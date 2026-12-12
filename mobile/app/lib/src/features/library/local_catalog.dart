import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/media_item.dart';

/// References to files the listener picked, never copies of the audio itself.
class LocalCatalog {
  LocalCatalog._(this._preferences);
  static const _key = 'local_music_v1';
  final SharedPreferences _preferences;
  final _items = <String, MediaItem>{};
  final _favorites = <String>{};
  List<MediaItem> get items => _items.values.toList();
  bool favorite(String id) => _favorites.contains(id);

  static Future<LocalCatalog> open() async {
    final catalog = LocalCatalog._(await SharedPreferences.getInstance());
    for (final row in catalog._preferences.getStringList(_key) ?? const <String>[]) {
      try {
        final data = jsonDecode(row);
        if (data is! Map || data['uri'] is! String || data['name'] is! String) continue;
        final uri = Uri.parse(data['uri'] as String);
        if (uri.scheme != 'content' && uri.scheme != 'file') continue;
        final item = MediaItem(id: uri.toString(), title: data['name'] as String, localFile: uri);
        catalog._items[item.id] = item;
        if (data['favorite'] == true) catalog._favorites.add(item.id);
      } on FormatException {
        continue;
      }
    }
    return catalog;
  }

  Future<void> add(List<MediaItem> files) async {
    for (final file in files) {
      if (file.localFile != null) _items[file.id] = file;
    }
    await _save();
  }

  Future<void> toggleFavorite(String id) async {
    if (!_items.containsKey(id)) return;
    if (!_favorites.remove(id)) _favorites.add(id);
    await _save();
  }

  Future<void> remove(String id) async {
    _items.remove(id);
    _favorites.remove(id);
    await _save();
  }

  Future<void> _save() async {
    final saved = await _preferences.setStringList(_key, [
      for (final item in _items.values)
        jsonEncode({'uri': item.id, 'name': item.title, 'favorite': favorite(item.id)}),
    ]);
    if (!saved) throw StateError('Catalog write failed');
  }
}
