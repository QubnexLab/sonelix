# Attribution

Sonelix is an independent fork of [ytm-rs](https://github.com/grapedjuice/ytm-rs), a native YouTube Music desktop app written in Rust.

## Upstream

- **Project:** ytm-rs
- **Author:** grapedjuice and contributors
- **Source:** https://github.com/grapedjuice/ytm-rs
- **License:** GNU General Public License v3.0 only

The Rust engine in `src/` and the upstream desktop application are carried over from ytm-rs. Sonelix's mobile work adds the Flutter application under `mobile/app`, the FFI crate under `mobile/ffi`, the shared engine crate under `mobile/rust`, Android/iOS platform projects, and the release and update tooling in this repository.

Upstream copyright notices and the GPL-3.0 license text are preserved. Sonelix source is available in this repository under the same license. Each release notes the exact source commit used to build it.

## Trademarks and provider terms

Sonelix is not affiliated with, endorsed by, sponsored by, or supported by Google LLC, YouTube, or any of their subsidiaries. "YouTube", "YouTube Music", "Google Play" and related marks are trademarks of their respective owners.

Sonelix browses and streams from YouTube Music's public catalog. Use of that service is governed by the provider's terms of service. Sonelix does not grant any rights to the catalog, artwork, lyrics or streams, and does not include provider downloads.

## Third-party software

Sonelix builds on open-source projects including:

- [Flutter](https://flutter.dev) and the Dart SDK (BSD-3-Clause)
- [just_audio](https://pub.dev/packages/just_audio), [audio_service](https://pub.dev/packages/audio_service) and [audio_session](https://pub.dev/packages/audio_session) (MIT)
- [Rust](https://www.rust-lang.org) and the crates declared in `Cargo.toml` / `Cargo.lock`
- [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) for platform keystore access
- [file_selector](https://pub.dev/packages/file_selector) for local audio selection

The full dependency graph and license texts are available from the respective package registries and the lockfiles in this repository. Distributors of modified builds must keep the GPL-3.0 notices and provide the corresponding source.
