#!/bin/zsh
# The game as a Mac app.
#   ship/macos.sh                    # for this Mac: Apple silicon, signed ad hoc, zipped
#   UNIVERSAL=1 ship/macos.sh        # Apple silicon and Intel
#   IDENTITY="Developer ID Application: ..." NOTARY_PROFILE=name ship/macos.sh
#                                    # to give away outside the store: signed, notarized, stapled
#   STORE=1 ship/macos.sh            # for the Mac App Store and TestFlight: universal, sandboxed, a .pkg
#   STORE=1 UPLOAD=1 ship/macos.sh   # ... validated and uploaded
# A store-signed app does not open from this folder: try it through TestFlight.
source "${0:A:h}/common.sh"
set -e
IDENTITY=${IDENTITY:--}
STORE=${STORE:-0}
export MACOSX_DEPLOYMENT_TARGET=$MACOS_MIN
if [[ $STORE == 1 ]]; then BUILD=${BUILD:-$(date +%Y%m%d.%H%M)}; UNIVERSAL=1; else BUILD=${BUILD:-$VERSION}; fi
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
APP="target/dist/macos/$APP_NAME.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# The executable has the game's name, not the crate's: winit writes the process's name in the menu
# ("About my-crate", "Quit my-crate"), and App Review has rejected that (guideline 2.3.8).
EXE="$APP/Contents/MacOS/$APP_NAME"
built=()
for arch in aarch64 $([[ ${UNIVERSAL:-0} == 1 ]] && echo x86_64); do
  cargo build --release -p $CARGO_PACKAGE --bin $CARGO_BIN $features --target $arch-apple-darwin
  built+=("$TARGET/$arch-apple-darwin/release/$CARGO_BIN")
done
lipo -create -output "$EXE" $built
no_private_api "$EXE"
no_home_path "$EXE"

# Bevy looks for assets/ beside the executable, but codesign takes everything there for code. So the
# folder is in Resources, where it belongs, and a link leads to it.
if [[ -n $ASSETS ]]; then
  cp -R "$ASSETS" "$APP/Contents/Resources/assets"
  ln -s ../Resources/assets "$APP/Contents/MacOS/assets"
fi
for f in ${=LICENCES}; do cp "$f" "$APP/Contents/Resources/"; done
cp ship/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"

# The icon as Macs have them: 824 of 1024 across, the corners round, nothing round it.
mkdir "$WORK/icon.iconset"
ffmpeg -nostdin -v error -y -i "$ICON" -vf "scale=824:824:flags=lanczos,format=rgba,\
geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*clip(185.5-hypot(max(abs(X-411.5)-227,0),max(abs(Y-411.5)-227,0)),0,1)',\
pad=1024:1024:100:100:color=black@0" -frames:v 1 "$WORK/icon.png"
for size in 16 32 128 256 512; do
  sips -z $size $size "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${size}x$size.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${size}x$size@2x.png" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleDisplayName</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleExecutable</key><string>$(xml "$APP_NAME")</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>ITSAppUsesNonExemptEncryption</key><false/>
  <key>LSApplicationCategoryType</key><string>$CATEGORY</string>
  <key>LSMinimumSystemVersion</key><string>$MACOS_MIN</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [[ $STORE == 1 ]]; then
  # Its profile inside, the sandbox on (saves go into the app's container), signed with the profile's
  # certificate, in a .pkg signed with the installer's.
  ship/provision-store.py
  PROFILE=
  for p in ~/Library/MobileDevice/Provisioning\ Profiles/*.provisionprofile(N.om); do
    security cms -D -i "$p" > "$WORK/p.plist" 2>/dev/null || continue
    app_id=$(plist "$WORK/p.plist" :Entitlements:com.apple.application-identifier) || continue
    plist "$WORK/p.plist" :ProvisionedDevices >/dev/null && continue
    if [[ $app_id == *.$BUNDLE_ID ]]; then PROFILE=$p; cp "$WORK/p.plist" "$WORK/profile.plist"; break; fi
  done
  [[ -n $PROFILE ]] || { echo "No Mac App Store profile for $BUNDLE_ID." >&2; exit 1; }
  cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
  TEAM=$(plist "$WORK/profile.plist" :Entitlements:com.apple.developer.team-identifier)
  cat > "$WORK/entitlements.plist" <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key><true/>
  <key>com.apple.application-identifier</key><string>$TEAM.$BUNDLE_ID</string>
  <key>com.apple.developer.team-identifier</key><string>$TEAM</string>
</dict>
</plist>
ENT
  INSTALLER=$(security find-identity -v | awk -F'"' '/Mac Developer Installer|Mac Installer Distribution/ {print $2; exit}')
  [[ -n $INSTALLER ]] || { echo "No Mac Installer Distribution identity in the keychain." >&2; exit 1; }
  clean_app "$APP"
  codesign --force --timestamp --sign "$(profile_identity "$WORK/profile.plist")" --entitlements "$WORK/entitlements.plist" "$APP"
  codesign --verify --strict "$APP"
  PKG="target/dist/macos/$SLUG-$VERSION-$BUILD.pkg"
  productbuild --component "$APP" /Applications --sign "$INSTALLER" "$PKG"
  echo "$PKG ($VERSION, build $BUILD)"
  [[ ${UPLOAD:-0} != 1 ]] || ship/upload.py "$PKG"
  exit 0
fi

clean_app "$APP"
if [[ $IDENTITY == - ]]; then
  codesign --force --sign - "$APP"
else
  codesign --force --timestamp --options runtime --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"
ZIP="target/dist/macos/$SLUG-$VERSION-macos.zip"
rm -f "$ZIP" && ditto -c -k --keepParent "$APP" "$ZIP"
if [[ -n ${NOTARY_PROFILE:-} && $IDENTITY != - ]]; then
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP" && ditto -c -k --keepParent "$APP" "$ZIP"
fi
echo "$APP\n$ZIP"
