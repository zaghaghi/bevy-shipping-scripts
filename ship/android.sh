#!/bin/zsh
# The game on Android: its library by cargo-ndk, the app round it by Gradle (ship/android).
#   ship/android.sh                    # installed and started on the plugged-in phone or the emulator
#   DEVICE=emulator-5554 ship/android.sh   # ... on this one of several (adb devices)
#   INSTALL=0 ship/android.sh          # built only: an .apk
#   STORE=1 ship/android.sh            # an .aab for Google Play, signed with the upload key
#   STORE=1 UPLOAD=1 ship/android.sh   # ... and sent to Play's internal testing track
# versionCode is MAJOR*1000000 + MINOR*10000 + PATCH*100 + BUILD (BUILD=1 unless set): Play takes each
# only once, so a second upload of a version needs BUILD=2.
source "${0:A:h}/common.sh"
setting=$(python3 ship/android-env.py) || exit 1
eval "$setting"
# the upload key is for Gradle and the store only: no crate's build script gets to see it
typeset +x ANDROID_UPLOAD_KEYSTORE ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS
set -e
parts=(${(s:.:)VERSION})
code=$(( parts[1] * 1000000 + parts[2] * 10000 + parts[3] * 100 + ${BUILD:-1} ))
adb=($ANDROID_HOME/platform-tools/adb ${DEVICE:+-s} $DEVICE)
abis=(arm64-v8a)
if [[ -n $STORE ]]; then
  [[ -n $ANDROID_UPLOAD_KEYSTORE ]] || { echo "no upload key yet: ship/android-key.sh" >&2; exit 1; }
  abis=(arm64-v8a x86_64)
elif [[ ${INSTALL:-1} == 1 ]]; then
  abi=$($adb shell getprop ro.product.cpu.abi 2>/dev/null | tr -d '\r') || true
  [[ -n $abi ]] || { echo "no device: plug a phone in (USB debugging on), or start an emulator" >&2; exit 1; }
  abis=($abi)
fi
app=ship/android/app/src/main

# The icon for each density: 108 dp, the picture in the middle 78 of it (a launcher's mask shows 72).
for d in mdpi:108 hdpi:162 xhdpi:216 xxhdpi:324 xxxhdpi:432; do
  to=$app/res/mipmap-${d%:*}; px=${d#*:}; mkdir -p $to
  sips -z $((px * 78 / 108)) $((px * 78 / 108)) "$ICON" --out $to/ic_launcher_foreground.png >/dev/null
  sips -p $px $px --padColor ${ANDROID_ICON_COLOR#\#} $to/ic_launcher_foreground.png >/dev/null
done
rm -rf $app/jniLibs $app/assets
[[ -z $ASSETS ]] || { cp -R "$ASSETS" $app/assets; find $app/assets -name .DS_Store -delete; }
targets=(); for a in $abis; do targets+=(-t $a); done
cargo ndk $targets --platform 28 -o $app/jniLibs build --release -p $ANDROID_PACKAGE $features
# whatever your crate is called, the app loads libgame.so
for a in $abis; do mv $app/jniLibs/$a/lib${ANDROID_PACKAGE//-/_}.so $app/jniLibs/$a/libgame.so; no_home_path $app/jniLibs/$a/libgame.so; done

case $ORIENTATION in landscape) turn=sensorLandscape ;; portrait) turn=portrait ;; *) turn=fullUser ;; esac
props=("-PappId=$BUNDLE_ID" "-PappName=$APP_NAME" "-PversionName=$VERSION" "-PversionCode=$code"
       "-PiconColor=$ANDROID_ICON_COLOR" "-Porientation=$turn" "-PndkVersion=${ANDROID_NDK_HOME:t}")
mkdir -p target/dist/android
cd ship/android
if [[ -n $STORE ]]; then
  export ANDROID_UPLOAD_KEYSTORE ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS
  ./gradlew -q bundleRelease $props
  out=target/dist/android/$SLUG-$VERSION-$code.aab
  cp app/build/outputs/bundle/release/app-release.aab "$ROOT/$out"
  cd "$ROOT"
  echo "$out (versionCode $code)"
  [[ -z $UPLOAD ]] || ship/play-upload.py $out
else
  ./gradlew -q assembleRelease $props
  out=target/dist/android/$SLUG-$VERSION-$code.apk
  cp app/build/outputs/apk/release/app-release.apk "$ROOT/$out"
  cd "$ROOT"
  echo "$out (versionCode $code)"
  [[ ${INSTALL:-1} == 1 ]] || exit 0
  $adb install -r $out
  $adb shell am start -n $BUNDLE_ID/ship.MainActivity
fi
