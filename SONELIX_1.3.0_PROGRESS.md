# Sonelix 1.3.0 Development Progress

Started: 2026-12-17
Base commit: 13c3ff5
Branch: main (tracking `sonelix/main` = QubnexLab/sonelix)

## P0 — Environment completion
- [x] Add Flutter/Dart bin to User PATH (appended last; SDK platform-tools/cmdline-tools/emulator prioritized; 19 existing entries preserved)
- [x] Prioritize Android SDK adb (preserve scrcpy etc.)
- [x] Verify toolchains (Flutter 3.50.x / Dart, JDK 21, Rust, Android SDK platforms/android-36, build-tools/36.0.0, NDK 28.2.13676358, licenses accepted)
- [x] Locate/create ytm-test emulator (Android Emulator 36.x + `system-images;android-35;default;x86_64` installed; `ytm-test` AVD boots headless with WHPX, `adb devices` shows `emulator-5554 device`, `sys.boot_completed=1`)
- [x] PowerShell tool processes updated machine+user PATH explicitly (tool shell does not inherit updated User env)

## P1 — Live updater repair (v1.2.0+13 on sonelix-progress)
- [x] Inspect release assets (v1.2.0+13 id 484998831, prerelease; APK asset id 891036473 51546349 bytes; SHA256SUMS.txt id 891060722 168 bytes UTF-16)
- [x] Download/verify existing APK SHA256 (`2df2495d32a965c227e0bd6e9d6caa165b25b6ff8064e789ecdc1cd2e0e58d8a`)
- [x] Back up broken manifest to `release-backup-v1.2.0+13/SHA256SUMS.txt.broken-168-bytes`
- [x] Fix SHA256SUMS.txt (UTF-8 no BOM, `hash  filename\n`, 82 bytes, asset id 894240281)
- [x] Replace broken checksum asset only (APK untouched; public re-download verified: HTTP 200, 82 bytes, SHA256 `65ec3df63171015325b92fe9af31180b0fcbacd150ed8d6573305bc88befc42b`, matches APK, 1.1.8 regex `^([a-fA-F0-9]{64})\s+\*?(.+)$` parses)
- [x] Harden `build-release.ps1` checksum generation (no BOM, LF, fails on BOM/CR) and future errors/parsing in `update_service.dart` / `update_controller.dart` + tests (`aadaeea`).

## P2 — Compilation repair
- [x] `flutter pub get` succeeds (url_launcher added)
- [x] `flutter analyze` reports "No issues found!" (0 errors, 0 warnings, 0 infos) after rewriting broken account/auth files, restoring clean `settings_sheet.dart` from `b90b272^` + Connected accounts tile, regenerating `catalog.dart` as valid UTF-8
- [x] No analyzer rules suppressed, no features/tests deleted
- [x] Account, platform and version changes committed in `9dfbdba`.

## P3 — Google/YouTube integration
- [x] Confirmed Google client types: `345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t` is the Web client (used as `GoogleSignIn.serverClientId`); the `v3d6...` client is an Android installed client, not usable as serverClientId
- [x] No client secret embedded/printed
- [x] Interactive + silent Google login, session restoration, token expiry handling (JWT `exp` + silent refresh + one 401 retry), account switching, disconnect + revocation (`disconnect()`), guest mode preserved
- [x] Read-only YouTube playlist sync (`youtube.readonly` scope only, GET-only), `nextPageToken` pagination for playlists and playlistItems, auto-sync after connect/startup, cached counts
- [ ] Live consent + sync runtime evidence: BLOCKED (requires owner Google account consent; emulator has no Play Services)

## P4 — Spotify PKCE
- [x] Real OAuth 2.0 Authorization Code + PKCE (`Random.secure`, 512-bit verifier, base64url SHA-256 S256 challenge, no padding, 256-bit state with constant-time compare)
- [x] System browser auth via `url_launcher` externalApplication + `sonelix://oauth/spotify` redirect listener
- [x] Android intent-filter + MainActivity `dev.ytmrs/oauth_links` channel; iOS Info.plist URL scheme + AppDelegate/SceneDelegate forwarding
- [x] Real code exchange + refresh against `https://accounts.spotify.com/api/token` (client_id + code_verifier / refresh_token, no client secret), secure persistence, paginated playlist sync (`next` links), disconnect clears tokens/cache
- [x] Placeholders/fake success/`UnsupportedError` removed; unconfigured build shows clear "Spotify is not configured in this build" error
- [x] Registered ID configured through `mobile/app/spotify.json` and verified in debug and every release ABI. Playlist metadata and saved-track count only.
- [ ] Live consent and library data pending. Browser handoff to accounts.spotify.com reached Chrome first-run. Play services installed on `sonelix-consent`. The exact Android callback resolves to Sonelix; `/other` does not.

### Spotify rebuild (supersedes earlier build evidence)
- Analysis clean. 45 completed tests before interruption plus 164 remaining passes, 0 failed, 33 files. Includes 31 auth/link tests with mocked providers.
- `~/sonelix-release-1.3.0+14-spotify/`: signed APKs and bundle verified. Manifest SHA-256 `099cb3cdae0cbb274f90d04f6ab8230e529794deec9242adf2addfdc89875c44`. The installed APK hash matched the universal build.
- `~/sonelix-1.3.0-evidence/logs/spotify-verification.txt` and `screenshots/spotify-ready.png`. No release published.

## P5 — Regression testing
- [x] `flutter test --no-pub -r expanded`: 202 passed, 0 failed. Includes all 13 palettes in both brightness modes, 5 player layouts at multiple sizes, settings persistence, playlists, favorites and history.
- [x] Signed emulator run: home, piano search, mini player, all 5 player layouts, favorites, history, playlists screen, local WAV import and playback. In airplane mode with no route, WAV playback advanced from 22,772 to 27,426 ms. Airplane mode restored.
- [x] Media session advanced in background and with screen off. Lock-screen controls displayed; tapping pause changed the icon to play. Restored the emulator's original lock-screen setting.
- [x] Guest UI and configuration error checked before the version bump. Debug 14 showed home after a slow start (`am start -W` timed out); one worker start, ready and FFI init in the captured startup log. Launcher/System UI ANRs under host load. No long-duration leak test.

## P6 — Build and test
- [x] `flutter analyze --no-pub`: 0 errors, warnings or infos. `flutter build apk --debug --target-platform android-x64 --no-pub`: exit 0, 101258403 bytes.
- [x] `cargo test --locked --features test-support` in mobile/rust: 2 passed, 0 failed, 9 warnings. Android packages use existing native builds.
- [x] Installed debug 14 on ytm-test. Evidence under `~/sonelix-1.3.0-evidence/` (screenshots 13, 15–17, 20–25, 26–33, 35 and logs/debug14-sanitized.txt).

## P7 — Release prep (1.3.0+14)
- [x] Confirm version code: latest published Android release on `sonelix-progress` is v1.2.0+13 (prerelease), so 14 is greater and unused; no v1.3.0+14 tag/release exists
- [x] Bump pubspec.yaml + `update_constants.dart` to 1.3.0+14
- [x] Signed universal APK, ARM64 APK, x86_64 APK, AAB in `~/sonelix-release-1.3.0+14/`. After a concurrent Gradle resource conflict, rebuilding only the bundle took 109.1s. Regenerated the manifest from the corrected artifacts.
- [x] CHANGELOG.md 1.3.0 entry, release notes, install/upgrade instructions
- [x] Verified all four artifacts: `dev.ytmrs.ytm_mobile`, 1.3.0 code 14, signer `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`, correct native ELF architectures and SHA-256. Manifest 371 bytes, LF, two spaces, no BOM; SHA-256 `0863845b107623ce7c833e4ea2d0d8f8b89c0e681b2082c42d25e2d9fda5e0b0`.
- [x] No new release published or visibility change.
- [x] `adb install -r` over 1.1.8 (12) → 1.2.0 (13) → universal 1.3.0 (14); firstInstallTime remained 2026-12-16 13:33:54. Physical installer flow still pending.
- [x] Diagnose split APK version offsets (2014 / 4014); enable Flutter's `force-version-code-ignoring-abi` and check actual package/version before packaging.

## P8 — Autonomous execution / delivery
- [x] Pushed aadaeea, 9dfbdba, 87e833b to sonelix/main; GitHub commit and tree `5615a57280ad0ccc4347a80de3b2b940f35759b3` matched local HEAD.
- [x] Evidence: `~/sonelix-1.3.0-evidence/logs/verification.txt`, `media.txt`, `upgrade13.txt`, `upgrade14.txt`, `debug14-sanitized.txt`; Flutter logs under `%TEMP%/opencode/`.

## Checkpoints / Notes
- Emulator install: `emulator` + `system-images;android-35;default;x86_64` + `google_apis_playstore` completed (exit 0). Emulator relaunched detached via WMI (`-no-window -no-audio -no-boot-anim -gpu swiftshader_indirect`), booted.
- Tool environment restarts intermittently kill foreground/background `shell` children; long-running jobs are started detached via `Invoke-CimMethod Win32_Process Create` and report via marker files in `C:\Users\love\AppData\Local\Temp\opencode`.
- `flutter analyze --no-fatal-infos --no-fatal-warnings` → "No issues found!" (22.4s) after P2/P3/P4 rewrite.
- `auth_service_test.dart`: 23/24 initially passed; 1 race fixed (YouTube 403 test waits on background auto-sync); final suite passed.
