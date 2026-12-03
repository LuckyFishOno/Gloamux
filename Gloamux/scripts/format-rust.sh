#!/bin/sh
# Format only the first-party desktop helper crate with a pinned rustfmt.
set -eu
repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
mode=${1:---lint}
if [ "$#" -gt 1 ]; then
    echo "usage: format-rust.sh [--lint | --format]" >&2
    exit 2
fi
case "$mode" in
    --lint|--format) ;;
    *) echo "usage: format-rust.sh [--lint | --format]" >&2; exit 2 ;;
esac
formatter=${RUSTFMT:-rustfmt}
expected=$(cat "$repo_dir/Gloamux/RDP/.rustfmt-version")
version=$("$formatter" --version) || {
    echo "Provide rustfmt $expected, or set RUSTFMT to its executable." >&2
    exit 1
}
actual=$(printf '%s\n' "$version" | awk '{print $2}')
if [ "$actual" != "$expected" ]; then
    echo "rustfmt $expected is required (found $actual). Set RUSTFMT to the matching executable." >&2
    exit 1
fi
cd "$repo_dir"
export RUSTFMT="$formatter"
if [ "$mode" = --lint ]; then
    exec cargo fmt --manifest-path Gloamux/RDP/Cargo.toml -- --check
fi
exec cargo fmt --manifest-path Gloamux/RDP/Cargo.toml
