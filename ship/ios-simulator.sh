#!/bin/zsh
# The game on a simulated iPhone or iPad, and a screenshot of it. Needs no Apple account.
#   ship/ios-simulator.sh OUT.png                 # an iPhone 17
#   SIM="iPad Air 13-inch (M3)" ship/ios-simulator.sh OUT.png
#   WAIT=30    seconds before the picture (the first frames are bare while the shaders compile)
#   KEEP=1     leaves it running: open Simulator.app to play it
source "${0:A:h}/common.sh"
set -eu
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
export IPHONEOS_DEPLOYMENT_TARGET=$IOS_MIN
OUT=${1:?"usage: ship/ios-simulator.sh OUT.png"}
SIM=${SIM:-iPhone 17}
cargo build --release -p $CARGO_PACKAGE --bin $CARGO_BIN $features --target aarch64-apple-ios-sim
APP="target/dist/ios-simulator/$APP_NAME.app"
rm -rf "$APP" && mkdir -p "$APP"
cp "$TARGET/aarch64-apple-ios-sim/release/$CARGO_BIN" "$APP/$CARGO_BIN"
[[ -z $ASSETS ]] || cp -R "$ASSETS" "$APP/assets"
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleDisplayName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleExecutable</key><string>$CARGO_BIN</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
  <key>MinimumOSVersion</key><string>$IOS_MIN</string>
$(ios_screen_plist)
</dict>
</plist>
PLIST
clean_app "$APP"
codesign --force --sign - "$APP"
xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl terminate "$SIM" $BUNDLE_ID 2>/dev/null || true
xcrun simctl install "$SIM" "$APP"
xcrun simctl launch "$SIM" $BUNDLE_ID
sleep ${WAIT:-30}
xcrun simctl io "$SIM" screenshot "$OUT" >/dev/null
# still there after all that? an app that stops at launch leaves a picture of the home screen
if ! xcrun simctl spawn "$SIM" launchctl list | grep -q "$BUNDLE_ID"; then
  echo "the app has stopped: xcrun simctl spawn '$SIM' log show --last 2m --predicate 'process == \"$CARGO_BIN\"'" >&2
  exit 1
fi
[[ ${KEEP:-0} == 1 ]] || xcrun simctl terminate "$SIM" $BUNDLE_ID
echo "$OUT"
