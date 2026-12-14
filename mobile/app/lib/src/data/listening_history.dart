
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ListeningHistoryEntry {
  final String id;
  final String title;
  final String subtitle;
  final String? artworkUrl;
  final String source; // local|remote
  final int playedAtMs;
  ListeningHistoryEntry({required this.id, required this.title, required this.subtitle, this.artworkUrl, required this.source, required this.playedAtMs});

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'subtitle': subtitle, 'artworkUrl': artworkUrl, 'source': source, 'playedAtMs': playedAtMs,
  };
  static ListeningHistoryEntry? fromJson(dynamic v) {
    if (v is! Map) return null;
    final id = v['id'];
    final title = v['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    return ListeningHistoryEntry(
      id: id,
      title: title,
      subtitle: (v['subtitle'] as String?) ?? '',
      artworkUrl: v['artworkUrl'] as String?,
      source: (v['source'] as String?) ?? 'remote',
      playedAtMs: (v['playedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class ListeningHistoryStore {
  static const key = 'sonelix_listening_history_v1';
  static const maxItems = 200;
  final SharedPreferences prefs;
  ListeningHistoryStore(this.prefs);

  List<ListeningHistoryEntry> load() {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List);
      return list.map(ListeningHistoryEntry.fromJson).whereType<ListeningHistoryEntry>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> record(ListeningHistoryEntry entry) async {
    final items = load();
    items.removeWhere((e) => e.id == entry.id);
    items.insert(0, entry);
    if (items.length > maxItems) items.removeRange(maxItems, items.length);
    await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<void> clear() => prefs.remove(key);
}
