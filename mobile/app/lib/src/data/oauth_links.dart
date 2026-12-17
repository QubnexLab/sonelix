/// Receives `sonelix://` redirect links from the Android / iOS host.
///
/// The OAuth consent page runs in the system browser. When the provider
/// redirects to `sonelix://oauth/spotify?code=...&state=...`, the OS hands the
/// URI to the app and the native host forwards it to Dart over this channel.
library;

import 'dart:async';

import 'package:flutter/services.dart';

/// Channel name shared with `MainActivity.kt` and the iOS scene delegate.
const String kOAuthLinksChannel = 'dev.ytmrs/oauth_links';

/// Broadcasts incoming `sonelix://` links and can wait for a matching one.
class OAuthLinkListener {
  OAuthLinkListener({
    this.channel = const MethodChannel(kOAuthLinksChannel),
  }) {
    channel.setMethodCallHandler(_onMethodCall);
  }

  /// Shared listener used by the default auth service.
  static final OAuthLinkListener instance = OAuthLinkListener();

  /// Platform channel the native host uses to deliver links.
  final MethodChannel channel;

  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();
  final List<Uri> _buffered = <Uri>[];
  Future<void>? _priming;

  Future<dynamic> _onMethodCall(MethodCall call) async {
    if (call.method == 'onLink' && call.arguments is String) {
      _remember(Uri.tryParse(call.arguments as String));
    }
    return null;
  }

  void _remember(Uri? uri) {
    if (uri == null || uri.scheme != 'sonelix') return;
    _buffered.add(uri);
    if (_buffered.length > 8) _buffered.removeAt(0);
    _controller.add(uri);
  }

  Future<void> _prime() {
    return _priming ??= () async {
      try {
        final initial = await channel.invokeMethod<String>('getInitialLink');
        if (initial != null) _remember(Uri.tryParse(initial));
      } catch (_) {
        // The host may be unavailable in widget tests; callers still work.
      }
    }();
  }

  /// Completes with the first redirect that satisfies [matches], or null when
  /// [timeout] elapses.
  Future<Uri?> waitForRedirect({
    required bool Function(Uri uri) matches,
    required Duration timeout,
  }) async {
    await _prime();
    for (final buffered in List<Uri>.of(_buffered)) {
      if (matches(buffered)) {
        _buffered.remove(buffered);
        return buffered;
      }
    }
    final completer = Completer<Uri?>();
    late final StreamSubscription<Uri> subscription;
    subscription = _controller.stream.listen((uri) {
      if (matches(uri) && !completer.isCompleted) {
        _buffered.remove(uri);
        completer.complete(uri);
      }
    });
    try {
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      await subscription.cancel();
    }
  }
}
