#!/bin/bash
set -e
LABEL="com.jboone81.appblockd"
APP="build/AppBlock.app"

# Build both the app and the daemon
swift build -c release

rm -rf "$APP" build/AppBlock.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# App executable
cp .build/release/AppBlockApp "$APP/Contents/MacOS/AppBlock"

# Bundled helper daemon + its launchd plist (the app installs these on first launch)
cp .build/release/appblockd "$APP/Contents/MacOS/appblockd"
cp "$LABEL.plist" "$APP/Contents/Resources/$LABEL.plist"

# App icon (stop sign)
swift scripts/make-icon.swift build/AppBlock.iconset
iconutil -c icns build/AppBlock.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>AppBlock</string>
    <key>CFBundleIdentifier</key><string>com.jboone81.appblock</string>
    <key>CFBundleName</key><string>AppBlock</string>
    <key>CFBundleDisplayName</key><string>AppBlock</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Sign the helper first, then the whole app (ad-hoc, for your own Mac)
codesign --force --sign - "$APP/Contents/MacOS/appblockd"
codesign --force --sign - "$APP"

# Make Finder/Dock pick up the new icon
touch "$APP"
echo "Built $APP"
