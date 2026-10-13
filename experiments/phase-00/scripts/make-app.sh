#!/bin/zsh
# Builds the spike and wraps it into AIDeskSpike.app (ad-hoc signed).
# Usage: scripts/make-app.sh [debug|release]
set -euo pipefail
config=${1:-release}
root=${0:A:h:h}
cd "$root/Spike"
swift build -c "$config" --product SpikeApp
swift build -c "$config" --product AIDeskHook
bin=$(swift build -c "$config" --show-bin-path)
app="$root/build/AIDeskSpike.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/SpikeApp" "$app/Contents/MacOS/AIDeskSpike"
cp "$bin/AIDeskHook" "$app/Contents/MacOS/AIDeskHook"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>dev.aidesk.spike00</string>
  <key>CFBundleName</key><string>AIDeskSpike</string>
  <key>CFBundleExecutable</key><string>AIDeskSpike</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$app/Contents/MacOS/AIDeskHook"
codesign --force --sign - "$app"
echo "$app ($config)"
