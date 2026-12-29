# Bevy shipping scripts

Take a [Bevy](https://bevyengine.org) game from `cargo run` to the App Store, the Mac App Store, Google Play and
itch.io, from a terminal on a Mac. No Xcode project, no fastlane, nothing to install from npm or pip.

They come from the games of [Xaghoul](https://xaghoul.games), a one-person studio, and carry what App Review
taught us the hard way: [the devlog tells that story](https://xaghoul.games/devlog/shipping-a-bevy-game/).

| | |
|---|---|
| `ship/ios-simulator.sh OUT.png` | On a simulated iPhone or iPad, and a screenshot. No Apple account needed. |
| `ship/ios.sh` | On your plugged-in iPhone or iPad. `STORE=1 UPLOAD=1`: to TestFlight and the App Store. |
| `ship/macos.sh` | A Mac app, zipped. `STORE=1 UPLOAD=1`: to TestFlight and the Mac App Store. |
| `ship/android.sh` | On your phone or an emulator. `STORE=1 UPLOAD=1`: to Google Play's internal testing. |
| `ship/web.sh` | A zip for itch.io. `SERVE=1`: on this computer. |

Each script says at its top what else it can do.

## Try it here

This repository is itself a small game, a paper boat, so you can see the scripts work before you move them.

```sh
ship/vendor-winit.sh                  # winit, with what the stores need
ship/ios-simulator.sh /tmp/boat.png
SERVE=1 ship/web.sh
```

## In your game

1. Copy `ship/`, `.githooks/`, `ship.conf` and `env.example` next to your `Cargo.toml`, and add the lines of this
   repository's `.gitignore` to yours. **The `.env` you will make holds keys: git must ignore it.**
   Then `git config core.hooksPath .githooks` turns on a check that refuses a commit with a key in it.
2. Fill in `ship.conf`: the game's name, its bundle id, its crate, its icon.
3. Run `ship/vendor-winit.sh`, and add to your workspace's `Cargo.toml`:

   ```toml
   [workspace]
   exclude = ["vendor/winit"]

   [patch.crates-io]
   winit = { path = "vendor/winit" }
   ```

   This is for Bevy 0.20, which uses winit 0.30.13. If you use another Bevy, look at the patch first.
4. In your code: what [`example/src/lib.rs`](example/src/lib.rs) marks for iOS and the web, and for Android a
   small cdylib like [`example/android`](example/android).
5. For the stores, the accounts and keys: [Apple](docs/APPLE.md), [Google Play](docs/ANDROID.md). The keys go in a
   `.env` file. [Every setting and environment variable](docs/SETTINGS.md) is in one table.

## What it takes care of

- **Signing without Xcode.** Bundle ids, devices, certificates and provisioning profiles are made through the App
  Store Connect API, as they are needed. Private keys are made on your Mac and stay in its keychain.
- **winit's private API**, for which App Review rejected our Mac build. The scripts also stop if a private
  CoreGraphics call is ever in the binary again.
- **The scene life cycle**, without which an app built with the iOS 27 SDK crashes at launch.
- **The Mac's menu**, which must say your game's name and not your crate's.
- **Assets on the Mac**, where Bevy looks for them and codesign accepts them.
- **An Android activity that is never restarted**, which would hang the game.
- **Your user name**, which rustc writes into every binary with the paths of your source files, and which these take out.

## What you need

A Mac with Xcode and Rust. For the Mac's icon, `ffmpeg`. For Android, the SDK, the NDK, Java 17 and `cargo-ndk`
([how](docs/ANDROID.md)). For the stores, a paid Apple Developer account and a Google Play one.

Not here: Windows and Linux builds, the stores' pages (texts and screenshots), and submitting for review, which
stays a button for you to press.

## Tested

The example, on 30 December 2026, with Bevy 0.20.1 and Rust 1.97.1: the Mac app, the iPhone simulator, the web
build, and Android's `.apk` and signed `.aab`. The parts that talk to Apple and Google are the ones our own games go out with,
moved here with their names in `ship.conf`; **they have not been run from this repository yet.**

## Written with Claude

These scripts were written with the help of [Claude](https://claude.ai), Anthropic's AI assistant. Read them before
you give them your keys, as you would any script.

## Licence

MIT or Apache-2.0, as you like. `ship/winit-0.30.13.patch` is a change to [winit](https://github.com/rust-windowing/winit),
which is Apache-2.0, and so is the patch.
