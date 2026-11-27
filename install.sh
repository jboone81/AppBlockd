#!/bin/bash
set -e
LABEL="com.jboone81.appblockd"

swift build -c release

sudo mkdir -p /Library/PrivilegedHelperTools "/Library/Application Support/AppBlock"
sudo cp .build/release/appblockd /Library/PrivilegedHelperTools/appblockd
sudo chown root:wheel /Library/PrivilegedHelperTools/appblockd
sudo chmod 755 /Library/PrivilegedHelperTools/appblockd

sudo cp "$LABEL.plist" /Library/LaunchDaemons/
sudo chown root:wheel "/Library/LaunchDaemons/$LABEL.plist"
sudo chmod 644 "/Library/LaunchDaemons/$LABEL.plist"

sudo launchctl bootout system/$LABEL 2>/dev/null || true
sudo launchctl bootstrap system "/Library/LaunchDaemons/$LABEL.plist"
echo "appblockd installed and running"