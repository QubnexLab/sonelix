# Sonelix 1.3.1+15 qualification

- [x] Fast-forward c1fe434 to 71119f4 including b235cad and fae3d20. Restore local account changes; retain Spotify configuration.
- [x] Check release and tag inventories: highest GitHub release code 13, local signed build 14. Play Console not available.
- [x] Exercise playlist display, account changes, restoration and provider states with mock providers.
- [x] Audit permissions, logs, dependencies, credentials, OAuth and installer checks. Prepare verification notes.
- [ ] Run Flutter and mobile Rust regression tests; rebuild both Android Rust targets.
- [ ] Verify package, signer, ABIs, checksums, upgrade and data retention.
- [ ] Record manual provider and Play Protect checks. No publication.

## Flutter regression and security review

- `flutter pub get` succeeded (one discontinued package, 26 newer versions outside constraints). `flutter analyze --no-pub` clean; `flutter test --no-pub --dart-define-from-file=spotify.json -r expanded -j 2`: 218 passed.
- Reproduced a Material widget mismatch, stale sync after disconnect/switch, stale picker completion and the playlist-25 cutoff. Tests now cover expansion, channel errors and retry, switching to a second identity, startup sync and retention of a local playlist. YouTube reads remain subject to pagination and quota limits.
- Reproduced cached APK and signer changes reaching the mock installer. Retried installs now verify the saved digest, package, minimum version and signing certificate again. Real Android permission and installer flows require separate device qualification.
- Removed boot and notification permissions. Internet and connectivity support streaming and Wi-Fi-only updates; wake lock and foreground media services support playback. The GitHub installer uses `REQUEST_INSTALL_PACKAGES`. Android network policy only exempts loopback from cleartext restrictions.
- Detected full FFI request/response logging strings in both signed +14 ABIs. Removed the logger and payload logs, and reduced Dart exception logging to type names. This is an exposure risk, not evidence of token disclosure.
- No matches for common private-key and credential patterns in the staged source snapshot. The signing properties are ignored. Public client IDs are intentional. Spotify uses secure random state and verifier, S256 and two read-only scopes. Provider sessions use Flutter secure storage. See [Google review notes](mobile/docs/google-oauth-verification.md).
- OSV batch scan of 134 hosted Pub and 353 crates.io package/version pairs: three unmaintained-package notices (RUSTSEC-2026-0370/0371/0372, zvariant, zbus_names, zvariant_derive). Neither Android FFI target's locked dependency tree includes them.
- OSV scan of 115 Maven coordinates from the release dependency report: GHSA-xxph-c9ww-hj94 on `com.google.guava:guava` 33.0.0-android (Java deserialization of CompactHashMap-family collections; fixed in 33.7.2-android). App code never calls `ObjectInputStream`; reachability depends on transitive consumers. Pinning Guava would change the unqualified dependency tree, so this is reported for the next dependency-review pass rather than changed silently here.
- Pending external checks: Google and Spotify live consent, provider-side revocation, Play Console version inventory, physical Android update flow and actual Play Protect warning. No stable release authorized.
