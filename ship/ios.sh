#!/bin/zsh
# The game on an iPhone or iPad, or packed for the App Store.
#   ship/ios.sh                    # built, signed, installed and started on the plugged-in iPhone
#   IPAD=1 ship/ios.sh             # ... on the plugged-in iPad
#   INSTALL=0 ship/ios.sh          # built and signed only
#   STORE=1 ship/ios.sh            # signed for the App Store and TestFlight, as an .ipa
#   STORE=1 UPLOAD=1 ship/ios.sh   # ... validated and uploaded
# The device needs Developer Mode (Settings > Privacy & Security). The certificates and profiles are
# made as needed through the App Store Connect API (.env, docs/APPLE.md).
source "${0:A:h}/common.sh"
set -e
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
export IPHONEOS_DEPLOYMENT_TARGET=$IOS_MIN
DEVICE_TYPE=$([[ ${IPAD:-0} == 1 ]] && echo iPad || echo iPhone)
STORE=${STORE:-0}
# Every upload needs a build number of its own: the date and time.
if [[ $STORE == 1 ]]; then BUILD=${BUILD:-$(date +%Y%m%d.%H%M)}; INSTALL=0; else BUILD=${BUILD:-$VERSION}; fi
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

# ---- the device, its certificate and its profile
if [[ $STORE == 1 ]]; then
  ship/provision-store.py
else
  xcrun devicectl list devices --quiet --json-output "$WORK/devices.json" >/dev/null 2>&1 || true
  # devicectl lists the simulators too: only a real one will do
  read -r DEVICE UDID NAME <<< "$(python3 -c '
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    h = d["hardwareProperties"]
    if h.get("reality") == "physical" and h.get("deviceType") == sys.argv[2] and d["connectionProperties"].get("tunnelState") != "unavailable":
        print(d["identifier"], h["udid"], d["deviceProperties"]["name"]); break
' "$WORK/devices.json" $DEVICE_TYPE 2>/dev/null)" || true
  if [[ -n $UDID ]]; then
    ship/provision-device.py "$UDID" "$NAME"
  elif [[ ${INSTALL:-1} == 1 ]]; then
    echo "No $DEVICE_TYPE connected (plug it in, unlock it, trust this Mac)." >&2; exit 1
  fi
fi

# The newest profile for the bundle id. A development one lets a debugger attach and lists devices;
# an App Store one does neither.
PROFILE=
want_debug=$([[ $STORE == 1 ]] && echo false || echo true)
for p in ~/Library/MobileDevice/Provisioning\ Profiles/*.mobileprovision(N.om); do
  security cms -D -i "$p" > "$WORK/p.plist" 2>/dev/null || continue
  app_id=$(plist "$WORK/p.plist" :Entitlements:application-identifier) || continue
  debug=$(plist "$WORK/p.plist" :Entitlements:get-task-allow || echo false)
  [[ $STORE == 1 ]] && plist "$WORK/p.plist" :ProvisionedDevices >/dev/null && continue
  if [[ $debug == $want_debug && $app_id == *.$BUNDLE_ID ]]; then PROFILE=$p; break; fi
done
[[ -n $PROFILE ]] || { echo "No $([[ $STORE == 1 ]] && echo 'App Store' || echo development) profile for $BUNDLE_ID." >&2; exit 1; }
security cms -D -i "$PROFILE" > "$WORK/profile.plist"
if [[ $STORE == 1 ]]; then
  # Only what the app is: the profile's own list has a wildcard keychain group.
  TEAM=$(plist "$WORK/profile.plist" :Entitlements:com.apple.developer.team-identifier)
  cat > "$WORK/entitlements.plist" <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>application-identifier</key><string>$TEAM.$BUNDLE_ID</string>
  <key>com.apple.developer.team-identifier</key><string>$TEAM</string>
  <key>get-task-allow</key><false/>
  <key>beta-reports-active</key><true/>
</dict>
</plist>
ENT
else
  /usr/libexec/PlistBuddy -x -c "Print :Entitlements" "$WORK/profile.plist" > "$WORK/entitlements.plist"
fi
IDENTITY=${IDENTITY:-$(profile_identity "$WORK/profile.plist")}

# ---- the app
cargo build --release -p $CARGO_PACKAGE --bin $CARGO_BIN $features --target aarch64-apple-ios
APP="target/dist/ios/$APP_NAME.app"
rm -rf "$APP" && mkdir -p "$APP"
cp "$TARGET/aarch64-apple-ios/release/$CARGO_BIN" "$APP/$CARGO_BIN"
no_private_api "$APP/$CARGO_BIN"
no_home_path "$APP/$CARGO_BIN"
[[ -z $ASSETS ]] || cp -R "$ASSETS" "$APP/assets"
for f in ${=LICENCES}; do cp "$f" "$APP/"; done
cp "$PROFILE" "$APP/embedded.mobileprovision"
cp ship/PrivacyInfo.xcprivacy "$APP/"
# The App Store wants an asset catalog. actool makes every size from the one picture.
ICONS="$WORK/Assets.xcassets/AppIcon.appiconset" && mkdir -p "$ICONS"
cp "$ICON" "$ICONS/icon-1024.png"
cat > "$ICONS/Contents.json" <<'JSON'
{ "images": [ { "filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024" } ],
  "info": { "author": "xcode", "version": 1 } }
JSON
xcrun actool "$WORK/Assets.xcassets" --compile "$APP" --platform iphoneos \
  --minimum-deployment-target $IOS_MIN --target-device iphone --target-device ipad \
  --app-icon AppIcon --output-partial-info-plist "$WORK/icon.plist" >/dev/null

# What Xcode writes about itself in every app it builds, and the App Store looks for (the DT keys).
SDK=$(xcrun --sdk iphoneos --show-sdk-version)
SDK_BUILD=$(xcrun --sdk iphoneos --show-sdk-build-version)
XCODE=$(xcodebuild -version | awk 'NR==1 {split($2, v, "."); printf "%d%d%d", v[1], v[2], v[3]}')
XCODE_BUILD=$(xcodebuild -version | awk 'NR==2 {print $3}')
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleDisplayName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleExecutable</key><string>$CARGO_BIN</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
  <key>BuildMachineOSBuild</key><string>$(sw_vers -buildVersion)</string>
  <key>DTCompiler</key><string>com.apple.compilers.llvm.clang.1_0</string>
  <key>DTPlatformBuild</key><string>$SDK_BUILD</string>
  <key>DTPlatformName</key><string>iphoneos</string>
  <key>DTPlatformVersion</key><string>$SDK</string>
  <key>DTSDKBuild</key><string>$SDK_BUILD</string>
  <key>DTSDKName</key><string>iphoneos$SDK</string>
  <key>DTXcode</key><string>$XCODE</string>
  <key>DTXcodeBuild</key><string>$XCODE_BUILD</string>
  <!-- true if yours has encryption of its own: https does not count -->
  <key>ITSAppUsesNonExemptEncryption</key><false/>
  <key>LSApplicationCategoryType</key><string>$CATEGORY</string>
  <key>MinimumOSVersion</key><string>$IOS_MIN</string>
  <key>UIRequiredDeviceCapabilities</key><array><string>arm64</string></array>
$(ios_screen_plist)
</dict>
</plist>
PLIST
/usr/libexec/PlistBuddy -c "Merge $WORK/icon.plist" "$APP/Info.plist" >/dev/null
clean_app "$APP"
codesign --force --sign "$IDENTITY" --entitlements "$WORK/entitlements.plist" "$APP"
codesign --verify --strict "$APP"
echo "built and signed: $APP ($VERSION, build $BUILD)"

if [[ $STORE == 1 ]]; then
  IPA="$PWD/target/dist/ios/$SLUG-$VERSION-$BUILD.ipa"
  mkdir "$WORK/Payload" && ditto "$APP" "$WORK/Payload/${APP:t}"
  (cd "$WORK" && ditto -c -k --sequesterRsrc --keepParent Payload "$IPA")
  echo "$IPA"
  [[ ${UPLOAD:-0} != 1 ]] || ship/upload.py "$IPA"
  exit 0
fi
[[ ${INSTALL:-1} == 1 ]] || exit 0
xcrun devicectl device install app --device "$DEVICE" "$APP"
xcrun devicectl device process launch --device "$DEVICE" $BUNDLE_ID
