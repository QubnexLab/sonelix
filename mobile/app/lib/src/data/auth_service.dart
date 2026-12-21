/// OAuth 2.0 authentication and read-only playlist sync for Sonelix.
///
/// Supported providers:
/// - Spotify Authorization Code flow with PKCE. The consent page opens in the
///   system browser and returns to `sonelix://oauth/spotify`. Tokens are
///   refreshed with the refresh token issued to this public client.
/// - Google Sign-In with the Web application client ID and the read-only
///   YouTube Data API scope. YouTube requests are GET-only playlist/playlistItem
///   reads and follow `nextPageToken` until the provider stops returning one.
///
/// Client IDs are public identifiers configured by the project owner. No OAuth
/// client secret is stored in or used by the app.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'oauth_links.dart';

/// Google OAuth Web application client ID for the Sonelix project.
///
/// This is the public "Web client" ID from the owner's Google Cloud project;
/// it is passed to `GoogleSignIn.serverClientId` so Android/iOS receive an
/// access token the YouTube Data API accepts. The matching client secret is
/// owner-only and is never embedded in the app.
const String kGoogleWebClientId =
    '345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com';

/// Deep link registered for the Spotify callback in AndroidManifest.xml and
/// Info.plist. It must also be listed in the Spotify Developer Dashboard.
const String kSpotifyRedirectUri = 'sonelix://oauth/spotify';

/// Public PKCE app identifier. Direct Flutter invocations use the same
/// registration as the scripts that pass --dart-define-from-file=spotify.json.
const String kSpotifyClientId = String.fromEnvironment(
  'SONELIX_SPOTIFY_CLIENT_ID',
  defaultValue: '137bab1a52d24bb9b31f440020638c62',
);

/// Read-only Spotify scopes used for playlist sync.
const List<String> kSpotifyScopes = <String>[
  'playlist-read-private',
  'user-library-read',
];

/// Read-only Google scopes. `youtube.force-ssl` is deliberately absent.
const List<String> kGoogleScopes = <String>[
  'email',
  'profile',
  'https://www.googleapis.com/auth/youtube.readonly',
];

/// Keys used in secure storage.
abstract final class AuthKeys {
  static const String spotifyAccessToken = 'spotify_access_token';
  static const String spotifyRefreshToken = 'spotify_refresh_token';
  static const String spotifyTokenExpiry = 'spotify_token_expiry';
  static const String spotifyDisplayName = 'spotify_display_name';
  static const String spotifyAvatarUrl = 'spotify_avatar_url';
  static const String spotifyUserId = 'spotify_user_id';
  static const String spotifyScopes = 'spotify_scopes';
  static const String spotifyLastSync = 'spotify_last_sync';
  static const String spotifyPlaylistCount = 'spotify_playlist_count';
  static const String spotifyTrackCount = 'spotify_track_count';

  static const String googleAccessToken = 'google_access_token';
  static const String googleIdToken = 'google_id_token';
  static const String googleProfileName = 'google_profile_name';
  static const String googleProfilePhoto = 'google_profile_photo';
  static const String googleEmail = 'google_email';
  static const String googleTokenExpiry = 'google_token_expiry';
  static const String googleLastSync = 'google_last_sync';
  static const String googlePlaylistCount = 'google_playlist_count';
  static const String googleTrackCount = 'google_track_count';
  static const String googlePlaylistsJson = 'google_playlists_json';
}

/// Error surfaced to the UI with a user-safe message.
class AuthException implements Exception {
  const AuthException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Thrown when the user dismisses the provider's consent UI.
class AuthCancelledException extends AuthException {
  const AuthCancelledException() : super('Sign-in was cancelled.', code: 'cancelled');
}

// ---------------------------------------------------------------------------
// Storage

/// Small key/value abstraction so flows can be tested without platform plugins.
abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Secure storage backed by Android Keystore / iOS Keychain.
class SecureKeyValueStore implements KeyValueStore {
  SecureKeyValueStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

// ---------------------------------------------------------------------------
// PKCE helpers

/// Base64url encoding without `=` padding, as RFC 7636 requires.
String base64UrlNoPadding(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// The per-authorization PKCE secret, its S256 challenge, and CSRF state.
class PkceCodes {
  const PkceCodes({
    required this.verifier,
    required this.challenge,
    required this.state,
  });

  final String verifier;
  final String challenge;
  final String state;
}

/// Generates a 512-bit verifier, its SHA-256 challenge, and a 256-bit state.
PkceCodes generatePkceCodes({Random? random}) {
  final rng = random ?? Random.secure();
  final verifier = base64UrlNoPadding(
    List<int>.generate(64, (_) => rng.nextInt(256)),
  );
  final challenge = base64UrlNoPadding(
    sha256.convert(ascii.encode(verifier)).bytes,
  );
  final state = base64UrlNoPadding(
    List<int>.generate(32, (_) => rng.nextInt(256)),
  );
  return PkceCodes(verifier: verifier, challenge: challenge, state: state);
}

/// Compares two strings without short-circuiting on the first differing byte.
bool constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}

/// Builds the Spotify authorization URL for the PKCE flow.
Uri buildSpotifyAuthorizeUri({
  required String clientId,
  required String redirectUri,
  required PkceCodes pkce,
  List<String> scopes = kSpotifyScopes,
}) {
  return Uri.https('accounts.spotify.com', '/authorize', <String, String>{
    'response_type': 'code',
    'client_id': clientId,
    'scope': scopes.join(' '),
    'redirect_uri': redirectUri,
    'state': pkce.state,
    'code_challenge': pkce.challenge,
    'code_challenge_method': 'S256',
  });
}

// ---------------------------------------------------------------------------
// Token endpoint

/// Tokens returned by Spotify's `/api/token` endpoint.
class OAuthTokenResponse {
  const OAuthTokenResponse({
    required this.accessToken,
    required this.expiresIn,
    this.refreshToken,
    this.scope,
  });

  final String accessToken;
  final String? refreshToken;
  final int expiresIn;
  final String? scope;
}

/// Exchanges an authorization code for tokens using PKCE (no client secret).
Future<OAuthTokenResponse> exchangeSpotifyCode({
  required http.Client client,
  required String clientId,
  required String code,
  required String redirectUri,
  required String codeVerifier,
}) async {
  final response = await client.post(
    Uri.https('accounts.spotify.com', '/api/token'),
    headers: const <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded',
      'Accept': 'application/json',
    },
    body: <String, String>{
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'client_id': clientId,
      'code_verifier': codeVerifier,
    },
  );
  return _parseSpotifyTokenResponse(response);
}

/// Refreshes a Spotify access token with the stored refresh token.
Future<OAuthTokenResponse> refreshSpotifyAccessToken({
  required http.Client client,
  required String clientId,
  required String refreshToken,
}) async {
  final response = await client.post(
    Uri.https('accounts.spotify.com', '/api/token'),
    headers: const <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded',
      'Accept': 'application/json',
    },
    body: <String, String>{
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'client_id': clientId,
    },
  );
  return _parseSpotifyTokenResponse(response);
}

OAuthTokenResponse _parseSpotifyTokenResponse(http.Response response) {
  Map<String, dynamic>? json;
  try {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) json = decoded;
  } on FormatException {
    json = null;
  }
  if (response.statusCode != 200) {
    final code = json?['error'] as String?;
    final description = json?['error_description'] as String?;
    final message = code == 'invalid_grant'
        ? 'Spotify session expired. Connect your account again.'
        : (description != null && description.isNotEmpty
              ? 'Spotify: $description'
              : 'Spotify token request failed (HTTP ${response.statusCode}).');
    throw AuthException(message, code: code);
  }
  if (json == null) {
    throw const AuthException('Spotify returned an unreadable token response.');
  }
  final accessToken = json['access_token'];
  if (accessToken is! String || accessToken.isEmpty) {
    throw const AuthException('Spotify did not return an access token.');
  }
  final rawExpires = json['expires_in'];
  final expiresIn = rawExpires is num ? rawExpires.toInt() : 3600;
  return OAuthTokenResponse(
    accessToken: accessToken,
    refreshToken: json['refresh_token'] as String?,
    expiresIn: expiresIn <= 0 ? 3600 : expiresIn,
    scope: json['scope'] as String?,
  );
}

// ---------------------------------------------------------------------------
// Sessions and synced models

/// Returns the `exp` claim of a JWT without verifying its signature.
///
/// Used only to schedule a client-side refresh; it is never treated as proof
/// of identity.
DateTime? parseJwtExpiry(String? jwt) {
  if (jwt == null || jwt.isEmpty) return null;
  final parts = jwt.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    final decoded = jsonDecode(payload);
    if (decoded is Map<String, dynamic>) {
      final exp = decoded['exp'];
      if (exp is num) {
        return DateTime.fromMillisecondsSinceEpoch(
          exp.toInt() * 1000,
          isUtc: true,
        );
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

class SpotifySession {
  const SpotifySession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.displayName,
    this.avatarUrl,
    this.userId,
    this.scopes = const <String>[],
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String? displayName;
  final String? avatarUrl;
  final String? userId;
  final List<String> scopes;

  bool isExpiredAt(DateTime now, {Duration skew = const Duration(seconds: 60)}) {
    return !now.add(skew).isBefore(expiresAt);
  }

  SpotifySession copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    String? displayName,
    String? avatarUrl,
    String? userId,
    List<String>? scopes,
  }) {
    return SpotifySession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      userId: userId ?? this.userId,
      scopes: scopes ?? this.scopes,
    );
  }
}

class GoogleSession {
  const GoogleSession({
    required this.accessToken,
    required this.expiresAt,
    this.idToken,
    this.displayName,
    this.email,
    this.photoUrl,
  });

  final String accessToken;
  final String? idToken;
  final DateTime expiresAt;
  final String? displayName;
  final String? email;
  final String? photoUrl;

  bool isExpiredAt(DateTime now, {Duration skew = const Duration(seconds: 60)}) {
    return !now.add(skew).isBefore(expiresAt);
  }
}

class SpotifyPlaylist {
  const SpotifyPlaylist({
    required this.id,
    required this.name,
    required this.trackCount,
    this.imageUrl,
    this.ownerName,
  });

  final String id;
  final String name;
  final int trackCount;
  final String? imageUrl;
  final String? ownerName;
}

class SpotifySyncSummary {
  const SpotifySyncSummary({
    this.savedTrackCount,
    required this.playlistCount,
    required this.trackCount,
    required this.syncedAt,
  });

  final int? savedTrackCount;
  final int playlistCount;
  final int trackCount;
  final DateTime syncedAt;
}

class YouTubePlaylist {
  const YouTubePlaylist({
    required this.id,
    required this.title,
    required this.itemCount,
    this.description = '',
    this.thumbnailUrl,
    this.isLikedMusic = false,
  });

  final String id;
  final String title;
  final int itemCount;
  final String description;
  final String? thumbnailUrl;

  /// True for the synthetic playlist built from the channel's official
  /// "liked videos" (LL) system playlist. The UI labels it via translation.
  final bool isLikedMusic;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'itemCount': itemCount,
    'description': description,
    if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
    if (isLikedMusic) 'liked': true,
  };
}

class YouTubePlaylistItem {
  const YouTubePlaylistItem({
    required this.videoId,
    required this.title,
    required this.playlistId,
    this.channelTitle,
    this.thumbnailUrl,
    this.position = 0,
    this.duration,
  });

  final String videoId;
  final String title;
  final String playlistId;
  final String? channelTitle;
  final String? thumbnailUrl;
  final int position;

  /// Track length. The `playlistItems` resource does not expose duration, so
  /// this is sourced from the `videos.list` classification call
  /// (`contentDetails.duration`) and attached after sync. Null for live,
  /// unavailable or malformed values.
  final Duration? duration;

  /// Returns a copy with [value] applied as the duration.
  YouTubePlaylistItem withDuration(Duration value) => YouTubePlaylistItem(
    videoId: videoId,
    title: title,
    playlistId: playlistId,
    channelTitle: channelTitle,
    thumbnailUrl: thumbnailUrl,
    position: position,
    duration: value,
  );
}

class YouTubeSyncSummary {
  const YouTubeSyncSummary({
    required this.playlistCount,
    required this.trackCount,
    required this.syncedAt,
    this.playlists = const <YouTubePlaylist>[],
  });

  final int playlistCount;
  final int trackCount;
  final DateTime syncedAt;
  final List<YouTubePlaylist> playlists;
}

// ---------------------------------------------------------------------------
// Pagination helpers

/// Collects items from a cursor-based API (`nextPageToken` in the body) until
/// the provider stops returning a token or [maxPages] pages are read.
Future<List<T>> collectNextPageTokenPages<T>({
  required Future<Map<String, dynamic>> Function(Uri uri) fetchPage,
  required Uri firstPage,
  required String tokenField,
  required List<T> Function(Map<String, dynamic> json) parseItems,
  int maxPages = 20,
}) async {
  final results = <T>[];
  Uri? next = firstPage;
  var pages = 0;
  while (next != null && pages < maxPages) {
    final json = await fetchPage(next);
    results.addAll(parseItems(json));
    final token = json[tokenField];
    if (token is String && token.isNotEmpty) {
      next = firstPage.replace(
        queryParameters: <String, String>{
          ...firstPage.queryParameters,
          'pageToken': token,
        },
      );
    } else {
      next = null;
    }
    pages++;
  }
  return results;
}

/// Collects items from a next-URL API (Spotify's `next` field) until null.
Future<List<T>> collectNextUrlPages<T>({
  required Future<Map<String, dynamic>> Function(Uri uri) fetchPage,
  required Uri firstPage,
  required List<T> Function(Map<String, dynamic> json) parseItems,
  int maxPages = 20,
}) async {
  final results = <T>[];
  Uri? next = firstPage;
  var pages = 0;
  while (next != null && pages < maxPages) {
    final json = await fetchPage(next);
    results.addAll(parseItems(json));
    final rawNext = json['next'];
    next = rawNext is String && rawNext.isNotEmpty
        ? Uri.tryParse(rawNext)
        : null;
    pages++;
  }
  return results;
}

// ---------------------------------------------------------------------------
// Response parsers

List<SpotifyPlaylist> parseSpotifyPlaylistsPage(Map<String, dynamic> json) {
  final rawItems = json['items'];
  if (rawItems is! List) return const <SpotifyPlaylist>[];
  final playlists = <SpotifyPlaylist>[];
  for (final raw in rawItems) {
    if (raw is! Map) continue;
    final item = Map<String, dynamic>.from(raw);
    final id = item['id'];
    if (id is! String || id.isEmpty) continue;
    var trackCount = 0;
    final tracks = item['items'] ?? item['tracks'];
    if (tracks is Map && tracks['total'] is num) {
      trackCount = (tracks['total'] as num).toInt();
    }
    String? imageUrl;
    final images = item['images'];
    if (images is List) {
      for (final image in images) {
        if (image is Map && image['url'] is String) {
          imageUrl = image['url'] as String;
          break;
        }
      }
    }
    final owner = item['owner'];
    final ownerName = owner is Map ? owner['display_name'] as String? : null;
    playlists.add(
      SpotifyPlaylist(
        id: id,
        name: (item['name'] as String?) ?? 'Untitled playlist',
        trackCount: trackCount,
        imageUrl: imageUrl,
        ownerName: ownerName,
      ),
    );
  }
  return playlists;
}

String? _youtubeThumbnail(dynamic snippet) {
  if (snippet is! Map) return null;
  final thumbs = snippet['thumbnails'];
  if (thumbs is! Map) return null;
  for (final size in const <String>['high', 'medium', 'default']) {
    final thumb = thumbs[size];
    if (thumb is Map && thumb['url'] is String) return thumb['url'] as String;
  }
  return null;
}

List<YouTubePlaylist> parseYouTubePlaylistsPage(Map<String, dynamic> json) {
  final rawItems = json['items'];
  if (rawItems is! List) return const <YouTubePlaylist>[];
  final playlists = <YouTubePlaylist>[];
  for (final raw in rawItems) {
    if (raw is! Map) continue;
    final item = Map<String, dynamic>.from(raw);
    final id = item['id'];
    if (id is! String || id.isEmpty) continue;
    final snippet = item['snippet'];
    final contentDetails = item['contentDetails'];
    var itemCount = 0;
    if (contentDetails is Map && contentDetails['itemCount'] is num) {
      itemCount = (contentDetails['itemCount'] as num).toInt();
    }
    playlists.add(
      YouTubePlaylist(
        id: id,
        title: snippet is Map
            ? ((snippet['title'] as String?) ?? 'Untitled playlist')
            : 'Untitled playlist',
        itemCount: itemCount,
        description: snippet is Map ? ((snippet['description'] as String?) ?? '') : '',
        thumbnailUrl: _youtubeThumbnail(snippet),
      ),
    );
  }
  return playlists;
}

List<YouTubePlaylistItem> parseYouTubePlaylistItemsPage(
  Map<String, dynamic> json,
) {
  final rawItems = json['items'];
  if (rawItems is! List) return const <YouTubePlaylistItem>[];
  final items = <YouTubePlaylistItem>[];
  for (final raw in rawItems) {
    if (raw is! Map) continue;
    final item = Map<String, dynamic>.from(raw);
    final snippet = item['snippet'];
    final contentDetails = item['contentDetails'];
    if (snippet is! Map) continue;
    final resourceId = snippet['resourceId'];
    String? videoId;
    if (resourceId is Map && resourceId['videoId'] is String) {
      videoId = resourceId['videoId'] as String;
    } else if (contentDetails is Map && contentDetails['videoId'] is String) {
      videoId = contentDetails['videoId'] as String;
    }
    if (videoId == null || videoId.isEmpty) continue;
    final position = snippet['position'] is num
        ? (snippet['position'] as num).toInt()
        : 0;
    items.add(
      YouTubePlaylistItem(
        videoId: videoId,
        title: (snippet['title'] as String?) ?? 'Untitled video',
        playlistId:
            (snippet['playlistId'] as String?) ??
            (item['id'] is String ? item['id'] as String : ''),
        channelTitle:
            (snippet['videoOwnerChannelTitle'] as String?) ??
            (snippet['channelTitle'] as String?),
        thumbnailUrl: _youtubeThumbnail(snippet),
        position: position,
        // playlistItems never returns duration; the sync attaches it from the
        // videos.list classification call (see _classifyVideos).
      ),
    );
  }
  return items;
}

/// Parses the ISO-8601 length YouTube returns for playlist video items.
/// Zero ("P0D", live or unavailable) and malformed values yield null.
Duration? _parseYouTubeDuration(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final match = RegExp(
    r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  ).firstMatch(raw);
  if (match == null) return null;
  final total = Duration(
    days: int.tryParse(match.group(1) ?? '') ?? 0,
    hours: int.tryParse(match.group(2) ?? '') ?? 0,
    minutes: int.tryParse(match.group(3) ?? '') ?? 0,
    seconds: int.tryParse(match.group(4) ?? '') ?? 0,
  );
  return total == Duration.zero ? null : total;
}

// ---------------------------------------------------------------------------
// Service

typedef BrowserOpener = Future<bool> Function(Uri uri);
typedef RedirectWaiter =
    Future<Uri?> Function({
      required bool Function(Uri uri) matches,
      required Duration timeout,
    });

/// Owns provider sessions, token refresh, and read-only playlist sync.
class AuthService extends ChangeNotifier {
  AuthService({
    KeyValueStore? store,
    http.Client Function()? httpClientFactory,
    BrowserOpener? openBrowser,
    RedirectWaiter? awaitRedirect,
    GoogleSignIn Function()? googleSignInFactory,
    this.spotifyClientId = kSpotifyClientId,
    this.spotifyRedirectUri = kSpotifyRedirectUri,
    String googleWebClientId = kGoogleWebClientId,
    DateTime Function()? now,
  }) : _store = store ?? SecureKeyValueStore(),
       _newHttpClient = httpClientFactory ?? http.Client.new,
       _openBrowser = openBrowser ?? _openSystemBrowser,
       _awaitRedirect = awaitRedirect ?? _defaultAwaitRedirect,
       _googleSignInFactory =
           googleSignInFactory ??
           (() => GoogleSignIn(
             serverClientId: googleWebClientId,
             scopes: kGoogleScopes,
           )),
       _googleWebClientId = googleWebClientId,
       _now = now ?? DateTime.now;

  /// Shared instance used by the app.
  static final AuthService instance = AuthService();

  final KeyValueStore _store;
  final http.Client Function() _newHttpClient;
  final BrowserOpener _openBrowser;
  final RedirectWaiter _awaitRedirect;
  final GoogleSignIn Function() _googleSignInFactory;

  /// Configured Spotify client ID (empty when the build is unconfigured).
  final String spotifyClientId;

  /// Redirect URI registered for the Spotify callback.
  final String spotifyRedirectUri;

  final String _googleWebClientId;
  final DateTime Function() _now;

  GoogleSignIn? _googleSignInInstance;
  GoogleSignIn get _googleSignIn =>
      _googleSignInInstance ??= _googleSignInFactory();

  bool _initialized = false;
  bool _busy = false;
  String? _busyProvider;
  String? _error;

  SpotifySession? _spotify;
  GoogleSession? _google;
  List<SpotifyPlaylist> _spotifyPlaylists = const <SpotifyPlaylist>[];
  List<YouTubePlaylist> _youtubePlaylists = const <YouTubePlaylist>[];
  Map<String, List<YouTubePlaylistItem>> _youtubeItemsByPlaylist =
      const <String, List<YouTubePlaylistItem>>{};
  DateTime? _spotifyLastSync;
  DateTime? _googleLastSync;
  SpotifySyncSummary? _lastSpotifySummary;
  YouTubeSyncSummary? _lastGoogleSummary;
  String? _spotifySyncError;
  String? _googleSyncError;
  bool _syncingSpotify = false;
  int _spotifyGeneration = 0;
  bool _syncingGoogle = false;
  int _googleGeneration = 0;
  Future<void> _googleWrites = Future<void>.value();

  // Serialize writes and cleanup so a disconnect always wins over an
  // in-flight secure-storage write from the previous account.
  Future<void> _writeGoogle(int generation, Future<void> Function() write) {
    final next = _googleWrites.then((_) async {
      if (generation == _googleGeneration) await write();
    });
    _googleWrites = next.catchError((Object _) {});
    return next;
  }

  /// Whether stored sessions have been restored once.
  bool get initialized => _initialized;

  /// Whether an account action (connect/disconnect) is running.
  bool get busy => _busy;

  /// Provider currently running an action, if any.
  String? get busyProvider => _busyProvider;

  /// Last user-visible error.
  String? get error => _error;

  /// Configured Google Web client ID.
  String get googleWebClientId => _googleWebClientId;

  SpotifySession? get spotify => _spotify;
  GoogleSession? get google => _google;
  bool get spotifyConnected => _spotify != null;
  bool get googleConnected => _google != null;
  bool get syncingSpotify => _syncingSpotify;
  bool get syncingGoogle => _syncingGoogle;
  String? get spotifySyncError => _spotifySyncError;
  String? get googleSyncError => _googleSyncError;
  DateTime? get spotifyLastSync => _spotifyLastSync;
  DateTime? get googleLastSync => _googleLastSync;
  List<SpotifyPlaylist> get spotifyPlaylists => _spotifyPlaylists;
  List<YouTubePlaylist> get youtubePlaylists => _youtubePlaylists;
  SpotifySyncSummary? get lastSpotifySummary => _lastSpotifySummary;
  YouTubeSyncSummary? get lastGoogleSummary => _lastGoogleSummary;

  List<YouTubePlaylistItem> youtubeItemsFor(String playlistId) =>
      _youtubeItemsByPlaylist[playlistId] ?? const <YouTubePlaylistItem>[];

  static Future<bool> _openSystemBrowser(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  static Future<Uri?> _defaultAwaitRedirect({
    required bool Function(Uri uri) matches,
    required Duration timeout,
  }) => OAuthLinkListener.instance.waitForRedirect(
    matches: matches,
    timeout: timeout,
  );

  void _setBusy(bool busy, String? provider) {
    _busy = busy;
    _busyProvider = provider;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Lifecycle

  /// Restore each provider and refresh its dashboard in the background.
  Future<void> initialize() async {
    if (_initialized || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      _spotify = await _restoreSpotifySession();
      final generation = _googleGeneration;
      final restored = await _restoreGoogleSession();
      if (generation == _googleGeneration) _google = restored;
      _spotifyLastSync = _parseDate(
        await _store.read(AuthKeys.spotifyLastSync),
      );
      final lastSync = await _store.read(AuthKeys.googleLastSync);
      if (generation == _googleGeneration) _googleLastSync = _parseDate(lastSync);
    } catch (_) {
      _error = 'Could not restore connected accounts.';
    } finally {
      _initialized = true;
      _busy = false;
      notifyListeners();
    }
    if (_spotify != null) {
      unawaited(syncSpotifyPlaylists(rethrowErrors: false));
    }
    if (_google != null) {
      unawaited(syncYouTubePlaylists(rethrowErrors: false));
    }
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  // -------------------------------------------------------------------------
  // Spotify

  /// Runs the interactive Spotify PKCE flow in the system browser.
  Future<SpotifySession> connectSpotify() async {
    if (spotifyClientId.isEmpty) {
      throw const AuthException(
        'Spotify is unavailable in this build.',
        code: 'not_configured',
      );
    }
    final session = await _connectSpotifyInteractive();
    unawaited(syncSpotifyPlaylists(rethrowErrors: false));
    return session;
  }

  Future<SpotifySession> _connectSpotifyInteractive() async {
    if (_busy) {
      throw const AuthException(
        'Another account action is still running.',
        code: 'busy',
      );
    }
    _setBusy(true, 'spotify');
    try {
      final pkce = generatePkceCodes();
      final authorizeUri = buildSpotifyAuthorizeUri(
        clientId: spotifyClientId,
        redirectUri: spotifyRedirectUri,
        pkce: pkce,
      );
      final redirectFuture = _awaitRedirect(
        matches: (uri) => uri.scheme == 'sonelix' &&
            uri.authority == 'oauth' && uri.path == '/spotify' &&
            !uri.hasFragment && constantTimeEquals(
              uri.queryParameters['state'] ?? '', pkce.state,
            ),
        timeout: const Duration(minutes: 5),
      );
      final opened = await _openBrowser(authorizeUri);
      if (!opened) {
        throw const AuthException(
          'Could not open the system browser for Spotify sign-in.',
          code: 'browser_unavailable',
        );
      }
      final redirect = await redirectFuture;
      if (redirect == null) {
        throw const AuthException(
          'Spotify sign-in timed out before the browser returned.',
          code: 'timeout',
        );
      }
      final params = redirect.queryParameters;
      if (redirect.queryParametersAll.values.any((values) => values.length != 1) ||
          !constantTimeEquals(params['state'] ?? '', pkce.state)) {
        throw const AuthException(
          'Spotify sign-in was rejected because the security state did not match.',
          code: 'state_mismatch',
        );
      }
      final providerError = params['error'];
      if (providerError != null && providerError.isNotEmpty) {
        final description = params['error_description'];
        throw AuthException(
          description != null && description.isNotEmpty
              ? 'Spotify sign-in failed: $description'
              : 'Spotify sign-in was declined ($providerError).',
          code: providerError,
        );
      }
      final code = params['code'];
      if (code == null || code.isEmpty) {
        throw const AuthException(
          'Spotify did not return an authorization code.',
          code: 'missing_code',
        );
      }

      final client = _newHttpClient();
      late final OAuthTokenResponse token;
      String? displayName;
      String? avatarUrl;
      String? userId;
      try {
        token = await exchangeSpotifyCode(
          client: client,
          clientId: spotifyClientId,
          code: code,
          redirectUri: spotifyRedirectUri,
          codeVerifier: pkce.verifier,
        );
        try {
          final profileResponse = await client.get(
            Uri.https('api.spotify.com', '/v1/me'),
            headers: <String, String>{
              'Authorization': 'Bearer ${token.accessToken}',
              'Accept': 'application/json',
            },
          );
          if (profileResponse.statusCode == 403 || profileResponse.statusCode == 429) {
            _decodeSpotifyResponse(profileResponse);
          }
          if (profileResponse.statusCode == 200) {
            final decoded = jsonDecode(profileResponse.body);
            if (decoded is Map<String, dynamic>) {
              displayName = decoded['display_name'] as String?;
              userId = decoded['id'] as String?;
              final images = decoded['images'];
              if (images is List && images.isNotEmpty && images.first is Map) {
                avatarUrl = (images.first as Map)['url'] as String?;
              }
            }
          }
        } on AuthException {
          rethrow;
        } on Exception {
          // Profile details are optional; the tokens remain usable without them.
        }
      } finally {
        client.close();
      }

      final scopeText = token.scope ?? kSpotifyScopes.join(' ');
      final session = SpotifySession(
        accessToken: token.accessToken,
        refreshToken: token.refreshToken ?? '',
        expiresAt: _now().add(Duration(seconds: token.expiresIn)),
        displayName: displayName,
        avatarUrl: avatarUrl,
        userId: userId,
        scopes: scopeText
            .split(' ')
            .where((scope) => scope.isNotEmpty)
            .toList(growable: false),
      );
      await _saveSpotifySession(session);
      _spotify = session;
      _spotifySyncError = null;
      _error = null;
      return session;
    } on AuthException catch (e) {
      _error = e.message;
      rethrow;
    } catch (e) {
      _error = 'Spotify sign-in failed. Check your browser and connection and try again.';
      throw AuthException(_error!);
    } finally {
      _setBusy(false, null);
    }
  }

  Future<SpotifySession> _refreshSpotifySession(SpotifySession session) async {
    if (session.refreshToken.isEmpty) {
      throw const AuthException(
        'Spotify session expired. Connect your account again.',
        code: 'invalid_grant',
      );
    }
    final client = _newHttpClient();
    try {
      final token = await refreshSpotifyAccessToken(
        client: client,
        clientId: spotifyClientId,
        refreshToken: session.refreshToken,
      );
      return session.copyWith(
        accessToken: token.accessToken,
        refreshToken: token.refreshToken ?? session.refreshToken,
        expiresAt: _now().add(Duration(seconds: token.expiresIn)),
        scopes: token.scope != null && token.scope!.isNotEmpty
            ? token.scope!
                  .split(' ')
                  .where((scope) => scope.isNotEmpty)
                  .toList(growable: false)
            : session.scopes,
      );
    } finally {
      client.close();
    }
  }

  Future<String> _ensureValidSpotifyAccessToken({bool force = false}) async {
    final current = _spotify;
    if (current == null) {
      throw const AuthException(
        'Connect a Spotify account first.',
        code: 'not_connected',
      );
    }
    if (!force && !current.isExpiredAt(_now())) return current.accessToken;
    final refreshed = await _refreshSpotifySession(current);
    if (!identical(_spotify, current)) {
      throw const AuthException('Spotify account changed.');
    }
    _spotify = refreshed;
    await _saveSpotifySession(refreshed);
    notifyListeners();
    return refreshed.accessToken;
  }

  /// Fetches every Spotify playlist, following `next` links.
  Future<List<SpotifyPlaylist>> _fetchSpotifyPlaylists(
    String accessToken,
  ) async {
    final client = _newHttpClient();
    try {
      return await collectNextUrlPages<SpotifyPlaylist>(
        fetchPage: (uri) => _spotifyGetJson(client, uri, accessToken),
        firstPage: Uri.https('api.spotify.com', '/v1/me/playlists', <String, String>{
          'limit': '50',
        }),
        parseItems: parseSpotifyPlaylistsPage,
      );
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> _spotifyGetJson(
    http.Client client,
    Uri uri,
    String accessToken,
  ) async {
    if (uri.scheme != 'https' || uri.authority != 'api.spotify.com' ||
        !const ['/v1/me/playlists', '/v1/me/tracks'].contains(uri.path)) {
      throw const AuthException('Invalid Spotify page address.');
    }
    final response = await client.get(
      uri,
      headers: <String, String>{
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/json',
      },
    );
    return _decodeSpotifyResponse(response);
  }

  Map<String, dynamic> _decodeSpotifyResponse(http.Response response) {
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) json = decoded;
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200) {
      if (json == null) {
        throw const AuthException('Spotify returned an unreadable response.');
      }
      return json;
    }
    if (response.statusCode == 401) {
      throw const AuthException(
        'Spotify session expired. Connect your account again.',
        code: 'unauthorized',
      );
    }
    String? detail;
    if (json != null) {
      final error = json['error'];
      if (error is Map && error['message'] is String) {
        detail = error['message'] as String;
      }
    }
    final error = json?['error'];
    final reason = error is Map ? error['reason'] : null;
    if (response.statusCode == 429) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      final limit = reason == 'QUOTA_EXCEEDED' ? 'app quota' : 'rate limit';
      throw AuthException(
        'Spotify $limit reached. Try again ${seconds == null ? 'later' : 'in $seconds seconds'}.',
        code: 'limited',
      );
    }
    if (response.statusCode == 403) {
      final message = detail?.toLowerCase() ?? '';
      throw AuthException(
        reason == 'PREMIUM_REQUIRED' || message.contains('premium')
            ? 'Spotify requires Premium for this request. On the Personal tier, the app owner needs active Premium.'
            : message.contains('scope')
            ? 'Disconnect Spotify and reconnect to grant read access to playlists and saved tracks.'
            : 'Spotify denied access. Personal apps require an owner with Premium and only allow the owner and up to five invited users. Check your invitation and permissions.',
        code: 'forbidden',
      );
    }
    throw AuthException(
      'Spotify request failed (HTTP ${response.statusCode})'
      '${detail == null ? '' : ': $detail'}.',
    );
  }

  Future<void> _saveSpotifySession(SpotifySession session) async {
    await _store.write(AuthKeys.spotifyAccessToken, session.accessToken);
    await _store.write(AuthKeys.spotifyRefreshToken, session.refreshToken);
    await _store.write(
      AuthKeys.spotifyTokenExpiry,
      session.expiresAt.toUtc().toIso8601String(),
    );
    if (session.displayName != null) {
      await _store.write(AuthKeys.spotifyDisplayName, session.displayName!);
    }
    if (session.avatarUrl != null) {
      await _store.write(AuthKeys.spotifyAvatarUrl, session.avatarUrl!);
    }
    if (session.userId != null) {
      await _store.write(AuthKeys.spotifyUserId, session.userId!);
    }
    await _store.write(AuthKeys.spotifyScopes, session.scopes.join(' '));
  }

  Future<SpotifySession?> _restoreSpotifySession() async {
    final accessToken = await _store.read(AuthKeys.spotifyAccessToken);
    if (accessToken == null || accessToken.isEmpty) return null;
    final refreshToken = await _store.read(AuthKeys.spotifyRefreshToken) ?? '';
    final scopesRaw = await _store.read(AuthKeys.spotifyScopes) ?? '';
    var session = SpotifySession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt:
          _parseDate(await _store.read(AuthKeys.spotifyTokenExpiry)) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      displayName: await _store.read(AuthKeys.spotifyDisplayName),
      avatarUrl: await _store.read(AuthKeys.spotifyAvatarUrl),
      userId: await _store.read(AuthKeys.spotifyUserId),
      scopes: scopesRaw
          .split(' ')
          .where((scope) => scope.isNotEmpty)
          .toList(growable: false),
    );
    if (!session.isExpiredAt(_now())) return session;
    try {
      session = await _refreshSpotifySession(session);
      await _saveSpotifySession(session);
      return session;
    } on AuthException catch (e) {
      if (e.code == 'invalid_grant') {
        await _clearSpotifyStorage();
        return null;
      }
      // Transient failure: keep the stored session so a later sync can retry.
      return session;
    } catch (_) {
      return session;
    }
  }

  /// Refreshes the session if needed and reads every Spotify playlist.
  Future<SpotifySyncSummary?> syncSpotifyPlaylists({
    bool rethrowErrors = true,
  }) async {
    if (_spotify == null) {
      if (rethrowErrors) {
        throw const AuthException(
          'Connect a Spotify account first.',
          code: 'not_connected',
        );
      }
      return null;
    }
    if (_syncingSpotify) return _lastSpotifySummary;
    final generation = _spotifyGeneration;
    _syncingSpotify = true;
    _spotifySyncError = null;
    notifyListeners();
    try {
      Future<(List<SpotifyPlaylist>, int?)> readLibrary(String token) async {
        final playlists = await _fetchSpotifyPlaylists(token);
        if (generation != _spotifyGeneration ||
            _spotify?.scopes.contains('user-library-read') != true) {
          return (playlists, null);
        }
        final client = _newHttpClient();
        try {
          final saved = await _spotifyGetJson(client,
              Uri.https('api.spotify.com', '/v1/me/tracks', {'limit': '1'}), token);
          final total = saved['total'];
          if (total is! int || total < 0) {
            throw const AuthException('Spotify did not return a saved track count.');
          }
          return (playlists, total);
        } finally {
          client.close();
        }
      }
      late final (List<SpotifyPlaylist>, int?) library;
      try {
        library = await readLibrary(await _ensureValidSpotifyAccessToken());
      } on AuthException catch (e) {
        if (generation != _spotifyGeneration) return null;
        if (e.code != 'unauthorized') rethrow;
        library = await readLibrary(await _ensureValidSpotifyAccessToken(force: true));
      }
      if (generation != _spotifyGeneration) return null;
      final (playlists, savedCount) = library;
      final now = _now();
      final trackCount = playlists.fold<int>(
        0,
        (sum, playlist) => sum + playlist.trackCount,
      );
      final summary = SpotifySyncSummary(
        savedTrackCount: savedCount,
        playlistCount: playlists.length,
        trackCount: trackCount,
        syncedAt: now,
      );
      _spotifyPlaylists = List<SpotifyPlaylist>.unmodifiable(playlists);
      _spotifyLastSync = now;
      _lastSpotifySummary = summary;
      await _store.write(
        AuthKeys.spotifyLastSync,
        now.toUtc().toIso8601String(),
      );
      await _store.write(
        AuthKeys.spotifyPlaylistCount,
        '${playlists.length}',
      );
      await _store.write(AuthKeys.spotifyTrackCount, '$trackCount');
      return summary;
    } on AuthException catch (e) {
      if (generation != _spotifyGeneration) return null;
      _spotifySyncError = e.message;
      _error = e.message;
      if (e.code == 'invalid_grant' || e.code == 'unauthorized') {
        await _clearSpotifyStorage();
        _spotify = null;
        _spotifyPlaylists = const <SpotifyPlaylist>[];
        _spotifyLastSync = null;
        _lastSpotifySummary = null;
      }
      if (rethrowErrors) rethrow;
      return null;
    } catch (e) {
      if (generation != _spotifyGeneration) return null;
      _spotifySyncError = 'Spotify sync failed. Check your connection and try again.';
      _error = _spotifySyncError;
      if (rethrowErrors) throw AuthException(_spotifySyncError!);
      return null;
    } finally {
      if (generation == _spotifyGeneration) {
        _syncingSpotify = false;
        notifyListeners();
      }
    }
  }

  Future<void> _clearSpotifyStorage() async {
    for (final key in const <String>[
      AuthKeys.spotifyAccessToken,
      AuthKeys.spotifyRefreshToken,
      AuthKeys.spotifyTokenExpiry,
      AuthKeys.spotifyDisplayName,
      AuthKeys.spotifyAvatarUrl,
      AuthKeys.spotifyUserId,
      AuthKeys.spotifyScopes,
      AuthKeys.spotifyLastSync,
      AuthKeys.spotifyPlaylistCount,
      AuthKeys.spotifyTrackCount,
    ]) {
      await _store.delete(key);
    }
  }

  /// Disconnects Spotify by dropping the stored tokens and cached playlists.
  ///
  /// Spotify has no public token-revocation endpoint for public PKCE clients;
  /// removing the refresh token locally ends the app's access.
  Future<void> disconnectSpotify() async {
    _spotifyGeneration++;
    _syncingSpotify = false;
    if (_error == _spotifySyncError) _error = null;
    _spotify = null;
    await _clearSpotifyStorage();
    _spotifyPlaylists = const <SpotifyPlaylist>[];
    _spotifyLastSync = null;
    _lastSpotifySummary = null;
    _spotifySyncError = null;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Google / YouTube

  /// Runs interactive Google Sign-In with read-only YouTube access.
  Future<GoogleSession> connectGoogle() async {
    final session = await _signInGoogleInteractively();
    unawaited(syncYouTubePlaylists(rethrowErrors: false));
    return session;
  }

  Future<GoogleSession> _signInGoogleInteractively() async {
    if (_busy) {
      throw const AuthException(
        'Another account action is still running.',
        code: 'busy',
      );
    }
    final generation = _googleGeneration;
    _setBusy(true, 'google');
    try {
      final account = await _googleSignIn.signIn();
      if (account == null || generation != _googleGeneration) {
        throw const AuthCancelledException();
      }
      final session = await _sessionFromGoogleAccount(account);
      if (generation != _googleGeneration) throw const AuthCancelledException();
      _google = session;
      _googleSyncError = null;
      _error = null;
      return session;
    } on AuthException catch (e) {
      if (e is! AuthCancelledException) _error = e.message;
      rethrow;
    } catch (e) {
      if (generation != _googleGeneration) throw const AuthCancelledException();
      _error = _googleErrorText(e);
      throw AuthException(_error!);
    } finally {
      if (generation == _googleGeneration) _setBusy(false, null);
    }
  }

  String _googleErrorText(Object error) {
    return 'Google sign-in failed. Check your connection and Google Play services, then try again.';
  }

  Future<GoogleSession> _sessionFromGoogleAccount(
    GoogleSignInAccount account,
  ) async {
    final generation = _googleGeneration;
    final authentication = await account.authentication;
    final accessToken = authentication.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AuthException(
        'Google did not return an access token. Try signing in again.',
        code: 'missing_token',
      );
    }
    final idToken = authentication.idToken;
    final session = GoogleSession(
      accessToken: accessToken,
      idToken: idToken,
      expiresAt:
          parseJwtExpiry(idToken) ??
          _now().toUtc().add(const Duration(minutes: 55)),
      displayName: account.displayName ?? account.email,
      email: account.email,
      photoUrl: account.photoUrl,
    );
    await _writeGoogle(generation, () => _saveGoogleSession(session));
    if (generation != _googleGeneration) {
      throw const AuthCancelledException();
    }
    return session;
  }

  Future<String> _ensureValidGoogleAccessToken({
    bool forceRefresh = false,
  }) async {
    final current = _google;
    if (current == null) {
      throw const AuthException(
        'Connect a Google account first.',
        code: 'not_connected',
      );
    }
    if (!forceRefresh && !current.isExpiredAt(_now())) {
      return current.accessToken;
    }
    GoogleSignInAccount? account;
    try {
      account = await _googleSignIn.signInSilently(
        suppressErrors: false,
        reAuthenticate: forceRefresh,
      );
    } catch (_) {
      account = null;
    }
    if (!identical(_google, current)) throw const AuthCancelledException();
    if (account == null || (current.email != null && current.email != account.email)) {
      throw const AuthException(
        'Google session expired. Reconnect your account.',
        code: 'unauthorized',
      );
    }
    final refreshed = await _sessionFromGoogleAccount(account);
    _google = refreshed;
    notifyListeners();
    return refreshed.accessToken;
  }

  Future<Map<String, dynamic>> _youtubeGet(Uri uri) async {
    final generation = _googleGeneration;
    final token = await _ensureValidGoogleAccessToken();
    final client = _newHttpClient();
    try {
      final response = await client.get(
        uri,
        headers: <String, String>{
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );
      if (generation != _googleGeneration) throw const AuthCancelledException();
      if (response.statusCode == 401) {
        // The token was rejected mid-session: force one silent refresh + retry.
        final refreshed = await _ensureValidGoogleAccessToken(
          forceRefresh: true,
        );
        final retry = await client.get(
          uri,
          headers: <String, String>{
            'Authorization': 'Bearer $refreshed',
            'Accept': 'application/json',
          },
        );
        if (generation != _googleGeneration) throw const AuthCancelledException();
        return _decodeYouTubeResponse(retry);
      }
      return _decodeYouTubeResponse(response);
    } finally {
      client.close();
    }
  }

  Map<String, dynamic> _decodeYouTubeResponse(http.Response response) {
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) json = decoded;
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200) {
      if (json == null) {
        throw const AuthException('YouTube returned an unreadable response.');
      }
      return json;
    }
    String? detail;
    if (json != null) {
      final error = json['error'];
      if (error is Map) {
        if (error['message'] is String) detail = error['message'] as String;
        final errors = error['errors'];
        if (detail == null &&
            errors is List &&
            errors.isNotEmpty &&
            errors.first is Map &&
            (errors.first as Map)['reason'] is String) {
          detail = (errors.first as Map)['reason'] as String;
        }
      }
    }
    if (response.statusCode == 401) {
      throw const AuthException(
        'Google session expired. Reconnect your account.',
        code: 'unauthorized',
      );
    }
    if (response.statusCode == 403) {
      throw AuthException(
        'YouTube refused the request: ${detail ?? 'access denied'}.',
        code: 'forbidden',
      );
    }
    throw AuthException(
      'YouTube request failed (HTTP ${response.statusCode})'
      '${detail == null ? '' : ': $detail'}.',
    );
  }

  Future<List<YouTubePlaylist>> _fetchYouTubePlaylists() {
    return collectNextPageTokenPages<YouTubePlaylist>(
      fetchPage: _youtubeGet,
      firstPage: Uri.https('www.googleapis.com', '/youtube/v3/playlists', <String, String>{
        'part': 'snippet,contentDetails',
        'mine': 'true',
        'maxResults': '50',
      }),
      tokenField: 'nextPageToken',
      parseItems: parseYouTubePlaylistsPage,
    );
  }

  Future<List<YouTubePlaylistItem>> _fetchYouTubePlaylistItems(
    String playlistId,
  ) {
    return collectNextPageTokenPages<YouTubePlaylistItem>(
      fetchPage: _youtubeGet,
      firstPage: Uri.https(
        'www.googleapis.com',
        '/youtube/v3/playlistItems',
        <String, String>{
          'part': 'snippet,contentDetails',
          'playlistId': playlistId,
          'maxResults': '50',
        },
      ),
      tokenField: 'nextPageToken',
      parseItems: parseYouTubePlaylistItemsPage,
    );
  }

  /// Performs a read-only sync of the connected channel's playlists and their
  /// items. Every request is a GET; nothing is written back to YouTube.
  Future<YouTubeSyncSummary?> syncYouTubePlaylists({
    bool rethrowErrors = true,
  }) async {
    if (_google == null) {
      if (rethrowErrors) {
        throw const AuthException(
          'Connect a Google account first.',
          code: 'not_connected',
        );
      }
      return null;
    }
    if (_syncingGoogle) return _lastGoogleSummary;
    final generation = _googleGeneration;
    if (_error == _googleSyncError) _error = null;
    _syncingGoogle = true;
    _googleSyncError = null;
    notifyListeners();
    try {
      final source = await _fetchYouTubePlaylists();
      final pending = <String, List<YouTubePlaylistItem>>{};
      final ids = <String>{};
      for (final playlist in source) {
        if (generation != _googleGeneration) return null;
        final items = await _fetchYouTubePlaylistItems(playlist.id);
        pending[playlist.id] = items;
        ids.addAll(items.map((item) => item.videoId).where((id) => id.isNotEmpty));
      }

      // YouTube mixes courses and music in the same channel. Classify each
      // distinct ID once, using only the Music category (10), not title text.
      // The same call sources each music track's duration.
      final classified = await _classifyVideos(ids, generation);
      final music = classified.music;

      final playlists = <YouTubePlaylist>[];
      final itemsByPlaylist = <String, List<YouTubePlaylistItem>>{};
      for (final playlist in source) {
        final tracks = _withDurations(
          pending[playlist.id]!.where((item) => music.contains(item.videoId)),
          classified.durations,
        );
        if (tracks.isEmpty) continue;
        playlists.add(YouTubePlaylist(
          id: playlist.id,
          title: playlist.title,
          itemCount: tracks.length,
          description: playlist.description,
          thumbnailUrl: tracks.first.thumbnailUrl,
        ));
        itemsByPlaylist[playlist.id] = tracks;
      }
      await _appendLikedMusic(generation, playlists, itemsByPlaylist);
      final totalItems =
          playlists.fold<int>(0, (sum, playlist) => sum + playlist.itemCount);
      final now = _now();
      if (generation != _googleGeneration) return null;
      final summary = YouTubeSyncSummary(
        playlistCount: playlists.length,
        trackCount: totalItems,
        syncedAt: now,
        playlists: List<YouTubePlaylist>.unmodifiable(playlists),
      );
      _youtubePlaylists = List<YouTubePlaylist>.unmodifiable(playlists);
      _youtubeItemsByPlaylist =
          Map<String, List<YouTubePlaylistItem>>.unmodifiable(itemsByPlaylist);
      _googleLastSync = now;
      _lastGoogleSummary = summary;
      await _writeGoogle(generation, () async {
        await _store.write(AuthKeys.googleLastSync, now.toUtc().toIso8601String());
        await _store.write(AuthKeys.googlePlaylistCount, '${playlists.length}');
        await _store.write(AuthKeys.googleTrackCount, '$totalItems');
        await _store.write(
          AuthKeys.googlePlaylistsJson,
          jsonEncode(playlists.take(50).map((playlist) => playlist.toJson()).toList()),
        );
      });
      if (generation != _googleGeneration) return null;
      return summary;
    } on AuthException catch (e) {
      if (generation != _googleGeneration) return null;
      _googleSyncError = e.message;
      _error = e.message;
      if (rethrowErrors) rethrow;
      return null;
    } catch (e) {
      if (generation != _googleGeneration) return null;
      _googleSyncError = 'YouTube sync failed. Check your connection and try again.';
      _error = _googleSyncError;
      if (rethrowErrors) throw AuthException(_googleSyncError!);
      return null;
    } finally {
      if (generation == _googleGeneration) {
        _syncingGoogle = false;
        notifyListeners();
      }
    }
  }

  /// Classifies [videoIds] with one `videos.list` call per 50-ID batch,
  /// returning the subset YouTube marks as Music (category 10) plus each
  /// music track's duration. `playlistItems` does not expose duration, so this
  /// is the only official place to source it. Batches keep quota predictable.
  Future<({Set<String> music, Map<String, Duration> durations})>
  _classifyVideos(Iterable<String> videoIds, int generation) async {
    final unique = videoIds.toSet().toList();
    final music = <String>{};
    final durations = <String, Duration>{};
    for (var i = 0; i < unique.length; i += 50) {
      if (generation != _googleGeneration) {
        throw const AuthCancelledException();
      }
      final batch = unique.sublist(
        i,
        i + 50 < unique.length ? i + 50 : unique.length,
      );
      final page = await _youtubeGet(
        Uri.https(
          'www.googleapis.com',
          '/youtube/v3/videos',
          <String, String>{
            'part': 'snippet,contentDetails',
            'fields': 'items(id,snippet(categoryId),contentDetails(duration))',
            'id': batch.join(','),
          },
        ),
      );
      if (generation != _googleGeneration) {
        throw const AuthCancelledException();
      }
      final rows = page['items'];
      if (rows is! List) {
        throw const AuthException('Could not check YouTube music categories.');
      }
      for (final row in rows) {
        if (row is! Map) continue;
        final snippet = row['snippet'];
        final id = row['id'];
        if (id is! String) continue;
        if (snippet is Map && snippet['categoryId'] == '10') {
          music.add(id);
          final contentDetails = row['contentDetails'];
          final duration = _parseYouTubeDuration(
            contentDetails is Map ? contentDetails['duration'] : null,
          );
          if (duration != null) durations[id] = duration;
        }
      }
    }
    return (music: music, durations: durations);
  }

  /// Copies [items], attaching the duration from [durations] when present.
  static List<YouTubePlaylistItem> _withDurations(
    Iterable<YouTubePlaylistItem> items,
    Map<String, Duration> durations,
  ) => List<YouTubePlaylistItem>.unmodifiable(
    items.map((item) {
      final duration = durations[item.videoId];
      return duration == null ? item : item.withDuration(duration);
    }),
  );

  /// Appends the user's liked music as a synthetic playlist.
  ///
  /// `playlists.list` never returns system playlists, so the official route is
  /// `channels.list` -> `relatedPlaylists.likes` (the "LL" playlist) ->
  /// `playlistItems.list`. Liked music is optional: any provider refusal,
  /// unreadable shape or empty result skips it without failing the whole
  /// sync, and nothing outside these official GET endpoints is attempted.
  Future<void> _appendLikedMusic(
    int generation,
    List<YouTubePlaylist> playlists,
    Map<String, List<YouTubePlaylistItem>> itemsByPlaylist,
  ) async {
    if (playlists.any((playlist) => playlist.isLikedMusic)) return;
    String? likesPlaylistId;
    try {
      final channel = await _youtubeGet(
        Uri.https(
          'www.googleapis.com',
          '/youtube/v3/channels',
          <String, String>{'part': 'contentDetails', 'mine': 'true'},
        ),
      );
      if (generation != _googleGeneration) return;
      final rows = channel['items'];
      if (rows is List && rows.isNotEmpty && rows.first is Map) {
        final details = (rows.first as Map)['contentDetails'];
        final related = details is Map ? details['relatedPlaylists'] : null;
        if (related is Map && related['likes'] is String) {
          likesPlaylistId = related['likes'] as String;
        }
      }
    } on AuthException {
      return;
    }
    if (generation != _googleGeneration) return;
    if (likesPlaylistId == null || likesPlaylistId.isEmpty) return;
    List<YouTubePlaylistItem> liked;
    try {
      liked = await _fetchYouTubePlaylistItems(likesPlaylistId);
    } on AuthException {
      return;
    }
    if (generation != _googleGeneration) return;
    final ({Set<String> music, Map<String, Duration> durations}) classified;
    try {
      classified = await _classifyVideos(
        liked.map((item) => item.videoId),
        generation,
      );
    } on AuthException {
      return;
    }
    if (generation != _googleGeneration) return;
    final tracks = _withDurations(
      liked.where((item) => classified.music.contains(item.videoId)),
      classified.durations,
    );
    if (tracks.isEmpty) return;
    playlists.add(
      YouTubePlaylist(
        id: likesPlaylistId,
        title: 'Liked music',
        itemCount: tracks.length,
        isLikedMusic: true,
        thumbnailUrl: tracks.first.thumbnailUrl,
      ),
    );
    itemsByPlaylist[likesPlaylistId] = tracks;
  }

  Future<void> _saveGoogleSession(GoogleSession session) async {
    await _store.write(AuthKeys.googleAccessToken, session.accessToken);
    if (session.idToken != null) {
      await _store.write(AuthKeys.googleIdToken, session.idToken!);
    }
    if (session.displayName != null) {
      await _store.write(AuthKeys.googleProfileName, session.displayName!);
    }
    if (session.photoUrl != null) {
      await _store.write(AuthKeys.googleProfilePhoto, session.photoUrl!);
    }
    if (session.email != null) {
      await _store.write(AuthKeys.googleEmail, session.email!);
    }
    await _store.write(
      AuthKeys.googleTokenExpiry,
      session.expiresAt.toUtc().toIso8601String(),
    );
  }

  Future<GoogleSession?> _restoreGoogleSession() async {
    final generation = _googleGeneration;
    final accessToken = await _store.read(AuthKeys.googleAccessToken);
    if (accessToken == null || accessToken.isEmpty) return null;
    final session = GoogleSession(
      accessToken: accessToken,
      idToken: await _store.read(AuthKeys.googleIdToken),
      expiresAt:
          _parseDate(await _store.read(AuthKeys.googleTokenExpiry)) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      displayName: await _store.read(AuthKeys.googleProfileName),
      email: await _store.read(AuthKeys.googleEmail),
      photoUrl: await _store.read(AuthKeys.googleProfilePhoto),
    );
    if (!session.isExpiredAt(_now())) return session;
    try {
      final account = await _googleSignIn.signInSilently();
      if (generation != _googleGeneration) return null;
      if (account != null && (session.email == null || account.email == session.email)) {
        return await _sessionFromGoogleAccount(account);
      }
    } catch (_) {
      // Keep the stored profile so the UI can ask for reconnect.
    }
    return session;
  }

  Future<void> _clearGoogleStorage() async {
    for (final key in const <String>[
      AuthKeys.googleAccessToken,
      AuthKeys.googleIdToken,
      AuthKeys.googleProfileName,
      AuthKeys.googleProfilePhoto,
      AuthKeys.googleEmail,
      AuthKeys.googleTokenExpiry,
      AuthKeys.googleLastSync,
      AuthKeys.googlePlaylistCount,
      AuthKeys.googleTrackCount,
      AuthKeys.googlePlaylistsJson,
    ]) {
      await _store.delete(key);
    }
  }

  /// Switches to a different Google account by revoking the old session and
  /// showing the system account picker again.
  Future<GoogleSession> switchGoogleAccount() async {
    if (_busy) {
      throw const AuthException(
        'Another account action is still running.',
        code: 'busy',
      );
    }
    await disconnectGoogle();
    return connectGoogle();
  }

  /// Revokes the Google grant and removes every stored Google token/profile.
  Future<void> disconnectGoogle() async {
    final generation = ++_googleGeneration;
    _syncingGoogle = false;
    _google = null;
    _youtubePlaylists = const [];
    _youtubeItemsByPlaylist = const {};
    _googleLastSync = null;
    _lastGoogleSummary = null;
    if (_error == _googleSyncError) _error = null;
    _googleSyncError = null;
    _setBusy(true, 'google');
    try {
      await _writeGoogle(generation, _clearGoogleStorage);
      try {
        await _googleSignIn.disconnect();
      } catch (_) {
        // Revocation needs Google Play services; local cleanup still runs.
      }
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Best-effort for the same reason.
      }
    } finally {
      _setBusy(false, null);
    }
  }
}

/// Reads the stored Google profile name, or returns null when disconnected.
Future<String?> googleIsConnected({KeyValueStore? store}) async {
  final target = store ?? SecureKeyValueStore();
  final name = await target.read(AuthKeys.googleProfileName);
  return name != null && name.isNotEmpty ? name : null;
}
