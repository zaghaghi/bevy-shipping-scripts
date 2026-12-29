# Android and Google Play

## The tools, once
```sh
brew install openjdk@17
brew install --cask android-commandlinetools
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0" "ndk;29.0.14206865"
rustup target add aarch64-linux-android x86_64-linux-android
cargo install cargo-ndk
```
The scripts look in these places. If yours are elsewhere, set `JAVA_HOME` and `ANDROID_HOME`.

## Google Play, once, on the web
1. A developer account. A personal one made after November 2023 must run a closed test (12 testers, 14 days)
   before it can publish.
2. Play Console > Create app. **Free or paid is chosen here, and a free app can never become a paid one.**
3. For uploads from the terminal: a Google Cloud project with the Google Play Android Developer API on, a service account
   with a JSON key, and that account invited in Play Console > Users and permissions with rights to release the app. The key
   goes in `.env`, as `env.example` says.
4. `ship/android-key.sh` makes your upload key, outside the project, and writes its password in `.env`. Back both up.

## Each build
```sh
ship/android.sh                      # on your phone, or an emulator
STORE=1 UPLOAD=1 ship/android.sh     # to Google Play's internal testing
```
A new app that was never published takes only draft releases: the script makes one, and you roll it out in Play Console.

## How it is put together
Your game is a library. A small cdylib (`example/android`) has the `android_main` that Google's GameActivity calls, and
`ship/android` is the Gradle project round it. You should not need to change that one: your names go in from `ship.conf`.
Permissions, such as the internet, go in its manifest.

## What went wrong for us
- **The game hung when the screen or the language changed.** Android restarts an activity on such a change, but the Rust side
  stays behind. The manifest lists every kind of change (`configChanges`), so that it never does.
- **The picture was stretched, and taps landed beside the buttons,** if the game was started on a locked phone. winit lost the
  resize that came while the app was paused. The patch keeps it.
- **On the emulator, taps from `adb` did nothing.** `input tap` is over within a frame, and Bevy's picking needs the pointer
  there the frame before. `adb shell input swipe X Y X Y 90` is as long as a finger.
- **The emulator was very slow** without `-gpu host`.
