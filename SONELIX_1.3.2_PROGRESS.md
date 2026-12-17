# Sonelix 1.3.2+16 qualification

- [x] Integrate `b88fbc1` (music-category filter) by fast-forward; no conflicts with local work.
- [x] Music-only playlists: official Music category (10) classification retained; empty playlists omitted.
- [x] Track rows show artwork, title, artist (channel) and ISO-8601 duration; per-track Play and playlist Play-all use the existing engine streaming path. Tests inject playback handlers; the engine default resolves via `YtmApiClient.song` + `playerController.playTrack`.
- [x] Liked music via the official `channels.list` -> `relatedPlaylists.likes` (LL) route, music-filtered; refusal/empty never fails the sync. Watch Later and the YouTube Music library have no official API and are not accessed — see `mobile/docs/youtube-library-access.md`.
- [x] Google login, Spotify and guest mode preserved: full suite 223 passed (5 new tests: duration parsing, rich music rows + play actions, liked-music LL, liked-read refusal), `flutter analyze --no-pub` clean.
- [x] Play Protect / OAuth investigation: the consented emulator surfaced Google's "Google hasn't verified this app" screen (OAuth consent screen still in Testing/unverified state, developer `sachingubhaju@gmail.com`). Captured as `C:\Users\love\sonelix-1.3.2-evidence\screenshots\google-unverified-oauth.png`; the warning was dismissed, not bypassed. This is the exact screen Google OAuth verification removes — see `mobile/docs/google-oauth-verification.md`. No Play Protect scan/block event was observed separately.
- [ ] Signed 1.3.2+16 artifacts + checksum verification.
- [ ] Emulator upgrade 1.3.1+15 -> 1.3.2+16 with data retention; live Google sync; music playlist screen screenshots.
- [ ] No publication.
