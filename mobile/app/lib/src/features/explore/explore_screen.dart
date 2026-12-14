import 'package:material_ui/material_ui.dart';

import '../../data/data_barrel.dart';
import '../../localization/labels.dart';
import '../home/home_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.loadGroups, this.loadMood});

  final Future<ApiResult<List<MoodGroupDto>>> Function()? loadGroups;
  final Future<ApiResult<MoodPage>> Function(String)? loadMood;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late Future<ApiResult<List<MoodGroupDto>>> groups = _load();

  Future<ApiResult<List<MoodGroupDto>>> _load() =>
      (widget.loadGroups?.call() ?? YtmApiClient.instance.moods())
          .timeout(const Duration(seconds: 15));

  void _retry() => setState(() { groups = _load(); });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'mobile-explore'))),
      body: FutureBuilder<ApiResult<List<MoodGroupDto>>>(
        future: groups,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data?.data;
          if (items == null) {
            return Center(child: FilledButton.icon(onPressed: _retry,
              icon: const Icon(Icons.refresh), label: Text(tr(context, 'ui-try-again'))));
          }
          final sections = <Widget>[];
          for (final group in items) {
            final moods = group.moods.where((m) => m.params.isNotEmpty && m.title.isNotEmpty);
            if (moods.isEmpty) continue;
            sections.add(Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (group.title.isNotEmpty) Semantics(header: true, child: Text(
                  group.title, style: Theme.of(context).textTheme.titleLarge)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final mood in moods) ActionChip(label: Text(mood.title),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => MoodScreen(title: mood.title, params: mood.params,
                        loadMood: widget.loadMood)))),
                ]),
              ]),
            ));
          }
          if (sections.isEmpty) {
            return Center(child: Text(tr(context, 'mobile-explore-empty')));
          }
          return ListView(padding: const EdgeInsets.all(16), children: sections);
        },
      ),
    );
  }
}
