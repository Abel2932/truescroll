#!/bin/sh
# Removes MouseFix and stops it from starting at login.
#   curl -fsSL https://raw.githubusercontent.com/Abel2932/mousefix/main/uninstall.sh | sh
BIN="MouseFix.app/Contents/MacOS/MouseFix"
for dir in "$HOME/Applications" /Applications; do
    if [ -d "$dir/MouseFix.app" ]; then
        "$dir/$BIN" --unregister 2>/dev/null || true   # remove it from Login Items
        pkill -f "$dir/$BIN" 2>/dev/null || true
        rm -rf "$dir/MouseFix.app"
    fi
done
defaults delete com.mousefix.app 2>/dev/null || true   # its settings
echo "MouseFix removed. You can also remove it from Accessibility"
echo "in System Settings > Privacy & Security."
