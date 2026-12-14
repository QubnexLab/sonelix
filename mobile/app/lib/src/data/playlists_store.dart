
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'listening_history.dart';

class LocalPlaylist {
  final String id;
  final String name;
  final List<ListeningHistoryEntry> tracks;
  LocalPlaylist({required this.id, required this.name, required this.tracks});
  Map<String,dynamic> toJson()=>{'id':id,'name':name,'tracks':tracks.map((e)=>e.toJson()).toList()};
  static LocalPlaylist? fromJson(dynamic v){
    if(v is! Map) return null; final id=v['id']; final name=v['name'];
    if(id is! String || name is! String || name.trim().isEmpty) return null;
    final tracks=(v['tracks'] as List? ?? []).map(ListeningHistoryEntry.fromJson).whereType<ListeningHistoryEntry>().toList();
    return LocalPlaylist(id:id,name:name,tracks:tracks);
  }
}

class PlaylistsStore {
  static const key='sonelix_playlists_v1';
  final SharedPreferences prefs;
  PlaylistsStore(this.prefs);
  List<LocalPlaylist> load(){
    final raw=prefs.getString(key); if(raw==null||raw.isEmpty) return [];
    try { return (jsonDecode(raw) as List).map(LocalPlaylist.fromJson).whereType<LocalPlaylist>().toList(); } catch(_){ return []; }
  }
  Future<void> save(List<LocalPlaylist> items)=>prefs.setString(key,jsonEncode(items.map((e)=>e.toJson()).toList()));
  Future<void> create(String name) async {
    final items=load();
    items.insert(0, LocalPlaylist(id: DateTime.now().microsecondsSinceEpoch.toString(), name: name.trim(), tracks: []));
    await save(items);
  }
  Future<void> addTrack(String playlistId, ListeningHistoryEntry track) async {
    final items=load();
    final idx=items.indexWhere((p)=>p.id==playlistId); if(idx<0) return;
    final p=items[idx];
    if(p.tracks.any((t)=>t.id==track.id)) return;
    items[idx]=LocalPlaylist(id:p.id,name:p.name,tracks:[...p.tracks, track]);
    await save(items);
  }
  Future<void> remove(String playlistId) async { final items=load()..removeWhere((p)=>p.id==playlistId); await save(items); }
  Future<void> clear()=>prefs.remove(key);
  List<Map<String,dynamic>> exportJson()=>load().map((e)=>e.toJson()).toList();
  Future<void> importJson(List list) async { await save(list.map(LocalPlaylist.fromJson).whereType<LocalPlaylist>().toList()); }
}
