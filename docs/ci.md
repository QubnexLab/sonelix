# Continuous integration

All workflows in this repository are **manual-only**. Nothing runs on push, pull request, schedule or tag, so a fork or a clone cannot consume runner minutes by accident. Maintainers start Android and iOS release workflows by hand from the Actions tab.

## Android release workflow

`.github/workflows/sonelix-android-ci.yml`

| Input | Purpose |
| --- | --- |
| `build_release` | Build with the Android signing secrets. Without it, CI produces a debug-signed verification APK only. |
| `upload_release` | Create or update a GitHub Release in this repository and attach the verified APK. Requires `build_release`. |
| `prerelease` | Mark the published release as a pre-release. Defaults to true. |

The workflow:

1. Checks out the repository and installs JDK, Flutter, Rust targets and NDK r29.
2. Builds `libytm_mobile_ffi.so` for `arm64-v8a` and `x86_64`.
3. Runs `flutter analyze` and the full Flutter test suite.
4. Builds either a debug-signed verification APK or a signed release APK.
5. Runs `mobile/tool/check_release_abis.py` to assert both ABIs are packaged.
6. For signed builds, compares the APK certificate with `mobile/app/android/expected-signer.sha256`.
7. Writes `SHA256SUMS.txt` and verifies it before upload.
8. Uploads the signed APK and checksum as workflow artifacts.
9. In a separate publish job with `contents: write`, creates or updates the GitHub Release and attaches the assets.

Debug-signed verification artifacts are never attached to a release. The signer gate fails the job if the certificate does not match the published Sonelix identity.

### Required secrets for signed builds

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`
- `ANDROID_STORE_PASSWORD`

Secrets live in repository settings and are never written to the repository, logs or release notes. A run without them fails before building a signed APK.

## iOS workflow

`.github/workflows/sonelix-ios-ci.yml`

| Input | Purpose |
| --- | --- |
| `build_signed_ipa` | Import Apple signing material and build an App Store Connect IPA. |
| `upload_release` | Attach the signed IPA and `SHA256SUMS-ios.txt` to a release. Requires `build_signed_ipa`. |
| `prerelease` | Mark the published release as a pre-release. Defaults to true. |

The workflow always compiles an unsigned app first. A signed IPA needs `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64` and `IOS_TEAM_ID`. iOS uploads use `SHA256SUMS-ios.txt` so an IPA can never overwrite the Android `SHA256SUMS.txt`.

macOS runners are paid. The iOS CI run (49827188487) is queued but pending macOS runner availability; no Apple signing is required for unsigned compilation.

## Inherited upstream workflows

`mobile.yml`, `release.yml`, `tests.yml`, `pages.yml` and `pr-labels.yml` come from the upstream ytm-rs project. Their automatic triggers are disabled in this fork and they remain manual. They are kept so the desktop source stays buildable and attributable; they are not used to publish Sonelix mobile releases.

## Reproducing a release locally

```powershell
cd mobile/app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
cd ../..
.\mobile\build-release.ps1 -OutputDirectory C:\path\outside\repo
```

The script builds the Rust libraries, the universal APK, both ABI splits and the AAB, verifies signatures, and writes SHA-256 digests. Verify the universal APK before creating a release:

```powershell
apksigner verify --print-certs Sonelix-Android-universal.apk
sha256sum Sonelix-Android-universal.apk
```

## Release checklist

- [ ] `flutter analyze` and `flutter test` pass.
- [ ] The version in `mobile/app/pubspec.yaml` and `mobile/app/lib/src/update/update_constants.dart` match.
- [ ] The APK carries `arm64-v8a` and `x86_64`.
- [ ] The signer matches `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`.
- [ ] `SHA256SUMS.txt` matches the uploaded APK.
- [ ] The release notes name the source commit (`2f6c32d`) and mark pre-release status.
- [ ] No internal report, credential or development note is attached.
- [ ] A physical-device in-place update has been exercised before promoting to stable (1.2.0+13 pre-release pending qualification).
