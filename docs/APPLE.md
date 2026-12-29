# The App Store, iPhone, iPad and Mac

## Once, on the web
1. Join the [Apple Developer Program](https://developer.apple.com/programs/), and accept its agreements. A paid
   app also needs the Paid Apps agreement, tax and banking.
2. [App Store Connect](https://appstoreconnect.apple.com) > Users and Access > Integrations: make an API key with
   the **App Manager** role. Its file can be downloaded only once. Put the key's id, the issuer's id and the
   file (`base64 -i AuthKey_XXXX.p8`) in `.env`, as `env.example` says.
3. Run `STORE=1 ship/ios.sh` once: it registers your bundle id. It also makes the certificates and profiles.
4. App Store Connect > Apps > + > New App, with that bundle id. **The API cannot do this step.** Tick iOS and macOS
   for one app, bought once, on both.

## Each build
```sh
ship/ios.sh                          # on your iPhone, to play (IPAD=1: on your iPad)
STORE=1 UPLOAD=1 ship/ios.sh         # to App Store Connect
STORE=1 UPLOAD=1 ship/macos.sh
```
The version is your `Cargo.toml`'s. The build number is the date and time, since every upload needs a new one. A
build shows in TestFlight some minutes later. Apple writes by mail if something is wrong with it.

A Mac app signed for the store does not open from your folder. Try it from TestFlight.

## What the patch changes in winit
`ship/winit-0.30.13.patch`, on the version Bevy 0.20 uses:

- **The Mac: no private API.** `Window::set_blur` calls `CGSSetWindowBackgroundBlurRadius`, which is not public. It
  does not matter that a game never calls it: the name is in the binary, and App Review rejects that
  ([guideline 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements)). The patch
  makes `set_blur` do nothing. winit has [the same fix](https://github.com/rust-windowing/winit/pull/4541), merged
  in July 2026, but no 0.30 release has it.
- **iOS: the scene life cycle.** An app built with the iOS 27 SDK must have it, or it
  [does not launch](https://developer.apple.com/documentation/uikit/transitioning-to-the-uikit-scene-based-life-cycle).
  It takes two halves: the `UIApplicationSceneManifest` in `Info.plist`, which the scripts write, and a window that is
  in the scene, which is the patch. winit makes its window before the scene is there, so the window waits for it.
  winit's issue is [#4224](https://github.com/rust-windowing/winit/issues/4224).
- **Android:** a resize that comes while the app is paused is kept, not lost ([more](ANDROID.md#what-went-wrong-for-us)).

You can drop the patch when Bevy uses a winit that has all three. Check a binary yourself with
`nm -u BINARY | grep _CGS`: only `_CGShieldingWindowLevel` may be there, and it is public.

## What App Review said to us
| When | Guideline | What was wrong | What does it now |
|---|---|---|---|
| 12 October 2026, Mac | 2.5.1 | winit's private blur call | the patch, and `no_private_api` in `ship/common.sh` |
| 24 October 2026, iPad | 2.1 | crashed at launch on iPadOS 27, with no scene life cycle | the scene manifest, and the patch |
| 4 November 2026, Mac | 2.3.8 | the menu said "Quit" and the crate's name | `ship/macos.sh` names the executable after the game |

Before any of these they asked questions (guideline 2.1): what the game is for, what it needs, and a recording of it on a
real device. Have a short screen recording ready.

## Other things worth knowing
- **Orientation:** winit allows every orientation on an iPhone, whatever `Info.plist` says. `hold_landscape` in
  `example/src/lib.rs` tells it otherwise.
- **The privacy manifest** (`ship/PrivacyInfo.xcprivacy`) says that nothing is collected, and gives the reasons for the clock
  and the file dates that Rust and the engine read. If your game collects anything, or has an SDK that does, change it.
- **Encryption:** the scripts say your app has none of its own (`ITSAppUsesNonExemptEncryption`). If it has, change that.
- **The sandbox:** the Mac App Store's build may only write in its own container. If it needs the network, or files the
  player picks, add those entitlements in `ship/macos.sh`.
