/// Library screen controller.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/data_barrel.dart';

/// Library tabs.
enum LibraryTab {
  playlists('Playlists', Icons.queue_music),
  albums('Albums', Icons.album),
  artists('Artists', Icons.person),
  songs('Songs', Icons.music_note);

  const LibraryTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Controller for the Library screen.
class LibraryController extends ChangeNotifier {
  final YtmApiClient _api = YtmApiClient.instance;

  LibraryDto? _library;
  bool _loading = false;
  String? _error;
  LibraryTab _currentTab = LibraryTab.playlists;

  LibraryDto? get library => _library;
  bool get loading => _loading;
  String? get error => _error;
  LibraryTab get currentTab => _currentTab;
  bool get hasData => _library != null;
  bool get signedIn => _library?.signedIn ?? false;

  /// Current tab's content.
  List<dynamic> get currentContent {
    return switch (_currentTab) {
      LibraryTab.playlists => _library?.playlists ?? [],
      LibraryTab.albums => _library?.albums ?? [],
      LibraryTab.artists => _library?.artists ?? [],
      LibraryTab.songs => _library?.songs ?? [],
    };
  }

  /// Load the library.
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _api.library();
      switch (result) {
        case Ok(value: final lib):
          _library = lib;
          _error = null;
        case Err(error: final e):
          _error = e;
          _library = null;
      }
    } catch (e) {
      _error = e.toString();
      _library = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Set the current tab.
  void setTab(LibraryTab tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    notifyListeners();
  }

  /// Refresh the library.
  Future<void> refresh() async {
    await load();
  }

  /// Clear error state.
  void clearError() {
    _error = null;
    notifyListeners();
  }
}