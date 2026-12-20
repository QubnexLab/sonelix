# Continuous integration

The full workflow catalogue, runner limits and cost notes live in
[CLOUD_BUILD.md](../CLOUD_BUILD.md). Release steps live in
[RELEASE.md](../RELEASE.md). This page covers what the mobile checks prove.

## Automatic checks on pull requests

- `.github/workflows/mobile-ci.yml` - for `mobile/**` changes: version
  consistency, `flutter analyze`, the full Flutter test suite, Rust core tests
  and clippy for the core and FFI crates.
- `.github/workflows/tests.yml` - for desktop Rust paths: `cargo test` and
  clippy on Windows and Ubuntu.

Both cancel superseded runs on the same ref.

## Manual build workflows

- `.github/workflows/sonelix-android-ci.yml` - Android APK/AAB builds with ABI,
  manifest, package identity and signer checks, SBOM and checksums. Optional
  emulator startup test and release publishing.
- `.github/workflows/sonelix-ios-ci.yml` - iOS simulator build and startup
  test on macOS, unsigned device compile, optional signed IPA.
- `.github/workflows/desktop-ci.yml` - Windows, Linux and macOS desktop builds.

## Current local evidence

With Flutter 3.50.2 on Windows:

```
flutter analyze --no-pub   -> No issues found
flutter test --no-pub      -> 223 tests passed
```

The SBOM tool passes its six unit tests and generates 1047 components from the
committed lockfiles.

## Signing secrets

Never commit these values. See [RELEASE.md](../RELEASE.md) for the full list.

- `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`,
  `ANDROID_STORE_PASSWORD`
- `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`,
  `IOS_PROVISIONING_PROFILE_BASE64`, `IOS_TEAM_ID`
- `PROGRESS_REPO_TOKEN`

## Release policy

Only verified signed artifacts are attached to releases. Checksums always name
the uploaded asset (`Sonelix-Android-universal.apk`, `Sonelix-iOS.ipa`) so the
in-app updater verifies the exact file it downloaded. No signing keys,
credentials or user data are uploaded. A debug-signed APK is never published.
