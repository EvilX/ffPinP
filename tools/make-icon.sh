#!/bin/sh
# Regenerates Resources/AppIcon.icns from tools/make-icon.swift.
set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
swiftc -O tools/make-icon.swift -o "$TMP/make-icon"
"$TMP/make-icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$TMP/AppIcon.iconset/icon_512x512.png" Resources/AppIcon-preview.png
echo "Wrote Resources/AppIcon.icns"
