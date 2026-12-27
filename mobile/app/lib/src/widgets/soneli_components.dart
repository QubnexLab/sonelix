/// Shared visual building blocks used across Sonelix screens.
///
/// Every component reads colors from the active [ColorScheme] so palette,
/// AMOLED, accent, high-contrast and debug overrides reach all surfaces.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme_barrel.dart';

/// Rounded artwork with a tonal fallback when there is no image or it fails.
class SoneliArtwork extends StatelessWidget {
  const SoneliArtwork({
    super.key,
    this.url,
    this.radius = ArtworkTokens.card,
    this.circle = false,
    this.icon = Icons.music_note_rounded,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.semanticLabel,
  });

  final String? url;
  final double radius;
  final bool circle;
  final IconData icon;
  final BoxFit fit;
  final int? cacheWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderRadius =
        BorderRadius.circular(circle ? RadiusTokens.full : radius);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerHighest,
            scheme.surfaceContainerHigh,
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.hasBoundedWidth &&
                  constraints.hasBoundedHeight
              ? constraints.biggest.shortestSide
              : 48.0;
          return Center(
            child: Icon(
              icon,
              size: (side * 0.3).clamp(18.0, 56.0),
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          );
        },
      ),
    );
    final hasUrl = url != null && url!.isNotEmpty;
    final Widget image = hasUrl
        ? LayoutBuilder(
            builder: (context, constraints) {
              // Decode only what the layout can display. Lists, tiles and hero
              // art share one cached path instead of re-downloading full-size
              // images on every scroll or rebuild.
              final dpr = MediaQuery.of(context).devicePixelRatio;
              final basis = constraints.hasBoundedWidth
                  ? constraints.maxWidth
                  : 96.0;
              final decoded =
                  (basis * dpr).clamp(96.0, 1024.0).round();
              final targetWidth = cacheWidth ?? decoded;
              return CachedNetworkImage(
                imageUrl: url!,
                fit: fit,
                memCacheWidth: targetWidth,
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
                fadeInDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                fadeInCurve: Curves.easeOut,
              );
            },
          )
        : fallback;
    return ClipRRect(
      borderRadius: borderRadius,
      child: Semantics(
        image: true,
        label: semanticLabel,
        child: image,
      ),
    );
  }
}

/// Dense, tappable row for a song or history entry.
class SoneliTrackTile extends StatelessWidget {
  const SoneliTrackTile({
    super.key,
    required this.title,
    this.subtitle,
    this.caption,
    this.artworkUrl,
    this.artworkIcon = Icons.music_note_rounded,
    this.artworkSize = 52,
    this.trailingText,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final String title;
  final String? subtitle;
  final String? caption;
  final String? artworkUrl;
  final IconData artworkIcon;
  final double artworkSize;
  final String? trailingText;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Highlights the row as the currently playing item.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final background = active
        ? (highContrast
            ? scheme.primaryContainer
            : scheme.primaryContainer.withValues(alpha: 0.62))
        : Colors.transparent;
    final titleColor = active ? scheme.onPrimaryContainer : scheme.onSurface;
    final secondaryColor = active
        ? scheme.onPrimaryContainer.withValues(alpha: 0.82)
        : scheme.onSurfaceVariant;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(RadiusTokens.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SpacingTokens.sm,
            vertical: SpacingTokens.xs + 2,
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: artworkSize,
                child: SoneliArtwork(
                  url: artworkUrl,
                  radius: ArtworkTokens.tile,
                  icon: artworkIcon,
                  cacheWidth: 160,
                ),
              ),
              const SizedBox(width: SpacingTokens.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TypographyTokens.bodyMedium.copyWith(
                        color: titleColor,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TypographyTokens.bodySmall.copyWith(
                            color: secondaryColor,
                          ),
                        ),
                      ),
                    if (caption != null && caption!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          caption!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TypographyTokens.labelSmall.copyWith(
                            color: secondaryColor.withValues(alpha: 0.82),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailingText != null && trailingText!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: SpacingTokens.sm),
                  child: Text(
                    trailingText!,
                    style: TypographyTokens.labelSmall.copyWith(
                      color: secondaryColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Artwork card for media shelves and grids.
class SoneliArtworkCard extends StatelessWidget {
  const SoneliArtworkCard({
    super.key,
    required this.title,
    this.subtitle,
    this.artworkUrl,
    this.width,
    this.aspectRatio = 1,
    this.circle = false,
    this.icon = Icons.music_note_rounded,
    this.onTap,
    this.onLongPress,
    this.badge,
    this.titleStyle,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final String? artworkUrl;
  final double? width;
  final double aspectRatio;
  final bool circle;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? badge;
  final TextStyle? titleStyle;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    return SizedBox(
      width: width,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(RadiusTokens.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: circle ? 1 : aspectRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SoneliArtwork(
                      url: artworkUrl,
                      circle: circle,
                      radius: ArtworkTokens.card,
                      icon: icon,
                      cacheWidth: 360,
                      semanticLabel: semanticLabel,
                    ),
                    if (badge != null)
                      Positioned(left: SpacingTokens.sm, top: SpacingTokens.sm, child: badge!),
                  ],
                ),
              ),
              const SizedBox(height: SpacingTokens.sm),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle ??
                    TypographyTokens.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
              ),
              if (hasSubtitle)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TypographyTokens.labelSmall.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section heading with optional strapline and trailing action.
class SoneliSectionHeader extends StatelessWidget {
  const SoneliSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.actionTooltip,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final String? actionTooltip;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final headingStyle = (theme.textTheme.titleLarge ?? TypographyTokens.titleLarge)
        .copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4, color: scheme.onSurface);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: headingStyle,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TypographyTokens.bodySmall.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onAction != null && actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          if (onAction != null && actionLabel == null && actionIcon != null)
            IconButton(
              onPressed: onAction,
              icon: Icon(actionIcon),
              tooltip: actionTooltip,
            ),
        ],
      ),
    );
  }
}

/// Compact statistic tile used by listening insights.
class SoneliStatCard extends StatelessWidget {
  const SoneliStatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.highlight = false,
  });

  final String label;
  final String value;
  final IconData? icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = highlight ? scheme.primaryContainer : scheme.surfaceContainerHigh;
    final foreground = highlight ? scheme.onPrimaryContainer : scheme.onSurface;
    final secondary = highlight
        ? scheme.onPrimaryContainer.withValues(alpha: 0.82)
        : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(SpacingTokens.md + 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(RadiusTokens.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: foreground.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: foreground),
            ),
            const SizedBox(height: SpacingTokens.sm),
          ],
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: (theme.textTheme.headlineSmall ?? TypographyTokens.headlineSmall).copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: foreground,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TypographyTokens.labelMedium.copyWith(color: secondary),
          ),
        ],
      ),
    );
  }
}

/// Friendly empty state with an icon, explanation and optional action.
class SoneliEmptyState extends StatelessWidget {
  const SoneliEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      // Scrollable so empty states never overflow tight panels or large text.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SpacingTokens.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 38, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: SpacingTokens.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: (theme.textTheme.titleMedium ?? TypographyTokens.titleMedium)
                    .copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TypographyTokens.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              if (onAction != null && actionLabel != null) ...[
                const SizedBox(height: SpacingTokens.lg),
                FilledButton.tonalIcon(
                  onPressed: onAction,
                  icon: Icon(actionIcon ?? Icons.add_rounded, size: 20),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Error state with a retry action. Uses a [FilledButton] so it stays the
/// single primary recovery action on the screen.
class SoneliErrorState extends StatelessWidget {
  const SoneliErrorState({
    super.key,
    required this.title,
    this.message,
    required this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String title;
  final String? message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SpacingTokens.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.error_outline_rounded, size: 38, color: scheme.onErrorContainer),
              ),
              const SizedBox(height: SpacingTokens.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: (theme.textTheme.titleMedium ?? TypographyTokens.titleMedium)
                    .copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TypographyTokens.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: SpacingTokens.lg),
              FilledButton(
                onPressed: onRetry,
                child: Text(retryLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered progress indicator with an optional caption.
class SoneliLoadingState extends StatelessWidget {
  const SoneliLoadingState({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SpacingTokens.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 30,
              child: CircularProgressIndicator(strokeWidth: 3, color: scheme.primary),
            ),
            if (label != null && label!.isNotEmpty) ...[
              const SizedBox(height: SpacingTokens.md),
              Text(
                label!,
                textAlign: TextAlign.center,
                style: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tonal placeholder block for loading skeletons.
///
/// The shimmer is subtle and is disabled for reduce motion, high contrast and
/// an explicit [shimmer] false, so it never becomes a motion or GPU problem.
class SoneliSkeleton extends StatefulWidget {
  const SoneliSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius = RadiusTokens.lg,
    this.circle = false,
    this.shimmer = true,
  });

  final double? width;
  final double? height;
  final double radius;
  final bool circle;
  final bool shimmer;

  @override
  State<SoneliSkeleton> createState() => _SoneliSkeletonState();
}

class _SoneliSkeletonState extends State<SoneliSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool _shouldAnimate(BuildContext context) =>
      widget.shimmer &&
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.highContrastOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shouldAnimate(context) && !_shimmer.isAnimating) {
      _shimmer.repeat();
    } else if (!_shouldAnimate(context) && _shimmer.isAnimating) {
      _shimmer.stop();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderRadius = widget.circle
        ? BorderRadius.circular(RadiusTokens.full)
        : BorderRadius.circular(widget.radius);
    final base = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
      ),
    );
    final animated = _shouldAnimate(context);
    if (!animated) return base;
    return ClipRRect(
      borderRadius: borderRadius,
      child: AnimatedBuilder(
        key: const ValueKey('soneli-skeleton-shimmer'),
        animation: _shimmer,
        builder: (context, _) {
          final slide = -1.5 + _shimmer.value * 3;
          return Stack(
            fit: StackFit.passthrough,
            children: [
              base,
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(slide - 0.6, -0.4),
                        end: Alignment(slide + 0.6, 0.4),
                        colors: [
                          scheme.onSurface.withValues(alpha: 0.0),
                          scheme.onSurface.withValues(alpha: 0.07),
                          scheme.onSurface.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Large screen title used by top-level destinations.
class SoneliScreenTitle extends StatelessWidget {
  const SoneliScreenTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (theme.textTheme.headlineLarge ?? TypographyTokens.headlineLarge).copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.0,
              color: scheme.onSurface,
            ),
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Real palette preview card used in appearance settings.
///
/// Shows the palette's own primary/secondary/tertiary swatches and surface
/// tones so users pick from an accurate preview instead of a color name.
class SoneliThemePreviewCard extends StatelessWidget {
  const SoneliThemePreviewCard({
    super.key,
    required this.palette,
    required this.label,
    required this.selected,
    required this.brightness,
    required this.onTap,
  });

  final ThemePalette palette;
  final String label;
  final bool selected;
  final Brightness brightness;
  final VoidCallback onTap;

  static const double cardWidth = 112;
  static const double cardHeight = 118;

  /// Card height for the active text scale so two label lines never overflow.
  static double heightFor(TextScaler scaler) {
    final extra = (scaler.scale(14) - 14) * 2.4;
    return cardHeight + extra.clamp(0, 96).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = brightness == Brightness.dark
        ? palette.darkScheme()
        : palette.lightScheme();
    return Semantics(
      button: true,
      selected: selected,
      label: 'Theme ${palette.name}',
      onTap: onTap,
      // Announce the palette once instead of repeating the visible label.
      excludeSemantics: true,
      child: InkWell(
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(RadiusTokens.md),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: cardWidth,
          height: cardHeight,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(RadiusTokens.md),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                _swatch(scheme.primary),
                const SizedBox(width: 6),
                _swatch(scheme.secondary),
                const SizedBox(width: 6),
                _swatch(scheme.tertiary),
                const Spacer(),
                if (selected) Icon(Icons.check_circle, size: 18, color: scheme.primary),
              ]),
              const Spacer(),
              Container(
                height: 8,
                width: 72,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 6,
                width: 48,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TypographyTokens.labelSmall.copyWith(
                    color: scheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _swatch(Color color) => Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );

/// Titled settings group with a tonal container background.
class SoneliSettingsGroup extends StatelessWidget {
  const SoneliSettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: SpacingTokens.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: SpacingTokens.sm),
          // Material (not DecoratedBox) so ListTiles inside the group can paint
          // their ink splashes on top of the tonal background.
          Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(RadiusTokens.xl),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
