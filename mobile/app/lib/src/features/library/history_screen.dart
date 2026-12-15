
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/listening_history.dart';
import '../../data/favorites_store.dart';
import '../../data/models.dart' as m;
import '../../audio/audio_handler.dart';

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

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = ListeningHistoryStore(prefs);
    if (!mounted) return;
    setState(() { _items = store.load(); _stats = store.loadStats(); _loading = false; });
  }

  bool _matchesFilter(ListeningHistoryEntry e) {
    final now = DateTime.now();
    final dt = DateTime.fromMillisecondsSinceEpoch(e.playedAtMs);
    if (_filter == 'today') return dt.year==now.year && dt.month==now.month && dt.day==now.day;
    if (_filter == 'week') return now.difference(dt).inDays < 7;
    if (_filter == 'month') return now.difference(dt).inDays < 30;
    return true;
  }

  List<ListeningHistoryEntry> get _visible {
    final q = _query.trim().toLowerCase();
    return _items.where(_matchesFilter).where((e) => q.isEmpty || e.title.toLowerCase().contains(q) || e.subtitle.toLowerCase().contains(q)).toList();
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Clear listening history?'),
      content: const Text('This removes local history and listening stats from this device.'),
      actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Cancel')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text('Clear'))],
    ));
    if (ok != true) return;
    final prefs = await SharedPreferences.getInstance();
    await ListeningHistoryStore(prefs).clear();
    await _load();
  }

  Future<void> _export() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = ListeningHistoryStore(prefs).exportJson();
    // Show JSON in a dialog for copy/save; keeps data local/private.
    if (!mounted) return;
    final text = const JsonEncoder.withIndent('  ').convert(payload);
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Backup (JSON)'),
      content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: SelectableText(text))),
      actions: [TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Restore backup JSON'),
      content: TextField(controller: controller, maxLines: 8, decoration: const InputDecoration(hintText: 'Paste backup JSON here')),
      actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Cancel')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text('Restore'))],
    ));
    if (ok != true) return;
    try {
      final decoded = jsonDecode(controller.text);
      if (decoded is! Map<String,dynamic>) throw const FormatException('Invalid backup');
      final prefs = await SharedPreferences.getInstance();
      final success = await ListeningHistoryStore(prefs).importJson(decoded);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success ? 'Backup restored' : 'Invalid backup')));
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invalid backup JSON')));
    }
  }

  String _fmtDurationMs(int ms) {
    final m = (ms/60000).floor();
    if (m < 60) return '${m}m';
    final h = (m/60).floor();
    return '${h}h ${m%60}m';
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final totalPlays = ((_stats['totalPlays'] as num?) ?? 0).toInt();
    final totalDur = ((_stats['totalDurationMs'] as num?) ?? 0).toInt();
    return Scaffold(
      appBar: AppBar(title: const Text('History'), actions: [
        IconButton(icon: const Icon(Icons.file_upload_outlined), tooltip: 'Export backup', onPressed: _export),
        IconButton(icon: const Icon(Icons.file_download_outlined), tooltip: 'Restore backup', onPressed: _import),
        IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Clear history', onPressed: _clear),
      ]),
      body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            _statCard('Plays', '$totalPlays'),
            _statCard('Listening time', _fmtDurationMs(totalDur)),
            _statCard('Tracks', '${_items.length}'),
          ]),
          const SizedBox(height: 12),
          TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search history'), onChanged: (v)=>setState(()=>_query=v)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final f in const ['all','today','week','month'])
              ChoiceChip(label: Text(f=='all'?'All':f=='today'?'Today':f=='week'?'7 days':'30 days'), selected: _filter==f, onSelected: (_)=>setState(()=>_filter=f)),
          ]),
          const SizedBox(height: 12),
          if (visible.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No listening history yet.')))
          else ...visible.map((e) => ListTile(
            leading: e.artworkUrl != null && e.artworkUrl!.isNotEmpty ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(e.artworkUrl!, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (c,err,st)=>const Icon(Icons.music_note))) : const Icon(Icons.music_note),
            title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(e.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Wrap(spacing: 0, children: [
              IconButton(icon: const Icon(Icons.favorite_border), tooltip: 'Toggle favorite', onPressed: () async { final messenger = ScaffoldMessenger.of(context); final p=await SharedPreferences.getInstance(); await FavoritesStore(p).toggle(e); messenger.showSnackBar(const SnackBar(content: Text('Favorites updated'))); }),
              IconButton(icon: const Icon(Icons.play_arrow), onPressed: () async {
                try {
                  if (e.source == 'local') {
                    await playerController.playLocalMediaId(e.id, e.title);
                  } else {
                    await playerController.playTrack(m.Track(id: e.id, title: e.title, artists: [m.Link(name: e.subtitle, id: '')], thumbs: e.artworkUrl != null && e.artworkUrl!.isNotEmpty ? [m.Thumb(url: e.artworkUrl!, width: 0, height: 0)] : const []));
                  }
                } catch (_) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not play this item')));
                }
              }),
            ]),
          )),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)), Text(label)]),
    );
  }
}
