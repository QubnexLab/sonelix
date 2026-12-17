# Sonelix 1.3.0+14 — release notes (pre-release)

Sonelix 1.3.0 adds optional connected accounts on top of the existing guest experience, and hardens the Android updater.

## Highlights

- **Connected accounts** (Settings → Connected accounts)
  - **Spotify** — OAuth 2.0 Authorization Code flow with PKCE in the system browser (`sonelix://oauth/spotify`). Only read-only playlist scopes are requested. Tokens refresh with the issued refresh token and are stored in Android Keystore / iOS Keychain. Disconnect removes the stored tokens and cached playlists.
  - **Google / YouTube Music** — Google Sign-In with the project Web client as `serverClientId` and only the read-only `youtube.readonly` scope. Playlist sync is GET-only and follows `nextPageToken` until the API returns no further pages. Sessions restore at startup, refresh silently when expired, retry once after HTTP 401, support account switching, and revoke the Google grant on disconnect.
  - **Guest mode** stays the default. Browsing, playback, the local library, favorites, playlists, history, themes, settings and the updater work without connecting an account.
- **Updater checksum hardening**
  - Clear, non-retryable errors for non-UTF-8 or malformed `SHA256SUMS.txt`.
  - UTF-8/UTF-16 BOM aware manifest parsing; missing-APK errors list the files the manifest does contain.
  - Checksum and signer verification remain mandatory; debug-signed builds are never offered as updates.
- **Release tooling** writes `SHA256SUMS.txt` as UTF-8 without a BOM, `hash  filename` with two spaces and LF line endings, and fails if a BOM or CR is present.
- **Code quality** — `flutter analyze` reports 0 issues; the Flutter test suite passes.

## Assets

| Asset | Purpose |
| --- | --- |
| `Sonelix-Android-universal.apk` | Universal signed APK (arm64-v8a + x86_64) — the file the in-app updater installs |
| `Sonelix-Android-arm64-v8a.apk` | Signed split APK for physical ARM64 devices |
| `Sonelix-Android-x86_64.apk` | Signed split APK for x86_64 emulators |
| `Sonelix-Android.aab` | Android App Bundle for store distribution |
| `SHA256SUMS.txt` | SHA-256 for every asset above (UTF-8, no BOM, LF) |

## Install and upgrade

1. Download `Sonelix-Android-universal.apk` (and `SHA256SUMS.txt` to verify it).
2. On Windows: `certutil -hashfile Sonelix-Android-universal.apk SHA256`; on Linux: `sha256sum Sonelix-Android-universal.apk`; on macOS: `shasum -a 256 Sonelix-Android-universal.apk`. Compare with the line in `SHA256SUMS.txt`.
3. Open the APK on the device and allow installing unknown apps for the file manager/browser when prompted.
4. **Upgrading from 1.1.7, 1.1.8 or 1.2.0+13**: install over the existing app without uninstalling. The package ID (`dev.ytmrs.ytm_mobile`), signing certificate (`be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`) and version code (`14`, greater than `13`) allow an in-place update that keeps app data. Uninstalling first erases local history, favorites, playlists and settings.
5. Debug builds use the `dev.ytmrs.ytm_mobile.dev` package ID and can be installed alongside the release app.

### Updater compatibility

Existing 1.1.x and 1.2.0+13 clients read `SHA256SUMS.txt` as one `hash  filename` entry per line. The 1.3.0 manifest keeps that format, and the release carries `Sonelix-Android-universal.apk` (the updater's preferred asset name) alongside the split APKs and AAB, so the updater selects the universal APK even when the release has multiple APK assets.

## Owner configuration required for live provider sign-in

For `mobile/build-release.ps1`, set the `SONELIX_SPOTIFY_CLIENT_ID` environment variable before packaging to pass the same public ID to all three build commands.

- **Spotify**: create/register an app in the Spotify Developer Dashboard, add `sonelix://oauth/spotify` as a redirect URI, and build with `--dart-define=SONELIX_SPOTIFY_CLIENT_ID=<client id>`. Builds without a client ID show "Spotify is not configured in this build" on the Spotify card and keep every other feature working. No client secret is used or stored.
- **Google / YouTube**: the app uses the public Web client ID `345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com`. Register the Android package name + signing SHA-1 (and iOS bundle ID) in the same Google Cloud project, and add test users if the OAuth consent screen is in testing.
- **Publishing**: this release is prepared as a pre-release. Do not promote it to stable until an in-place update from 1.1.8 / 1.2.0+13 has been qualified on a physical Android device. Live Google and Spotify consent/sync also require owner-account testing on a device with browser + Google Play services; the emulator run verifies guest mode, UI, FFI init and updater/build integrity only.

## Known limitations

- Google/YouTube and Spotify live sign-in cannot be completed in an emulator without owner consent and (for Google) Play services.
- Playlist sync currently surfaces connection status, playlist/item counts and last sync time in the account dashboard; playback queues remain catalog, local audio and guest-library based.
- No signed iOS build is distributed; iOS compilation requires macOS.
- The release artifacts in this preparation are local; nothing has been uploaded or published by this change.
