
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'listening_history.dart';

class FavoritesStore {
  static const key = 'sonelix_favorites_v1';
  final SharedPreferences prefs;
  FavoritesStore(this.prefs);

  List<ListeningHistoryEntry> load() {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try { return (jsonDecode(raw) as List).map(ListeningHistoryEntry.fromJson).whereType<ListeningHistoryEntry>().toList(); }
    catch (_) { return []; }
  }

  Future<void> toggle(ListeningHistoryEntry entry) async {
    final items = load();
    final exists = items.any((e) => e.id == entry.id);
    items.removeWhere((e) => e.id == entry.id);
    if (!exists) items.insert(0, entry);
    await prefs.setString(key, jsonEncode(items.map((e)=>e.toJson()).toList()));
  }

  bool contains(String id) => load().any((e) => e.id == id);
  Future<void> clear() => prefs.remove(key);
  List<Map<String,dynamic>> exportJson() => load().map((e)=>e.toJson()).toList();
  Future<void> importJson(List list) async {
    final items = list.map(ListeningHistoryEntry.fromJson).whereType<ListeningHistoryEntry>().toList();
    await prefs.setString(key, jsonEncode(items.map((e)=>e.toJson()).toList()));
  }
}
