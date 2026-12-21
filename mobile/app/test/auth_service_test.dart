import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ytm_mobile/src/data/auth_service.dart';
import 'package:ytm_mobile/src/data/oauth_links.dart';

class MemoryStore implements KeyValueStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

Future<void> waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) {
      throw StateError('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixedNow = DateTime.utc(2026, 12, 17, 12);

  group('PKCE', () {
    test('generates a 512-bit verifier, S256 challenge, and random state', () {
      final codes = generatePkceCodes(random: Random(42));
      expect(codes.verifier.length, 86);
      expect(
        RegExp(r'^[A-Za-z0-9_-]{43,128}$').hasMatch(codes.verifier),
        isTrue,
      );
      final expectedChallenge = base64Url
          .encode(sha256.convert(ascii.encode(codes.verifier)).bytes)
          .replaceAll('=', '');
      expect(codes.challenge, expectedChallenge);
      expect(codes.challenge.contains('='), isFalse);
      expect(codes.challenge.length, 43);
      expect(codes.state.length, 43);
      expect(codes.state.contains('='), isFalse);

      final other = generatePkceCodes(random: Random(43));
      expect(other.verifier, isNot(codes.verifier));
      expect(other.state, isNot(codes.state));
    });

    test('uses Random.secure by default for fresh values', () {
      final first = generatePkceCodes();
      final second = generatePkceCodes();
      expect(first.verifier, isNot(second.verifier));
      expect(first.state, isNot(second.state));
    });

    test('constantTimeEquals compares complete strings', () {
      expect(constantTimeEquals('abc', 'abc'), isTrue);
      expect(constantTimeEquals('abc', 'abd'), isFalse);
      expect(constantTimeEquals('abc', 'abcd'), isFalse);
    });

    test('authorization URL carries S256 PKCE and read-only scopes', () {
      final codes = generatePkceCodes(random: Random(7));
      final uri = buildSpotifyAuthorizeUri(
        clientId: 'client-123',
        redirectUri: kSpotifyRedirectUri,
        pkce: codes,
      );
      expect(uri.host, 'accounts.spotify.com');
      expect(uri.path, '/authorize');
      final params = uri.queryParameters;
      expect(params['response_type'], 'code');
      expect(params['client_id'], 'client-123');
      expect(params['redirect_uri'], 'sonelix://oauth/spotify');
      expect(params['state'], codes.state);
      expect(params['code_challenge'], codes.challenge);
      expect(params['code_challenge_method'], 'S256');
      final scopes = params['scope']!.split(' ');
      expect(scopes, contains('playlist-read-private'));
      expect(scopes, isNot(contains('playlist-read-collaborative')));
      expect(scopes, contains('user-library-read'));
      expect(scopes, isNot(contains('user-top-read')));
      expect(scopes.any((scope) => scope.contains('modify')), isFalse);
    });
  });

  group('Spotify token endpoint', () {
    test('exchangeSpotifyCode sends verifier fields and no secret', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'access_token': 'access-token-1',
            'token_type': 'Bearer',
            'expires_in': 3600,
            'refresh_token': 'refresh-token-1',
            'scope': 'playlist-read-private user-read-private',
          }),
          200,
        );
      });
      final token = await exchangeSpotifyCode(
        client: client,
        clientId: 'client-123',
        code: 'auth-code',
        redirectUri: 'sonelix://oauth/spotify',
        codeVerifier: 'verifier-abc',
      );
      expect(captured.method, 'POST');
      expect(captured.url.toString(), 'https://accounts.spotify.com/api/token');
      expect(
        captured.headers['Content-Type'],
        contains('application/x-www-form-urlencoded'),
      );
      final body = Uri.splitQueryString(captured.body);
      expect(body['grant_type'], 'authorization_code');
      expect(body['code'], 'auth-code');
      expect(body['redirect_uri'], 'sonelix://oauth/spotify');
      expect(body['client_id'], 'client-123');
      expect(body['code_verifier'], 'verifier-abc');
      expect(body.containsKey('client_secret'), isFalse);
      expect(token.accessToken, 'access-token-1');
      expect(token.refreshToken, 'refresh-token-1');
      expect(token.expiresIn, 3600);
      expect(token.scope, 'playlist-read-private user-read-private');
    });

    test('refreshSpotifyAccessToken uses refresh_token grant only', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'access_token': 'access-token-2',
            'expires_in': 3600,
          }),
          200,
        );
      });
      final token = await refreshSpotifyAccessToken(
        client: client,
        clientId: 'client-123',
        refreshToken: 'refresh-token-1',
      );
      final body = Uri.splitQueryString(captured.body);
      expect(body['grant_type'], 'refresh_token');
      expect(body['refresh_token'], 'refresh-token-1');
      expect(body['client_id'], 'client-123');
      expect(body.containsKey('client_secret'), isFalse);
      expect(token.accessToken, 'access-token-2');
      expect(token.refreshToken, isNull);
    });

    test('invalid_grant error keeps provider code and friendly message', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, dynamic>{
            'error': 'invalid_grant',
            'error_description': 'Refresh token revoked',
          }),
          400,
        ),
      );
      await expectLater(
        refreshSpotifyAccessToken(
          client: client,
          clientId: 'client-123',
          refreshToken: 'stale',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'invalid_grant')
              .having(
                (e) => e.message,
                'message',
                contains('Spotify session expired'),
              ),
        ),
      );
    });
  });

  group('pagination helpers', () {
    test('collectNextPageTokenPages follows nextPageToken to the end', () async {
      final requested = <Uri>[];
      final results = await collectNextPageTokenPages<String>(
        fetchPage: (uri) async {
          requested.add(uri);
          final token = uri.queryParameters['pageToken'];
          if (token == null) {
            return <String, dynamic>{
              'items': <String>['a'],
              'nextPageToken': 'page-2',
            };
          }
          if (token == 'page-2') {
            return <String, dynamic>{
              'items': <String>['b'],
              'nextPageToken': 'page-3',
            };
          }
          expect(token, 'page-3');
          return <String, dynamic>{
            'items': <String>['c'],
          };
        },
        firstPage: Uri.https('www.googleapis.com', '/youtube/v3/playlists', {
          'part': 'snippet,contentDetails',
          'mine': 'true',
          'maxResults': '50',
        }),
        tokenField: 'nextPageToken',
        parseItems: (json) =>
            (json['items'] as List<dynamic>).cast<String>(),
      );
      expect(results, <String>['a', 'b', 'c']);
      expect(requested.length, 3);
      expect(requested[0].queryParameters.containsKey('pageToken'), isFalse);
      expect(requested[1].queryParameters['pageToken'], 'page-2');
      expect(requested[2].queryParameters['pageToken'], 'page-3');
      expect(requested[2].queryParameters['mine'], 'true');
    });

    test('collectNextPageTokenPages honors the maxPages guard', () async {
      var calls = 0;
      final results = await collectNextPageTokenPages<int>(
        fetchPage: (uri) async {
          calls++;
          return <String, dynamic>{
            'items': <int>[calls],
            'nextPageToken': 'more',
          };
        },
        firstPage: Uri.https('www.googleapis.com', '/youtube/v3/playlists'),
        tokenField: 'nextPageToken',
        parseItems: (json) => (json['items'] as List<dynamic>).cast<int>(),
        maxPages: 2,
      );
      expect(results, <int>[1, 2]);
      expect(calls, 2);
    });

    test('collectNextUrlPages follows Spotify next links until null', () async {
      final requested = <Uri>[];
      final results = await collectNextUrlPages<String>(
        fetchPage: (uri) async {
          requested.add(uri);
          if (requested.length == 1) {
            return <String, dynamic>{
              'items': <String>['first'],
              'next': 'https://api.spotify.com/v1/me/playlists?offset=1&limit=1',
            };
          }
          return <String, dynamic>{
            'items': <String>['second'],
            'next': null,
          };
        },
        firstPage: Uri.https('api.spotify.com', '/v1/me/playlists', {
          'limit': '1',
        }),
        parseItems: (json) =>
            (json['items'] as List<dynamic>).cast<String>(),
      );
      expect(results, <String>['first', 'second']);
      expect(requested.length, 2);
      expect(requested[1].queryParameters['offset'], '1');
    });
  });

  group('response parsers', () {
    test('parseSpotifyPlaylistsPage reads names, counts, images, owner', () {
      final playlists = parseSpotifyPlaylistsPage(<String, dynamic>{
        'items': <dynamic>[
          <String, dynamic>{
            'id': 'pl-1',
            'name': 'Road Trip',
            'tracks': <String, dynamic>{'total': 12},
            'images': <dynamic>[
              <String, dynamic>{'url': 'https://img.test/pl1.jpg'},
            ],
            'owner': <String, dynamic>{'display_name': 'Listener'},
          },
          <String, dynamic>{'id': null, 'name': 'Removed'},
        ],
      });
      expect(playlists.length, 1);
      expect(playlists.single.id, 'pl-1');
      expect(playlists.single.name, 'Road Trip');
      expect(playlists.single.trackCount, 12);
      expect(playlists.single.imageUrl, 'https://img.test/pl1.jpg');
      expect(playlists.single.ownerName, 'Listener');
    });

    test('parseYouTubePlaylistsPage reads snippets and item counts', () {
      final playlists = parseYouTubePlaylistsPage(<String, dynamic>{
        'items': <dynamic>[
          <String, dynamic>{
            'id': 'ytpl-1',
            'snippet': <String, dynamic>{
              'title': 'Favorites',
              'description': 'Read-only list',
              'thumbnails': <String, dynamic>{
                'high': <String, dynamic>{'url': 'https://img.test/yt1.jpg'},
              },
            },
            'contentDetails': <String, dynamic>{'itemCount': 4},
          },
        ],
      });
      expect(playlists.single.id, 'ytpl-1');
      expect(playlists.single.title, 'Favorites');
      expect(playlists.single.description, 'Read-only list');
      expect(playlists.single.itemCount, 4);
      expect(playlists.single.thumbnailUrl, 'https://img.test/yt1.jpg');
    });

    test('parseYouTubePlaylistItemsPage reads video ids and skips gaps', () {
      final items = parseYouTubePlaylistItemsPage(<String, dynamic>{
        'items': <dynamic>[
          <String, dynamic>{
            'snippet': <String, dynamic>{
              'title': 'Track One',
              'playlistId': 'ytpl-1',
              'position': 0,
              'resourceId': <String, dynamic>{'videoId': 'vid-1'},
              'videoOwnerChannelTitle': 'Artist A',
              'thumbnails': <String, dynamic>{
                'medium': <String, dynamic>{'url': 'https://img.test/v1.jpg'},
              },
            },
          },
          <String, dynamic>{
            'snippet': <String, dynamic>{
              'title': 'Deleted video',
              'playlistId': 'ytpl-1',
              'resourceId': <String, dynamic>{},
            },
          },
        ],
      });
      expect(items.length, 1);
      expect(items.single.videoId, 'vid-1');
      expect(items.single.title, 'Track One');
      expect(items.single.playlistId, 'ytpl-1');
      expect(items.single.channelTitle, 'Artist A');
      expect(items.single.thumbnailUrl, 'https://img.test/v1.jpg');
    });

    test('playlistItems items carry no duration; withDuration attaches it', () {
      // The playlistItems resource has no duration field, so parsing yields
      // null; the sync sources duration from videos.list and attaches it via
      // withDuration (end-to-end coverage lives in youtube_library_test.dart).
      final parsed = parseYouTubePlaylistItemsPage(<String, dynamic>{
        'items': <dynamic>[
          <String, dynamic>{
            'snippet': <String, dynamic>{
              'title': 'Track',
              'playlistId': 'ytpl-1',
              'resourceId': <String, dynamic>{'videoId': 'vid-1'},
              'videoOwnerChannelTitle': 'Artist A',
            },
          },
        ],
      }).single;
      expect(parsed.duration, isNull);
      final timed = parsed.withDuration(
        const Duration(minutes: 3, seconds: 24),
      );
      expect(timed.duration, const Duration(minutes: 3, seconds: 24));
      expect(timed.videoId, 'vid-1');
      expect(timed.title, 'Track');
      expect(timed.playlistId, 'ytpl-1');
      expect(timed.channelTitle, 'Artist A');
    });

    test('parseJwtExpiry reads the exp claim and rejects malformed tokens', () {
      final payload = base64Url
          .encode(utf8.encode(jsonEncode(<String, dynamic>{'exp': 1893456000})))
          .replaceAll('=', '');
      final jwt = 'header.$payload.signature';
      expect(
        parseJwtExpiry(jwt),
        DateTime.fromMillisecondsSinceEpoch(1893456000 * 1000, isUtc: true),
      );
      expect(parseJwtExpiry('not-a-jwt'), isNull);
      expect(parseJwtExpiry(null), isNull);
    });
  });

  group('Spotify PKCE flow', () {
    test('a 401 refreshes once and persists the rotated refresh token', () async {
      final store = MemoryStore();
      store.values[AuthKeys.spotifyAccessToken] = 'stale';
      store.values[AuthKeys.spotifyRefreshToken] = 'original';
      store.values[AuthKeys.spotifyTokenExpiry] =
          fixedNow.add(const Duration(hours: 1)).toIso8601String();
      final calls = <String>[];
      final service = AuthService(
        store: store,
        now: () => fixedNow,
        httpClientFactory: () => MockClient((r) async {
          calls.add(r.url.path);
          if (r.url.path == '/api/token') {
            expect(r.bodyFields['refresh_token'], 'original');
            return http.Response('{"access_token":"new","refresh_token":"rotated","expires_in":3600}', 200);
          }
          if (r.headers['Authorization'] == 'Bearer stale') return http.Response('{}', 401);
          expect(r.headers['Authorization'], 'Bearer new');
          return http.Response('{"items":[],"next":null}', 200);
        }),
      );
      await service.initialize();
      await waitFor(() => !service.syncingSpotify);
      expect(calls, ['/v1/me/playlists', '/api/token', '/v1/me/playlists']);
      expect(store.values[AuthKeys.spotifyRefreshToken], 'rotated');
      expect(service.lastSpotifySummary?.playlistCount, 0);
    });

    test('disconnect ignores late failures from an old sync', () async {
      final store = MemoryStore();
      store.values[AuthKeys.spotifyAccessToken] = 'old';
      store.values[AuthKeys.spotifyTokenExpiry] =
          fixedNow.add(const Duration(hours: 1)).toIso8601String();
      final response = Completer<http.Response>();
      final started = Completer<void>();
      final service = AuthService(
        store: store,
        now: () => fixedNow,
        httpClientFactory: () => MockClient((r) async {
          started.complete();
          return response.future;
        }),
      );
      await service.initialize();
      await started.future.timeout(const Duration(seconds: 2));
      await service.disconnectSpotify();
      response.completeError(Exception('offline'));
      await waitFor(() => !service.syncingSpotify);
      expect(service.spotifySyncError, isNull);
      expect(service.spotifyConnected, isFalse);
    });

    test('registered app asks only for playlist and saved music reads', () {
      expect(kSpotifyClientId, '137bab1a52d24bb9b31f440020638c62');
      expect(kSpotifyRedirectUri, 'sonelix://oauth/spotify');
      expect(kSpotifyScopes, unorderedEquals(['playlist-read-private', 'user-library-read']));
    });

    for (final (status, reason, expected) in [
      (403, 'FORBIDDEN', 'Personal'),
      (403, 'PREMIUM_REQUIRED', 'Premium'),
      (429, 'QUOTA_EXCEEDED', 'quota'),
      (429, '', 'rate limit'),
    ]) {
      test('Spotify $status $reason keeps the session and explains access', () async {
        final store = MemoryStore();
        store.values[AuthKeys.spotifyAccessToken] = 'valid';
        store.values[AuthKeys.spotifyTokenExpiry] =
            fixedNow.add(const Duration(hours: 1)).toIso8601String();
        final service = AuthService(
          store: store,
          now: () => fixedNow,
          httpClientFactory: () => MockClient((r) async => http.Response(
            jsonEncode({'error': {'reason': reason}}), status,
            headers: {'retry-after': '60'},
          )),
        );
        await service.initialize();
        await waitFor(() => !service.syncingSpotify);
        expect(service.spotifySyncError, contains(expected));
        expect(service.spotifyConnected, isTrue);
      });
    }

    test('connectSpotify exchanges code, stores session, and syncs playlists', () async {
      final store = MemoryStore();
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' && request.url.path == '/api/token') {
          final body = Uri.splitQueryString(request.body);
          expect(body['grant_type'], 'authorization_code');
          expect(body['code'], 'spotify-code');
          expect(body['code_verifier'], isNotEmpty);
          expect(body.containsKey('client_secret'), isFalse);
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'access-1',
              'token_type': 'Bearer',
              'expires_in': 3600,
              'refresh_token': 'refresh-1',
              'scope': 'playlist-read-private user-library-read',
            }),
            200,
          );
        }
        if (request.url.path == '/v1/me/tracks') {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['limit'], '1');
          expect(request.headers['Authorization'], 'Bearer access-1');
          return http.Response('{"items":[],"total":42}', 200);
        }
        if (request.method == 'GET' &&
            request.url.path == '/v1/me') {
          expect(request.headers['Authorization'], 'Bearer access-1');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'user-1',
              'display_name': 'Test Listener',
              'images': <dynamic>[
                <String, dynamic>{'url': 'https://img.test/avatar.jpg'},
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/v1/me/playlists') {
          expect(request.headers['Authorization'], 'Bearer access-1');
          if (request.url.queryParameters['offset'] == null) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'id': 'pl-1',
                    'name': 'First',
                     'items': <String, dynamic>{'total': 3},
                    'images': <dynamic>[
                      <String, dynamic>{'url': 'https://img.test/p1.jpg'},
                    ],
                    'owner': <String, dynamic>{'display_name': 'Test Listener'},
                  },
                ],
                'next':
                    'https://api.spotify.com/v1/me/playlists?offset=1&limit=50',
              }),
              200,
            );
          }
          expect(request.url.queryParameters['offset'], '1');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'items': <dynamic>[
                <String, dynamic>{
                  'id': 'pl-2',
                  'name': 'Second',
                  'tracks': <String, dynamic>{'total': 5},
                  'images': <dynamic>[],
                  'owner': <String, dynamic>{'display_name': 'Test Listener'},
                },
              ],
              'next': null,
            }),
            200,
          );
        }
        return http.Response('unexpected ${request.method} ${request.url}', 500);
      });

      Uri? openedUri;
      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        spotifyClientId: 'test-spotify-client',
        openBrowser: (uri) async {
          openedUri = uri;
          return true;
        },
        awaitRedirect: ({
          required bool Function(Uri uri) matches,
          required Duration timeout,
        }) async {
          await Future<void>.delayed(Duration.zero);
          final state = openedUri!.queryParameters['state']!;
          final redirect = Uri.parse(
            'sonelix://oauth/spotify?code=spotify-code&state=$state',
          );
          expect(matches(redirect), isTrue);
          return redirect;
        },
        googleSignInFactory: () => throw UnimplementedError('unused'),
        now: () => fixedNow,
      );

      var syncNotified = false;
      final syncDone = Completer<void>();
      service.addListener(() {
        if (!service.syncingSpotify &&
            service.lastSpotifySummary != null &&
            !syncDone.isCompleted) {
          syncNotified = true;
          syncDone.complete();
        }
      });

      final session = await service.connectSpotify();
      expect(session.accessToken, 'access-1');
      expect(session.refreshToken, 'refresh-1');
      expect(session.displayName, 'Test Listener');
      expect(session.avatarUrl, 'https://img.test/avatar.jpg');
      expect(session.userId, 'user-1');
      expect(session.expiresAt, fixedNow.add(const Duration(seconds: 3600)));
      expect(
        openedUri!.host,
        'accounts.spotify.com',
      );
      expect(openedUri!.queryParameters['code_challenge_method'], 'S256');

      await syncDone.future.timeout(const Duration(seconds: 3));
      expect(syncNotified, isTrue);
      expect(
        service.spotifyPlaylists.map((playlist) => playlist.id).toList(),
        <String>['pl-1', 'pl-2'],
      );
      expect(service.lastSpotifySummary!.playlistCount, 2);
      expect(service.lastSpotifySummary!.trackCount, 8);
      expect(service.lastSpotifySummary!.savedTrackCount, 42);
      expect(requests.where((r) => r.url.path == '/v1/me/tracks'), hasLength(1));
      expect(store.values[AuthKeys.spotifyAccessToken], 'access-1');
      expect(store.values[AuthKeys.spotifyRefreshToken], 'refresh-1');
      expect(store.values[AuthKeys.spotifyDisplayName], 'Test Listener');
      expect(
        store.values[AuthKeys.spotifyTokenExpiry],
        fixedNow.add(const Duration(seconds: 3600)).toUtc().toIso8601String(),
      );
      expect(store.values[AuthKeys.spotifyPlaylistCount], '2');
      expect(store.values[AuthKeys.spotifyTrackCount], '8');
      expect(store.values[AuthKeys.spotifyLastSync], fixedNow.toIso8601String());

      await service.disconnectSpotify();
      expect(service.spotify, isNull);
      expect(service.spotifyPlaylists, isEmpty);
      expect(store.values.containsKey(AuthKeys.spotifyAccessToken), isFalse);
      expect(store.values.containsKey(AuthKeys.spotifyRefreshToken), isFalse);
      expect(store.values.containsKey(AuthKeys.spotifyLastSync), isFalse);
      final state = openedUri!.queryParameters['state'];
      await service.connectSpotify();
      await waitFor(() => !service.syncingSpotify);
      expect(openedUri!.queryParameters['state'], isNot(state));
      expect(service.spotifyPlaylists, hasLength(2));
    });

    test('rejects a redirect whose state does not match', () async {
      final store = MemoryStore();
      var tokenRequests = 0;
      final client = MockClient((request) async {
        tokenRequests++;
        return http.Response('{}', 500);
      });
      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        spotifyClientId: 'test-spotify-client',
        openBrowser: (_) async => true,
        awaitRedirect: ({
          required bool Function(Uri uri) matches,
          required Duration timeout,
        }) async => Uri.parse(
          'sonelix://oauth/spotify?code=spotify-code&state=wrong-state',
        ),
        googleSignInFactory: () => throw UnimplementedError('unused'),
      );
      await expectLater(
        service.connectSpotify(),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'state_mismatch'),
        ),
      );
      expect(tokenRequests, 0);
      expect(store.values, isEmpty);
      expect(service.spotify, isNull);
    });

    test('reports provider denial without exchanging a code', () async {
      final store = MemoryStore();
      String? state;
      final service = AuthService(
        store: store,
        spotifyClientId: 'test-spotify-client',
        openBrowser: (url) async {
          state = url.queryParameters['state'];
          return true;
        },
        awaitRedirect: ({
          required bool Function(Uri uri) matches,
          required Duration timeout,
        }) async {
          await Future<void>.delayed(Duration.zero);
          return Uri.parse('sonelix://oauth/spotify?error=access_denied&state=$state');
        },
        googleSignInFactory: () => throw UnimplementedError('unused'),
      );
      await expectLater(
        service.connectSpotify(),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'access_denied')
              .having((e) => e.message, 'message', contains('declined')),
        ),
      );
    });

    test('unconfigured builds fail clearly before opening a browser', () async {
      var opened = false;
      final service = AuthService(
        store: MemoryStore(),
        spotifyClientId: '',
        openBrowser: (_) async {
          opened = true;
          return true;
        },
        googleSignInFactory: () => throw UnimplementedError('unused'),
      );
      await expectLater(
        service.connectSpotify(),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'not_configured')
              .having((e) => e.message, 'message', contains('unavailable')),
        ),
      );
      expect(opened, isFalse);
    });

    test('restore refreshes an expired access token and keeps the refresh token', () async {
      final store = MemoryStore();
      store.values[AuthKeys.spotifyAccessToken] = 'old-access';
      store.values[AuthKeys.spotifyRefreshToken] = 'refresh-1';
      store.values[AuthKeys.spotifyDisplayName] = 'Test Listener';
      store.values[AuthKeys.spotifyTokenExpiry] = fixedNow
          .subtract(const Duration(minutes: 5))
          .toIso8601String();
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' && request.url.path == '/api/token') {
          final body = Uri.splitQueryString(request.body);
          expect(body['grant_type'], 'refresh_token');
          expect(body['refresh_token'], 'refresh-1');
          expect(body['client_id'], 'test-spotify-client');
          expect(body.containsKey('client_secret'), isFalse);
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'access-2',
              'expires_in': 3600,
              'scope': 'playlist-read-private',
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/v1/me/playlists') {
          expect(request.headers['Authorization'], 'Bearer access-2');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'items': <dynamic>[],
              'next': null,
            }),
            200,
          );
        }
        return http.Response('unexpected ${request.method} ${request.url}', 500);
      });

      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        spotifyClientId: 'test-spotify-client',
        googleSignInFactory: () => throw UnimplementedError('unused'),
        now: () => fixedNow,
      );
      await service.initialize();
      expect(service.spotify, isNotNull);
      expect(service.spotify!.accessToken, 'access-2');
      expect(service.spotify!.refreshToken, 'refresh-1');
      expect(service.spotify!.displayName, 'Test Listener');
      expect(store.values[AuthKeys.spotifyAccessToken], 'access-2');
      expect(store.values[AuthKeys.spotifyRefreshToken], 'refresh-1');
      expect(
        store.values[AuthKeys.spotifyTokenExpiry],
        fixedNow.add(const Duration(seconds: 3600)).toUtc().toIso8601String(),
      );
      await waitFor(() => !service.syncingSpotify);
      final summary = service.lastSpotifySummary;
      expect(summary, isNotNull);
      expect(summary!.playlistCount, 0);
      expect(requests.where((r) => r.method == 'GET').length, 1);
      expect(requests.where((r) => r.method == 'POST').length, 1);
    });

    test('restore drops a session whose refresh token is rejected', () async {
      final store = MemoryStore();
      store.values[AuthKeys.spotifyAccessToken] = 'old-access';
      store.values[AuthKeys.spotifyRefreshToken] = 'stale';
      store.values[AuthKeys.spotifyTokenExpiry] = fixedNow
          .subtract(const Duration(minutes: 5))
          .toIso8601String();
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, dynamic>{'error': 'invalid_grant'}),
          400,
        ),
      );
      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        spotifyClientId: 'test-spotify-client',
        googleSignInFactory: () => throw UnimplementedError('unused'),
        now: () => fixedNow,
      );
      await service.initialize();
      expect(service.spotify, isNull);
      expect(store.values.containsKey(AuthKeys.spotifyAccessToken), isFalse);
      expect(store.values.containsKey(AuthKeys.spotifyRefreshToken), isFalse);
    });
  });

  group('YouTube read-only sync', () {
    test('restores a Google session and paginates playlists and items', () async {
      final store = MemoryStore();
      store.values[AuthKeys.googleAccessToken] = 'google-access-1';
      store.values[AuthKeys.googleProfileName] = 'Test Channel';
      store.values[AuthKeys.googleEmail] = 'listener@example.com';
      store.values[AuthKeys.googleTokenExpiry] = fixedNow
          .add(const Duration(hours: 1))
          .toIso8601String();
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        expect(request.method, 'GET');
        expect(request.headers['Authorization'], 'Bearer google-access-1');
        if (request.url.path == '/youtube/v3/playlists') {
          final token = request.url.queryParameters['pageToken'];
          if (token == null) {
            expect(request.url.queryParameters['mine'], 'true');
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'id': 'ytpl-1',
                    'snippet': <String, dynamic>{
                      'title': 'Favorites',
                      'description': 'Read only',
                      'thumbnails': <String, dynamic>{
                        'high': <String, dynamic>{
                          'url': 'https://img.test/yt1.jpg',
                        },
                      },
                    },
                    'contentDetails': <String, dynamic>{'itemCount': 2},
                  },
                ],
                'nextPageToken': 'pl-page-2',
              }),
              200,
            );
          }
          expect(token, 'pl-page-2');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'items': <dynamic>[
                <String, dynamic>{
                  'id': 'ytpl-2',
                  'snippet': <String, dynamic>{
                    'title': 'Road Trip',
                    'description': '',
                    'thumbnails': <String, dynamic>{},
                  },
                  'contentDetails': <String, dynamic>{'itemCount': 1},
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/youtube/v3/videos') {
          return http.Response(jsonEncode({
            'items': [
              for (final id in request.url.queryParameters['id']!.split(','))
                {'id': id, 'snippet': {'categoryId': '10'}},
            ],
          }), 200);
        }
        if (request.url.path == '/youtube/v3/playlistItems') {
          final playlistId = request.url.queryParameters['playlistId'];
          final token = request.url.queryParameters['pageToken'];
          if (playlistId == 'ytpl-1' && token == null) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'snippet': <String, dynamic>{
                      'title': 'Track One',
                      'playlistId': 'ytpl-1',
                      'position': 0,
                      'resourceId': <String, dynamic>{'videoId': 'vid-1'},
                      'videoOwnerChannelTitle': 'Artist A',
                      'thumbnails': <String, dynamic>{},
                    },
                  },
                ],
                'nextPageToken': 'items-page-2',
              }),
              200,
            );
          }
          if (playlistId == 'ytpl-1' && token == 'items-page-2') {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'snippet': <String, dynamic>{
                      'title': 'Track Two',
                      'playlistId': 'ytpl-1',
                      'position': 1,
                      'resourceId': <String, dynamic>{'videoId': 'vid-2'},
                      'videoOwnerChannelTitle': 'Artist B',
                      'thumbnails': <String, dynamic>{},
                    },
                  },
                ],
              }),
              200,
            );
          }
          if (playlistId == 'ytpl-2') {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'snippet': <String, dynamic>{
                      'title': 'Track Three',
                      'playlistId': 'ytpl-2',
                      'position': 0,
                      'resourceId': <String, dynamic>{'videoId': 'vid-3'},
                      'thumbnails': <String, dynamic>{},
                    },
                  },
                ],
              }),
              200,
            );
          }
        }
        return http.Response('unexpected ${request.method} ${request.url}', 404);
      });

      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        googleSignInFactory: () => throw UnimplementedError('unused'),
        now: () => fixedNow,
      );
      var finished = false;
      final done = Completer<void>();
      service.addListener(() {
        if (!service.busy &&
            !service.syncingGoogle &&
            service.lastGoogleSummary != null &&
            !done.isCompleted) {
          finished = true;
          done.complete();
        }
      });
      await service.initialize();
      expect(service.google, isNotNull);
      expect(service.google!.displayName, 'Test Channel');
      expect(service.google!.email, 'listener@example.com');
      await done.future.timeout(const Duration(seconds: 3));
      expect(finished, isTrue);

      expect(requests.every((request) => request.method == 'GET'), isTrue);
      final playlistRequests = requests
          .where((request) => request.url.path == '/youtube/v3/playlists')
          .toList();
      expect(playlistRequests.length, 2);
      expect(
        playlistRequests[1].url.queryParameters['pageToken'],
        'pl-page-2',
      );
      final itemRequests = requests
          .where((request) => request.url.path == '/youtube/v3/playlistItems')
          .toList();
      expect(itemRequests.length, 3);
      expect(
        itemRequests
            .where(
              (request) =>
                  request.url.queryParameters['playlistId'] == 'ytpl-1' &&
                  request.url.queryParameters['pageToken'] == 'items-page-2',
            )
            .length,
        1,
      );
      expect(service.lastGoogleSummary!.playlistCount, 2);
      expect(service.lastGoogleSummary!.trackCount, 3);
      expect(
        service.youtubePlaylists.map((playlist) => playlist.id).toList(),
        <String>['ytpl-1', 'ytpl-2'],
      );
      expect(
        service
            .youtubeItemsFor('ytpl-1')
            .map((item) => item.videoId)
            .toList(),
        <String>['vid-1', 'vid-2'],
      );
      expect(service.youtubeItemsFor('ytpl-2').single.videoId, 'vid-3');
      expect(store.values[AuthKeys.googlePlaylistCount], '2');
      expect(store.values[AuthKeys.googleTrackCount], '3');
      expect(store.values[AuthKeys.googleLastSync], fixedNow.toIso8601String());
      final cached = jsonDecode(store.values[AuthKeys.googlePlaylistsJson]!)
          as List<dynamic>;
      expect(cached.length, 2);
      expect(
        (cached.first as Map<String, dynamic>)['title'],
        'Favorites',
      );

      await service.disconnectGoogle();
      expect(service.google, isNull);
      expect(service.youtubePlaylists, isEmpty);
      expect(service.lastGoogleSummary, isNull);
      expect(store.values.containsKey(AuthKeys.googleAccessToken), isFalse);
      expect(store.values.containsKey(AuthKeys.googleProfileName), isFalse);
      expect(store.values.containsKey(AuthKeys.googlePlaylistsJson), isFalse);
    });

    test('YouTube 403 surfaces the provider message and keeps the session', () async {
      final store = MemoryStore();
      store.values[AuthKeys.googleAccessToken] = 'google-access-1';
      store.values[AuthKeys.googleProfileName] = 'Test Channel';
      store.values[AuthKeys.googleTokenExpiry] = fixedNow
          .add(const Duration(hours: 1))
          .toIso8601String();
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, dynamic>{
            'error': <String, dynamic>{
              'code': 403,
              'message': 'The request cannot be completed because you have exceeded your quota.',
              'errors': <dynamic>[
                <String, dynamic>{'reason': 'quotaExceeded'},
              ],
            },
          }),
          403,
        ),
      );
      final service = AuthService(
        store: store,
        httpClientFactory: () => client,
        googleSignInFactory: () => throw UnimplementedError('unused'),
        now: () => fixedNow,
      );
      final failed = Completer<void>();
      service.addListener(() {
        if (!service.busy &&
            !service.syncingGoogle &&
            service.googleSyncError != null &&
            !failed.isCompleted) {
          failed.complete();
        }
      });
      await service.initialize();
      // initialize() starts the auto-sync; wait for it to surface the error.
      await failed.future.timeout(const Duration(seconds: 3));
      expect(service.google, isNotNull);
      expect(service.googleSyncError, contains('quota'));
      expect(service.lastGoogleSummary, isNull);
    });
  });

  group('OAuth link listener', () {
    test('delivers a cold-start link and ignores non-matching schemes', () async {
      const channel = MethodChannel('test/oauth_links_cold');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInitialLink') {
          return 'sonelix://oauth/spotify?code=initial&state=s1';
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final listener = OAuthLinkListener(channel: channel);
      final uri = await listener.waitForRedirect(
        matches: (candidate) => candidate.host == 'oauth',
        timeout: const Duration(seconds: 1),
      );
      expect(uri, isNotNull);
      expect(uri!.queryParameters['code'], 'initial');
      final none = await listener.waitForRedirect(
        matches: (candidate) => candidate.host == 'oauth',
        timeout: const Duration(milliseconds: 20),
      );
      expect(none, isNull);
    });

    test('delivers a warm link sent by the native host', () async {
      const channel = MethodChannel('test/oauth_links_warm');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final listener = OAuthLinkListener(channel: channel);
      final pending = listener.waitForRedirect(
        matches: (candidate) => candidate.host == 'oauth',
        timeout: const Duration(seconds: 1),
      );
      await Future<void>.delayed(Duration.zero);
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall(
            'onLink',
            'sonelix://oauth/spotify?code=warm&state=s2',
          ),
        ),
        (_) {},
      );
      final uri = await pending;
      expect(uri, isNotNull);
      expect(uri!.queryParameters['code'], 'warm');
    });
  });
}
