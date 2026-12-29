#!/bin/bash
# Builds PineappleJuiced.app and zips it to .build/PineappleJuiced.zip.
# Usage: scripts/package.sh [version] [build-number]
#        scripts/package.sh --debug
# Without arguments, the values in Resources/Info.plist are kept.
# --debug builds .build/PineappleJuiced-Debug.app instead, without a zip. It has its own bundle ID,
# so its settings and notification permission are separate from the real app.
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=release
name=PineappleJuiced
if [[ "${1:-}" == --debug ]]; then
  configuration=debug
  name=PineappleJuiced-Debug
  shift
fi

usage() {
  echo "Usage: scripts/package.sh [version] [build-number]" >&2
  echo "       scripts/package.sh --debug" >&2
  exit 64
}
if [[ "$configuration" == debug && $# -gt 0 ]] || (( $# > 2 )); then
  usage
fi
for arg in "$@"; do
  if [[ "$arg" == -* ]]; then usage; fi
done

version="${1:-}"
build_number="${2:-}"
app=".build/$name.app"
zip=".build/$name.zip"

swift build -c "$configuration"
bin_dir="$(swift build -c "$configuration" --show-bin-path)"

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

if [[ "$configuration" == debug ]]; then
  bundle_id="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
  plutil -replace CFBundleIdentifier -string "$bundle_id.debug" "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string "PineappleJuiced Debug" "$app/Contents/Info.plist"
fi

codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "$configuration" == debug ]]; then
  echo "Created $app"
  exit
fi
ditto -c -k --keepParent "$app" "$zip"
echo "Created $zip"
