#!/bin/sh
# Builds build/FFPiP.app (menu bar app, no Dock icon). Needs only the Xcode Command Line Tools.
# ARCHS selects the architectures, e.g. ARCHS="arm64 x86_64" for a universal binary (default: this Mac's).
set -eu
cd "$(dirname "$0")"
APP=build/FFPiP.app
VERSION=1.0   # shown in the About window
BUILD=1
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
[ -f Resources/AppIcon.icns ] || ./tools/make-icon.sh
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
OBJ=build/obj
rm -rf "$OBJ"
mkdir -p "$OBJ"
for arch in ${ARCHS:-$(uname -m)}; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "$OBJ/FFPiP-$arch"
done
lipo -create "$OBJ"/FFPiP-* -output "$APP/Contents/MacOS/FFPiP"
rm -rf "$OBJ"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.ffpip</string>
    <key>CFBundleName</key><string>FFPiP</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleExecutable</key><string>FFPiP</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 Leonid Nasedkin</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
