#!/bin/sh
set -e
cd "$(dirname "$0")"
APP="PointerSwap.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/"
# Explicit target: this toolchain defaults to a newer macOS than the one installed (error -10825).
swiftc -O -swift-version 5 -target arm64-apple-macos13 main.swift -o "$APP/Contents/MacOS/PointerSwap"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>PointerSwap</string>
  <key>CFBundleIdentifier</key><string>local.pointerswap</string>
  <key>CFBundleName</key><string>PointerSwap</string>
  <key>CFBundleDisplayName</key><string>PointerSwap</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign -s - --force "$APP"
echo "Built $(pwd)/$APP"
