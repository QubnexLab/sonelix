import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/models.dart';
import '../theme/theme_barrel.dart';

/// Scroll by occurrence rather than by a mounted row: line heights can vary
/// with wrapping and text scale, and a seek can cross the entire song.
class SyncedLyricsLines extends StatefulWidget {
  const SyncedLyricsLines({super.key, required this.lines, required this.active,
    required this.expanded, required this.onLineTap});

  final List<LyricsLineDto> lines;
  final int active;
  final bool expanded;
  final ValueChanged<LyricsLineDto> onLineTap;

  @override
  State<SyncedLyricsLines> createState() => _SyncedLyricsLinesState();
}

class _SyncedLyricsLinesState extends State<SyncedLyricsLines> {
  final _scroll = ItemScrollController();

  @override
  void didUpdateWidget(SyncedLyricsLines oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.active;
    if (target == oldWidget.active || target < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.isAttached || widget.active != target) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(index: target, alignment: .4);
      } else {
        _scroll.scrollTo(index: target, alignment: .4,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ScrollablePositionedList.builder(
      initialScrollIndex: widget.active < 0 ? 0 : widget.active,
      initialAlignment: widget.active <= 0 ? 0 : .4,
      padding: const EdgeInsets.all(SpacingTokens.xl),
      itemScrollController: _scroll,
      itemCount: widget.lines.length,
      itemBuilder: (context, index) {
        final line = widget.lines[index];
        final selected = index == widget.active;
        return Semantics(selected: selected, button: true, child: InkWell(
          onTap: () => widget.onLineTap(line),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: SpacingTokens.sm),
            child: Text(line.text.trim().isEmpty ? '• • •' : line.text,
              style: TypographyTokens.bodyLarge.copyWith(height: 1.5,
                fontSize: widget.expanded ? 30 : 20, fontWeight: FontWeight.w700,
                color: selected ? colors.onSurface : colors.onSurfaceVariant))),
        ));
      },
    );
  }
}
