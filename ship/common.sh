# Read by every script here: goes to the project's folder, reads ship.conf, and has what they share.
ROOT=${${(%):-%x}:A:h:h}
cd "$ROOT" || exit 1
[[ -f ship.conf ]] || { echo "no ship.conf in $ROOT" >&2; exit 1; }
source ./ship.conf
VERSION=$(grep -m1 '^version' "$VERSION_FILE" | cut -d'"' -f2)
[[ $VERSION =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "no MAJOR.MINOR.PATCH version in $VERSION_FILE" >&2; exit 1; }
TARGET=${CARGO_TARGET_DIR:-target}
features=(${CARGO_FEATURES:+--features} $CARGO_FEATURES)

# A text as XML wants it, for the names in a plist.
xml() { local s=${1//&/&amp;}; s=${s//</&lt;}; print -r -- "${s//>/&gt;}" }

# rustc writes the paths of source files into the binary, your user name among them. This takes them out.
export RUSTFLAGS="$RUSTFLAGS --remap-path-prefix=$HOME= --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=cargo --remap-path-prefix=$PWD="
no_home_path() {
  if grep -aqF "$HOME/" "$1"; then echo "a path of this computer is in $1" >&2; exit 1; fi
}

# Before signing: what Finder and the browser leave on files (.DS_Store, where a picture came from).
clean_app() { find "$1" -name .DS_Store -delete; xattr -cr "$1" }

# App Review rejects private APIs (guideline 2.5.1). CGShieldingWindowLevel is a public one.
no_private_api() {
  local found=$(nm -u "$1" | grep -E '_CGS[A-Z]' | grep -v _CGShieldingWindowLevel)
  [[ -z $found ]] && return
  echo "private CoreGraphics calls in the binary, which App Review rejects:\n$found" >&2
  echo "patch winit: ship/vendor-winit.sh (docs/APPLE.md)" >&2
  exit 1
}

# The SHA-1 of the certificate a provisioning profile names, which is its identity for codesign.
profile_identity() {
  python3 -c '
import hashlib, plistlib, sys
print(hashlib.sha1(plistlib.load(open(sys.argv[1], "rb"))["DeveloperCertificates"][0]).hexdigest().upper())
' "$1"
}
plist() { /usr/libexec/PlistBuddy -c "Print $2" "$1" 2>/dev/null }

# The part of Info.plist about the screen and the scene life cycle, for iPhone and iPad.
ios_screen_plist() {
  local -a ways
  case $ORIENTATION in
    landscape) ways=(LandscapeLeft LandscapeRight) ;;
    portrait) ways=(Portrait) ;;
    *) ways=(Portrait PortraitUpsideDown LandscapeLeft LandscapeRight) ;;
  esac
  local list=
  for w in $ways; do list+="<string>UIInterfaceOrientation$w</string>"; done
  cat <<PLIST
  <key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
  <key>UILaunchScreen</key><dict/>
  <key>UIRequiresFullScreen</key><true/>
  <key>UIStatusBarHidden</key><true/>
  <key>UISupportedInterfaceOrientations</key><array>$list</array>
  <key>UISupportedInterfaceOrientations~ipad</key><array>$list</array>
  <!-- An app built with the iOS 27 SDK must have the scene life cycle, or it stops at launch: one
       window scene, no delegate. The patched winit puts its window in it. -->
  <key>UIApplicationSceneManifest</key>
  <dict>
    <key>UIApplicationSupportsMultipleScenes</key><false/>
    <key>UISceneConfigurations</key>
    <dict>
      <key>UIWindowSceneSessionRoleApplication</key>
      <array><dict>
        <key>UISceneConfigurationName</key><string>Default Configuration</string>
        <key>UISceneClassName</key><string>UIWindowScene</string>
      </dict></array>
    </dict>
  </dict>
PLIST
}
