#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(python3 scripts/version.py)
revision=$(git rev-parse :HostHelper/voxl)
if [[ ! -e HostHelper/voxl/.git || $(git -C HostHelper/voxl rev-parse HEAD) != "$revision" ]]; then
    echo "Run 'make init' to check out the pinned Voxl submodule." >&2
    exit 1
fi

# Patch a fresh copy without changing the submodule or clearing Cargo's cache.
src=.build/voxl-src
rm -rf "$src"
mkdir -p "$src"
git -C HostHelper/voxl archive "$revision" | tar -x -C "$src"
for patch in HostHelper/Patches/{scrolling,clients,on-demand,login,quality}.patch; do
    git apply --directory="$src" "$patch"
done
mkdir -p "$src/src/bin"
cp HostHelper/host.rs "$src/src/bin/voxl-host.rs"
X264_STATIC=1 OPUS_STATIC=1 cargo build --locked --release --bin voxl-host \
    --manifest-path "$src/Cargo.toml" --target-dir .build/target

app=Voxl.app/Contents
bin=$app/MacOS
res=$app/Resources
# A helper in Contents/MacOS inherits Voxl's foreground app identity.
host=$app/Helpers/voxl-host
mkdir -p "$bin" "$res" "$app/Helpers"
cp Resources/Info.plist "$app/"
plutil -insert CFBundleShortVersionString -string "$version" "$app/Info.plist"
plutil -insert CFBundleVersion -string "${GITHUB_RUN_NUMBER:-1}" "$app/Info.plist"
cp Resources/Voxl.icns "$res/"
cp "$src/LICENSE" "$res/Voxl-LICENSE.txt"
cp "$src/web/inter-LICENSE.txt" "$res/"
cp "$(pkg-config --variable=prefix x264)/COPYING" "$res/x264-GPL-2.0.txt"
cp "$(pkg-config --variable=prefix opus)/COPYING" "$res/Opus-LICENSE.txt"
swiftc -O -target "$(uname -m)-apple-macos14.0" -parse-as-library \
    Sources/*/*.swift -o "$bin/Voxl"
rm -f "$bin/voxl-host"
strip -S -o "$host" .build/target/release/voxl-host
if otool -L "$host" | tail -n +2 | grep -vE '^[[:space:]]+/(System/|usr/lib/)'; then
    echo "Expected a standalone host. Check the static libraries for x264 and Opus." >&2
    exit 1
fi
./scripts/sign.sh
