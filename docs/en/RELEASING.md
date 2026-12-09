# Releasing Gloamux

[English](RELEASING.md) · [繁體中文](../zh-TW/RELEASING.md) · [Back to README](../../README.md)

Current release: **Gloamux 1.1.0**. This procedure covers local review, validation, and publication. Building a package does not authorize a push, release, history rewrite, or website deployment.

## Version rules

| Field | Current release | Next fix (example) |
|---|---|---|
| Release title | `Gloamux 1.1.0` | `Gloamux 1.1.1` |
| Git tag | `v1.1.0` | `v1.1.1` |
| App version (`CFBundleShortVersionString`) | `1.1.0` | `1.1.1` |
| Release build (`GloamuxReleaseBuild`) | `1` | `2` |
| Update sequence (`CFBundleVersion` and `sparkle:version`) | `1` | `2` |

- **Small changes: `1.1.x`.** Fixes and small adjustments increase the third component, for example `1.1.0 → 1.1.1 → 1.1.2`.
- **Large changes: `1.x`.** Larger changes increase the second component and reset the third to zero, for example `1.1.2 → 1.2.0 → 1.3.0`.
- App versions and tags always retain three numeric components. `1.x` names a release series; an actual release uses `1.2.0`. Small changes within that series continue as `1.2.0 → 1.2.1`.
- Release titles, update titles, README version lines, and release commit subjects contain only `Gloamux VERSION`. Never append `(build N)`.
- The Free release build starts at 1 and increases once for every published release signed with the Free key. It is technical metadata, included in the release's build information and local artifact directory.
- Sparkle orders updates by the internal sequence, independent of the displayed app version. Free uses the release build for both `CFBundleVersion` and `sparkle:version`. Increase it for each release signed with the same key. See [Sparkle's version requirements](https://sparkle-project.org/documentation/upgrading/).
- Keep `package-app.sh` defaults at the release being prepared. Local builds use those defaults. Do not reuse a published tag or replace a published archive; publish the next patch and build instead.

## Prerequisites

Use an Apple silicon Mac with macOS 14 or later, Xcode, Rust 1.94 or later, Python 3, the GitHub CLI, and the standard macOS packaging tools. Check `gh auth status` for access to `LuckyFishOno/Gloamux`.

The EdDSA private key must be in the login Keychain under account `Gloamux-Free-20261209-final`; its public half must equal `update_key` in `package-app.sh`. After building once, check it with:

```sh
/tmp/gloamux-build/artifacts/sparkle/Sparkle/bin/generate_keys --account Gloamux-Free-20261209-final -p
```

Every new DMG needs a new signature, created by `appcast.sh`. Re-signing an archive does not require replacing the key. Keep private keys out of the repository, console logs, notes, and build artifacts. Back up the key with Sparkle's `generate_keys -x` to a password manager. A key change requires a deliberate migration plan: installed apps trust the key embedded in them.

## 1. Prepare the release

Inspect the current local and remote state; preserve unrelated work. Update both English and Traditional Chinese documents together:

- `package-app.sh`: app version and release build defaults.
- Both READMEs: the `**Gloamux VERSION**` line, headline capabilities, platform and installation requirements.
- `USER-GUIDE`: user-visible behavior, menus, shortcuts, Settings, and CLI commands, with names matching the app.
- `ROADMAP`: included capabilities and maintenance scope. Do not describe development checkpoints as public releases.
- `DATA-PROTECTION`: stored data, secrets, output paths, and remaining protection gaps.
- `DEVELOPMENT`: architecture, preferences, scripts, and test instructions.
- `VERIFICATION`: actual results, dates, external skips, historical coverage, and checks still pending. Never present an earlier run as a new result.
- Website generator and generated pages: accurate product facts in both languages. Local generation does not deploy.
- Screenshots: replace only when needed to show the current interface. Use disposable workspaces and example hosts, with no personal identifiers or secrets.

Keep generated builds, credentials, and local hosting material out of the repository. Review `git diff --stat` and `git diff --check`, relative links, and packaged CLI help.

## 2. Build for review

For an uncommitted local review package:

```sh
Gloamux/scripts/release.sh build 1.1.1 2 --preview
```

`--preview` allows local changes. It does not push, tag, publish, or delete anything on GitHub. The script still checks the app defaults, unused tag, published update sequence, signing key, tests, app, and DMG. `--skip-tests` is allowed only after the suites have passed on the same source.

Artifacts go to `build/release/1.1.1-2/`: `Gloamux.app`, `Gloamux.dmg`, checksum, self-test output, and `source.sha256`. The source fingerprint covers tracked and non-ignored new files, including paths, contents, symlink targets, and executable bits. It does not depend on commit history. Building fails if source changes during packaging; publishing fails if the source no longer matches the archive.

Checks include Swift and Rust suites, version fields, feed URL and key, daily checks, Sparkle framework, deep signature validation, arm64 executables, packaged self-test 9/9, CLI version, DMG contents, the Applications link, image verification, and SHA-256. External fixtures may be skipped; record them accurately. Run the packaged feature check in an isolated app copy as described in [Development](DEVELOPMENT.md#feature-check).

## 3. Review, commit, and push

Show the owner the concrete local changes, release notes, package, and validation. Wait for explicit authorization when publication is gated on review. Use a release commit subject such as `Release Gloamux 1.1.1`.

Ordinary releases use a clean `main`, a normal commit, and `git push origin main`. Do not force-push or delete releases/tags during ordinary maintenance. Any one-time repository reset requires separate owner authorization and is performed immediately before the authorized push; it is not part of `release.sh`.

If any source or documentation changes after packaging, rebuild. A commit that records the identical source does not invalidate the source fingerprint.

## 4. Prepare release notes

Write English notes to `build/release/1.1.1-2/notes.md`. Release notes describe the product and its user-facing capabilities:

```markdown
**Gloamux 1.1.1** is a native macOS workspace for SSH, file transfers, and remote desktops.

## Included
- Saved connections, terminal tabs and splits, and three workspace layouts.
- SFTP, SCP, FTP/FTPS, remote editing, and resumable file transfers.
- RDP and VNC, SSH jump hosts, proxies, forwarding, and X11.
- Session Log, runbooks, the command line, and opt-in AI agent access through MCP.

## Installation
1. Open **Gloamux.dmg** and drag **Gloamux.app** onto **Applications**.
2. Open Gloamux from Applications.
3. If macOS blocks the first launch, use **System Settings › Privacy & Security › Open Anyway**.

Requires macOS 14 or later and an Apple silicon Mac. The app is ad hoc signed and is not notarized.

## Validation
Record the actual Swift/Rust counts, external skips, packaged checks, and remaining limits.
```

Do not add the build information section yourself: publication appends the release build, update sequence, architecture, minimum macOS, commit, and DMG checksum.

## 5. Publish after authorization

```sh
Gloamux/scripts/release.sh publish 1.1.1 2 build/release/1.1.1-2/notes.md
```

The script requires a clean `main`, matching defaults and source fingerprint, an unused tag, an update sequence above the published feed, the correct Keychain key, unchanged DMG, matching README version lines, and a remote `main` matching local HEAD. Network or authentication failures stop publication.

It renders notes through GitHub's Markdown API, freshly signs the DMG with EdDSA, writes and validates `appcast.xml`, and creates `v1.1.1` with title **Gloamux 1.1.1**. It attaches the DMG and feed and marks the release latest. Finally it checks the latest-download URL and feed sequence.

## 6. Verify publication

Read the release page, check the download and SHA-256, and test **Gloamux › Check for Updates** from the preceding installed build. Confirm download, signature verification, replacement, relaunch, and preservation of connections/settings. A feed or unit test alone does not establish successful installation. Report what ran and any remaining limits.

Website deployment is a separate action and requires authorization.

## Troubleshooting

| Failure | Action |
|---|---|
| Existing tag or non-increasing update sequence | Pick the next patch and release build; never silently reuse a tag. |
| Network/authentication/feed error | Fix access and retry; do not assume there are no releases. |
| Defaults or README mismatch | Update both languages and package defaults, then rebuild. |
| Missing or different Keychain key | Import the correct private-key backup. Do not silently rotate keys. |
| Source fingerprint or DMG checksum mismatch | Rebuild the reviewed source; never edit the fingerprint to bypass a mismatch. |
| Remote main differs | Inspect remote changes, push only when authorized, and rebuild if source changed. |
| Test fails | Inspect the failure and rerun it alone to distinguish fixture problems from product defects. Fix a real defect before publication. |
| Feed asset is unavailable | Check the release asset and allow for GitHub propagation; do not claim an update was installed. |
