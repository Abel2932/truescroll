#!/bin/sh
# Installs TrueScroll from the latest GitHub release and opens it.
# A curl download isn't marked as "downloaded from the internet", so macOS doesn't show
# the "Apple could not verify" warning that a browser download of the same app gets.
#   curl -fsSL https://raw.githubusercontent.com/Abel2932/truescroll/main/install.sh | sh
set -e
URL="https://github.com/Abel2932/truescroll/releases/latest/download/TrueScroll.zip"
APP="$HOME/Applications/TrueScroll.app"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "Downloading TrueScroll..."
curl -fsSL "$URL" -o "$WORK/app.zip"

pkill -f "TrueScroll.app/Contents/MacOS/TrueScroll" 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$HOME/Applications"
ditto -x -k "$WORK/app.zip" "$HOME/Applications"
open "$APP"

echo ""
echo "TrueScroll is installed in your Applications folder and starts at every login."
echo "Last step: in System Settings > Privacy & Security > Accessibility, turn on TrueScroll."
echo "It starts working as soon as you do. Look for the mouse icon in the menu bar."
