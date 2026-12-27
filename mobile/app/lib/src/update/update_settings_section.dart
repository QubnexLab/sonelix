import 'package:material_ui/material_ui.dart';

import '../localization/labels.dart';
import 'update_controller.dart';

class UpdateSettingsSection extends StatefulWidget {
  const UpdateSettingsSection({super.key});

  @override
  State<UpdateSettingsSection> createState() => _UpdateSettingsSectionState();
}

class _UpdateSettingsSectionState extends State<UpdateSettingsSection> with WidgetsBindingObserver {
  final UpdateController _controller = UpdateController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.initialize();
    _controller.syncInstalledVersion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.syncInstalledVersion();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final c = _controller;
        final release = c.release;
        final isDownloading = c.phase == UpdatePhase.downloading;
        final isVerifying = c.phase == UpdatePhase.verifying;
        final isInstalling = c.phase == UpdatePhase.installing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('About Sonelix'),
              subtitle: Text(
                'Version ${c.displayVersion}\n'
                'Independent GPL-3.0 mobile fork of ytm-rs by QubnexLab.',
              ),
            ),
            const Divider(height: 8),
            if (!c.isIOS)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.rocket_launch_outlined),
                title: Text(tr(context, 'mobile-update-channel')),
                subtitle: Text(
                  c.includePrerelease
                      ? tr(context, 'mobile-update-channel-beta')
                      : tr(context, 'mobile-update-channel-stable'),
                ),
                value: c.includePrerelease,
                onChanged: c.busy ? null : c.setIncludePrerelease,
              ),
            if (!c.isIOS)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'mobile-update-auto-check')),
                subtitle: Text(
                  tr(context, 'mobile-update-auto-check-subtitle'),
                ),
                value: c.autoCheck,
                onChanged: c.setAutoCheck,
              ),
            if (!c.isIOS)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'mobile-update-wifi-only')),
                subtitle: Text(
                  tr(context, 'mobile-update-wifi-only-subtitle'),
                ),
                value: c.wifiOnly,
                onChanged: c.setWifiOnly,
              ),
            if (!c.isIOS) ...[
              const SizedBox(height: 4),
              FilledButton.icon(
                onPressed: c.busy
                    ? null
                    : () {
                        c.checkForUpdates();
                      },
                icon: c.phase == UpdatePhase.checking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_alt),
                label: Text(tr(context, 'mobile-update-check')),
              ),
            ],
            if (c.message != null) ...[
              const SizedBox(height: 10),
              Text(c.message!, style: Theme.of(context).textTheme.bodySmall),
            ],
            if (c.error != null) ...[
              const SizedBox(height: 10),
              Text(
                c.error!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (release != null && c.updateAvailable) ...[
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Sonelix ${release.version}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (release.prerelease)
                            const Chip(label: Text('pre-release')),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        release.notes.isEmpty
                            ? 'No changelog was provided for this release.'
                            : release.notes,
                        maxLines: 7,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (isDownloading) ...[
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: c.progress == 0 ? null : c.progress,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_formatBytes(c.receivedBytes)} / ${_formatBytes(c.totalBytes)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            TextButton(
                              onPressed: c.cancelDownload,
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ] else if (isVerifying || isInstalling) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 6),
                        Text(
                          isVerifying
                              ? 'Verifying SHA-256, package, version code and signer...'
                              : 'Confirm the update in the Android installer.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ] else if (c.isAndroid) ...[
                        const SizedBox(height: 8),
                        if (c.hasVerifiedDownload)
                          FilledButton.icon(
                            onPressed: c.busy ? null : c.installVerifiedDownload,
                            icon: const Icon(Icons.install_mobile),
                            label: const Text('Install downloaded update'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: c.downloadAndInstall,
                            icon: const Icon(Icons.download),
                            label: const Text('Download and install'),
                          ),
                        if (c.hasVerifiedDownload)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Verified APK is ready. Android will ask for confirmation before installing.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        if (c.phase == UpdatePhase.error)
                          TextButton.icon(
                            onPressed: c.retryDownload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry download'),
                          ),
                      ] else if (c.isIOS) ...[
                        const SizedBox(height: 8),
                        Text(
                          c.iosHandoffAvailable
                              ? 'Open TestFlight or the App Store to update.'
                              : 'iOS updates are delivered through TestFlight or the App Store. '
                                    'The distribution link is not configured yet.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton(
                          onPressed: null,
                          child: Text(
                            c.iosHandoffAvailable
                                ? 'Open TestFlight / App Store'
                                : 'TestFlight / App Store link pending',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              c.isAndroid
                  ? 'Updates are published on public GitHub Releases. The signed APK '
                        'is verified against its SHA-256, package, version code and signing '
                        'certificate before Android\'s standard installer opens. In-place '
                        'updates keep history, favorites, playlists and settings.'
                  : 'iOS updates use Apple\'s supported TestFlight or App Store update path.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }
}
