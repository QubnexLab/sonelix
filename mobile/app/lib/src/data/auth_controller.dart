/// Account state and cleanup of sessions from older mobile builds.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show CookieManager;
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show
        AndroidOptions,
        FlutterSecureStorage,
        IOSOptions,
        KeychainAccessibility;

import 'api_client.dart';
import 'models.dart';

/// How the account state is kept across starts.
class AuthController extends ChangeNotifier {
  AuthController._();

  static final AuthController _instance = AuthController._();

  /// The shared account state.
  static AuthController get instance => _instance;

  static const String _cookieKey = 'youtube_cookie';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  final YtmApiClient _api = YtmApiClient.instance;

  AccountDto? _account;
  bool _initialized = false;
  bool _busy = false;
  String? _error;

  /// The signed-in account, when there is one.
  AccountDto? get account => _account;

  /// Whether requests currently go signed in.
  bool get signedIn => _account != null;

  /// Whether the saved session has been checked once.
  bool get initialized => _initialized;

  /// Whether a sign-in or sign-out is running.
  bool get busy => _busy;

  /// The last sign-in error, if any.
  String? get error => _error;

  /// Clear legacy credentials without restoring them.
  Future<void> initialize() async {
    if (_initialized || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      // Retire legacy embedded-browser sessions without reading their values.
      await _storage.delete(key: _cookieKey);
      await CookieManager.instance().deleteAllCookies();
    } catch (e) {
      _error = 'Could not clear the previous session';
    } finally {
      _busy = false;
      _initialized = true;
      notifyListeners();
    }
  }


  /// Sign out here, drop the saved cookie, and clear the browser's cookies.
  Future<void> signOut() async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await _api.signOut();
    } catch (_) {
      // The engine may already be signed out; the local cleanup still runs.
    } finally {
      _account = null;
      _error = null;
      try {
        await _storage.delete(key: _cookieKey);
      } catch (_) {
        // A locked keystore fails closed: no account state either way.
      }
      try {
        await CookieManager.instance().deleteAllCookies();
      } catch (_) {
        // Clearing the webview is best-effort; the cookie store is gone already.
      }
      _busy = false;
      notifyListeners();
    }
  }

}
