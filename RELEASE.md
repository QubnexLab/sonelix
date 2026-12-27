# Release

How Sonelix versions, signs and publishes builds, and how to roll one back.

## Where releases live

The Android in-app updater reads public GitHub Releases from
**`QubnexLab/sonelix-progress`** (the code constant is `kUpdateRepo` in
`mobile/app/lib/src/update/update_constants.dart`). The source repository
`QubnexLab/sonelix` holds the code and CI, and may also receive signed assets
for archival, but an APK published only to `sonelix` is invisible to the
updater.

As of this writing `sonelix-progress` has releases up to `v1.2.0+13`
(pre-release); the newest stable release is `v1.1.5`.

## Versioning

Three places carry the mobile version and must agree:

| File | Field |
| --- | --- |
| `mobile/app/pubspec.yaml` | `version: 1.3.3+17` |
| `mobile/app/lib/src/update/update_constants.dart` | `kSonelixVersion`, `kSonelixVersionName`, `kSonelixVersionCode` |
| Release tag | `v1.3.3+17` or `v1.3.3` |

Android accepts an update only when the APK's `versionCode` is at least the
release's build number and the signer matches. Never reuse a version code for a
different binary. The desktop Rust crate (`Cargo.toml`, `0.4.1`) versions
independently of the mobile app.

The `Version consistency` CI job and both mobile build workflows fail if the
three mobile values disagree.

## Channels

| Channel | What the updater offers |
| --- | --- |
| Stable (default) | Releases that are not marked pre-release |
| Beta | Stable releases plus pre-releases |

A build becomes stable only after an in-place update on a physical Android
device keeps history, favorites, playlists and settings.

## Updater contract

A release qualifies only when it:

- is published, not a draft;
- matches the channel;
- carries a version tag such as `v1.3.2`;
- includes exactly one usable APK, preferably `Sonelix-Android-universal.apk`;
- includes `SHA256SUMS.txt` with a SHA-256 line for that APK.

The app then verifies HTTPS on every redirect, the checksum, the package ID
`dev.ytmrs.ytm_mobile`, the minimum version code and the signing certificate of
the installed app before handing the file to Android's installer. Anything that
fails a check is skipped, never installed. Builds published from `1.3.2+16`
onward use certificate SHA-256
`7b694db149a22f975985cd431995cb1776ada742c6d9441b50a495ba75656bb9`; Android CI
compares every signed APK and AAB with
`mobile/app/android/expected-signer.sha256` before artifacts can be published.

## Signing

The official Android certificate SHA-256 is stored in
`mobile/app/android/expected-signer.sha256`. The keystore itself is outside the
repository.

Required secrets (names only):

- `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`,
  `ANDROID_STORE_PASSWORD` - Android signing identity
- `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`,
  `IOS_PROVISIONING_PROFILE_BASE64`, `IOS_TEAM_ID` - Apple distribution
  identity
- `PROGRESS_REPO_TOKEN` - fine-grained token for `sonelix-progress` with
  `Contents: read and write`

As of 2026-12-27, the four Android signing secrets are configured. `PROGRESS_REPO_TOKEN` and the Apple signing secrets are not configured. Android verification builds can run, but publishing to `sonelix-progress` remains blocked until the owner adds `PROGRESS_REPO_TOKEN` and explicitly approves the release.

### Configure `PROGRESS_REPO_TOKEN`

Do this only after explicitly approving that future Android CI runs may publish to `QubnexLab/sonelix-progress`. Do not put the token in the repository, workflow file, issue, log or chat.

1. Sign in to GitHub as the owner or an account with admin access to `QubnexLab/sonelix-progress`.
2. Open **Settings → Developer settings → Fine-grained tokens → New token** (or create a token limited to `sonelix-progress`).
3. Set **Repository access** to **Only select repositories** and choose `QubnexLab/sonelix-progress`.
4. Set **Permissions → Contents** to **Read and write**. This is the minimum needed to create releases and upload assets. Do not grant admin or extra repository permissions.
5. Set a short expiration appropriate for the release window, then create the token and copy it once.
6. In `QubnexLab/sonelix`, open **Settings → Secrets and variables → Actions → New repository secret**.
7. Name the secret exactly `PROGRESS_REPO_TOKEN` and paste the token as the value.
8. Verify only the name exists, never the value:
   `gh secret list -R QubnexLab/sonelix`
9. Keep publishing disabled until a release is explicitly approved. The Android CI publish job still requires `build_release=true` plus `upload_release=true` or `publish_to_progress=true`, and the `release` environment.

For Google OAuth console setup, follow `mobile/docs/google-oauth-verification.md`. It preserves the existing Web client and adds the new Android SHA-1 fingerprint; it does not authorize or approve the app by itself.

## Android release runbook

Publishing is disabled by default. Every dispatch input that can publish
(`build_release`, `upload_release`, `publish_to_progress`) defaults to `false`,
and the `publish` job also requires the `release` environment. Do not enable a
publishing input without explicit owner approval.

Preconditions: Android signing secrets and, for `sonelix-progress`,
`PROGRESS_REPO_TOKEN` are set; the changes are on `main`; `flutter analyze` and
`flutter test` pass on free GitHub-hosted runners.

1. Bump `mobile/app/pubspec.yaml` and `update_constants.dart` together, and
   write the release notes.
2. Run the verification build first:
   `gh workflow run sonelix-android-ci.yml -R QubnexLab/sonelix -f smoke_test=true`
3. Inspect the run: ABI inventory, package identity, manifest, signer and
   checksums must all pass. Download the emulator screenshot/log.
4. After approval, dispatch the release:
   `gh workflow run sonelix-android-ci.yml -R QubnexLab/sonelix -f build_release=true -f publish_to_progress=true -f prerelease=true`
5. Approve the `release` environment if required reviewers are configured.
6. Verify the published release in `sonelix-progress`: `Sonelix-Android-universal.apk`
   and `SHA256SUMS.txt` are attached, `gh release view v<version>`.
7. Install over the previous version on a physical device and check data
   retention before promoting to stable.

The publish job runs only after a successful signed build, re-verifies the
checksum manifest, package identity and signer, refuses an existing release tag,
refuses a build number that does not increase the highest published build number,
and never attaches debug-signed or unsigned artifacts.

## iOS release runbook

iOS uses TestFlight or the App Store, not the APK updater.

1. Configure the Apple secrets.
2. `gh workflow run sonelix-ios-ci.yml -R QubnexLab/sonelix -f build_signed_ipa=true`
3. Download the signed IPA artifact and upload it to App Store Connect /
   TestFlight as a separate approved step.
4. Do not publish unsigned IPAs.

## Known build-tool constraints

- Flutter 3.50.2 requires AGP 9.1.1 or newer. The stable `flutter_inappwebview`
  Android plugin does not support AGP 9, so the app uses the 6.2.0-beta line.
  OAuth webview sign-in must be re-qualified on a device before a stable release.
- `rquickjs` has no pregenerated iOS bindings; iOS builds generate them with
  bindgen against the Xcode SDK (`mobile/ffi/build-ios.sh`).

## SBOM

Every Android build generates `sbom.cdx.json` (CycloneDX 1.5) from
`Cargo.lock` files and `mobile/app/pubspec.lock`. It ships beside the APKs in
the workflow artifact and, when published, in the release. Regenerate it with
`mobile/tool/generate_sbom.py`; its tests are in `mobile/tool/test_sbom.py`.

## Evaluated: moving the updater from `sonelix-progress` to `sonelix`

The installed app reads `QubnexLab/sonelix-progress` from `kUpdateRepo`. Moving
the updater to this public repository is possible but must not strand existing
installs:

1. Keep publishing to `sonelix-progress` while an app that still reads it is in
   the field.
2. Ship a release whose `kUpdateRepo` points at `sonelix`, published to both
   repositories with identical assets and checksums.
3. Wait until the old channel has had time to install the transition release.
4. Only then stop publishing to `sonelix-progress`. Never delete its releases.

Desktop releases from `release.yml` also land in `sonelix`; the updater already
skips releases without a usable APK and `SHA256SUMS.txt`, so they do not
interfere. The upside of one repository is that source and mobile releases sit
together; the risk is a missed transition, which leaves an install permanently
on the old repository. Recommendation: stay on `sonelix-progress` until signing
is configured and a transition release has been qualified on a device.

## Promotion to stable

After device qualification:

```bash
gh release edit v<version> -R QubnexLab/sonelix-progress --prerelease=false
```

This does not rebuild anything; it only changes which channel offers the
verified asset.

## Rollback

- **Stop offering a bad build:** mark it pre-release again, or delete the
  `Sonelix-Android-universal.apk` asset. The updater skips releases it cannot
  verify and leaves the installed app untouched.
- **Bad build already installed:** publish a higher version code with the fix.
  Android will not downgrade, and reinstalling an older APK requires an
  uninstall, which deletes user data.
- **Bad workflow change:** `git revert <commit>` and push; see
  [CLOUD_BUILD.md](CLOUD_BUILD.md#rollback).
- **Compromised signing key:** there is no in-place recovery. Rotate the key,
  update `expected-signer.sha256` and the updater constant, and tell users that
  migrating requires a backup/restore path. Treat this as an incident.

Never delete a release merely because a newer one exists, and never attach a
keystore, `key.properties`, token or user data to any release.

## Licensing

Sonelix is GPL-3.0-only. Every release names the source commit, and the full
source is `QubnexLab/sonelix`. Keep the license and attribution files with the
distributed artifacts.
