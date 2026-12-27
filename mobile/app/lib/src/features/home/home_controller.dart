/// Home screen controller with pagination and pull-to-refresh.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data_barrel.dart';

/// Controller for the Home screen.
class HomeController extends ChangeNotifier {
  final YtmApiClient _api = YtmApiClient.instance;

  HomePage? _homePage;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  bool _stale = false;
  String? _continuation;

  HomePage? get homePage => _homePage;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;
  bool get stale => _stale;
  bool get hasMore => _continuation != null;
  bool get hasData => _homePage != null;

  /// Load the initial home page. Signed-in accounts get their personal feed.
  Future<void> load({bool? auth}) async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _api.home(
        auth: auth ?? AuthController.instance.signedIn,
      );
      switch (result) {
        case Ok(value: final page):
          _homePage = page;
          _continuation = page.continuation;
          _error = null;
          _stale = false;
        case Err(error: final e):
          // On refresh error, preserve cached home page and mark stale;
          // on initial load with no prior data, show error.
          if (_homePage != null) {
            _stale = true;
          } else {
            _error = e;
            _homePage = null;
            _continuation = null;
          }
      }
    } catch (e) {
      // On refresh error, preserve cached home page and mark stale;
      // on initial load with no prior data, show error.
      if (_homePage != null) {
        _stale = true;
      } else {
        _error = e.toString();
        _homePage = null;
        _continuation = null;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Load the next page of the home feed.
  Future<void> loadMore({bool? auth}) async {
    if (_loadingMore || _continuation == null) return;
    _loadingMore = true;
    notifyListeners();

    try {
      final result = await _api.homeMore(
        _continuation!,
        auth: auth ?? AuthController.instance.signedIn,
      );
      switch (result) {
        case Ok(value: final page):
          // Append shelves from the new page
          _homePage = HomePage(
            chips: _homePage?.chips ?? [],
            shelves: [...(_homePage?.shelves ?? []), ...page.shelves],
            continuation: page.continuation,
          );
          _continuation = page.continuation;
        case Err(error: final e):
          _error = e;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  /// Refresh the home page (pull-to-refresh).
  Future<void> refresh({bool? auth}) async {
    _continuation = null;
    await load(auth: auth);
  }

  /// Clear error state.
  void clearError() {
    _error = null;
    notifyListeners();
  }
}