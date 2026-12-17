/// Main app widget with theme controller integration.
library;

import 'dart:async';

import 'localization/labels.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:path_provider/path_provider.dart';

import 'theme/theme_barrel.dart';
import 'shell/shell_barrel.dart';
import 'shell/destination_stack.dart';
import 'data/data_barrel.dart';
import 'data/auth_service.dart';
import 'audio/audio_handler.dart';
import 'features/home/home_barrel.dart';
import 'features/explore/explore_screen.dart';
import 'features/search/search_barrel.dart';
import 'features/library/library_barrel.dart';
import 'player/mini_player.dart';
import 'update/update_controller.dart';
import 'theme/dev_design_overrides.dart';

/// The root app widget.
class YtmApp extends StatefulWidget {
  const YtmApp({super.key});

  @override
  State<YtmApp> createState() => _YtmAppState();
}

class _YtmAppState extends State<YtmApp> {
  final ThemeController _themeController = ThemeController.instance;
  AppDestination _currentDestination = AppDestination.home;
  String? _engineError;
  bool _engineReady = false;
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _initializeTheme();
    _initializeEngine();
  }

  Future<void> _initializeTheme() async {
    await _themeController.initialize();
    if (mounted) {
      setState(() {});
    }
  }

  bool _engineInitializing = false;

  Future<void> _initializeEngine() async {
    if (_engineInitializing) return; // guard against double call
    _engineInitializing = true;
    final total = Stopwatch()..start();
    final core = Stopwatch()..start();
    final player = Stopwatch()..start();

    try {
      await Future.wait([
        _initializeCore().whenComplete(() {
          core.stop();
          debugPrint('[startup] core_init_ms=${core.elapsedMilliseconds}');
        }),
        initPlayerController().whenComplete(() {
          player.stop();
          debugPrint('[startup] player_init_ms=${player.elapsedMilliseconds}');
        }),
      ]);
      if (mounted) setState(() => _engineReady = true);
      unawaited(_maybeCheckForUpdates());
    } catch (e) {
      debugPrint('[startup] engine_init_error=${e.runtimeType}');
      if (mounted) setState(() => _engineError = 'Could not start the music engine.');
    } finally {
      total.stop();
      debugPrint('[startup] engine_init_total_ms=${total.elapsedMilliseconds}');
      _engineInitializing = false;
    }
  }

  Future<void> _maybeCheckForUpdates() async {
    final result = await UpdateController.instance.maybeAutoCheck();
    if (!mounted || result?.updateAvailable != true) return;
    final version = result?.latest?.version;
    if (version == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Sonelix $version is available. Open Settings > About to update.'),
          duration: const Duration(seconds: 8),
        ),
      );
    });
  }

  Future<void> _initializeCore() async {
    final directory = await getApplicationDocumentsDirectory();
    final result = await YtmApiClient.instance.init(
      dataDir: directory.path, hl: 'en', gl: 'US',
    );
    if (result is Err) throw StateError('Engine initialization failed');
    await AuthController.instance.initialize();
    // Restore connected Spotify / Google sessions without blocking startup;
    // a connected Google account starts its read-only YouTube sync in the
    // background.
    unawaited(AuthService.instance.initialize());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeController,
      builder: (context, child) {
        return MaterialApp(
          title: 'Sonelix',
          scaffoldMessengerKey: _messengerKey,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: sonelixSystemUiOverlay(Theme.of(context)),
              child: MediaQuery(data: media.copyWith(
                disableAnimations: media.disableAnimations || _themeController.reduceMotion,
              ), child: child!),
            );
          },
          themeAnimationDuration: _themeController.reduceMotion
              ? Duration.zero
              : Duration(milliseconds: (200 * (DevDesignOverrides.active ? DevDesignOverrides.animationScale : 1.0)).round()),
          debugShowCheckedModeBanner: false,
          theme: buildTheme(_themeController.palette, Brightness.light,
              accentSeed: _themeController.accentSeed,
              amoled: _themeController.amoled,
              highContrast: _themeController.highContrast),
          darkTheme: buildTheme(_themeController.palette, Brightness.dark,
              accentSeed: _themeController.accentSeed,
              amoled: _themeController.amoled,
              highContrast: _themeController.highContrast),
          themeMode: DevDesignOverrides.active && DevDesignOverrides.themeMode != 'system'
              ? (DevDesignOverrides.themeMode == 'dark' ? ThemeMode.dark : ThemeMode.light)
              : _themeModeFromBrightness(_themeController.brightnessMode),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: supportedCatalogLocales,
          home: _themeController.initialized && _engineReady
              ? _buildAppShell()
                : Builder(builder: _buildLoadingScreen),
        );
      },
    );
  }

  ThemeMode _themeModeFromBrightness(BrightnessMode mode) {
    switch (mode) {
      case BrightnessMode.light:
        return ThemeMode.light;
      case BrightnessMode.dark:
        return ThemeMode.dark;
      case BrightnessMode.system:
        return ThemeMode.system;
    }
  }

  Widget _buildLoadingScreen(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .9, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : const Duration(milliseconds: 240),
              builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
              child: Image.asset('assets/brand/signal.png', width: 96, height: 96,
                  semanticLabel: 'Sonelix'),
            ),
            const SizedBox(height: SpacingTokens.lg),
            Text(
              _engineError ?? tr(context, 'mobile-brand-tagline'),
              style: TypographyTokens.bodyLarge,
            ),
            if (_engineError != null) ...[
              const SizedBox(height: SpacingTokens.lg),
              FilledButton(
                onPressed: () {
                  setState(() => _engineError = null);
                  _initializeEngine();
                },
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAppShell() {
    return AppShell(
      currentDestination: _currentDestination,
      onDestinationSelected: (destination) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _currentDestination = destination;
        });
      },
      miniPlayer: _buildMiniPlayer(),
      child: DestinationStack(index: _currentDestination.destinationIndex,
        count: AppDestination.values.length,
        buildRoot: (index) => _buildDestinationScreen(AppDestination.fromIndex(index))),
    );
  }

  Widget _buildDestinationScreen(AppDestination destination) {
    switch (destination) {
      case AppDestination.home:
        return const HomeScreen();
      case AppDestination.search:
        return const SearchScreen();
      case AppDestination.library:
        return const LibraryScreen();
      case AppDestination.explore:
        return const ExploreScreen();
    }
  }

  Widget? _buildMiniPlayer() {
    return const MiniPlayer();
  }
}
