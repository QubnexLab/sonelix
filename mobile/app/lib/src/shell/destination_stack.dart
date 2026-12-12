import 'package:material_ui/material_ui.dart';

/// Each tab keeps its own routes and scroll positions after its first visit.
class DestinationStack extends StatefulWidget {
  const DestinationStack({super.key, required this.index,
    required this.count, required this.buildRoot});
  final int index;
  final int count;
  final Widget Function(int) buildRoot;

  @override
  State<DestinationStack> createState() => _DestinationStackState();
}

class _DestinationStackState extends State<DestinationStack> {
  final _navigators = <int, GlobalKey<NavigatorState>>{};

  @override
  Widget build(BuildContext context) {
    _navigators.putIfAbsent(widget.index, () => GlobalKey<NavigatorState>());
    return IndexedStack(index: widget.index, children: [
      for (var i = 0; i < widget.count; i++) _tab(i),
    ]);
  }

  Widget _tab(int index) {
    final key = _navigators[index];
    if (key == null) return const SizedBox.shrink();
    final active = index == widget.index;
    return TickerMode(enabled: active, child: NavigatorPopHandler<Object?>(
      enabled: active,
      onPopWithResult: (result) {
        if (active && key.currentState!.canPop()) key.currentState!.pop(result);
      },
      child: HeroControllerScope.none(child: Navigator(key: key,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => widget.buildRoot(index)))),
    ));
  }
}
