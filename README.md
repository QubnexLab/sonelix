<div align="center">
  <img src="docs/assets/logo.svg" alt="Sonelix logo" width="112">
  <h1>Sonelix</h1>
  <p><strong>An independent YouTube Music client for Android.<br>Flutter UI, Rust engine, native playback.</strong></p>

  <p>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases"><img src="https://img.shields.io/github/v/release/QubnexLab/sonelix?include_prereleases&style=flat-square&color=A78BFA" alt="Latest release"></a>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases"><img src="https://img.shields.io/github/downloads/QubnexLab/sonelix/total?style=flat-square&color=FF5386" alt="Downloads"></a>
    <img src="https://img.shields.io/badge/platform-Android%207.0%2B-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+">
    <img src="https://img.shields.io/badge/Flutter%20%2B%20Rust-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter and Rust">
    <a href="LICENSE"><img src="https://img.shields.io/github/license/QubnexLab/sonelix?style=flat-square&color=333" alt="License: GPL-3.0"></a>
  </p>

  <p>
    <a href="https://github.com/QubnexLab/sonelix-progress/releases">Download</a> &nbsp;Â·&nbsp;
    <a href="docs/install.md">Install</a> &nbsp;Â·&nbsp;
    <a href="docs/features.md">Features</a> &nbsp;Â·&nbsp;
    <a href="docs/updating.md">Updating</a> &nbsp;Â·&nbsp;
    <a href="mobile/README.md">Build from source</a>
  </p>
</div>

<p align="center">
  <img src="docs/readme/sonelix/home.png" alt="Sonelix Home showing recently played music, song mixes and the mini player" width="330">
</p>

Sonelix brings the music you already listen to on YouTube Music to a fast native Android app. It is built with Flutter for the interface and the same Rust engine that powers the [ytm-rs](https://github.com/grapedjuice/ytm-rs) desktop app, so browsing, playback and media controls do not depend on a web wrapper.

Sonelix runs as a guest. It browses the public YouTube Music catalog without a Google account, keeps your history and favorites on the device, and ships signed APKs that verify their own updates.

> [!IMPORTANT]
> Sonelix is an independent project. It is not affiliated with, endorsed by, or supported by Google or YouTube. Use of YouTube Music is subject to the provider's terms. See [Attribution](ATTRIBUTION.md).

## Screenshots

| Home | Library | Explore |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/after-home.png" alt="Home with recently played shelves, mood chips and mini player" width="300"> | <img src="docs/readme/sonelix/after-library.png" alt="Local audio library with tabs, stat cards and track rows" width="300"> | <img src="docs/readme/sonelix/after-explore.png" alt="Explore mood shelves with section headers" width="300"> |

| History | Favorites | Playlists |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/after-history.png" alt="Listening history with filters and stats" width="300"> | <img src="docs/readme/sonelix/after-favorites.png" alt="Favorites list with swipe-to-remove" width="300"> | <img src="docs/readme/sonelix/after-playlists.png" alt="Playlists grid with artwork cards" width="300"> |

| Insights | Collection |
| :---: | :---: |
| <img src="docs/readme/sonelix/after-insights.png" alt="Insights statistics and listening charts" width="300"> | <img src="docs/readme/sonelix/after-collection.png" alt="Collection screen with artist/album/song pages" width="300"> |

| **Sonelix Signature** | **Immersive Artwork** | **Minimal** |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/after-nowplaying-signature.png" alt="Now Playing: Sonelix Signature layout with adaptive wash and Hero artwork" width="300"> | <img src="docs/readme/sonelix/after-nowplaying-immersive.png" alt="Now Playing: Immersive Artwork layout with full-bleed blurred art and tonal scrim" width="300"> | <img src="docs/readme/sonelix/after-nowplaying-minimal.png" alt="Now Playing: Minimal layout, typography-first, tiny cover" width="300"> |

| **Material Expressive** | **Compact Classic** |
| :---: | :---: |
| <img src="docs/readme/sonelix/after-nowplaying-material.png" alt="Now Playing: Material Expressive layout with tonal blobs and pill progress" width="300"> | <img src="docs/readme/sonelix/after-nowplaying-compact.png" alt="Now Playing: Compact Classic layout, dense row and slim progress" width="300"> |

| **Theme Preview: Light** | **Theme Preview: Dark** | **Theme Preview: AMOLED** |
| :---: | :---: | :---: |
| <img src="docs/readme/sonelix/theme_previews_light.png" alt="13-theme palette grid, light mode" width="300"> | <img src="docs/readme/sonelix/theme_previews_dark.png" alt="13-theme palette grid, dark mode" width="300"> | <img src="docs/readme/sonelix/component_gallery_amoled_hc.png" alt="AMOLED + High Contrast theme variants" width="300"> |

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

Android accepts an in-place update only when the new APK is signed by the same certificate as the installed app. Official Sonelix builds use certificate SHA-256 `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`. Installing a build signed by anyone else requires uninstalling first, which deletes app data.

See [docs/install.md](docs/install.md) for step-by-step instructions, checksum commands and troubleshooting.

## Status

| | |
| --- | --- |
| **Android** | Sonelix 1.2.0 is published as a pre-release on GitHub Packages. Build `1.2.0+13` with 13 theme palettes, 5 Now Playing layouts, and all redesigned screens. Signing certificate SHA-256: `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`. |
| **iOS** | The Flutter project, Rust FFI build and a manual macOS CI workflow are in the repository. No signed IPA or TestFlight build is distributed yet. iOS compilation requires macOS runner with Apple signing credentials. |
| **Accounts** | Guest only. Google sign-in, account playlists, uploads and personalized recommendations are not part of this release. |
| **Quality gates** | `flutter analyze --no-pub`: 0 issues. `flutter test --no-pub --concurrency=1 --exclude-tags golden`: 169/169 passed. Golden tests (9) pass individually. See [docs/ci.md](docs/ci.md). |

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

A signed release additionally needs `mobile/app/android/key.properties` pointing at a keystore outside the repository. Without it, release builds fall back to the debug key and must not be published. Full instructions, iOS notes and the release script are in [mobile/README.md](mobile/README.md).

## Contributing

Issues and pull requests are welcome. Keep changes focused, run `flutter analyze` and `flutter test` in `mobile/app`, and do not include keystores, signing passwords, tokens or personal data in a commit. Security reports should follow [SECURITY.md](SECURITY.md), not a public issue.

This repository also carries the upstream desktop Rust crate that the mobile engine builds from. Upstream contribution rules remain in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Sonelix is free software under the [GNU General Public License v3.0 only](LICENSE). It is derived from [ytm-rs](https://github.com/grapedjuice/ytm-rs) by grapedjuice and contributors. The full source of every published build is this repository; release notes name the exact commit.

See [ATTRIBUTION.md](ATTRIBUTION.md) for upstream and third-party credits.

