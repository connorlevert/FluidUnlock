#!/bin/bash
# Builds FluidUnlock.app into ./build and (optionally) installs it to /Applications.
#   ./build.sh            -> release build into ./build/FluidUnlock.app
#   ./build.sh install    -> also copy to /Applications and launch
set -euo pipefail
cd "$(dirname "$0")"

APP=build/FluidUnlock.app
swift build -c release
BIN=$(swift build -c release --show-bin-path)/FluidUnlock

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/FluidUnlock"
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.fluidunlock.FluidUnlock</string>
  <key>CFBundleName</key><string>FluidUnlock</string>
  <key>CFBundleDisplayName</key><string>FluidUnlock</string>
  <key>CFBundleExecutable</key><string>FluidUnlock</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.3.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCameraUsageDescription</key><string>FluidUnlock uses the camera for face, gesture, QR, object and colour unlocks, and for intruder photos.</string>
  <key>NSMicrophoneUsageDescription</key><string>FluidUnlock listens for your passphrase, claps, melodies and screams, and records intruder audio.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>FluidUnlock recognises your secret passphrase.</string>
  <key>NSLocationUsageDescription</key><string>FluidUnlock uses your location for the anti-theft geofence and to read Wi-Fi network names.</string>
  <key>NSLocationWhenInUseUsageDescription</key><string>FluidUnlock uses your location for the anti-theft geofence and to read Wi-Fi network names.</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>FluidUnlock unlocks when your trusted Bluetooth devices are nearby.</string>
  <key>NSAppleEventsUsageDescription</key><string>FluidUnlock can type your password via System Events and send intruder emails via Mail.</string>
  <key>NSLocalNetworkUsageDescription</key><string>FluidUnlock lets your iPhone lock and unlock this Mac over your local network.</string>
  <key>NSBonjourServices</key><array><string>_fluidunlock._tcp</string></array>
</dict></plist>
PLIST

cat > build/entitlements.plist <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.device.camera</key><true/>
  <key>com.apple.security.device.audio-input</key><true/>
  <key>com.apple.security.personal-information.location</key><true/>
  <key>com.apple.security.device.bluetooth</key><true/>
  <key>com.apple.security.automation.apple-events</key><true/>
</dict></plist>
ENT

# Signing: a stable identity keeps macOS permissions (Accessibility, Camera, Mic) across rebuilds.
# Priority: $FLUIDUNLOCK_SIGN_IDENTITY, then the project-local keychain in ./signing, then ad-hoc.
KC="$PWD/signing/FluidUnlockSigning.keychain-db"
KCARGS=()
if [[ -n "${FLUIDUNLOCK_SIGN_IDENTITY:-}" ]]; then
  IDENTITY="$FLUIDUNLOCK_SIGN_IDENTITY"
elif [[ -f "$KC" && -f signing/.keychain-pass ]]; then
  security unlock-keychain -p "$(cat signing/.keychain-pass)" "$KC"
  IDENTITY=$(security find-identity "$KC" | awk '/FluidUnlock Local Signing/ {print $2; exit}')
  KCARGS=(--keychain "$KC")
else
  IDENTITY="-"
fi
codesign --force --deep --options runtime --entitlements build/entitlements.plist "${KCARGS[@]}" -s "${IDENTITY:--}" "$APP"
echo "Built $APP (signed with: $IDENTITY)"

if [[ "${1:-}" == "install" ]]; then
  pkill -x FluidUnlock 2>/dev/null || true
  sleep 1
  rm -rf /Applications/FluidUnlock.app
  cp -R "$APP" /Applications/
  # Refresh Launch Services + Notification Center so the app icon shows in notifications.
  touch /Applications/FluidUnlock.app
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/FluidUnlock.app >/dev/null 2>&1 || true
  killall usernoted NotificationCenter >/dev/null 2>&1 || true
  open /Applications/FluidUnlock.app
  echo "Installed to /Applications and launched."
fi
