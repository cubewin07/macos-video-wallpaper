#!/bin/sh
# Builds "dist/Video Wallpaper.app", signed ad hoc for use on this Mac.
set -eu
cd "$(dirname "$0")/.."
scratch="${SCRATCH_PATH:-/tmp/macos-video-wallpaper-build}"
swift build -c release --scratch-path "$scratch" --product VideoWallpaper
bin="$(swift build -c release --scratch-path "$scratch" --show-bin-path)"
app="dist/Video Wallpaper.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/VideoWallpaper" "$app/Contents/MacOS/"
# Made by scripts/make-icon.swift; see the comment there to redraw it.
cp packaging/AppIcon.icns "$app/Contents/Resources/"
cp packaging/Info.plist "$app/Contents/"
codesign --force --sign - "$app"
echo "built $app"
