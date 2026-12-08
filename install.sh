#!/bin/sh
# Installs MouseFix from the latest GitHub release and opens it.
# A curl download isn't marked as "downloaded from the internet", so macOS doesn't show
# the "Apple could not verify" warning that a browser download of the same app gets.
#   curl -fsSL https://raw.githubusercontent.com/Abel2932/mousefix/main/install.sh | sh
set -e
URL="https://github.com/Abel2932/mousefix/releases/latest/download/MouseFix.zip"
APP="$HOME/Applications/MouseFix.app"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "Downloading MouseFix..."
curl -fsSL "$URL" -o "$WORK/app.zip"

pkill -f "MouseFix.app/Contents/MacOS/MouseFix" 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$HOME/Applications"
ditto -x -k "$WORK/app.zip" "$HOME/Applications"
open "$APP"

echo ""
echo "MouseFix is installed in your Applications folder and starts at every login."
echo "Last step: in System Settings > Privacy & Security > Accessibility, turn on MouseFix."
echo "It starts working as soon as you do. Look for the mouse icon in the menu bar."
