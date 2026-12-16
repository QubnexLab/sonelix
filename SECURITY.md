# Security policy

## Supported versions

Security fixes target the latest 1.1.x release. Pre-release builds are supported on a best-effort basis until they are promoted to stable.

## Reporting a vulnerability

Use GitHub's private vulnerability reporting on this repository:

1. Open the **Security** tab.
2. Choose **Report a vulnerability**.
3. Include the affected version, Android version, device or emulator, reproduction steps, and impact.

Do not open a public issue for a vulnerability. Do not include personal data, signing keys, keystores or access tokens in a report; a proof of concept should use synthetic data.

If private reporting is unavailable, open a minimal public issue asking for a private channel, without disclosing the vulnerability.

## Release integrity

Official Android builds are signed with certificate SHA-256:

```
be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57
```

Each release publishes `Sonelix-Android-universal.apk` and `SHA256SUMS.txt`. The in-app updater verifies HTTPS, SHA-256, package ID, minimum version code and signing certificate before invoking Android's installer.

A build signed by a different key is not an official Sonelix build, even if it installs under the same package name after an uninstall. Do not install one over an existing app.

## Repository hygiene

No keystore, signing password, API token, personal access token or private key belongs in this repository. Signing material is supplied through repository secrets in CI or through a gitignored `mobile/app/android/key.properties` file outside version control. The public tree contains no personal email addresses, internal development reports or device identifiers.

## Scope

In scope:

- The Flutter application in `mobile/app`
- The Rust FFI and engine code used by the mobile app
- The update discovery, download, verification and install hand-off
- Release workflows and published artifacts

Out of scope:

- Vulnerabilities in YouTube Music, Google services or GitHub
- Modified builds not signed by the published certificate
- Social engineering, physical device access, or denial of service against third-party providers
- Reports that require a rooted device without a realistic attack path

## Disclosure

Please allow time to reproduce and fix the issue before publishing details. A coordinated disclosure date can be agreed in the advisory thread.
