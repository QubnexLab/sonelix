# ytm-rs mobile

Flutter client for Android and iOS on top of the same Rust engine the desktop
app uses (`src/`, included by `mobile/rust` with `#[path]`). The engine is
reached through a small JSON-over-C ABI (`ytm_invoke` / `ytm_free_string`) in
`mobile/ffi`, called from a single Dart worker isolate.

Licensed GPL-3.0-only, same as the desktop app.

## Layout

- `mobile/rust` — engine core (rlib) reused by host tests and by the FFI crate.
- `mobile/ffi` — cdylib (Android) / staticlib (iOS) plus the ABI and log setup.
- `mobile/app` — Flutter app (Dart UI, just_audio playback, audio_service media
  session, Keystore/Keychain credential storage).

## Android

Prerequisites: Flutter (stable), JDK 21, Android SDK + NDK, Rust targets
`aarch64-linux-android` and `x86_64-linux-android`.

```powershell
cd mobile/ffi
./build-android.ps1            # release .so for arm64-v8a + x86_64 into jniLibs
cd ../app
flutter build apk --debug --target-platform android-x64     # emulator
flutter build apk --debug --target-platform android-arm64   # device
```

The script links through the NDK clang driver, not `ld.lld` directly: clang
accepts every flag rustc emits. bindgen paths must use forward slashes.

Release (signed with the local keystore described below):

From the repository root, `.\mobile\build-release.ps1 -OutputDirectory <path>`
packages the universal APK, both release splits, and AAB, verifies the APK
signatures, and writes SHA-256 file digests. Run `flutter pub get` in
`mobile/app` and build the Rust libraries first. The equivalent Flutter commands
from `mobile/app` are:

```powershell
flutter build apk --release --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
flutter build appbundle --release --target-platform android-arm64,android-x64 --split-debug-info=build/symbols
```

### Signing

`mobile/app/android/key.properties` is gitignored and points at a keystore
outside the repository:

```
storePassword=...
keyPassword=...
keyAlias=ytm-upload
storeFile=C:/path/outside/repo/ytm-upload.jks
```

Without that file, release builds fall back to the debug key (this is what CI
produces). No keystore or password is committed.

To update the existing `ytm-test` emulator without erasing application data,
run these from `mobile/app` after `adb devices -l` shows the emulator online:

```powershell
adb -s emulator-5554 emu avd name
adb -s emulator-5554 shell getprop sys.boot_completed
adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-release.apk
adb -s emulator-5554 shell am start -W -n dev.ytmrs.ytm_mobile/.MainActivity
```

### Network security

`usesCleartextTraffic="false"` with `network_security_config.xml` allowing
cleartext only for `127.0.0.1`/`localhost`. just_audio serves header-bearing
streams through a loopback proxy; every other host stays HTTPS-only.

## iOS

iOS builds require macOS; nothing iOS-related can be compiled on Windows.
`.github/workflows/mobile.yml` (macos-15) is the verification path.

```bash
cd mobile/ffi
bash build-ios.sh       # device + Apple Silicon simulator, creates XCFramework
cd ../app
flutter build ios --simulator --debug
```

- `ios/RustFFI/ytm_mobile_ffi.podspec` links the XCFramework into Runner.
- Dart uses `DynamicLibrary.executable()` because the engine is static.
- `UIBackgroundModes=audio`, AVAudioSession via `audio_session`, Now Playing via
  `audio_service`, Keychain via `flutter_secure_storage`.
- CI signs an IPA only when `IOS_CERTIFICATE_BASE64`,
  `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64` and
  `APPLE_TEAM_ID` secrets are present; otherwise it uploads an unsigned app.

## Playback and background behavior

In the guest Library, **Open local audio** selects one or more audio files
through the system document picker (`file_selector`). The selected files replace
the current queue and use the same player and media session as other tracks.
They do not require a provider session. This opens files for the current queue;
it does not maintain a permanent imported library.

`PlayerController` owns the queue and a just_audio player.
`PlayerAudioHandler` (audio_service) publishes the media session and forwards
notification / lock-screen / Bluetooth buttons to that same controller.
`MainActivity` extends `AudioServiceActivity`, so the service shares the app's
FlutterEngine — a plain `FlutterActivity` makes audio_service spawn a second
engine and run `main()` again (this once duplicated the Rust worker).

## Sign-in and secrets

Mobile runs as a guest. The previous embedded sign-in exported browser session
cookies and was not a supported account authorization flow. Startup attempts to
delete the legacy secure-storage entry and WebView cookies without restoring
the session. Personalized account functionality requires an approved API and
authorization flow; providing a password does not enable it.
