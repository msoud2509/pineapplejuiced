#!/bin/bash
# Builds PineappleJuiced.app and zips it to .build/PineappleJuiced.zip.
# Usage: scripts/package.sh [version] [build-number]
# Without arguments, the values in Resources/Info.plist are kept.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-}"
build_number="${2:-}"
app=".build/PineappleJuiced.app"
zip=".build/PineappleJuiced.zip"

swift build -c release
bin_dir="$(swift build -c release --show-bin-path)"

rm -rf "$app" "$zip"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/Pineapplejuiced" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Sources/Pineapplejuiced/Resources/pineapple.svg "$app/Contents/Resources/"
scripts/make-icns.sh Resources/AppIcon.svg "$app/Contents/Resources/AppIcon.icns"

if [[ -n "$version" ]]; then
  plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
fi
if [[ -n "$build_number" ]]; then
  plutil -replace CFBundleVersion -string "$build_number" "$app/Contents/Info.plist"
fi

codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "$zip"
echo "Created $zip"
