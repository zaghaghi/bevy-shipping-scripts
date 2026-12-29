# Settings

They live in three places.

## `ship.conf`: your game
Its name, bundle id, crate, icon, oldest systems. Not secret: commit it. Each line has its explanation there.

## `.env`: your keys
Secret: git must ignore it. Copy `env.example` to `.env` beside `ship.conf`, and `chmod 600 .env`. A variable already in the environment wins over
the file, so on a build server you can set them there and have no `.env`.

**You need no `.env`** for the simulator, a Mac app for yourself, the web, or an Android `.apk`.

| Variable | What it is | Needed for |
|---|---|---|
| `APPLE_KEY_ID` | The App Store Connect API key's id | `ship/ios.sh`, and `STORE=1` on the Mac |
| `APPLE_ISSUER_ID` | Your team's issuer id, on the same page | the same |
| `APPLE_KEY_P8_BASE64` | The key's `.p8` file: `base64 -i AuthKey_XXXX.p8` | the same |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_BASE64` | The service account's JSON key, in base64 | `STORE=1 UPLOAD=1 ship/android.sh` |
| `ANDROID_UPLOAD_KEYSTORE` | Where the upload key is. `ship/android-key.sh` writes these three | `STORE=1 ship/android.sh` |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | Its password | the same |
| `ANDROID_UPLOAD_KEY_ALIAS` | Its name in the keystore: `upload` | the same |

How to get them: [Apple](APPLE.md), [Google Play](ANDROID.md).

## On the command line: this run
As in `STORE=1 UPLOAD=1 ship/ios.sh`. `1` is yes; for no, leave it out. All are optional.

| Variable | Script | What it does |
|---|---|---|
| `STORE` | ios, macos, android | Signed for the store |
| `UPLOAD` | ios, macos, android | With `STORE=1`: sent there too |
| `VALIDATE_ONLY` | ios, macos | With `UPLOAD=1`: Apple checks the build, and it is not sent |
| `BUILD` | ios, macos, android | The build number. Apple: the date and time in the store, if not set. Android: 1, and each upload of a version needs a higher one |
| `INSTALL=0` | ios, android | Built, not installed |
| `IPAD` | ios | The plugged-in iPad, not the iPhone |
| `DEVICE` | android | Which phone or emulator, as `adb devices` names it |
| `SIM`, `WAIT`, `KEEP` | ios-simulator | Which simulator, seconds before the picture, leave it running |
| `UNIVERSAL` | macos | Intel too |
| `IDENTITY` | ios, macos | The certificate to sign with, if not the one the script finds. On the Mac, only outside the store |
| `NOTARY_PROFILE` | macos | A `notarytool` keychain profile, to notarize an app given away outside the store |
| `SERVE`, `FAST` | web | Serve it here; skip `wasm-opt` |

The tools' own variables are respected: `DEVELOPER_DIR` (Xcode), `JAVA_HOME`, `ANDROID_HOME`, `ANDROID_NDK_HOME`, `CARGO_TARGET_DIR`.
