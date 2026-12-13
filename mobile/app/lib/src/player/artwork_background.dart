import 'package:material_ui/material_ui.dart';

/// Translates a cached wash, independently of the transport or lyric widgets.
class AdaptiveArtworkBackground extends StatefulWidget {
  const AdaptiveArtworkBackground({super.key, required this.accent,
    required this.moving, required this.child});
  final Color accent;
  final bool moving;
  final Widget child;

  @override
  State<AdaptiveArtworkBackground> createState() => _AdaptiveArtworkBackgroundState();
}

class _AdaptiveArtworkBackgroundState extends State<AdaptiveArtworkBackground>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(AdaptiveArtworkBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moving != widget.moving) _syncMotion();
  }

  void _syncMotion() {
    final run = widget.moving && TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) && !MediaQuery.highContrastOf(context);
    if (run && !_motion.isAnimating) _motion.repeat(reverse: true);
    if (!run && _motion.isAnimating) _motion.stop();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.scaffoldBackgroundColor;
    if (MediaQuery.highContrastOf(context)) {
      return ColoredBox(color: base, child: widget.child);
    }
    final tint = Color.lerp(base, widget.accent, theme.brightness == Brightness.dark ? .36 : .22)!;
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: base),
      Positioned.fill(left: -24, right: -24, top: -24, bottom: -24,
        child: AnimatedBuilder(animation: _motion,
          builder: (_, wash) => Transform.translate(offset:
            Offset((_motion.value - .5) * 36, (.5 - _motion.value) * 24), child: wash),
          child: RepaintBoundary(child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 800),
            decoration: BoxDecoration(gradient: RadialGradient(
              center: const Alignment(-.55, -.65), radius: 1.45,
              colors: [tint, Color.lerp(base, tint, .48)!, base],
            )),
          )),
        )),
      widget.child,
    ]);
  }
}
