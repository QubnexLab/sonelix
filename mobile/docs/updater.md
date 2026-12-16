# Android updater

The Sonelix updater ships inside the Android app and reads public GitHub Releases. It does not use a private repository, a personal access token or an account.

## Release contract

For a release to be offered, it must:

- be published (not a draft),
- match the selected channel,
- include exactly one usable APK asset â€” preferably `Sonelix-Android-universal.apk`,
- include `SHA256SUMS.txt` with a SHA-256 line for that APK,
- carry a version tag such as `v1.1.7`.

Releases that cannot be verified are skipped. If no release in the channel qualifies, the app reports that the channel has no release yet; it does not fall back to an unverifiable build.

## Channels

| Channel | API behavior | UI |
| --- | --- | --- |
| Stable | Excludes releases with `prerelease: true` | Default |
| Beta | Includes stable and pre-release entries | Opt-in in Settings â†’ Updates |

`UpdateService.selectLatest` filters by channel and requires both assets, then picks the highest semantic version. Build metadata after `+` is compared when both versions carry it.

## Check schedule

- Startup: checks when the last successful check is at least 24 hours old.
- Manual: **Check for updates** always performs a request.
- Changing the channel clears the current release and forces the next check to use the new channel.

The API request is `GET https://api.github.com/repos/QubnexLab/sonelix-progress/releases?per_page=30`, with `Accept: application/vnd.github+json` and a `Sonelix-Updater` user agent. No `Authorization` header is sent.

## Download and verification

1. Download the APK and `SHA256SUMS.txt` over HTTPS. Every redirect must remain HTTPS.
2. Bound retries, respect cancellation, and delete partial files.
3. Compare the APK's SHA-256 with the manifest entry.
4. Read the APK package ID and require `dev.ytmrs.ytm_mobile`.
5. Require a version code at least as high as the release version's build number.
6. Require signer SHA-256 `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`.
7. Move the verified file into the app cache and expose only that path through a scoped `FileProvider`.
8. Hand the file to Android's standard installer.

A failure at any step leaves the installed app untouched. The updater does not attempt a silent install and does not request root.

## Preferences

- `auto_check` â€” enable the 24-hour startup check (default on)
- `wifi_only` â€” block downloads on metered connections (default on)
- `prerelease` â€” beta channel (default off)

These are stored in SharedPreferences. No update token is stored anywhere; the legacy secure-storage token key is no longer read or written.

## Testing

Unit tests in `mobile/app/test/update_service_test.dart` and `update_controller_test.dart` cover:

- semver and build-number comparison
- release JSON parsing and asset selection
- stable vs beta channel selection
- rejection of releases without a checksum or APK
- checksum mismatch and wrong signer
- Wi-Fi-only gating
- cancellation and retry
- path traversal through a hostile release tag
- the install hand-off

Device-level qualification still needs a physical Android device: discovery, download, cancel, bad checksum, wrong signer, Wi-Fi gate and post-update data retention. Until that runs, public Android builds stay pre-release.

## iOS

The APK updater is not used on iOS. iOS distribution, when available, uses TestFlight or the App Store. The iOS build still compiles the update settings section so the app can explain that difference, but it never downloads an APK.

