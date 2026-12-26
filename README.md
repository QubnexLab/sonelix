<div align="center">
  <img src="docs/assets/logo.svg" alt="Sonelix logo" width="112">
  <h1>Sonelix</h1>
  <p><strong>An independent YouTube Music client for Android.<br>Flutter UI, Rust engine, native playback.</strong></p>

  <p>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases"><img src="https://img.shields.io/github/v/release/QubnexLab/sonelix-progress?include_prereleases&style=flat-square&color=A78BFA" alt="Latest release"></a>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases"><img src="https://img.shields.io/github/downloads/QubnexLab/sonelix-progress/total?style=flat-square&color=FF5386" alt="Downloads"></a>
    <img src="https://img.shields.io/badge/platform-Android%207.0%2B-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+">
    <img src="https://img.shields.io/badge/Flutter%20%2B%20Rust-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter and Rust">
    <a href="LICENSE"><img src="https://img.shields.io/github/license/QubnexLab/sonelix?style=flat-square&color=333" alt="License: GPL-3.0"></a>
  </p>

  <p>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases">Download</a> &nbsp;Ã‚Â·&nbsp;
    <a href="docs/install.md">Install</a> &nbsp;Ã‚Â·&nbsp;
    <a href="docs/features.md">Features</a> &nbsp;Ã‚Â·&nbsp;
    <a href="docs/updating.md">Updating</a> &nbsp;Ã‚Â·&nbsp;
    <a href="mobile/README.md">Build from source</a> &nbsp;Ã‚Â·&nbsp;
    <a href="CLOUD_BUILD.md">Cloud builds</a>
  </p>
</div>

<p align="center">
  <img src="docs/readme/sonelix/home.webp" alt="Sonelix Home showing recently played music, song mixes and the mini player" width="330">
</p>

Sonelix brings the music you already listen to on YouTube Music to a fast native Android app. It is built with Flutter for the interface and the same Rust engine that powers the [ytm-rs](https://github.com/grapedjuice/ytm-rs) desktop app, so browsing, playback and media controls do not depend on a web wrapper.

Sonelix runs as a guest. It browses the public YouTube Music catalog without a Google account, keeps your history and favorites on the device, and ships signed APKs that verify their own updates.

> [!IMPORTANT]
> Sonelix is an independent project. It is not affiliated with, endorsed by, or supported by Google or YouTube. Use of YouTube Music is subject to the provider's terms. See [Attribution](ATTRIBUTION.md).

## Screenshots

| Explore | Playlist | Now Playing queue |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/explore.webp" alt="Explore" width="300"> | <img src="docs/readme/sonelix/artist.webp" alt="Playlist" width="300"> | <img src="docs/readme/sonelix/queue.webp" alt="Now Playing queue" width="300"> |

| History | Light theme | Dark theme |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/history.webp" alt="History" width="300"> | <img src="docs/readme/sonelix/themes.webp" alt="Light theme" width="300"> | <img src="docs/readme/sonelix/dark.webp" alt="Dark theme" width="300"> |

## Features

**Browse**

- Anonymous Home shelves, Search, and Explore moods and genres
- Artist, album and playlist pages with pagination
- Plain and synchronized lyrics where the provider supplies them

**Play**

- Background audio with a media notification, lock screen and Bluetooth controls
- Queue management with play-next, reorder, remove, clear and jump
- Seek, shuffle, repeat, playback speed and a sleep timer with fade-out
- 5 selectable Now Playing layouts: Sonelix Signature, Immersive Artwork, Minimal, Material Expressive, Compact Classic
- Android equalizer bands, presets and loudness enhancement
- Local audio files through the system document picker, no account needed

**Keep**

- Listening history with search, date filters, stats and JSON export/restore
- Favorites and Recently played
- 13 theme palettes: Light, Dark, AMOLED, High Contrast, Custom Accent, Translucency, Reduced Motion, and 6 legacy palettes
- Player layout persistence across app restart

**Update**

- In-app updates from public GitHub Releases, with no token or sign-in
- Stable and beta channels
- SHA-256, package, version-code and signing-certificate verification before Android's installer opens

## Install

1. Download `Sonelix-Android-universal.apk` from [Releases](https://github.com/QubnexLab/sonelix-progress/releases).
2. On Android, allow your browser or file manager to install unknown apps.
3. Open the APK and confirm the install. Android 7.0 (API 24) or newer is required; the APK includes `arm64-v8a` for devices and `x86_64` for emulators.
4. Compare the file against `SHA256SUMS.txt` in the same release if you want to verify the download first.

Android accepts an in-place update only when the new APK is signed by the same certificate as the installed app. Official Sonelix builds from version `1.3.2+16` use certificate SHA-256 `7b694db149a22f975985cd431995cb1776ada742c6d9441b50a495ba75656bb9`. Installing a build signed by anyone else requires uninstalling first, which deletes app data. Updates from 1.2.0+13 to 1.3.2+16 require uninstalling first because the signing certificates differ.

See [docs/install.md](docs/install.md) for step-by-step instructions, checksum commands and troubleshooting.

## Status

| | |
| --- | --- |
| **Android** | The newest published Android build is a pre-release in [QubnexLab/sonelix-progress](https://github.com/QubnexLab/sonelix-progress/releases). Build `1.2.0+13` with 13 theme palettes, 5 Now Playing layouts, and all redesigned screens. Signing certificate SHA-256: `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`. |
| **iOS** | The Flutter project, Rust FFI build and a manual macOS CI workflow are in the repository. No signed IPA or TestFlight build is distributed yet. iOS compilation requires macOS runner with Apple signing credentials. |
| **Accounts** | Guest only. Google sign-in, account playlists, uploads and personalized recommendations are not part of this release. |
| **Quality gates** | On Flutter 3.50.2: `flutter analyze --no-pub`: 0 issues. `flutter test --no-pub`: 223/223 passed. Pull requests run these plus Rust tests and clippy in the cloud. See [docs/ci.md](docs/ci.md) and [CLOUD_BUILD.md](CLOUD_BUILD.md). |

### Not in this release

- Google account sign-in or sync of account playlists, likes or uploads
- Provider downloads, music videos or podcasts
- True ReplayGain, gapless playback or crossfade
- Casting, Android Auto, widgets or Listen Together

## Privacy

Sonelix has no ads, analytics, crash reporting or telemetry. History, favorites, settings and queue state are stored locally. The app talks to YouTube Music endpoints to browse and stream, and to `api.github.com` when it checks for updates. Update checks are unauthenticated; no personal access token is requested or stored.

## Build from source

You need Flutter stable, JDK 17 or newer, the Android SDK and NDK, and the Rust targets `aarch64-linux-android` and `x86_64-linux-android`.

```powershell
# 1. Build the Rust engine for Android
cd mobile/ffi
./build-android.ps1

# 2. Build the Flutter app
cd ../app
flutter pub get
flutter build apk --release --target-platform android-arm64,android-x64
```

A signed release additionally needs `mobile/app/android/key.properties` pointing at a keystore outside the repository. Without it, release builds fall back to the debug key and must not be published. Full instructions, iOS notes and the release script are in [mobile/README.md](mobile/README.md); cloud builds are described in [CLOUD_BUILD.md](CLOUD_BUILD.md) and releases in [RELEASE.md](RELEASE.md).

## Contributing

Issues and pull requests are welcome. Keep changes focused, run `flutter analyze` and `flutter test` in `mobile/app`, and do not include keystores, signing passwords, tokens or personal data in a commit. Security reports should follow [SECURITY.md](SECURITY.md), not a public issue.

This repository also carries the upstream desktop Rust crate that the mobile engine builds from. Upstream contribution rules remain in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Sonelix is free software under the [GNU General Public License v3.0 only](LICENSE). It is derived from [ytm-rs](https://github.com/grapedjuice/ytm-rs) by grapedjuice and contributors. The full source of every published build is this repository; release notes name the exact commit.

See [ATTRIBUTION.md](ATTRIBUTION.md) for upstream and third-party credits.

