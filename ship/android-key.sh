#!/bin/zsh
# Google Play's upload key, made once: a keystore outside the project, its password random, both
# written into .env and never shown. Back the keystore and its password up.
source "${0:A:h}/common.sh"
setting=$(python3 ship/android-env.py) || exit 1
eval "$setting"
store=~/.android-keys/$SLUG-upload.jks
[[ ! -e $store ]] || { echo "already made: $store"; exit 0; }
git check-ignore -q .env 2>/dev/null || { echo "git does not ignore .env here: put it in .gitignore first" >&2; exit 1; }
mkdir -p ${store:h} && chmod 700 ${store:h}
export pass=$(python3 -I -c 'import secrets; print(secrets.token_urlsafe(24))')
$JAVA_HOME/bin/keytool -genkeypair -keystore $store -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 \
  -validity 10000 -storepass:env pass -keypass:env pass -dname "CN=$SLUG" >/dev/null 2>&1 || { echo "keytool failed" >&2; exit 1; }
chmod 600 $store
[[ -e .env ]] || { touch .env && chmod 600 .env; }
{ echo ""; echo "# Google Play's upload key (ship/android-key.sh)"; echo "ANDROID_UPLOAD_KEYSTORE=$store"
  echo "ANDROID_UPLOAD_KEYSTORE_PASSWORD=$pass"; echo "ANDROID_UPLOAD_KEY_ALIAS=upload"; } >> .env
echo "made $store (its password is in .env): back both up"
