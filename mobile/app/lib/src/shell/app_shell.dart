/// Responsive app shell with NavigationBar (phone) and NavigationRail (tablet/desktop).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/audio_handler.dart';
import '../theme/theme_barrel.dart';
import 'settings_sheet.dart';

/// Destinations for the main navigation.
enum AppDestination {
  home(0, 'Home', Icons.home_outlined, Icons.home),
  search(1, 'Search', Icons.search_outlined, Icons.search),
  library(2, 'Library', Icons.queue_music_outlined, Icons.queue_music);

  const AppDestination(this.destinationIndex, this.label, this.icon, this.selectedIcon);

  final int destinationIndex;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  static AppDestination fromIndex(int index) {
    return AppDestination.values.firstWhere(
      (d) => d.destinationIndex == index,
      orElse: () => AppDestination.home,
    );
  }
}

/// Responsive app shell that adapts between phone (NavigationBar) and
/// tablet/desktop (NavigationRail) layouts.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.child,
    required this.currentDestination,
    required this.onDestinationSelected,
    this.miniPlayer,
    this.floatingActionButton,
  });

  /// The current screen content.
  final Widget child;

  /// Currently selected destination.
  final AppDestination currentDestination;

  /// Callback when destination changes.
  final ValueChanged<AppDestination> onDestinationSelected;

  /// Optional mini player widget to show at the bottom.
  final Widget? miniPlayer;

  /// Optional floating action button.
  final Widget? floatingActionButton;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with TickerProviderStateMixin {
  late final AnimationController _miniPlayerController;
  late final Animation<double> _miniPlayerAnimation;
  bool _showMiniPlayer = false;
  StreamSubscription<PlayerState>? _playerSubscription;

  @override
  void initState() {
    super.initState();
    _miniPlayerController = AnimationController(
      duration: DurationTokens.medium,
      vsync: this,
    );
    _miniPlayerAnimation = CurvedAnimation(
      parent: _miniPlayerController,
      curve: Curves.easeInOut,
    );
    // Visibility follows real playback state, not whether a widget was passed.
    final controller = playerControllerOrNull;
    _showMiniPlayer = controller?.currentMediaItem != null;
    if (_showMiniPlayer) _miniPlayerController.value = 1.0;
    _playerSubscription = controller?.stream.listen((state) {
      final shouldShow = state.mediaItem != null;
      if (shouldShow != _showMiniPlayer) {
        setState(() => _showMiniPlayer = shouldShow);
        if (shouldShow) {
          _miniPlayerController.forward();
        } else {
          _miniPlayerController.reverse();
        }
      }
    });
  }

  @override
  void dispose() {
    _playerSubscription?.cancel();
    _miniPlayerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = _isTablet(context);

    return Scaffold(
      body: SafeArea(
        child: _buildBody(context, isTablet),
      ),
      floatingActionButton: widget.floatingActionButton,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: !isTablet ? _buildBottomNavBar(context) : null,
      extendBody: true,
    );
  }

  Widget _buildBody(BuildContext context, bool isTablet) {
    if (isTablet) {
      return Row(
        children: [
          _buildNavRail(context),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: _buildContentArea(context)),
        ],
      );
    }

    return _buildContentArea(context);
  }

  Widget _buildContentArea(BuildContext context) {
    return Stack(
      children: [
        // Main content
        widget.child,

        // Mini player overlay
        if (widget.miniPlayer != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SizeTransition(
              sizeFactor: _miniPlayerAnimation,
              child: widget.miniPlayer!,
            ),
          ),
      ],
    );
  }

  Widget _buildNavRail(BuildContext context) {
    final theme = Theme.of(context);

    return NavigationRail(
      selectedIndex: widget.currentDestination.destinationIndex,
      onDestinationSelected: (index) {
        widget.onDestinationSelected(AppDestination.fromIndex(index));
      },
      labelType: NavigationRailLabelType.all,
      leading: _buildNavRailLeading(context),
      trailing: _buildNavRailTrailing(context),
      destinations: AppDestination.values.map((dest) {
        return NavigationRailDestination(
          icon: Icon(dest.icon, size: 24),
          selectedIcon: Icon(dest.selectedIcon, size: 24),
          label: Text(dest.label, style: TypographyTokens.labelSmall),
        );
      }).toList(),
      backgroundColor: theme.colorScheme.surface,
      indicatorColor: theme.colorScheme.primaryContainer,
      selectedIconTheme: IconThemeData(
        color: theme.colorScheme.onPrimaryContainer,
        size: 24,
      ),
      unselectedIconTheme: IconThemeData(
        color: theme.colorScheme.onSurfaceVariant,
        size: 24,
      ),
      selectedLabelTextStyle: TypographyTokens.labelSmall.copyWith(
        color: theme.colorScheme.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TypographyTokens.labelSmall.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      minWidth: kNavRailWidth,
      useIndicator: true,
    );
  }

  Widget _buildNavRailLeading(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: SpacingTokens.lg, bottom: SpacingTokens.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              ThemeController.instance.effectiveBrightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: () => ThemeController.instance.toggleBrightness(),
            tooltip: 'Toggle theme',
            iconSize: 24,
          ),
          const SizedBox(height: SpacingTokens.sm),
          const Divider(height: 1),
        ],
      ),
    );
  }

  Widget _buildNavRailTrailing(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: SpacingTokens.md, bottom: SpacingTokens.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1),
          const SizedBox(height: SpacingTokens.sm),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
            tooltip: 'Settings',
            iconSize: 24,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavBar(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        height: kNavBarHeight +
            (widget.miniPlayer != null && _showMiniPlayer ? kMiniPlayerHeight : 0),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.outlineVariant,
              width: 0.5,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: widget.currentDestination.destinationIndex,
          onDestinationSelected: (index) {
            widget.onDestinationSelected(AppDestination.fromIndex(index));
          },
          destinations: AppDestination.values.map((dest) {
            return NavigationDestination(
              icon: Icon(dest.icon, size: 24),
              selectedIcon: Icon(dest.selectedIcon, size: 24),
              label: dest.label,
            );
          }).toList(),
          backgroundColor: theme.colorScheme.surface,
          indicatorColor: theme.colorScheme.primaryContainer,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          height: kNavBarHeight,
          animationDuration: DurationTokens.fast,
        ),
      ),
    );
  }

  bool _isTablet(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return width >= BreakpointTokens.tablet;
  }
}

/// Animated mini player bar that slides up from the bottom.
class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.artworkUrl,
    required this.title,
    required this.artist,
    required this.isPlaying,
    required this.onTap,
    required this.onPlayPause,
    required this.onNext,
    this.onClose,
  });

  final String artworkUrl;
  final String title;
  final String artist;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      elevation: ElevationTokens.level3,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SpacingTokens.md,
            vertical: SpacingTokens.sm,
          ),
          child: Row(
            children: [
              // Artwork
              ClipRRect(
                borderRadius: BorderRadius.circular(RadiusTokens.sm),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Image.network(
                    artworkUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.music_note,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: SpacingTokens.md),

              // Track info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TypographyTokens.bodyMedium.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      artist,
                      style: TypographyTokens.bodySmall.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Controls
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      size: 28,
                    ),
                    onPressed: onPlayPause,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: kMinTouchTarget,
                      minHeight: kMinTouchTarget,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, size: 24),
                    onPressed: onNext,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: kMinTouchTarget,
                      minHeight: kMinTouchTarget,
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: onClose,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: kMinTouchTarget,
                        minHeight: kMinTouchTarget,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}