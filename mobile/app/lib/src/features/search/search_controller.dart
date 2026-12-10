/// Search controller with debouncing and pagination.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/data_barrel.dart';

/// Search filter types.
enum SearchFilter {
  songs('songs', 'Songs'),
  videos('videos', 'Videos'),
  albums('albums', 'Albums'),
  artists('artists', 'Artists'),
  playlists('playlists', 'Playlists'),
  community('community', 'Community'),
  podcasts('podcasts', 'Podcasts'),
  episodes('episodes', 'Episodes');

  const SearchFilter(this.value, this.label);
  final String value;
  final String label;

  static SearchFilter fromValue(String value) {
    return SearchFilter.values.firstWhere(
      (f) => f.value == value,
      orElse: () => SearchFilter.songs,
    );
  }
}

/// Controller for the Search screen.
class YtmSearchController extends ChangeNotifier {
  final YtmApiClient _api = YtmApiClient.instance;

  // Query state
  String _query = '';
  SearchFilter _filter = SearchFilter.songs;
  Timer? _debounceTimer;

  // Results state
  SearchResult? _result;
  List<SearchResult> _pages = [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String? _continuation;

  // Suggestions
  SuggestionsResult? _suggestions;
  Timer? _suggestionsTimer;
  int _generation = 0;

  String get query => _query;
  SearchFilter get filter => _filter;
  SearchResult? get result => _result;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;
  bool get hasMore => _continuation != null;
  bool get hasData => _result != null;
  SuggestionsResult? get suggestions => _suggestions;

  /// Update the search query with debouncing.
  void updateQuery(String query) {
    if (query == _query) return;
    _resetResults();
    _query = query;
    notifyListeners();

    // Cancel previous debounce
    _debounceTimer?.cancel();

    // Debounce search
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (_query.trim().isNotEmpty) {
        search();
      } else {
        _result = null;
        _pages = [];
        _continuation = null;
        notifyListeners();
      }
    });

    // Debounce suggestions
    _suggestionsTimer?.cancel();
    _suggestionsTimer = Timer(const Duration(milliseconds: 150), () {
      if (_query.trim().isNotEmpty) {
        _fetchSuggestions();
      } else {
        _suggestions = null;
        notifyListeners();
      }
    });
  }

  /// Set the search filter.
  void setFilter(SearchFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _resetResults();
    if (_query.trim().isNotEmpty) {
      search();
    }
    notifyListeners();
  }

  /// Perform search. Signed-in accounts search with their session.
  Future<void> search({bool? auth}) async {
    if (_loading || _query.trim().isEmpty) return;
    final generation = _generation;
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _api.search(
        query: _query.trim(),
        filter: _filter.value,
        auth: auth ?? AuthController.instance.signedIn,
      );
      if (generation != _generation) return;
      switch (result) {
        case Ok(value: final searchResult):
          _result = searchResult;
          _pages = [searchResult];
          _continuation = searchResult.continuation;
          _error = null;
        case Err(error: final e):
          _error = e;
          _result = null;
          _pages = [];
          _continuation = null;
      }
    } catch (e) {
      if (generation != _generation) return;
      _error = e.toString();
      _result = null;
      _pages = [];
      _continuation = null;
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Load next page of search results.
  Future<void> loadMore({bool? auth}) async {
    if (_loadingMore || _continuation == null) return;
    final generation = _generation;
    _loadingMore = true;
    notifyListeners();

    try {
      final result = await _api.searchMore(
        _continuation!,
        auth: auth ?? AuthController.instance.signedIn,
      );
      if (generation != _generation) return;
      switch (result) {
        case Ok(value: final searchResult):
          _pages.add(searchResult);
          _continuation = searchResult.continuation;
        case Err(error: final e):
          _error = e;
      }
    } catch (e) {
      if (generation != _generation) return;
      _error = e.toString();
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
        notifyListeners();
      }
    }
  }

  /// Fetch search suggestions.
  Future<void> _fetchSuggestions({bool? auth}) async {
    final generation = _generation;
    try {
      final result = await _api.suggestions(
        _query.trim(),
        auth: auth ?? AuthController.instance.signedIn,
      );
      if (generation != _generation) return;
      switch (result) {
        case Ok(value: final suggestions):
          _suggestions = suggestions;
        case Err(error: _):
          _suggestions = null;
      }
      notifyListeners();
    } catch (_) {
      if (generation != _generation) return;
      _suggestions = null;
      notifyListeners();
    }
  }

  /// Get all tracks from all loaded pages.
  List<Track> get allTracks {
    return _pages.expand((p) => p.tracks).toList();
  }

  /// Get all cards from all loaded pages.
  List<CardItem> get allCards {
    return _pages.expand((p) => p.cards).toList();
  }

  /// Clear search state.
  void clear() {
    _query = '';
    _resetResults();
    _debounceTimer?.cancel();
    _suggestionsTimer?.cancel();
    notifyListeners();
  }

  void _resetResults() {
    _generation++;
    _loading = false;
    _loadingMore = false;
    _result = null;
    _pages = [];
    _continuation = null;
    _suggestions = null;
    _error = null;
  }

  @override
  void dispose() {
    _generation++;
    _debounceTimer?.cancel();
    _suggestionsTimer?.cancel();
    super.dispose();
  }
}
