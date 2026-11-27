#!/bin/bash
set -e
swift build -c release --product AppBlockApp

APP="build/AppBlock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/AppBlockApp "$APP/Contents/MacOS/AppBlock"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>AppBlock</string>
    <key>CFBundleIdentifier</key><string>com.jboone81.appblock</string>
    <key>CFBundleName</key><string>AppBlock</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"
