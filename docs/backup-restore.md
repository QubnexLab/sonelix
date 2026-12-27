# Backup and restore

Sonelix can export and restore the listener's local data as one JSON file. The control is in **Settings → General → Backup and restore**; the History screen options menu opens the same screen.

## What a full backup includes

A full backup uses the `sonelix-backup` format with schema version `1`. It contains:

- local playlists and the tracks in them
- favorites
- listening history
- listening statistics (plays, duration, daily and per-track counts)
- supported appearance, audio and update preferences

The file also records the Sonelix version and export time. It is plain, human-readable JSON so it can be inspected before it is stored elsewhere.

## What is excluded

A backup never contains or restores:

- account credentials, OAuth tokens, IDs or secure-storage session data
- the legacy embedded-browser cookie
- the local music document catalog and file-picker grants (history entries may still include the track identifier and artwork URL needed to display them)
- queued playback and the current playback position
- recent searches
- temporary update state, such as a downloaded APK path or checksum
- any preference key outside the documented backup allow-list

After restoring, signed-in accounts must be connected again in the app. Local music must be picked again through the document picker.

## Exporting

1. Open **Settings → General → Backup and restore**.
2. Tap **Export backup**.
3. Review the summary, then share the JSON file or copy the JSON text.

Store the file where it will not be lost or exposed. It contains listening history and preference data, but no account credentials.

## Restoring

1. Open **Settings → General → Backup and restore**.
2. Tap **Restore backup** and choose the JSON file, or tap **Paste JSON** and paste the file contents.
3. Review the confirmation summary. Restoring a full backup replaces the current playlists, favorites, history, statistics and supported settings on this device.
4. Tap **Restore** to apply it, or cancel without changing anything.

Validation happens before any preference is changed. A file that is not valid JSON, is not a Sonelix backup, has a newer schema version, contains malformed data or contains an unsupported setting is rejected.

## Legacy history-only files

Sonelix `1.2.0+13` could export listening history and statistics only. The new app recognizes that older `version: 1` history file and restores only history and statistics. Playlists, favorites and settings are left unchanged. The older build cannot export the data covered by a full backup; see [Updating Sonelix](updating.md#migrating-from-12013) for the migration steps and limits.

## Schema rules

- `format` must be `sonelix-backup`.
- `schemaVersion` must be an integer from `1` through the highest version this build supports.
- A higher schema version means the file came from a newer app and is not restored.
- Track, playlist, favorite, history, statistics and setting values are type-checked, range-checked and checked for duplicates before restore.
- Unknown or unsupported setting keys are rejected instead of being written to preferences.

When the backup schema changes, increase `kAppBackupSchemaVersion` in `mobile/app/lib/src/data/app_backup.dart`, add a migration for supported older versions, and keep the exclusion list unchanged unless the change has been reviewed.