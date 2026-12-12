import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'theme_controller.dart';

/// Floating controls share one clipped material; artwork and lists stay opaque.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.radius = 24});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final solid = !ThemeController.instance.translucent || media.highContrast || media.disableAnimations ||
        media.accessibleNavigation;
    final corners = BorderRadius.circular(radius);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: solid ? 1 : .88),
        borderRadius: corners,
        border: Border.all(color: theme.colorScheme.onSurface.withValues(alpha: .12)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: corners, boxShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: .09),
            blurRadius: 12, offset: const Offset(0, 3)),
      ]),
      child: ClipRRect(borderRadius: corners, child: solid ? panel :
          BackdropFilter(filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10), child: panel)),
    );
  }
}
