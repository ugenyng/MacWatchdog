#!/bin/bash
# Builds build/MacWatchdog.app. Usage: scripts/build-app.sh [--universal]
set -euo pipefail
cd "$(dirname "$0")/.."

archs=("$(uname -m)")
[[ "${1:-}" == "--universal" ]] && archs=(arm64 x86_64)

binaries=()
for arch in "${archs[@]}"; do
  options=(-c release --triple "$arch-apple-macosx13.0" --scratch-path ".build/$arch" --product MacWatchdog)
  swift build "${options[@]}"
  binaries+=("$(swift build "${options[@]}" --show-bin-path)/MacWatchdog")
done

app="build/MacWatchdog.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/MacWatchdog"
strip -S "$app/Contents/MacOS/MacWatchdog"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R Resources/*.lproj "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist" "$app"/Contents/Resources/*.lproj/*.strings

# Ad-hoc signature: enough to run on this Mac, not notarized by Apple.
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app ($(lipo -archs "$app/Contents/MacOS/MacWatchdog"))"
