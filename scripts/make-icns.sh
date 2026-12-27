#!/bin/bash
# Builds a macOS .icns app icon from an SVG, using only tools that come with macOS.
# Usage: scripts/make-icns.sh <input.svg> <output.icns>
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <input.svg> <output.icns>" >&2
  exit 1
fi
svg="$1"
icns="$2"

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
iconset="$work_dir/AppIcon.iconset"
mkdir "$iconset"

render() {
  sips -s format png -z "$1" "$1" "$svg" --out "$iconset/$2" >/dev/null
}

for size in 16 32 128 256 512; do
  render "$size" "icon_${size}x${size}.png"
  render "$((size * 2))" "icon_${size}x${size}@2x.png"
done

iconutil -c icns "$iconset" -o "$icns"
