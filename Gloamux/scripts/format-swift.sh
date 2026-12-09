#!/bin/sh
# Format or lint first-party Swift without traversing vendored dependencies or build output.
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
mode=${1:---lint}
if [ "$#" -gt 1 ]; then
    echo "usage: format-swift.sh [--lint | --format]" >&2
    exit 2
fi
case "$mode" in
    --lint|--format) ;;
    *) echo "usage: format-swift.sh [--lint | --format]" >&2; exit 2 ;;
esac
formatter=${SWIFTFORMAT_BIN:-swiftformat}
expected=$(cat "$repo_dir/.swiftformat-version")
actual=$("$formatter" --version) || {
    echo "Install SwiftFormat $expected, or set SWIFTFORMAT_BIN to its executable." >&2
    exit 1
}
if [ "$actual" != "$expected" ]; then
    echo "SwiftFormat $expected is required (found $actual). Set SWIFTFORMAT_BIN to the matching executable." >&2
    exit 1
fi
cd "$repo_dir"
if [ "$mode" = --lint ]; then
    set -- --lint
else
    set --
fi
exec "$formatter" Gloamux/Package.swift Gloamux/Sources Gloamux/Tests \
    --config "$repo_dir/.swiftformat" --cache ignore "$@"
