#!/bin/bash
# Renders the app icon and packs it into Resources/AppIcon.icns.
# Only needed after changing Scripts/render-icon.swift; the .icns is checked in.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

xcrun -sdk macosx swiftc -O Scripts/render-icon.swift -o "$WORK/render-icon"
"$WORK/render-icon" "$WORK/icon.png"

ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$WORK/icon.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$WORK/icon.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

mkdir -p Resources
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
echo "Wrote $(pwd)/Resources/AppIcon.icns"
