# Sonelix 1.3.1+15 — release notes (draft, not published)

Sonelix 1.3.1 fixes the synced-playlist display from 1.3.0, hardens account switching and the Android updater, and removes native logging that could expose media requests.

## Highlights

- **YouTube playlists on the Playlists screen** — synced playlists and their tracks appear next to local playlists, with a "View YouTube playlists" shortcut from Accounts. Local playlists are never modified by provider sync.
- **Account safety** — a sync, sign-in or restore result that arrives after disconnect or account switching is discarded instead of repopulating the UI or secure storage. Switching accounts now replaces the cached library with the new account's.
- **Updater retry safety** — after Android asks for install permission, retrying an install re-verifies the cached APK (SHA-256, package, minimum version, signing certificate) before opening the installer.
- **Privacy** — the Rust engine bridge no longer logs full requests or responses (they can contain cookies and signed URLs) to Android logcat; Dart engine/audio logs report error types only.
- **Fewer permissions** — removed `RECEIVE_BOOT_COMPLETED` and `POST_NOTIFICATIONS`; neither is used by the app.

## Quality

- `flutter analyze --no-pub`: 0 issues. Flutter tests: 218 passed (provider APIs mocked; live Google/Spotify consent pending manual verification).
- Rust core tests pass. Both Android native libraries are rebuilt from the current source with the logging removed.

## Known gaps (do not treat as verified)

- Live Spotify consent, token exchange and library sync, and live Google consent and YouTube sync, still require manual account consent on a device with Google Play services.
- Physical-device in-app updater qualification (1.3.0+14 → 1.3.1+15) has not been performed; emulator `adb install -r` retention is verified separately.
- Play Protect behavior on real devices is unconfirmed; see `mobile/docs/google-oauth-verification.md` before any Play submission.

## Assets

Same four signed artifacts plus `SHA256SUMS.txt` as 1.3.0 (universal APK, arm64-v8a APK, x86_64 APK, AAB). In-app updater installs the universal APK.
