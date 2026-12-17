# Sonelix mobile

Flutter client for Android and iOS on top of the Rust engine that the desktop app uses (`src/`, included by `mobile/rust` with `#[path]`). The engine is reached through a small JSON-over-C ABI (`ytm_invoke` / `ytm_free_string`) in `mobile/ffi`, called from a single Dart worker isolate.

Licensed GPL-3.0-only, same as the upstream ytm-rs project.

## Layout

- `mobile/rust` — engine core (rlib) reused by host tests and by the FFI crate.
- `mobile/ffi` — cdylib for Android, staticlib for iOS, plus the ABI and log setup.
- `mobile/app` — Flutter app: Dart UI, just_audio playback, audio_service media session, platform keystore access.
- `mobile/tool` — release verification helpers used by local builds and CI.

## Android

Prerequisites:

- Flutter stable and Dart 3.14 or newer
- JDK 17 or newer (JDK 21 is used locally)
- Android SDK with compile SDK 36 and NDK r29
- Rust targets `aarch64-linux-android` and `x86_64-linux-android`

```powershell
cd mobile/ffi
./build-android.ps1            # release .so for arm64-v8a + x86_64 into jniLibs

cd ../app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --target-platform android-x64     # emulator
flutter build apk --debug --target-platform android-arm64   # device
```

The FFI script links through the NDK clang driver, not `ld.lld` directly: clang accepts every flag rustc emits. bindgen paths must use forward slashes.

### Signed release

From the repository root:

```powershell
.\mobile\build-release.ps1 -OutputDirectory C:\path\outside\repo
```

The script builds the Rust libraries, the universal APK, both ABI splits and the AAB. It verifies signatures, checks that `arm64-v8a` and `x86_64` are present, and writes SHA-256 digests.

Equivalent Flutter commands from `mobile/app`:

```powershell
flutter build apk --release --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
flutter build appbundle --release --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
```

### Signing

`mobile/app/android/key.properties` is gitignored and points at a keystore outside the repository:

```
storePassword=...
keyPassword=...
keyAlias=...
storeFile=C:/path/outside/repo/release.jks
```

Without that file, release builds fall back to the debug key. Debug-signed builds are for verification only and must never be attached to a public release.

The expected official signer is stored in `mobile/app/android/expected-signer.sha256`:

```
be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57
```

### Install over an existing build

An in-place update requires the same application ID and signing certificate. To test without erasing data:

```powershell
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -W -n dev.ytmrs.ytm_mobile/.MainActivity
```

The debug build uses the `.dev` application ID suffix, so it can coexist with a release build.

### Network security

`usesCleartextTraffic="false"` with `network_security_config.xml` allowing cleartext only for `127.0.0.1`/`localhost`. just_audio serves header-bearing streams through a loopback proxy; every other host stays HTTPS-only.

## Updater

The Android updater reads public GitHub Releases from `QubnexLab/sonelix-progress`. It never asks for a token. See [docs/updater.md](docs/updater.md) for the release contract, channel selection and verification steps.

## iOS

iOS builds require macOS; nothing iOS-related can be compiled on Windows. `.github/workflows/sonelix-ios-ci.yml` is the manual verification path.

```bash
cd mobile/ffi
bash build-ios.sh       # device + Apple Silicon simulator, creates XCFramework
cd ../app
flutter build ios --simulator --debug
```

- `ios/RustFFI/ytm_mobile_ffi.podspec` links the XCFramework into Runner.
- Dart uses `DynamicLibrary.executable()` because the engine is static.
- `UIBackgroundModes=audio`, AVAudioSession via `audio_session`, Now Playing via `audio_service`, Keychain via `flutter_secure_storage`.
- CI signs an IPA only when `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64` and `IOS_TEAM_ID` secrets are present; otherwise it uploads an unsigned app.
- iOS updates go through TestFlight or the App Store. The APK updater is Android-only.

## Playback and background behavior

In the guest Library, **Open local audio** selects one or more audio files through the system document picker (`file_selector` on iOS, a document channel on Android). The selected files replace the current queue and use the same player and media session as catalog tracks. They do not require a provider session.

`PlayerController` owns the queue and a just_audio player. `PlayerAudioHandler` (audio_service) publishes the media session and forwards notification, lock-screen and Bluetooth buttons to that same controller.

`MainActivity` extends `AudioServiceActivity`, so the service shares the app's FlutterEngine. A plain `FlutterActivity` makes audio_service spawn a second engine and run `main()` again, which duplicates the Rust worker.

## Connected accounts, guest mode and privacy

Mobile runs in guest mode unless the listener connects a provider from **Settings → Connected accounts**. Guest browsing, playback, the local library, favorites, history and the queue stay in app-private storage and need no account. The previous embedded cookie-export sign-in was not a supported authorization flow; startup still deletes the legacy secure-storage entry and WebView cookies without restoring that session.

Account connections use official provider APIs only:

- **Spotify** — OAuth 2.0 Authorization Code flow with PKCE. The consent page opens in the system browser and returns to `sonelix://oauth/spotify`. The app generates a fresh 512-bit verifier, SHA-256 S256 challenge and 256-bit `state` for every attempt, verifies the state before exchanging the code, refreshes tokens with the issued refresh token, and exchanges no client secret. Playlists are read with `playlist-read-private`, `playlist-read-collaborative`, `user-library-read`, `user-top-read` and `user-read-private`, following `next` links to the end. Spotify has no public revocation endpoint for PKCE clients, so disconnect removes the stored tokens and cached playlists.
- **Google / YouTube Music** — Google Sign-In with the Web application client ID `345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com` as `serverClientId` and the read-only `https://www.googleapis.com/auth/youtube.readonly` scope. YouTube sync only issues `GET` requests to `playlists` and `playlistItems`, follows `nextPageToken` until the API stops returning one, restores the session at startup, retries once after a silent token refresh on HTTP 401, and revokes the grant with `disconnect()` when disconnecting or switching accounts.

No OAuth client secret is embedded in the app. Tokens are kept in Android Keystore / iOS Keychain via `flutter_secure_storage`.

Spotify needs a client ID at build time; nothing is committed:

```powershell
flutter build apk --release --dart-define=SONELIX_SPOTIFY_CLIENT_ID=<your spotify client id>
```

Register `sonelix://oauth/spotify` as a redirect URI in the Spotify Developer Dashboard. Without a client ID the Spotify card stays disabled with a clear "Spotify is not configured in this build" message; all other features keep working.

There is no analytics or telemetry SDK.

## Tests

From `mobile/app`:

```powershell
flutter analyze --no-pub
flutter test --no-pub --reporter compact
```

The update tests cover channel selection, semantic version comparison, checksum parsing, checksum failures, signer rejection, Wi-Fi gating, cancellation, path traversal and the install hand-off. Host-side Rust tests live with the engine and FFI crates.

## License

GPL-3.0-only. Sonelix is derived from [ytm-rs](https://github.com/grapedjuice/ytm-rs); see the repository [ATTRIBUTION.md](../ATTRIBUTION.md) and [LICENSE](../LICENSE).
