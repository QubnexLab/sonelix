/// Full backup and restore controls for local playlists, favorites, history,
/// statistics and settings.
library;

import 'dart:async' show unawaited;
import 'dart:convert';

import 'package:file_selector/file_selector.dart' hide XFile;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/audio_handler.dart';
import '../data/app_backup.dart';
import '../localization/labels.dart';
import '../theme/theme_barrel.dart';
import '../update/update_controller.dart';
import '../widgets/widgets_barrel.dart';

/// Screen reachable from Settings and from the History screen. Export produces
/// one JSON file; restore accepts a file or pasted JSON and asks before writing.
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? json;
    try {
      final prefs = await SharedPreferences.getInstance();
      json = AppBackupService.encode(prefs);
    } catch (_) {
      json = null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (json == null) {
      _showMessage(tr(context, 'mobile-backup-export-failed'));
      return;
    }
    await _showExportDialog(json);
  }

  Future<void> _showExportDialog(String json) async {
    AppBackup backup;
    try {
      backup = AppBackupService.parseJson(json);
    } catch (_) {
      if (!mounted) return;
      _showMessage(tr(context, 'mobile-backup-export-failed'));
      return;
    }
    final fileName = 'sonelix-backup-${DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'[:.]'), '-')}.json';
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'mobile-backup-export-ready')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(dialogContext, 'mobile-backup-excluded-note'),
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: SpacingTokens.md),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-playlists'),
                value: backup.playlists.length,
              ),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-favorites'),
                value: backup.favorites.length,
              ),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-history'),
                value: backup.history.length,
              ),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-stats'),
                value: backup.stats.length,
              ),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-settings'),
                value: backup.settings.length,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr(dialogContext, 'mobile-backup-close')),
          ),
          TextButton.icon(
            key: const ValueKey('backup-copy-json'),
            icon: const Icon(Icons.copy_rounded),
            label: Text(tr(dialogContext, 'mobile-backup-copy-json')),
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: json));
              } catch (_) {
                if (!mounted) return;
                _showMessage(tr(context, 'mobile-backup-export-failed'));
                return;
              }
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (!mounted) return;
              _showMessage(tr(context, 'mobile-backup-copied'));
            },
          ),
          FilledButton.icon(
            key: const ValueKey('backup-share-file'),
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(tr(dialogContext, 'mobile-backup-share-file')),
            onPressed: () {
              Navigator.pop(dialogContext);
              unawaited(_shareBackup(json, fileName));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _shareBackup(String json, String fileName) async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(json),
            mimeType: 'application/json',
          ),
        ],
        fileNameOverrides: [fileName],
        subject: 'Sonelix backup',
      ));
    } catch (_) {
      if (!mounted) return;
      _showMessage(tr(context, 'mobile-backup-export-failed'));
    }
  }

  Future<void> _restoreFromFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? text;
    var failed = false;
    try {
      const group = XTypeGroup(
        label: 'Sonelix backup',
        extensions: ['json'],
        mimeTypes: ['application/json', 'text/plain'],
      );
      final file = await openFile(acceptedTypeGroups: [group]);
      if (file == null) return; // The user canceled the picker.
      text = await file.readAsString();
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (failed || text == null) {
      _showMessage(tr(context, 'mobile-backup-file-failed'));
      return;
    }
    await _previewAndRestore(text);
  }

  Future<void> _restoreFromPaste() async {
    if (_busy) return;
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => const _PasteBackupDialog(),
    );
    if (!mounted || text == null) return;
    await _previewAndRestore(text);
  }

  Future<void> _previewAndRestore(String text) async {
    if (_busy) return;
    AppBackup backup;
    try {
      backup = AppBackupService.parseJson(text);
    } on AppBackupException catch (error) {
      if (!mounted) return;
      _showMessage(_errorText(error));
      return;
    } catch (_) {
      if (!mounted) return;
      _showMessage(tr(context, 'mobile-backup-error-malformed'));
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'mobile-backup-restore-title')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  dialogContext,
                  backup.legacyHistoryOnly
                      ? 'mobile-backup-restore-legacy-body'
                      : 'mobile-backup-restore-body',
                ),
              ),
              const SizedBox(height: SpacingTokens.md),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-history'),
                value: backup.history.length,
              ),
              _SummaryRow(
                label: tr(dialogContext, 'mobile-backup-summary-stats'),
                value: backup.stats.length,
              ),
              if (!backup.legacyHistoryOnly) ...[
                _SummaryRow(
                  label: tr(dialogContext, 'mobile-backup-summary-playlists'),
                  value: backup.playlists.length,
                ),
                _SummaryRow(
                  label: tr(dialogContext, 'mobile-backup-summary-favorites'),
                  value: backup.favorites.length,
                ),
                _SummaryRow(
                  label: tr(dialogContext, 'mobile-backup-summary-settings'),
                  value: backup.settings.length,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(dialogContext, 'mobile-backup-cancel')),
          ),
          FilledButton(
            key: const ValueKey('backup-restore-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(dialogContext, 'mobile-backup-restore-confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await AppBackupService.restore(prefs, backup);
      await ThemeController.instance.reloadFromPreferences();
      await UpdateController.instance.reloadPreferences();
      final player = playerControllerOrNull;
      if (player != null) {
        try {
          await player.reloadAudioSettings();
        } catch (_) {
          // Restored preferences are still valid; device effects may be busy.
        }
      }
      if (!mounted) return;
      _showMessage(
        tr(
          context,
          backup.legacyHistoryOnly
              ? 'mobile-backup-restored-legacy'
              : 'mobile-backup-restored',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage(tr(context, 'mobile-backup-restore-failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _errorText(AppBackupException error) => switch (error.code) {
        AppBackupErrorCode.invalidJson =>
          tr(context, 'mobile-backup-error-invalid-json'),
        AppBackupErrorCode.notAppBackup =>
          tr(context, 'mobile-backup-error-not-app-backup'),
        AppBackupErrorCode.unsupportedSchemaVersion =>
          tr(context, 'mobile-backup-error-unsupported-version'),
        AppBackupErrorCode.malformedBackup =>
          tr(context, 'mobile-backup-error-malformed'),
        AppBackupErrorCode.invalidSettings =>
          tr(context, 'mobile-backup-error-invalid-settings'),
      };

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'mobile-backup-title')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SpacingTokens.lg,
          SpacingTokens.lg,
          SpacingTokens.lg,
          SpacingTokens.xxl,
        ),
        children: [
          Text(
            tr(context, 'mobile-backup-excluded-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: SpacingTokens.lg),
          SoneliSettingsGroup(
            title: tr(context, 'mobile-backup-title'),
            children: [
              ListTile(
                key: const ValueKey('backup-export'),
                enabled: !_busy,
                leading: const Icon(Icons.file_upload_outlined),
                title: Text(tr(context, 'mobile-backup-export')),
                subtitle: Text(
                  tr(context, 'mobile-backup-export-subtitle'),
                ),
                trailing: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _export,
              ),
              const Divider(),
              ListTile(
                key: const ValueKey('backup-restore-file'),
                enabled: !_busy,
                leading: const Icon(Icons.file_download_outlined),
                title: Text(tr(context, 'mobile-backup-import')),
                subtitle: Text(
                  tr(context, 'mobile-backup-import-subtitle'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _restoreFromFile,
              ),
              const Divider(),
              ListTile(
                key: const ValueKey('backup-restore-paste'),
                enabled: !_busy,
                leading: const Icon(Icons.content_paste_rounded),
                title: Text(tr(context, 'mobile-backup-paste-json')),
                subtitle: Text(
                  tr(context, 'mobile-backup-paste-hint'),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _restoreFromPaste,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PasteBackupDialog extends StatefulWidget {
  const _PasteBackupDialog();

  @override
  State<_PasteBackupDialog> createState() => _PasteBackupDialogState();
}

class _PasteBackupDialogState extends State<_PasteBackupDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr(context, 'mobile-backup-paste-json')),
      content: TextField(
        key: const ValueKey('backup-paste-field'),
        controller: _controller,
        maxLines: 10,
        decoration: InputDecoration(
          hintText: tr(context, 'mobile-backup-paste-hint'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'mobile-backup-cancel')),
        ),
        FilledButton(
          key: const ValueKey('backup-paste-continue'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(tr(context, 'mobile-backup-import')),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SpacingTokens.xs / 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text('$value', style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );
  }
}