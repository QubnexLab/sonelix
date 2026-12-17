# Sonelix 1.3.2+16 — release notes (draft, not published)

Sonelix 1.3.2 turns synced YouTube playlists into a music-only experience with
proper track metadata and playback, and adds liked music through the official
API route.

## Highlights

- **Music-only synced playlists** — tracks appear only when YouTube's official
  Music category (10) classifies them as music; educational and other non-music
  videos are excluded, and playlists left without music are omitted entirely.
- **Rich track rows** — artwork, title, artist (channel) and duration for every
  synced track, with per-track **Play** and playlist **Play all** using the
  same engine streaming path as guest playback.
- **Liked music** — a "Liked music" playlist built from the official
  `channels.list` → `relatedPlaylists.likes` ("LL") route, music-filtered like
  owned playlists. If Google refuses or returns nothing, the rest of the sync
  succeeds normally.
- **No provider restrictions bypassed** — the YouTube Music library and Watch
  Later have no official API and are not accessed; see
  `mobile/docs/youtube-library-access.md`. Spotify saved-track totals remain
  read-only (in-app Spotify playback would require Premium + SDK).
- Google login, Spotify and guest mode, and all local playlists are preserved;
  the 1.3.1 → 1.3.2 in-place upgrade keeps app data.

## Quality

- `flutter analyze --no-pub`: 0 issues. Flutter tests: 223 passed (5 new for
  duration parsing, music rows + play actions, liked-music LL route, and
  liked-read refusal). Provider APIs mocked; live sync verified on emulator.

## Known gaps (do not treat as verified)

- Live **Spotify** consent/token exchange remains unverified.
- Google's OAuth consent screen is still unverified ("Google hasn't verified
  this app"); complete `mobile/docs/google-oauth-verification.md` before any
  Play submission.
- Physical-device in-app updater flow not qualified; emulator `adb install -r`
  retention verified separately.

## Assets

Same four signed artifacts plus `SHA256SUMS.txt` as 1.3.1 (universal APK,
arm64-v8a APK, x86_64 APK, AAB). In-app updater installs the universal APK.
