import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/listening_history.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';

/// Local listening insights computed entirely from on-device history stats.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  bool _loading = true;
  Map<String, dynamic> _stats = const {};
  List<ListeningHistoryEntry> _history = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = ListeningHistoryStore(prefs);
    if (!mounted) return;
    setState(() {
      _stats = store.loadStats();
      _history = store.load();
      _loading = false;
    });
  }

  String _fmtDuration(int ms) {
    final minutes = ms ~/ 60000;
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    return '${hours}h ${minutes % 60}m';
  }

  int get _totalPlays => ((_stats['totalPlays'] as num?) ?? 0).toInt();
  int get _totalDurationMs => ((_stats['totalDurationMs'] as num?) ?? 0).toInt();

  int get _activeDays {
    final byDay = _stats['byDay'];
    if (byDay is! Map) return 0;
    return byDay.values.where((v) => v is num && v > 0).length;
  }

  List<MapEntry<String, int>> get _topTracks {
    final byTrack = _stats['byTrack'];
    final counts = <String, int>{};
    if (byTrack is Map) {
      for (final entry in byTrack.entries) {
        final value = entry.value;
        if (entry.key is String && value is num) {
          counts[entry.key as String] = value.toInt();
        }
      }
    }
    if (counts.isEmpty) {
      for (final e in _history) {
        counts[e.id] = (counts[e.id] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(5).toList();
  }

  List<MapEntry<String, int>> get _topArtists {
    final counts = <String, int>{};
    final byTrack = _stats['byTrack'];
    final playsById = <String, int>{};
    if (byTrack is Map) {
      for (final entry in byTrack.entries) {
        final value = entry.value;
        if (entry.key is String && value is num) {
          playsById[entry.key as String] = value.toInt();
        }
      }
    }
    for (final e in _history) {
      final artist = e.subtitle.trim();
      if (artist.isEmpty) continue;
      counts[artist] = (counts[artist] ?? 0) + (playsById[e.id] ?? 1);
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(5).toList();
  }

  ListeningHistoryEntry? _entryFor(String id) {
    for (final e in _history) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasData = _history.isNotEmpty || _totalPlays > 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: _loading
          ? const SoneliLoadingState(label: 'Reading your listening stats…')
          : !hasData
              ? const SoneliEmptyState(
                  icon: Icons.insights_rounded,
                  title: 'No insights yet',
                  message:
                      'Play a few tracks and your listening trends will appear here.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.lg,
                    SpacingTokens.sm,
                    SpacingTokens.lg,
                    SpacingTokens.xxl,
                  ),
                  children: [
                    SoneliScreenTitle(
                      'Your listening',
                      subtitle: 'Private, on-device statistics',
                    ),
                    const SizedBox(height: SpacingTokens.lg),
                    Row(
                      spacing: SpacingTokens.sm,
                      children: [
                        Expanded(
                          child: SoneliStatCard(
                            label: 'Total plays',
                            value: '$_totalPlays',
                            icon: Icons.play_circle_outline_rounded,
                            highlight: true,
                          ),
                        ),
                        Expanded(
                          child: SoneliStatCard(
                            label: 'Listening time',
                            value: _fmtDuration(_totalDurationMs),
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
                            value: '${_history.length}',
                            icon: Icons.music_note_rounded,
                          ),
                        ),
                        Expanded(
                          child: SoneliStatCard(
                            label: 'Active days',
                            value: '$_activeDays',
                            icon: Icons.calendar_today_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: SpacingTokens.xl),
                    SoneliSectionHeader(
                      title: 'Last 14 days',
                      subtitle: 'Plays per day',
                      padding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: SpacingTokens.md),
                    _ActivityChart(
                      values: _playsByDay(14),
                    ),
                    if (_topTracks.isNotEmpty) ...[
                      const SizedBox(height: SpacingTokens.xl),
                      SoneliSectionHeader(
                        title: 'Top tracks',
                        subtitle: 'Most played on this device',
                        padding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: SpacingTokens.sm),
                      for (var i = 0; i < _topTracks.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: SpacingTokens.xs),
                          child: _rankedRow(
                            context,
                            rank: i + 1,
                            title: _entryFor(_topTracks[i].key)?.title ?? 'Track ${_topTracks[i].key}',
                            subtitle: _entryFor(_topTracks[i].key)?.subtitle,
                            artworkUrl: _entryFor(_topTracks[i].key)?.artworkUrl,
                            count: _topTracks[i].value,
                          ),
                        ),
                    ],
                    if (_topArtists.isNotEmpty) ...[
                      const SizedBox(height: SpacingTokens.lg),
                      SoneliSectionHeader(
                        title: 'Top artists',
                        subtitle: 'Artists you return to',
                        padding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: SpacingTokens.sm),
                      for (var i = 0; i < _topArtists.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: SpacingTokens.xs),
                          child: SoneliTrackTile(
                            title: _topArtists[i].key,
                            subtitle:
                                '${_topArtists[i].value} ${_topArtists[i].value == 1 ? 'play' : 'plays'}',
                            artworkIcon: Icons.person_rounded,
                            artworkSize: 44,
                            trailingText: '#${i + 1}',
                          ),
                        ),
                    ],
                    if (_topTracks.isEmpty && _topArtists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: SpacingTokens.lg),
                        child: Container(
                          padding: const EdgeInsets.all(SpacingTokens.lg),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(RadiusTokens.xl),
                          ),
                          child: Text(
                            'Keep listening — top tracks and artists will show up here.',
                            style: TypographyTokens.bodyMedium.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  Map<String, int> _playsByDay(int days) {
    final byDay = _stats['byDay'];
    final out = <String, int>{};
    final now = DateTime.now();
    for (var i = days - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: i))
          .toIso8601String()
          .substring(0, 10);
      final raw = byDay is Map ? byDay[d] : null;
      out[d] = raw is num ? raw.toInt() : 0;
    }
    return out;
  }

  Widget _rankedRow(
    BuildContext context, {
    required int rank,
    required String title,
    String? subtitle,
    String? artworkUrl,
    required int count,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return SoneliTrackTile(
      title: title,
      subtitle: subtitle,
      artworkUrl: artworkUrl,
      artworkSize: 44,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        child: Text(
          '$count',
          style: TypographyTokens.labelMedium.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      onTap: null,
    );
  }
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart({required this.values});

  final Map<String, int> values;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = values.entries.toList();
    final maxValue = entries.fold<int>(0, (m, e) => e.value > m ? e.value : m);
    return Container(
      height: 150,
      padding: const EdgeInsets.fromLTRB(
        SpacingTokens.md,
        SpacingTokens.md,
        SpacingTokens.md,
        SpacingTokens.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(RadiusTokens.xl),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 4,
        children: [
          for (final entry in entries)
            Expanded(
              child: Semantics(
                label: '${entry.key}: ${entry.value} plays',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          widthFactor: 1,
                          heightFactor: maxValue == 0
                              ? 0.04
                              : (entry.value / maxValue).clamp(0.04, 1.0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: entry.value == 0
                                  ? scheme.outlineVariant
                                  : scheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.key.substring(8),
                      style: TypographyTokens.labelSmall.copyWith(
                        fontSize: 9,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
