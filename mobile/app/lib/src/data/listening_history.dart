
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
  static const statsKey = 'sonelix_listening_stats_v1';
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
    await _recordPlayEvent(entry);
  }

  Future<void> _recordPlayEvent(ListeningHistoryEntry entry) async {
    final stats = loadStats();
    final day = DateTime.fromMillisecondsSinceEpoch(entry.playedAtMs).toIso8601String().substring(0, 10);
    stats['totalPlays'] = ((stats['totalPlays'] as num?) ?? 0).toInt() + 1;
    final byDay = (stats['byDay'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    byDay[day] = ((byDay[day] as num?) ?? 0).toInt() + 1;
    final keys = byDay.keys.toList()..sort();
    while (keys.length > 120) { byDay.remove(keys.removeAt(0)); }
    stats['byDay'] = byDay;
    final byTrack = (stats['byTrack'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    byTrack[entry.id] = ((byTrack[entry.id] as num?) ?? 0).toInt() + 1;
    if (byTrack.length > 500) {
      final sorted = byTrack.entries.toList()..sort((a,b)=>((a.value as num).toInt()).compareTo((b.value as num).toInt()));
      for (final e in sorted.take(byTrack.length - 500)) { byTrack.remove(e.key); }
    }
    stats['byTrack'] = byTrack;
    await prefs.setString(statsKey, jsonEncode(stats));
  }

  Future<void> addListeningDurationMs(int deltaMs, {DateTime? at}) async {
    if (deltaMs <= 0) return;
    final stats = loadStats();
    final when = at ?? DateTime.now();
    final day = when.toIso8601String().substring(0, 10);
    stats['totalDurationMs'] = ((stats['totalDurationMs'] as num?) ?? 0).toInt() + deltaMs;
    final durByDay = (stats['durationByDay'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    durByDay[day] = ((durByDay[day] as num?) ?? 0).toInt() + deltaMs;
    final keys = durByDay.keys.toList()..sort();
    while (keys.length > 120) { durByDay.remove(keys.removeAt(0)); }
    stats['durationByDay'] = durByDay;
    await prefs.setString(statsKey, jsonEncode(stats));
  }

  Map<String, int> playsByDay({int days = 30}) {
    final stats = loadStats();
    final byDay = (stats['byDay'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    final now = DateTime.now();
    final out = <String,int>{};
    for (int i = days - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i)).toIso8601String().substring(0,10);
      out[d] = ((byDay[d] as num?) ?? 0).toInt();
    }
    return out;
  }

  Map<String, int> durationByDay({int days = 30}) {
    final stats = loadStats();
    final byDay = (stats['durationByDay'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
    final now = DateTime.now();
    final out = <String,int>{};
    for (int i = days - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i)).toIso8601String().substring(0,10);
      out[d] = ((byDay[d] as num?) ?? 0).toInt();
    }
    return out;
  }

  Map<String, dynamic> loadStats() {
    final raw = prefs.getString(statsKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try { return (jsonDecode(raw) as Map).cast<String, dynamic>(); } catch (_) { return <String, dynamic>{}; }
  }

  Future<void> clear() async {
    await prefs.remove(key);
    await prefs.remove(statsKey);
  }

  Map<String, dynamic> exportJson() => {
    'version': 1,
    'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
    'history': load().map((e) => e.toJson()).toList(),
    'stats': loadStats(),
  };

  Future<bool> importJson(Map<String, dynamic> payload) async {
    try {
      final history = (payload['history'] as List?) ?? [];
      final items = history.map(ListeningHistoryEntry.fromJson).whereType<ListeningHistoryEntry>().take(maxItems).toList();
      await prefs.setString(key, jsonEncode(items.map((e)=>e.toJson()).toList()));
      final stats = payload['stats'];
      if (stats is Map) await prefs.setString(statsKey, jsonEncode(Map<String, dynamic>.from(stats)));
      return true;
    } catch (_) {
      return false;
    }
  }
}
