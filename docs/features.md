# Features

Sonelix is a guest-mode YouTube Music client with a local-first library. This page describes what the current Android build does and, just as importantly, what it does not do yet.

## Browse

- **Home** — anonymous shelves such as Recently played, Song mixes and mood rows, with retry and timeout handling.
- **Search** — songs, artists, albums and playlists, with recent searches and filters.
- **Explore** — moods and genres from the public catalog.
- **Collections** — artist, album and playlist pages, with pagination for long lists.
- **Lyrics** — plain and synchronized lyrics when the provider supplies them, with an offset control for timed lyrics.

No Google account is used. Personalized shelves, account playlists, uploads and library sync are not available in guest mode.

## Playback

- Background audio through a foreground media service
- Media notification, lock screen, headset and Bluetooth transport controls
- Queue with play-next, append, move, remove, clear and jump
- Shuffle and repeat
- Seek, playback speed and a sleep timer with fade-out
- Android equalizer bands and presets, plus loudness enhancement where the device exposes it
- Local audio playback through the system document picker

Playback uses the Rust engine through a JSON-over-C FFI boundary. The Flutter layer owns the queue and the media session; the engine resolves catalog data and stream URLs.

## Library and history

- **Favorites** — saved tracks with search and removal.
- **Recently played** — a short shelf on Home.
- **History** — searchable listening history with All / Today / 7 days / 30 days filters, play counts, listening time and track totals.
- **Export and restore** — history is exported as JSON and can be restored on the same device.

History and favorites are stored in app-private storage. They are not uploaded anywhere.

## Appearance

- Light and dark modes, following the system by default
- Six palettes, including the default Studio look
- Material 3 components with a floating navigation bar and mini player
- Navigation rail on tablets
- Reduced-motion and high-contrast handling for the animated surfaces

## Updates

- Checks public GitHub Releases, no token needed
- Stable channel by default; beta channel includes pre-releases
- Automatic check at most once every 24 hours, plus a manual check
- Downloads the APK and `SHA256SUMS.txt`, verifies SHA-256, package ID, minimum version code and signing certificate
- Opens Android's standard installer and keeps app data on in-place updates
- Wi-Fi-only download preference, progress, cancel and retry

See [updating.md](updating.md) for the channel and verification details.

## What is not here yet

| Area | Status |
| --- | --- |
| Google sign-in, account library, uploads, playlist sync | Not implemented |
| Provider downloads, music videos, podcasts | Not implemented |
| Casting, Android Auto, home-screen widgets, Listen Together | Not implemented |
| True ReplayGain, gapless playback, crossfade, silence skipping | Not implemented |
| iOS distribution | Source and CI are prepared; no signed build is published (1.2.0+13 Android pre-release) |
| Physical-device and ARM64 update qualification | Pending; 1.2.0+13 is a pre-release awaiting physical-device qualification |

Sonelix does not label unimplemented DSP or platform features as working. If a control is present, it is wired to a real platform capability; the limitations above are the honest boundary of this release.

## Device support

- Android 7.0 (API 24) or newer
- `arm64-v8a` devices and `x86_64` emulators
- Phones and tablets; the layout switches to a navigation rail on wider screens

The APK is universal but contains only the two ABIs above. It will not install on 32-bit ARM devices.

## Privacy

- No ads, analytics, crash reporting or telemetry SDKs
- No account credentials stored
- Local history, favorites, settings and queue state in app-private storage
- Network access limited to YouTube Music catalog/stream endpoints and GitHub release checks
- HTTPS only, with cleartext permitted solely for the loopback audio proxy
