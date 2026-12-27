# Install Sonelix on Android

Sonelix is distributed as a signed APK on [GitHub Releases](https://github.com/QubnexLab/sonelix-progress/releases). Google Play is not used, so Android asks for confirmation before installing or updating.

## Requirements

- Android 7.0 (API 24) or newer
- An `arm64-v8a` device or an `x86_64` emulator
- About 100 MB of free space for the download and the installed app
- A network connection for catalog browsing and streaming

## Fresh install

1. Open the [latest release](https://github.com/QubnexLab/sonelix-progress/releases) on the device.
2. Download `Sonelix-Android-universal.apk` from the release assets.
3. Open the download. If Android blocks it, choose **Settings** in the prompt and enable **Allow from this source** for the browser or file manager you used.
4. Tap **Install**, then **Open**.

If you prefer to transfer the APK from a computer, `adb install Sonelix-Android-universal.apk` works with USB debugging enabled.

## Verify the download

Each release includes `SHA256SUMS.txt` next to the APK. The file contains one SHA-256 digest and the asset name.

On Android, a terminal app such as Termux can run:

```sh
sha256sum Sonelix-Android-universal.apk
```

On Windows:

```powershell
Get-FileHash .\Sonelix-Android-universal.apk -Algorithm SHA256
```

On macOS or Linux:

```sh
shasum -a 256 Sonelix-Android-universal.apk
```

The digest must match the first field in `SHA256SUMS.txt`. The in-app updater performs this check automatically, along with package, version and signing-certificate checks.

## Signed builds and data

Official builds are signed with certificate SHA-256:

```
7b694db149a22f975985cd431995cb1776ada742c6d9441b50a495ba75656bb9
```

(builds from version `1.3.2+16` onwards, published to `QubnexLab/sonelix-progress`)

Android only applies an update in place when the certificate matches the installed app. This is what keeps history, favorites and settings during an update. A build signed with a different key cannot be installed over Sonelix; Android will report a signature mismatch, and uninstalling to bypass it erases app data.

## Migrating from 1.2.0+13

The installed app `1.2.0+13` uses a different signing certificate (`be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57`). Android does not allow in-place updates from a different signing key — attempting to install the new APK over the old one will fail with a signature mismatch. To migrate:

1. **Export the data the old build can export.** In Sonelix `1.2.0+13`, open **History → options menu → Export backup (JSON)** and copy or save the complete JSON text. It contains listening history and listening statistics only.
2. **Accept the remaining limits.** Sonelix `1.2.0+13` has no complete backup UI. Favorites, playlists, settings, recent searches and queued playback cannot be exported from that build, and uninstalling erases them.
3. **Uninstall** Sonelix 1.2.0+13. This will erase its local data.
4. **Install** Sonelix `1.3.2+16` or later from the GitHub Releases page.
5. **Restore the old history file:** **Settings → General → Backup and restore → Paste JSON**. The new app recognizes the legacy history-only format. Then export a full backup from the same screen so future migrations include playlists, favorites, history, statistics and supported settings.

See [Backup and restore](backup-restore.md) and [Updating Sonelix](updating.md#migrating-from-12013) for details. The new APK cannot be installed over the old-key app; you must uninstall first.

Debug builds and CI verification artifacts are never published as releases. Debug builds use a different application ID (`dev.ytmrs.ytm_mobile.debug`) and can be installed next to a release build for testing.

## First launch

Sonelix starts in guest mode. No Google account is required. Home, Search and Explore load the public catalog; Library opens local audio files and the device's Sonelix library.

To add local music, open **Library**, choose **Open local audio**, and pick one or more files. Supported extensions include MP3, M4A, AAC, WAV, FLAC, OGG and Opus.

## Updating

Open **Settings → General** (update section) and choose **Check for updates**, or wait for the automatic check. The default channel is stable. Enable the beta channel to include pre-releases.

The updater downloads the APK and its checksum manifest over HTTPS, verifies both, checks the package ID, minimum version code and signing certificate, then opens Android's installer. A Wi-Fi-only preference is enabled by default and can be changed in the same section.

If Android blocks the install, allow Sonelix to install unknown apps in system settings. The permission is used only for the verified update hand-off.

## Uninstall

Uninstalling removes the app, its local history, favorites, settings and cached audio files. Export a full backup first from **Settings → General → Backup and restore** if you want a copy.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| "App not installed" during an update | The installed app was signed by a different key, or the version code is not newer. Install an official signed build or uninstall first; uninstalling erases data. |
| Install blocked by Play Protect | The APK is distributed outside Google Play. Confirm the checksum, then allow the install for that source. |
| Update check reports a rate limit | GitHub limits anonymous API requests per address. Wait and retry, or download the release manually. |
| Update check says no release is available | The selected channel may have no qualifying release. Try the beta channel or download from Releases. |
| Playback stops in the background | Disable battery optimization for Sonelix in system settings. |
| Local files disappear | The document picker grants access per selection. Re-open the files if Android revoked the grant after a reboot or storage change. |

For anything else, open an issue with the Android version, device model and app version from **Settings → General** (About Sonelix).

