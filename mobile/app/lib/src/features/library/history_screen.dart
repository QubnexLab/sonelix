import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/audio_handler.dart';
import '../../data/favorites_store.dart';
import '../../data/listening_history.dart';
import '../../data/models.dart' as m;
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';
import 'insights_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<ListeningHistoryEntry> _items = [];
  String _query = '';
  String _filter = 'all'; // all|today|week|month
  Map<String, dynamic> _stats = const {};
  bool _loading = true;
  final Set<String> _favorited = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = ListeningHistoryStore(prefs);
    final favorites = FavoritesStore(prefs).load().map((e) => e.id).toSet();
    if (!mounted) return;
    setState(() {
      _items = store.load();
      _stats = store.loadStats();
      _favorited
        ..clear()
        ..addAll(favorites);
      _loading = false;
    });
  }

  bool _matchesFilter(ListeningHistoryEntry e) {
    final now = DateTime.now();
    final dt = DateTime.fromMillisecondsSinceEpoch(e.playedAtMs);
    if (_filter == 'today') {
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }
    if (_filter == 'week') return now.difference(dt).inDays < 7;
    if (_filter == 'month') return now.difference(dt).inDays < 30;
    return true;
  }

  List<ListeningHistoryEntry> get _visible {
    final q = _query.trim().toLowerCase();
    return _items
        .where(_matchesFilter)
        .where((e) =>
            q.isEmpty ||
            e.title.toLowerCase().contains(q) ||
            e.subtitle.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear listening history?'),
        content: const Text(
          'This removes local history and listening stats from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final prefs = await SharedPreferences.getInstance();
    await ListeningHistoryStore(prefs).clear();
    await _load();
  }

  Future<void> _export() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = ListeningHistoryStore(prefs).exportJson();
    if (!mounted) return;
    final text = const JsonEncoder.withIndent('  ').convert(payload);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backup (JSON)'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore backup JSON'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(hintText: 'Paste backup JSON here'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final decoded = jsonDecode(controller.text);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid backup');
      }
      final prefs = await SharedPreferences.getInstance();
      final success = await ListeningHistoryStore(prefs).importJson(decoded);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success ? 'Backup restored' : 'Invalid backup')),
      );
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid backup JSON')),
      );
    }
  }

  String _fmtDurationMs(int ms) {
    final m = (ms / 60000).floor();
    if (m < 60) return '${m}m';
    final h = (m / 60).floor();
    return '${h}h ${m % 60}m';
  }

  Future<void> _toggleFavorite(ListeningHistoryEntry e) async {
    final messenger = ScaffoldMessenger.of(context);
    final prefs = await SharedPreferences.getInstance();
    await FavoritesStore(prefs).toggle(e);
    if (!mounted) return;
    setState(() {
      if (!_favorited.remove(e.id)) _favorited.add(e.id);
    });
    messenger.showSnackBar(const SnackBar(content: Text('Favorites updated')));
  }

  Future<void> _play(ListeningHistoryEntry e) async {
    try {
      if (e.source == 'local') {
        await playerController.playLocalMediaId(e.id, e.title);
      } else {
        await playerController.playTrack(m.Track(
          id: e.id,
          title: e.title,
          artists: [m.Link(name: e.subtitle, id: '')],
          thumbs: e.artworkUrl != null && e.artworkUrl!.isNotEmpty
              ? [m.Thumb(url: e.artworkUrl!, width: 0, height: 0)]
              : const [],
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play this item')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final totalPlays = ((_stats['totalPlays'] as num?) ?? 0).toInt();
    final totalDur = ((_stats['totalDurationMs'] as num?) ?? 0).toInt();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.insights_rounded),
            tooltip: 'Listening insights',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const InsightsScreen()),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'History options',
            onSelected: (value) {
              switch (value) {
                case 'export':
                  _export();
                case 'import':
                  _import();
                case 'clear':
                  _clear();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'export',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_upload_outlined),
                  title: Text('Export backup'),
                ),
              ),
              PopupMenuItem(
                value: 'import',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_download_outlined),
                  title: Text('Restore backup'),
                ),
              ),
              PopupMenuItem(
                value: 'clear',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('Clear history'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const SoneliLoadingState(label: 'Loading history…')
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  SpacingTokens.lg,
                  SpacingTokens.sm,
                  SpacingTokens.lg,
                  SpacingTokens.xxl,
                ),
                children: [
                  Row(
                    spacing: SpacingTokens.sm,
                    children: [
                      Expanded(
                        child: SoneliStatCard(
                          label: 'Plays',
                          value: '$totalPlays',
                          icon: Icons.play_arrow_rounded,
                          highlight: true,
                        ),
                      ),
                      Expanded(
                        child: SoneliStatCard(
                          label: 'Listening time',
                          value: _fmtDurationMs(totalDur),
                          icon: Icons.schedule_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SpacingTokens.sm),
                  Row(
                    spacing: SpacingTokens.sm,
                    children: [
                      Expanded(
                        child: SoneliStatCard(
                          label: 'Tracks in history',
                          value: '${_items.length}',
                          icon: Icons.library_music_rounded,
                        ),
                      ),
                      Expanded(
                        child: _InsightsLink(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const InsightsScreen(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SpacingTokens.lg),
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Search history',
                      filled: true,
                      fillColor: scheme.surfaceContainerHigh,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(RadiusTokens.lg),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(RadiusTokens.lg),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: SpacingTokens.md),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: SpacingTokens.sm,
                      children: [
                        for (final f in const ['all', 'today', 'week', 'month'])
                          ChoiceChip(
                            label: Text(f == 'all'
                                ? 'All'
                                : f == 'today'
                                    ? 'Today'
                                    : f == 'week'
                                        ? '7 days'
                                        : '30 days'),
                            selected: _filter == f,
                            showCheckmark: false,
                            shape: const StadiumBorder(),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: SpacingTokens.lg),
                  if (visible.isEmpty)
                    SoneliEmptyState(
                      icon: Icons.history_toggle_off_rounded,
                      title: _items.isEmpty
                          ? 'No listening history yet'
                          : 'No matching plays',
                      message: _items.isEmpty
                          ? 'Tracks you play will show up here so you can find them again.'
                          : 'Try a different search or time range.',
                    )
                  else ...[
                    SoneliSectionHeader(
                      title: _query.isEmpty && _filter == 'all'
                          ? 'Recently played'
                          : '${visible.length} ${visible.length == 1 ? 'track' : 'tracks'}',
                      padding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: SpacingTokens.xs),
                    for (final e in visible)
                      SoneliTrackTile(
                        title: e.title,
                        subtitle: e.subtitle,
                        artworkUrl: e.artworkUrl,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                _favorited.contains(e.id)
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: _favorited.contains(e.id) ? scheme.primary : null,
                              ),
                              tooltip: 'Toggle favorite',
                              onPressed: () => _toggleFavorite(e),
                            ),
                            IconButton(
                              icon: const Icon(Icons.play_arrow_rounded),
                              tooltip: 'Play',
                              onPressed: () => _play(e),
                            ),
                          ],
                        ),
                        onTap: () => _play(e),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Tappable card that leads to the listening insights breakdown.
class _InsightsLink extends StatelessWidget {
  const _InsightsLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(RadiusTokens.xl),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(SpacingTokens.md + 2),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.insights_rounded, size: 18, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: SpacingTokens.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Insights',
                      style: TypographyTokens.labelMedium.copyWith(
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.82),
                      ),
                    ),
                    Text(
                      'View trends',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: (theme.textTheme.titleMedium ?? TypographyTokens.titleMedium).copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}
