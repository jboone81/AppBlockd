#!/bin/bash
# Usage: ./start-block.sh <minutes> "/Applications/App1.app" "/Applications/App2.app" ...
MINUTES=$1; shift
FILE="/Library/Application Support/AppBlock/block.json"
if [ -f "$FILE" ]; then echo "A block is already active."; exit 1; fi

APPS=$(printf '"%s",' "$@"); APPS="[${APPS%,}]"
END=$(( $(date +%s) + MINUTES * 60 ))
echo "{\"apps\":$APPS,\"endTime\":$END}" | sudo tee "$FILE" > /dev/null
echo "Blocking $# app(s) for $MINUTES minutes"