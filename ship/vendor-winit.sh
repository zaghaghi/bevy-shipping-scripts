#!/bin/zsh
# winit 0.30.13, which Bevy 0.20 uses, with what the stores need (ship/winit-0.30.13.patch), into
# vendor/winit. Then, once, in your workspace's Cargo.toml:
#   [workspace]
#   exclude = ["vendor/winit"]
#   [patch.crates-io]
#   winit = { path = "vendor/winit" }
# docs/APPLE.md says what it changes, and when you can drop it.
set -e
cd "${0:A:h:h}"
version=0.30.13
sum=a6755fa58a9f8350bd1e472d4c3fcc25f824ec358933bba33306d0b63df5978d   # crates.io's
[[ ! -e vendor/winit ]] || { echo "vendor/winit is already there: delete it to make it again" >&2; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
curl -fsSL -o "$work/winit.crate" https://static.crates.io/crates/winit/winit-$version.crate
echo "$sum  $work/winit.crate" | shasum -a 256 -c - >/dev/null || { echo "that is not winit $version" >&2; exit 1; }
tar xzf "$work/winit.crate" -C "$work"
patch -s -p1 -d "$work/winit-$version" < ship/winit-$version.patch
mkdir -p vendor && mv "$work/winit-$version" vendor/winit
echo "vendor/winit is winit $version, patched"
