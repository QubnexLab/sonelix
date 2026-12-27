# Cloud builds

Sonelix builds in the cloud on GitHub Actions. The goal is a free-first setup:
heavy Rust, Gradle and Xcode work happens on GitHub-hosted runners instead of
this machine, and nothing is enabled that can generate a bill.

## Repository visibility and billing

`QubnexLab/sonelix` is a **public** repository. GitHub states that standard
GitHub-hosted runners are **free and unlimited on public repositories**, so the
Linux, Windows and macOS jobs below do not consume the account's included
compute. Larger runners are billed even for public repositories and are not
used anywhere in this repository. No paid service, GPU runner or hosted AI
inference is activated by these workflows.

The remaining limits still apply:

| Limit | Value on the Free plan |
| --- | --- |
| Concurrent jobs | 20 total, at most 5 on macOS |
| Single job | 6 hours |
| Artifact storage | 500 MB, shared with GitHub Packages |
| Actions cache | 10 GB per repository |
| Workflow run | 35 days total |

Artifacts therefore use short retention: Android build and desktop
artifacts 7 days, debug and smoke evidence 7-14 days. Delete old artifacts with
`gh api repos/QubnexLab/sonelix/actions/artifacts` if storage fills up.

## Runners

| Label | OS | Architecture | Used for |
| --- | --- | --- | --- |
| `ubuntu-latest` | Ubuntu (current LTS) | x64 | Android, Rust, Flutter tests, publishing |
| `ubuntu-22.04` | Ubuntu 22.04 | x64 | Desktop Rust tests (matches the AppImage target) |
| `macos-15` | macOS 15 | arm64 (Apple Silicon) | iOS and macOS desktop builds |
| `windows-latest` | Windows Server | x64 | Windows desktop builds and Rust tests |

`macos-15-intel` runs the Intel desktop build; `macos-15` is Apple Silicon.

## Workflow catalogue

| Workflow | File | Trigger | What it does |
| --- | --- | --- | --- |
| Mobile CI | `mobile-ci.yml` | Pull request touching `mobile/**`; manual | Version consistency, `flutter analyze` + `flutter test`, Rust core tests + clippy |
| Tests | `tests.yml` | Pull request touching desktop Rust code; manual | `cargo test` and clippy on Windows and Ubuntu, area-label check |
| Android CI | `sonelix-android-ci.yml` | Manual | Universal/split/AAB/debug builds, ABI + manifest + signer checks, SBOM, optional emulator smoke test and release publish |
| iOS CI | `sonelix-ios-ci.yml` | Manual | Rust device + simulator FFI, simulator startup test with screenshot, unsigned device app, optional signed IPA |
| Desktop CI | `desktop-ci.yml` | Manual | Debug or release builds and packages for Windows, Linux and macOS |
| Release | `release.yml` | Manual | Inherited upstream desktop installers; not used for Sonelix mobile releases |
| Mobile | `mobile.yml` | Manual | Inherited upstream Android build; superseded by Android CI |
| Website | `pages.yml` | Manual | Deploys the static site |
| Pull request labels | `pr-labels.yml` | Manual | Size and area labels |
| pages-build-deployment | dynamic | Push to `main` | GitHub Pages deployment while Pages is enabled |

The Sonelix product workflows are Android CI and iOS CI. The desktop workflows
prove that the shared Rust engine still builds on every desktop platform.

## Automatic pull request validation

Two workflows run automatically on pull requests:

- `mobile-ci.yml` for `mobile/**`: the Flutter analyzer and 223 widget/unit
  tests, plus the Rust core tests and clippy for the core and FFI crates.
- `tests.yml` for desktop Rust paths: the full `cargo test` suite and clippy on
  both Windows and Ubuntu.

Both use a concurrency group per ref with `cancel-in-progress: true`, so pushing
a new commit cancels the previous run. Path filters keep documentation-only and
website-only pull requests from starting any job.

## Manual builds

Manual workflows are dispatched from the Actions tab or with `gh`:

```bash
# Android verification build (debug-signed, not publishable)
gh workflow run sonelix-android-ci.yml -R QubnexLab/sonelix

# Android with the emulator smoke test
gh workflow run sonelix-android-ci.yml -R QubnexLab/sonelix -f smoke_test=true

# iOS simulator build and startup test
gh workflow run sonelix-ios-ci.yml -R QubnexLab/sonelix

# Desktop debug builds for Windows, Linux and macOS
gh workflow run desktop-ci.yml -R QubnexLab/sonelix
```

Android CI inputs:

| Input | Default | Effect |
| --- | --- | --- |
| `build_release` | false | Use the Android signing secrets and enforce the expected certificate |
| `upload_release` | false | Publish signed assets to this repository's Releases |
| `publish_to_progress` | false | Publish to `QubnexLab/sonelix-progress`, where the in-app updater reads releases (needs `PROGRESS_REPO_TOKEN`) |
| `prerelease` | true | Mark the release as a pre-release |
| `smoke_test` | false | Boot an Android emulator and check that the app starts |

iOS CI inputs: `build_signed_ipa`, `upload_release`, `prerelease`,
`run_simulator_test` (default true).

## Caching

- Flutter SDK and pub cache: `subosito/flutter-action` with `cache: true`.
- Rust: `Swatinem/rust-cache` per workspace (`mobile/ffi`, `mobile/rust`, root).
- Gradle: `actions/setup-java` with `cache: gradle`.
- `cargo-ndk` is installed with `cargo install --locked` because the install
  action does not carry it in its manifest.

Caches are scoped by lockfile and OS, so a dependency change starts a fresh
cache instead of reusing stale objects.

## Artifacts

Android CI produces:

- `Sonelix-Android-universal.apk` - the updater's preferred APK
- `Sonelix-Android-arm64-v8a.apk`, `Sonelix-Android-x86_64.apk` - ABI splits
- `Sonelix-Android.aab` - store bundle
- `Sonelix-Android-debug-x86_64.apk` - emulator only, never published
- `sbom.cdx.json` - CycloneDX SBOM of Cargo and Pub dependencies
- `SHA256SUMS.txt` - one `hash  filename` line per released asset

iOS CI produces simulator screenshots, logs and an optional demo recording,
plus the signed IPA and `SHA256SUMS-ios.txt` when signing succeeds.

## Secrets

Only names are documented; values live in repository settings. As of
2026-12-27, the Android signing secrets are configured. `PROGRESS_REPO_TOKEN`
and the Apple signing secrets are not configured.

| Secret | Used by |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD` | Android signed builds |
| `IOS_CERTIFICATE_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64`, `IOS_TEAM_ID` | iOS signed IPA |
| `PROGRESS_REPO_TOKEN` | Publishing to `sonelix-progress` |

Without the Android secrets, a signed release build fails its preflight; the
default verification build is debug-signed and is never published. Without the
Apple secrets, iOS runs compile an unsigned app and skip the IPA.

## Troubleshooting

- **A workflow does not appear in the Actions list.** `workflow_dispatch`
  workflows must exist on the default branch (`main`) to be listed.
- **The emulator times out.** Re-run the job; KVM boot failures are usually
  transient. The smoke test is optional.
- **The Xcode build fails after a Flutter upgrade.** Check the pinned
  `FLUTTER_VERSION` in the workflow against `mobile/app/pubspec.yaml`'s SDK
  constraint.
- **A cache seems stale.** Caches are immutable; bump the lockfile or change the
  cache key in the workflow.
- **An artifact upload fails with a storage error.** Delete old artifacts, or
  shorten retention.

## Rollback

Every change is a normal Git commit, so rollback is a revert:

```bash
git revert <commit>   # workflow and documentation changes
git push origin main
```

To stop automatic runs immediately without reverting, disable a workflow in
the Actions tab. A running workflow can be cancelled from the UI or with
`gh run cancel <run-id>`. Published releases are never deleted automatically;
see [RELEASE.md](RELEASE.md) for release rollback.
