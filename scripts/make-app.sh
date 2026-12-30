#!/bin/sh
# Builds a release FPGAStudio.app in ./dist (ad-hoc signed, for local use).
set -eu
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="dist/FPGAStudio.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/FPGAStudio" "$APP/Contents/MacOS/"
cp -R "$BIN/FPGAStudio_FPGAStudio.bundle" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>FPGA Studio</string>
    <key>CFBundleDisplayName</key><string>FPGA Studio</string>
    <key>CFBundleIdentifier</key><string>io.github.youssef-salem.FPGAStudio</string>
    <key>CFBundleExecutable</key><string>FPGAStudio</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "Built $APP"
