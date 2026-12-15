
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../audio/audio_handler.dart';
import '../../data/favorites_store.dart';
import '../../data/listening_history.dart';
import '../../data/models.dart' as m;

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});
  @override State<FavoritesScreen> createState() => _FavoritesScreenState();
}
class _FavoritesScreenState extends State<FavoritesScreen> {
  List<ListeningHistoryEntry> _items = [];
  String _query = '';
  @override void initState(){ super.initState(); _load(); }
  Future<void> _load() async { final p = await SharedPreferences.getInstance(); if(!mounted) return; setState(()=>_items = FavoritesStore(p).load()); }
  Future<void> _remove(String id) async { final p = await SharedPreferences.getInstance(); final s=FavoritesStore(p); final e=_items.firstWhere((x)=>x.id==id); await s.toggle(e); await _load(); }
  @override Widget build(BuildContext context){
    final q=_query.toLowerCase().trim();
    final visible=_items.where((e)=>q.isEmpty||e.title.toLowerCase().contains(q)||e.subtitle.toLowerCase().contains(q)).toList();
    return Scaffold(appBar: AppBar(title: const Text('Favorites')), body: ListView(padding: const EdgeInsets.all(16), children:[
      TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText:'Search favorites'), onChanged:(v)=>setState(()=>_query=v)),
      const SizedBox(height:12),
      if (visible.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No favorites yet.')))
      else ...visible.map((e)=>ListTile(
        leading: e.artworkUrl!=null && e.artworkUrl!.isNotEmpty ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(e.artworkUrl!, width:48,height:48,fit:BoxFit.cover,errorBuilder:(c,er,st)=>const Icon(Icons.favorite))) : const Icon(Icons.favorite),
        title: Text(e.title, maxLines:1, overflow: TextOverflow.ellipsis),
        subtitle: Text(e.subtitle, maxLines:1, overflow: TextOverflow.ellipsis),
        onTap: () async { try { if(e.source=='local'){ await playerController.playLocalMediaId(e.id,e.title);} else { await playerController.playTrack(m.Track(id:e.id,title:e.title,artists:[m.Link(name:e.subtitle,id:'')],thumbs:e.artworkUrl!=null&&e.artworkUrl!.isNotEmpty?[m.Thumb(url:e.artworkUrl!,width:0,height:0)]:const [])); } } catch(_){ } },
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: ()=>_remove(e.id)),
      )),
    ]));
  }
}
