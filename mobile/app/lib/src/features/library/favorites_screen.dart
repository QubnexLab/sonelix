import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/audio_handler.dart';
import '../../data/favorites_store.dart';
import '../../data/listening_history.dart';
import '../../localization/labels.dart';
import '../../data/models.dart' as m;
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<ListeningHistoryEntry> _items = [];
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _items = FavoritesStore(p).load();
      _loading = false;
    });
  }

  Future<void> _remove(String id) async {
    final p = await SharedPreferences.getInstance();
    final s = FavoritesStore(p);
    final e = _items.firstWhere((x) => x.id == id);
    await s.toggle(e);
    await _load();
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
          SnackBar(content: Text(tr(context, 'mobile-playback-failed'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _query.toLowerCase().trim();
    final visible = _items
        .where((e) =>
            q.isEmpty ||
            e.title.toLowerCase().contains(q) ||
            e.subtitle.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Favorites'),
        actions: [
          if (_items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: SpacingTokens.md),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(RadiusTokens.full),
                  ),
                  child: Text(
                    '${_items.length}',
                    style: TypographyTokens.labelMedium.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const SoneliLoadingState(label: 'Loading favorites…')
          : _items.isEmpty
              ? const SoneliEmptyState(
                  icon: Icons.favorite_border_rounded,
                  title: 'No favorites yet',
                  message:
                      'Tap the heart on a track in History or Now Playing to save it here.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.lg,
                    SpacingTokens.sm,
                    SpacingTokens.lg,
                    SpacingTokens.xxl,
                  ),
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Search favorites',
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
                    const SizedBox(height: SpacingTokens.lg),
                    if (visible.isEmpty)
                      const SoneliEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching favorites',
                        message: 'Try a different search.',
                      )
                    else
                      for (final e in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: SpacingTokens.xs),
                          child: SoneliTrackTile(
                            title: e.title,
                            subtitle: e.subtitle,
                            artworkUrl: e.artworkUrl,
                            artworkIcon: Icons.favorite_rounded,
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              tooltip: 'Remove favorite',
                              onPressed: () => _remove(e.id),
                            ),
                            onTap: () => _play(e),
                          ),
                        ),
                  ],
                ),
    );
  }
}
