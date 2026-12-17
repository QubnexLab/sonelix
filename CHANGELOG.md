# Changelog

All notable changes to Sonelix are recorded here. Releases before 1.1.7 were internal development builds and were not distributed publicly.

## 1.3.2+16 (unreleased)

- Music-only synced playlists: tracks are kept only when YouTube's official Music category (10) says so; playlists without music are omitted. Synced rows now show artwork, title, artist and duration, with per-track Play and playlist Play-all through the existing engine streaming path.
- Liked music: the official `channels.list` -> `relatedPlaylists.likes` ("LL") route adds a "Liked music" playlist, music-filtered like owned playlists. A refused or empty liked read never fails the sync. The YouTube Music library itself has no official API and is not accessed (see `mobile/docs/youtube-library-access.md`).

## 1.3.1+15 (unreleased)

- Expand synced YouTube playlists to see tracks separately from local playlists. Discard pending sync results when switching accounts or disconnecting.
- Verify cached Android updates again before opening the installer. Remove native request and response logs and unused boot and notification permissions.

## 1.3.0 – 2026-12-17 (pre-release)

### Added

- Connected accounts screen (Settings → Connected accounts) with a guest mode that keeps browsing, playback, the local library, favorites, history and settings working without any account.
- Spotify OAuth 2.0 Authorization Code flow with PKCE: `Random.secure` 512-bit verifier, base64url SHA-256 S256 challenge without padding, 256-bit `state` with constant-time verification, system-browser consent, `sonelix://oauth/spotify` redirect handling on Android and iOS, real code exchange and refresh-token grants, secure token persistence, read-only paginated playlist sync and disconnect.
- Google Sign-In using the project Web application client ID (`serverClientId`) and the read-only `youtube.readonly` scope: interactive and silent sign-in, session restoration, expiry handling with silent refresh and one retry after HTTP 401, account switching, disconnect with grant revocation, and read-only YouTube playlist sync that follows `nextPageToken` for both `playlists` and `playlistItems`.
- Background auto-sync of YouTube playlists after startup or connect, with playlist and item counts cached for the account dashboard.
- Unit tests for PKCE generation and state validation, token exchange/refresh, Spotify pagination, YouTube `nextPageToken` pagination, session restore/expiry/disconnect, and the Android deep-link listener.

### Changed

- Version bumped to `1.3.0+14`.
- Account UI uses the official provider APIs only; the previous broken/placeholder account code and duplicate auth implementations were removed.
- `url_launcher` added for system-browser OAuth consent.

### Fixed

- `flutter analyze` is clean (0 errors, 0 warnings, 0 infos): duplicate `_launchSpotifyAuth`/`refreshToken`/`disconnectSpotify`, missing HTTP imports, wrong relative imports, unawaited secure-storage reads, Google auth `Future` handling, invalid HTTP client calls and duplicate Material imports.
- Updater checksum parsing (`SHA256SUMS.txt`): accepts UTF-8 (with or without BOM) and UTF-16 BOM manifests, rejects non-UTF-8 content with a clear non-retryable error, lists the APK names a manifest does contain when the expected file is missing, and keeps signature and checksum verification mandatory.
- `mobile/build-release.ps1` writes `SHA256SUMS.txt` as UTF-8 without a BOM, `hash  filename` entries with two spaces and LF line endings, and fails if a BOM or CR is present.
- Live `v1.2.0+13` release on `QubnexLab/sonelix-progress`: the broken 168-byte UTF-16 `SHA256SUMS.txt` asset was replaced with the corrected 82-byte manifest; the published APK was not modified and still matches the manifest.
- Localization catalog regenerated as valid UTF-8.

### Known limitations

- Android 1.3.0 is prepared as a pre-release. It is not promoted to stable until an in-place update is qualified on a physical Android device.
- Spotify builds include the registered public client ID. Personal access requires Premium for the app owner and is limited to the owner and up to five invited users. Playlist and saved-track reads still require live consent.
- Live Google/YouTube consent and sync require an owner Google account on a device with Google Play services; the build itself embeds no client secret.
- No signed iOS build is distributed; iOS requires macOS to build.
- Provider playlist sync currently feeds the account dashboard (connection status, playlist/item counts, last sync). Playback queues remain catalog, local audio and guest-library based.

## 1.1.7 – 2026-12-15 (pre-release)

First public release.

### Added

- Public website-style repository presentation: logo, screenshots, install, feature and update documentation, attribution and security policy.
- Token-free updater that reads public GitHub Releases for `QubnexLab/sonelix`.
- Stable and beta release channels, with the newest installable release selected per channel.
- Release checks require an APK plus `SHA256SUMS.txt`; releases that cannot be verified are skipped.
- Public CI documentation and manual Android/iOS release workflows targeting this repository.

### Changed

- Version bumped to `1.1.7+11`.
- Update checks are anonymous. The private-token button, secure-storage token path and authenticated download branch were removed.
- Update errors now describe public release availability, rate limits and network failures instead of private-repository access.
- APK verification keeps the existing checks: HTTPS, SHA-256, package ID `dev.ytmrs.ytm_mobile`, minimum version code and signer SHA-256 `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`.

### Fixed

- Version and build-number handling for safe update paths.
- iOS update surface now directs users to TestFlight or the App Store instead of the Android APK flow.

### Known limitations

- Android 1.1.7 is published as a pre-release until an in-place update from a physical device is qualified.
- No signed iOS build is distributed.
- Guest mode only; account sync, provider downloads, casting and advanced DSP are not included.

## Earlier builds

Versions 1.1.0 through 1.1.6 were private development builds used to bring up playback, media sessions, local history, themes and the signed updater. They are superseded by 1.1.7.
