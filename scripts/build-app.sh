#!/usr/bin/env bash
# Builds ClaudeMeter.app. Pass --install to copy it into ~/Applications and launch it.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="build/ClaudeMeter.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ClaudeMeter"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeMeter"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Claude Meter</string>
    <key>CFBundleDisplayName</key><string>Claude Meter</string>
    <key>CFBundleIdentifier</key><string>com.whoisjoshua.claudemeter</string>
    <key>CFBundleExecutable</key><string>ClaudeMeter</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x ClaudeMeter 2>/dev/null || true
    rm -rf "$HOME/Applications/ClaudeMeter.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/ClaudeMeter.app"
    echo "Installed to ~/Applications/ClaudeMeter.app and launched"
fi
