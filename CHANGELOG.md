# Changelog

All notable changes to Sonelix are recorded here. Releases before 1.1.7 were internal development builds and were not distributed publicly.

## 1.1.7 — 2026-12-15 (pre-release)

First public release.

### Added

- Public website-style repository presentation: logo, screenshots, install, feature and update documentation, attribution and security policy.
- Token-free updater that reads public GitHub Releases for `QubnexLab/sonelix`.
- Stable and beta release channels, with the newest installable release selected per channel.
- Release checks require an APK plus `SHA256SUMS.txt`; releases that cannot be verified are skipped.
- Public CI documentation and manual Android/iOS release workflows targeting this repository.

### Changed

- Version bumped to `1.1.7+11`.
- Update checks are anonymous. The private-token button, secure-storage token path and authenticated download branch were removed.
- Update errors now describe public release availability, rate limits and network failures instead of private-repository access.
- APK verification keeps the existing checks: HTTPS, SHA-256, package ID `dev.ytmrs.ytm_mobile`, minimum version code and signer SHA-256 `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`.

### Fixed

- Version and build-number handling for safe update paths.
- iOS update surface now directs users to TestFlight or the App Store instead of the Android APK flow.

### Known limitations

- Android 1.1.7 is published as a pre-release until an in-place update from a physical device is qualified.
- No signed iOS build is distributed.
- Guest mode only; account sync, provider downloads, casting and advanced DSP are not included.

## Earlier builds

Versions 1.1.0 through 1.1.6 were private development builds used to bring up playback, media sessions, local history, themes and the signed updater. They are superseded by 1.1.7.
