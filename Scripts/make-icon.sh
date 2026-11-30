#!/bin/bash
# Renders the app icon into Resources/AppIcon.icns (flat, for older systems and Finder previews) and
# Resources/AppIcon.icon (Icon Composer layers that macOS 26 renders with Liquid Glass).
# Only needed after changing Scripts/render-icon.swift; both are checked in.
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

# Icon Composer document: the indigo tile is the fill; keycap and dial are layers.
ICON="Resources/AppIcon.icon"
rm -rf "$ICON"
mkdir -p "$ICON/Assets"
"$WORK/render-icon" --layers "$ICON/Assets"
cat > "$ICON/icon.json" <<'JSON'
{
  "fill" : {
    "linear-gradient" : [
      "display-p3:0.30000,0.32000,0.93000,1.00000",
      "display-p3:0.11000,0.09000,0.36000,1.00000"
    ]
  },
  "groups" : [
    {
      "layers" : [
        { "glass" : true, "image-name" : "dial.png", "name" : "dial" }
      ],
      "shadow" : { "kind" : "neutral", "opacity" : 0.5 },
      "specular" : true,
      "translucency" : { "enabled" : false, "value" : 0.5 }
    },
    {
      "layers" : [
        { "glass" : false, "image-name" : "keycap.png", "name" : "keycap" }
      ],
      "shadow" : { "kind" : "layer-color", "opacity" : 0.5 },
      "specular" : true,
      "translucency" : { "enabled" : false, "value" : 0.5 }
    }
  ],
  "supported-platforms" : {
    "squares" : [ "macOS" ]
  }
}
JSON
echo "Wrote $(pwd)/$ICON"
