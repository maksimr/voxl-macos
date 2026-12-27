#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

revision=aaa3e6d0dd1278df84344fec243ee58e3c841ead
src=.build/voxl
if [[ ! -d $src/.git ]]; then
    git init -q "$src"
    git -C "$src" fetch --depth 1 https://github.com/tembo/voxl.git "$revision"
    git -C "$src" checkout -q --detach FETCH_HEAD
fi
[[ $(git -C "$src" rev-parse HEAD) == "$revision" ]] || { echo "Wrong Voxl revision in $src" >&2; exit 1; }
for patch in scrolling.patch display-recovery.patch clients.patch; do
    if ! git -C "$src" apply --reverse --check --quiet "$PWD/$patch"; then
        git -C "$src" apply "$PWD/$patch"
    fi
done
mkdir -p "$src/src/bin"
cp host.rs "$src/src/bin/voxl-host.rs"
cp retina.rs "$src/src/mac/retina.rs"
(cd "$src" && X264_STATIC=1 OPUS_STATIC=1 cargo build --locked --release --bin voxl-host)

app=Voxl.app/Contents
bin=$app/MacOS
res=$app/Resources
# A helper in Contents/MacOS inherits Voxl's foreground app identity.
host=$app/Helpers/voxl-host
mkdir -p "$bin" "$res" "$app/Helpers"
cp Info.plist "$app/"
cp Voxl.icns "$res/"
cp "$src/LICENSE" "$res/Voxl-LICENSE.txt"
cp "$src/web/inter-LICENSE.txt" "$res/"
cp "$(pkg-config --variable=prefix x264)/COPYING" "$res/x264-GPL-2.0.txt"
cp "$(pkg-config --variable=prefix opus)/COPYING" "$res/Opus-LICENSE.txt"
swiftc -O -target "$(uname -m)-apple-macos14.0" -parse-as-library \
    Voxl.swift Host.swift HostPassword.swift Connection.swift SavedLinks.swift DesktopView.swift Viewer.swift MenuBar.swift -o "$bin/Voxl"
rm -f "$bin/voxl-host"
strip -S -o "$host" "$src/target/release/voxl-host"
if otool -L "$host" | tail -n +2 | grep -vE '^[[:space:]]+/(System/|usr/lib/)'; then
    echo "Expected a standalone host. Check the static libraries for x264 and Opus." >&2
    exit 1
fi
codesign -f -s - "$host"
codesign -f -s - Voxl.app
codesign --verify --deep --strict Voxl.app
