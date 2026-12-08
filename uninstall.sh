#!/bin/sh
# Removes TrueScroll and stops it from starting at login.
#   curl -fsSL https://raw.githubusercontent.com/Abel2932/truescroll/main/uninstall.sh | sh
BIN="TrueScroll.app/Contents/MacOS/TrueScroll"
for dir in "$HOME/Applications" /Applications; do
    if [ -d "$dir/TrueScroll.app" ]; then
        "$dir/$BIN" --unregister 2>/dev/null || true   # remove it from Login Items
        pkill -f "$dir/$BIN" 2>/dev/null || true
        rm -rf "$dir/TrueScroll.app"
    fi
done
defaults delete com.truescroll.app 2>/dev/null || true   # its settings
echo "TrueScroll removed. You can also remove it from Accessibility"
echo "in System Settings > Privacy & Security."
