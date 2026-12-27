# Updating Sonelix

Sonelix updates from public GitHub Releases. There is no private repository, no access token and no sign-in.

## Release channels

| Channel | What it includes | Default |
| --- | --- | --- |
| **Stable** | Published releases that are not marked pre-release | Yes |
| **Beta** | Stable releases plus pre-releases | No |

Switch channels in **Settings → General** (update section). Changing the channel clears the current result and the next check uses the new channel.

The updater lists releases for `QubnexLab/sonelix-progress`, ignores drafts, and chooses the newest release for the channel that ships both an installable APK and `SHA256SUMS.txt`. A release that cannot be verified is skipped rather than offered.

## Automatic and manual checks

- On startup, Sonelix checks when the last successful check is older than 24 hours.
- **Check for updates** performs a check immediately.
- Release checks are anonymous requests to `api.github.com`. GitHub may rate-limit a shared address; the app reports that and leaves the current install untouched.

## What the updater verifies

Before Android's installer opens, Sonelix:

1. Requires HTTPS for the release asset and every redirect.
2. Downloads the APK with bounded retries and supports cancellation.
3. Downloads `SHA256SUMS.txt` and matches the APK's SHA-256 digest.
4. Checks the APK package ID is `dev.ytmrs.ytm_mobile`.
5. Checks the APK version code is at least the version named by the release.
6. Checks the downloaded APK's signing certificate SHA-256 matches the certificate of the installed app. A release signed by a different key is rejected before Android's installer opens.
7. Copies the verified APK to a cache path exposed through a scoped `FileProvider` and hands it to the standard installer.

If any check fails, the file is deleted and the update is not installed. The installed app and its data are untouched.

Builds published from `1.3.2+16` onward use the new release certificate whose SHA-256 is `7b694db149a22f975985cd431995cb1776ada742c6d9441b50a495ba75656bb9`; Android CI compares signed artifacts with `mobile/app/android/expected-signer.sha256`. The installed `1.2.0+13` app uses a different certificate, so an in-place update from that build is not possible (see [Migration from 1.2.0+13](#migrating-from-12013) below).

## Wi-Fi-only downloads

Wi-Fi-only is enabled by default. On mobile data, Sonelix refuses to start a download until the preference is disabled or the device joins Wi-Fi. Local playback and browsing are unaffected.

## Data during an update

An in-place Android update keeps history, favorites, playlists, queue state, settings and local file grants. Android only allows the update because the signing certificate matches. Uninstalling to bypass a signature mismatch deletes this data.

From `1.3.2+16` onward, a full local backup can also be exported from **Settings → General → Backup and restore**. See [Backup and restore](backup-restore.md) for what is included and excluded.

## Manual installation

If the in-app path is unavailable, download the APK and `SHA256SUMS.txt` from the [release page](https://github.com/QubnexLab/sonelix-progress/releases), verify the digest, and install it over the existing app. Do not install a build signed by a different key.

## Stable and pre-release policy

The first public build, 1.1.7, is a pre-release because physical-device update qualification is still pending. **1.2.0+13 is a pre-release** available on the beta channel. A build is promoted to stable only after:

- the release asset matches its checksum,
- the signer matches the published certificate,
- an in-place update from the previous public build has been exercised on a physical Android device,
- history, favorites and settings survive the update.

## Migrating from 1.2.0+13

The installed app `1.2.0+13` uses a different signing certificate (`be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`). Android does not allow in-place updates from a different signing key — the installer will reject the new APK with a signature mismatch. To migrate to `1.3.2+16` or later:

1. **Export the data the old build can export.** In Sonelix `1.2.0+13`, open **History → options menu → Export backup (JSON)** and copy or save the complete JSON text. That file contains listening history and listening statistics only.
2. **Accept the remaining limits.** Sonelix `1.2.0+13` has no complete backup UI. Favorites, playlists, settings, recent searches and queued playback cannot be exported from that build, and uninstalling erases them. If any of those matter, write down or screenshot the information before uninstalling.
3. **Uninstall** Sonelix `1.2.0+13`. This erases its local data, including the items that could not be exported.
4. **Install** Sonelix `1.3.2+16` or later from the GitHub Releases page.
5. **Restore the old history file.** In the new app, open **Settings → General → Backup and restore → Paste JSON**, paste the `1.2.0+13` JSON, and confirm. The new app recognizes the legacy history-only format and restores history and statistics without touching other data.
6. **Create a full backup after migrating.** Once the new app is installed, export a complete backup from the same screen so future migrations include playlists, favorites, history, statistics and supported settings.

Signing back in to Spotify or Google is a separate step. Authentication tokens and credentials are never included in a backup.

iOS does not use the APK updater. Distribution, when available, goes through Apple's TestFlight or App Store update path. The repository contains the iOS project and a manual macOS workflow, but no signed IPA is published.