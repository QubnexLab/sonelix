
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../audio/audio_handler.dart';
import '../../data/listening_history.dart';
import '../../data/models.dart' as m;
import '../../data/playlists_store.dart';

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key});
  @override State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}
class _PlaylistsScreenState extends State<PlaylistsScreen> {
  List<LocalPlaylist> _items = [];
  @override void initState(){ super.initState(); _load(); }
  Future<void> _load() async { final p=await SharedPreferences.getInstance(); if(!mounted) return; setState(()=>_items=PlaylistsStore(p).load()); }
  Future<void> _create() async { final name = await _ask('New playlist'); if(name==null||name.trim().isEmpty) return; final p=await SharedPreferences.getInstance(); await PlaylistsStore(p).create(name); await _load(); }
  Future<void> _rename(LocalPlaylist pl) async { final name = await _ask('Rename playlist', initial: pl.name); if(name==null||name.trim().isEmpty) return; final p=await SharedPreferences.getInstance(); final s=PlaylistsStore(p); final items=s.load(); final i=items.indexWhere((x)=>x.id==pl.id); if(i<0) return; items[i]=LocalPlaylist(id:pl.id,name:name.trim(),tracks:pl.tracks); await s.save(items); await _load(); }
  Future<void> _delete(LocalPlaylist pl) async { final p=await SharedPreferences.getInstance(); await PlaylistsStore(p).remove(pl.id); await _load(); }
  Future<String?> _ask(String title,{String initial=''}) async { final c=TextEditingController(text:initial); return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Save'))])); }
  @override Widget build(BuildContext context){
    return Scaffold(appBar: AppBar(title: const Text('Playlists'), actions:[IconButton(icon: const Icon(Icons.add), onPressed:_create, tooltip:'Create playlist')]), body: ListView(padding: const EdgeInsets.all(16), children:[
      if(_items.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No playlists yet.')))
      else ..._items.map((pl)=>ListTile(
        leading: const Icon(Icons.queue_music),
        title: Text(pl.name),
        subtitle: Text('${pl.tracks.length} tracks'),
        onTap: ()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>PlaylistDetailScreen(playlistId: pl.id))).then((_)=>_load()),
        trailing: PopupMenuButton<String>(onSelected:(v) async { if(v=='rename') await _rename(pl); if(v=='delete') await _delete(pl); }, itemBuilder:(_)=>const [PopupMenuItem(value:'rename',child:Text('Rename')), PopupMenuItem(value:'delete',child:Text('Delete'))]),
      )),
    ]));
  }
}

class PlaylistDetailScreen extends StatefulWidget {
  final String playlistId;
  const PlaylistDetailScreen({super.key, required this.playlistId});
  @override State<PlaylistDetailScreen> createState()=>_PlaylistDetailScreenState();
}
class _PlaylistDetailScreenState extends State<PlaylistDetailScreen>{
  LocalPlaylist? _pl;
  @override void initState(){ super.initState(); _load(); }
  Future<void> _load() async { final p=await SharedPreferences.getInstance(); final items=PlaylistsStore(p).load(); if(!mounted) return; setState(()=>_pl = items.where((x)=>x.id==widget.playlistId).cast<LocalPlaylist?>().firstWhere((x)=>true, orElse: ()=>null)); }
  Future<void> _removeTrack(String trackId) async { final p=await SharedPreferences.getInstance(); final s=PlaylistsStore(p); final items=s.load(); final i=items.indexWhere((x)=>x.id==widget.playlistId); if(i<0) return; final pl=items[i]; items[i]=LocalPlaylist(id:pl.id,name:pl.name,tracks:pl.tracks.where((t)=>t.id!=trackId).toList()); await s.save(items); await _load(); }
  Future<void> _addFromHistory() async {
    final p=await SharedPreferences.getInstance();
    final history = ListeningHistoryStore(p).load().take(30).toList();
    if(!mounted) return;
    final selected = await showModalBottomSheet<ListeningHistoryEntry>(context: context, builder: (ctx)=>ListView(children:[
      const ListTile(title: Text('Add from recent history')),
      ...history.map((e)=>ListTile(title: Text(e.title, maxLines:1, overflow: TextOverflow.ellipsis), subtitle: Text(e.subtitle, maxLines:1, overflow: TextOverflow.ellipsis), onTap: ()=>Navigator.pop(ctx,e)))
    ]));
    if(selected==null) return;
    await PlaylistsStore(p).addTrack(widget.playlistId, selected); await _load();
  }
  @override Widget build(BuildContext context){
    final pl=_pl;
    return Scaffold(appBar: AppBar(title: Text(pl?.name ?? 'Playlist'), actions:[IconButton(icon: const Icon(Icons.add), tooltip:'Add from history', onPressed:_addFromHistory)]), body: pl==null ? const Center(child: Text('Playlist not found')) : ListView(children:[
      for(final e in pl.tracks) ListTile(
        leading: e.artworkUrl!=null && e.artworkUrl!.isNotEmpty ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(e.artworkUrl!, width:48,height:48,fit:BoxFit.cover,errorBuilder:(c,er,st)=>const Icon(Icons.music_note))) : const Icon(Icons.music_note),
        title: Text(e.title, maxLines:1, overflow: TextOverflow.ellipsis),
        subtitle: Text(e.subtitle, maxLines:1, overflow: TextOverflow.ellipsis),
        onTap: () async { try { if(e.source=='local'){ await playerController.playLocalMediaId(e.id,e.title);} else { await playerController.playTrack(m.Track(id:e.id,title:e.title,artists:[m.Link(name:e.subtitle,id:'')],thumbs:e.artworkUrl!=null&&e.artworkUrl!.isNotEmpty?[m.Thumb(url:e.artworkUrl!,width:0,height:0)]:const [])); } } catch(_){ } },
        trailing: IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: ()=>_removeTrack(e.id)),
      )
    ]));
  }
}
