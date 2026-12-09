#!/bin/sh
# Builds and publishes a Gloamux release. See docs/en/RELEASING.md for the whole checklist.
#
#   Gloamux/scripts/release.sh build VERSION BUILD [--skip-tests] [--preview]
#   Gloamux/scripts/release.sh publish VERSION BUILD NOTES.md
#
# `build` checks the working tree, runs the tests, packages the app with VERSION and BUILD, makes
# build/release/VERSION-BUILD/Gloamux.dmg (the app and an Applications link), and verifies both.
# `publish` checks that the release commit is on GitHub and that both READMEs name this release, writes the
# Sparkle update feed (appcast.xml, with NOTES.md and the DMG's EdDSA signature), then creates the tag vVERSION
# and the GitHub release "Gloamux VERSION" with the DMG and the feed. The build information
# (tag, versions, architecture, commit, SHA-256) is appended to NOTES.md automatically.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
github_repo=LuckyFishOno/Gloamux
feed_url="https://github.com/$github_repo/releases/latest/download/appcast.xml"

fail() { printf 'release: %s\n' "$*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

[ $# -ge 3 ] || fail "usage: release.sh build VERSION BUILD [--skip-tests] [--preview] | release.sh publish VERSION BUILD NOTES.md"
command=$1 version=$2 build=$3
shift 3
printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || fail "VERSION must use MAJOR.MINOR.PATCH, for example 1.1.0, not '$version'"
printf '%s' "$build" | grep -Eq '^[0-9]+$' || fail "BUILD must be a whole number, not '$build'"

[ "$build" -gt 0 ] || fail "BUILD must be positive"
update_version=$build
preview=no

tag="v$version"
title="Gloamux $version"
out_dir="$repo_dir/build/release/$version-$build"
dmg="$out_dir/Gloamux.dmg"
app="$out_dir/Gloamux.app"
cd "$repo_dir"

check_tree() {
    [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || fail "check out main first"
    package=Gloamux/scripts/package-app.sh
    [ "$(sed -n 's/^version=${GLOAMUX_VERSION:-\(.*\)}$/\1/p' "$package")" = "$version" ] &&
        [ "$(sed -n 's/^build_number=${GLOAMUX_BUILD:-\(.*\)}$/\1/p' "$package")" = "$build" ] ||
        fail "set version=\${GLOAMUX_VERSION:-$version} and build_number=\${GLOAMUX_BUILD:-$build} in $package and commit it"
    [ "$preview" = yes ] || [ -z "$(git status --porcelain)" ] || { git status --short >&2; fail "commit or stash the changes above first"; }
    if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then fail "tag $tag already exists"; fi
}

# The EdDSA private key that signs updates must be in this Mac's login Keychain and match SUPublicEDKey.
check_update_key() {
    generate_keys=$(ls /tmp/gloamux-build/artifacts/sparkle/Sparkle/bin/generate_keys \
        Gloamux/.build/artifacts/sparkle/Sparkle/bin/generate_keys 2>/dev/null | head -n 1)
    [ -n "$generate_keys" ] || fail "Sparkle's tools are missing; run 'swift build --package-path Gloamux' once"
    expected=$(sed -n 's/^update_key=//p' Gloamux/scripts/package-app.sh)
    actual=$("$generate_keys" --account Gloamux-Free-20261209-final -p 2>/dev/null) ||
        fail "the Gloamux-Free-20261209-final update signing key is not in the login Keychain; import the backup (docs/en/RELEASING.md)"
    [ "$actual" = "$expected" ] || fail "the Keychain's update key does not match update_key in package-app.sh"
}

check_newer_build() {
    # Read the feed, never the human-facing release title. Fail closed on network/auth errors.
    releases=$(gh release list -R "$github_repo" --limit 1 --exclude-drafts --exclude-pre-releases --json tagName) ||
        fail "could not inspect published releases"
    [ "$releases" != '[]' ] || return 0
    latest_feed=$(mktemp)
    curl -fsL "$feed_url" -o "$latest_feed" || { rm -f "$latest_feed"; fail "could not read the published update feed"; }
    latest=$(xmllint --xpath 'string(/rss/channel/item/*[local-name()="version"])' "$latest_feed") || {
        rm -f "$latest_feed"; fail "invalid published update feed";
    }
    rm -f "$latest_feed"
    case $latest in ''|*[!0-9]*) fail "published update sequence is not an integer" ;; esac
    [ "$update_version" -gt "$latest" ] || fail "update sequence $update_version is not above published $latest"
}

source_digest() {
    python3 "$repo_dir/Gloamux/scripts/release-source.py"
}

case $command in
build)
    skip_tests=no
    for option in "$@"; do
        case $option in
            --skip-tests) skip_tests=yes ;;
            --preview) preview=yes ;;
            *) fail "unknown build option: $option" ;;
        esac
    done
    check_tree
    check_newer_build
    check_update_key

    if [ $skip_tests = no ]; then
        step "Swift tests"
        swift test --package-path Gloamux
        step "Rust remote desktop engine tests"
        (cd Gloamux/RDP && cargo test --release --locked)
    fi

    source_before=$(source_digest)
    step "Package Gloamux $version"
    rm -rf "$out_dir"
    mkdir -p "$out_dir"
    unset GLOAMUX_FEED_URL
    GLOAMUX_VERSION=$version GLOAMUX_BUILD=$build ./Gloamux/scripts/package-app.sh /tmp/gloamux-build "$out_dir"

    step "Verify the app"
    plist="$app/Contents/Info.plist"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$version" ] || fail "app version is not $version"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")" = "$update_version" ] || fail "update sequence is not $update_version"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :GloamuxReleaseBuild' "$plist")" = "$build" ] || fail "release build is not $build"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$plist")" = "$feed_url" ] || fail "the update feed is not $feed_url"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :SUEnableAutomaticChecks' "$plist" 2>/dev/null)" = "true" ] || fail "daily update checks are not on by default"
    [ "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$plist")" = "$(sed -n 's/^update_key=//p' Gloamux/scripts/package-app.sh)" ] ||
        fail "the app's update key does not match package-app.sh"
    [ -f "$app/Contents/Frameworks/Sparkle.framework/Versions/B/Sparkle" ] || fail "Sparkle.framework is missing"
    codesign --verify --deep --strict "$app"
    for binary in "$app/Contents/MacOS/Gloamux" "$app/Contents/Helpers/gloamux-rdp"; do
        [ "$(lipo -archs "$binary")" = arm64 ] || fail "$binary is not arm64"
    done
    workspace=$(mktemp -d)
    "$app/Contents/MacOS/Gloamux" --self-test --workspace "$workspace" | tee "$out_dir/self-test.txt"
    rm -rf "$workspace"
    grep -q '"implemented":9' "$out_dir/self-test.txt" && grep -q '"total":9' "$out_dir/self-test.txt" || fail "self-test did not pass every feature"
    [ "$("$app/Contents/Resources/bin/gloamux" --version)" = "$version" ] || fail "gloamux --version is not $version"

    step "Make Gloamux.dmg"
    stage="$out_dir/dmg"
    mkdir -p "$stage"
    ditto "$app" "$stage/Gloamux.app"
    ln -s /Applications "$stage/Applications"
    hdiutil create -volname Gloamux -srcfolder "$stage" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$dmg" >/dev/null
    rm -rf "$stage"

    step "Verify Gloamux.dmg"
    hdiutil verify "$dmg" >/dev/null
    mount=$(mktemp -d)
    hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$dmg" >/dev/null
    contents=$(ls "$mount" | tr '\n' ' ')
    link=$(readlink "$mount/Applications" || true)
    codesign --verify --deep --strict "$mount/Gloamux.app" || { hdiutil detach "$mount" -quiet; fail "the app in the DMG fails signature verification"; }
    hdiutil detach "$mount" -quiet
    [ "$contents" = "Applications Gloamux.app " ] || fail "unexpected DMG contents: $contents"
    [ "$link" = /Applications ] || fail "the Applications link points at '$link'"

    (cd "$out_dir" && shasum -a 256 Gloamux.dmg > Gloamux.dmg.sha256)
    [ "$(source_digest)" = "$source_before" ] || fail "source changed while building; rebuild"
    printf '%s\n' "$source_before" > "$out_dir/source.sha256"
    step "Done"
    printf 'App:     %s\nDMG:     %s (%s)\nSHA-256: %s\nCommit:  %s\n' "$app" "$dmg" "$(du -h "$dmg" | cut -f1 | tr -d ' ')" \
        "$(cut -d' ' -f1 "$out_dir/Gloamux.dmg.sha256")" "$(git rev-parse HEAD)"
    ;;

publish)
    [ $# -ge 1 ] || fail "publish needs the release notes file"
    notes=$1
    [ -s "$notes" ] || fail "release notes '$notes' are missing or empty"
    check_tree
    check_newer_build
    check_update_key
    [ -f "$dmg" ] || fail "no $dmg; run 'release.sh build $version $build' first"
    (cd "$out_dir" && shasum -a 256 -c Gloamux.dmg.sha256 >/dev/null) || fail "the DMG changed after it was built"
    grep -qF "**Gloamux $version**" README.md || fail "README.md does not name Gloamux $version"
    grep -qF "**Gloamux $version**" README.zh-TW.md || fail "README.zh-TW.md does not name Gloamux $version"

    [ -f "$out_dir/source.sha256" ] || fail "missing source fingerprint; rebuild"
    [ "$(source_digest)" = "$(cat "$out_dir/source.sha256")" ] || fail "source differs from the built DMG; rebuild"

    step "Check that main is on GitHub"
    commit=$(git rev-parse HEAD)
    remote=$(git ls-remote "https://github.com/$github_repo.git" refs/heads/main | cut -f1)
    [ "$remote" = "$commit" ] || fail "GitHub main is ${remote:-unknown}, not $commit; push main first"

    step "Write the update feed"
    notes_html="$out_dir/notes.html"
    gh api markdown -f mode=gfm -f context="$github_repo" -F text=@"$notes" > "$notes_html" ||
        fail "GitHub could not render $notes as HTML"
    appcast="$out_dir/appcast.xml"
    ./Gloamux/scripts/appcast.sh "$version" "$build" "$dmg" \
        "https://github.com/$github_repo/releases/download/$tag/Gloamux.dmg" "$notes_html" > "$appcast"
    xmllint --noout "$appcast" || fail "appcast.xml is not well-formed XML"

    step "Create $tag"
    body=$(mktemp)
    cat "$notes" > "$body"
    cat >> "$body" <<EOF

## Build information
- Tag: $tag
- App version: $version
- Release build: $build
- Update sequence: $update_version
- Architecture: arm64
- Minimum macOS: 14.0
- Commit: $commit
- Gloamux.dmg SHA-256: $(cut -d' ' -f1 "$out_dir/Gloamux.dmg.sha256")
EOF
    gh release create "$tag" "$dmg" "$appcast" -R "$github_repo" --target "$commit" --title "$title" --notes-file "$body" --latest
    rm -f "$body"
    git fetch -q --tags "https://github.com/$github_repo.git" 2>/dev/null || true

    step "Verify the release"
    gh release view "$tag" -R "$github_repo" --json name,tagName,assets \
        -q '"\(.name) · \(.tagName) · " + (.assets | map(.name + " " + (.size | tostring) + " bytes") | join(", "))'
    curl -fsIL "https://github.com/$github_repo/releases/latest/download/Gloamux.dmg" >/dev/null ||
        fail "the latest-download link does not answer"
    curl -fsL "$feed_url" | grep -qF "<sparkle:version>$update_version</sparkle:version>" ||
        fail "the update feed at $feed_url does not offer update sequence $update_version"
    printf 'Published %s: https://github.com/%s/releases/tag/%s\n' "$title" "$github_repo" "$tag"
    ;;

*) fail "unknown command '$command'; use build or publish" ;;
esac
