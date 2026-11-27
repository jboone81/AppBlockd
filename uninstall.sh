#!/bin/bash
LABEL="com.jboone81.appblockd"
if [ -f "/Library/Application Support/AppBlock/block.json" ]; then
    echo "A block is active. You can't uninstall until it ends."
    exit 1
fi
sudo launchctl bootout system/$LABEL 2>/dev/null || true
sudo rm -f "/Library/LaunchDaemons/$LABEL.plist" /Library/PrivilegedHelperTools/appblockd
echo "appblockd uninstalled"