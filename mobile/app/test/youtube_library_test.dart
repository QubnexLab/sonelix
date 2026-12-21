import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/auth_service.dart';
import 'package:ytm_mobile/src/data/playlists_store.dart';
import 'package:ytm_mobile/src/features/library/playlists_screen.dart';

import 'auth_service_test.dart' show MemoryStore, waitFor;

class _Tokens extends Fake implements GoogleSignInAuthentication {
  @override
  String get accessToken => 'second';
  @override
  String? get idToken => null;
}

class _Account extends Fake implements GoogleSignInAccount {
  @override
  String get email => 'second@example.org';
  @override
  String? get displayName => null;
  @override
  String? get photoUrl => null;
  @override
  Future<GoogleSignInAuthentication> get authentication async => _Tokens();
}

class _SignIn extends Fake implements GoogleSignIn {
  Future<GoogleSignInAccount?>? selection;
  @override
  Future<GoogleSignInAccount?> signIn() async => selection;
  @override
  Future<GoogleSignInAccount?> disconnect() async => null;
  @override
  Future<GoogleSignInAccount?> signOut() async => null;
}

void main() {
  late MemoryStore store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = MemoryStore();
    store.values[AuthKeys.googleAccessToken] = 'fixture';
    store.values[AuthKeys.googleTokenExpiry] = DateTime.now()
        .add(const Duration(hours: 1))
        .toIso8601String();
  });

  AuthService service(Future<http.Response> Function(http.Request) get) =>
      AuthService(
        store: store,
        googleSignInFactory: _SignIn.new,
        httpClientFactory: () => MockClient((r) async {
          if (!r.url.path.endsWith('/videos')) return get(r);
          return http.Response(
            '{"items":[{"id":"v","snippet":{"categoryId":"10"}},{"id":"course","snippet":{"categoryId":"27"}}]}',
            200,
          );
        }),
      );

  testWidgets(
    'restored YouTube tracks expand separately from local playlists',
    (tester) async {
      final local = PlaylistsStore(await SharedPreferences.getInstance());
      await local.create('On my phone');
      final auth = service(
        (r) async => http.Response(
          r.url.path.endsWith('/playlists')
              ? '{"items":[{"id":"pl","snippet":{"title":"My channel"},"contentDetails":{"itemCount":1}}]}'
              : '{"items":[{"snippet":{"title":"First track","resourceId":{"videoId":"v"},"videoOwnerChannelTitle":"Artist"}}]}',
          200,
        ),
      );
      await tester.pumpWidget(MaterialApp(home: PlaylistsScreen(auth: auth)));
      await tester.pumpAndSettle();
      expect(find.text('My channel'), findsOneWidget);
      await tester.tap(find.text('My channel'));
      await tester.pumpAndSettle();
      expect(find.text('First track'), findsOneWidget);
      expect(find.text('Artist'), findsOneWidget);
      expect(find.text('Local playlists'), findsOneWidget);
      await auth.disconnectGoogle();
      await tester.pumpAndSettle();
      expect(find.text('My channel'), findsNothing);
      expect(find.text('First track'), findsNothing);
      expect(local.load().single.name, 'On my phone');
      expect(find.text('On my phone'), findsOneWidget);
    },
  );

  for (final switching in [false, true]) {
    test(
      'late sync cannot restore private data after ${switching ? "switch" : "disconnect"}',
      () async {
        final reply = Completer<http.Response>();
        final started = Completer<void>();
        final auth = service((r) {
          started.complete();
          return reply.future;
        });
        await auth.initialize();
        await started.future;
        if (switching) {
          await expectLater(
            auth.switchGoogleAccount(),
            throwsA(isA<AuthCancelledException>()),
          );
        } else {
          await auth.disconnectGoogle();
        }
        reply.complete(http.Response('{"items":[]}', 200));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(auth.googleConnected, isFalse);
        expect(auth.lastGoogleSummary, isNull);
        expect(store.values, isEmpty);
      },
    );
  }

  test(
    'a sign-in result arriving after disconnect cannot save credentials',
    () async {
      store.values.clear();
      final picker = Completer<GoogleSignInAccount?>();
      final signIn = _SignIn()..selection = picker.future;
      final auth = AuthService(
        store: store,
        googleSignInFactory: () => signIn,
        httpClientFactory: () =>
            MockClient((_) async => http.Response('{"items":[]}', 200)),
      );
      final pending = auth.connectGoogle();
      await auth.disconnectGoogle();
      picker.complete(_Account());
      await expectLater(pending, throwsA(isA<AuthCancelledException>()));
      expect(auth.googleConnected, isFalse);
      expect(store.values, isEmpty);
    },
  );

  test(
    'switch automatically replaces the old library with the new account',
    () async {
      final signIn = _SignIn()..selection = Future.value(_Account());
      final auth = AuthService(
        store: store,
        googleSignInFactory: () => signIn,
        httpClientFactory: () => MockClient((r) async {
          final id = r.headers['Authorization'] == 'Bearer second'
              ? 'new'
              : 'old';
          if (r.url.path.endsWith('/videos')) {
            return http.Response('{"items":[{"id":"$id","snippet":{"categoryId":"10"}}]}', 200);
          }
          return http.Response(
            r.url.path.endsWith('/playlists')
                ? '{"items":[{"id":"$id"}]}'
                : '{"items":[{"snippet":{"title":"Song","resourceId":{"videoId":"$id"}}}]}',
            200,
          );
        }),
      );
      await auth.initialize();
      await waitFor(() => !auth.syncingGoogle);
      expect(auth.youtubePlaylists.single.id, 'old');
      await auth.switchGoogleAccount();
      await waitFor(() => !auth.syncingGoogle);
      expect(auth.youtubePlaylists.single.id, 'new');
      expect(
        store.values[AuthKeys.googlePlaylistsJson],
        isNot(contains('old')),
      );
      expect(store.values[AuthKeys.googleEmail], 'second@example.org');
    },
  );

  test('hide courses and count only music in mixed playlists', () async {
    final auth = service((r) async {
      if (r.url.path.endsWith('/playlists')) {
        return http.Response('{"items":[{"id":"learn"},{"id":"mix"}]}', 200);
      }
      final mixed = r.url.queryParameters['playlistId'] == 'mix';
      return http.Response(jsonEncode({
        'items': [
          for (final id in ['course', if (mixed) 'v', 'unavailable'])
            {'snippet': {'title': id, 'resourceId': {'videoId': id}}},
        ],
      }), 200);
    });
    await auth.initialize();
    await waitFor(() => !auth.syncingGoogle);
    expect(auth.youtubePlaylists.single.id, 'mix');
    expect(auth.youtubePlaylists.single.itemCount, 1);
    expect(auth.youtubeItemsFor('mix').single.videoId, 'v');
    expect(auth.youtubeItemsFor('learn'), isEmpty);
    expect(auth.lastGoogleSummary!.trackCount, 1);
    expect(store.values[AuthKeys.googlePlaylistsJson], isNot(contains('learn')));
  });

  test('track durations come from the videos.list classification, not playlistItems', () async {
    // The real playlistItems API never returns contentDetails.duration, so the
    // sync must source durations from the videos.list call it already makes for
    // category classification. Edge cases (P0D, malformed, absent) yield null.
    const durations = <String, String>{
      'd1': 'PT1H2M3S',
      'd2': 'PT3M24S',
      'd3': 'PT45S',
      'd4': 'P0D',
      'd5': 'not-a-duration',
    };
    final auth = AuthService(
      store: store,
      googleSignInFactory: _SignIn.new,
      httpClientFactory: () => MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/channels')) {
          return http.Response('{"items":[{"contentDetails":{}}]}', 200);
        }
        if (path.endsWith('/playlists')) {
          return http.Response(
            '{"items":[{"id":"pl","snippet":{"title":"Own"},"contentDetails":{"itemCount":6}}]}',
            200,
          );
        }
        if (path.endsWith('/videos')) {
          final ids = (r.url.queryParameters['id'] ?? '').split(',');
          return http.Response(
            jsonEncode({
              'items': [
                for (final id in ids)
                  {
                    'id': id,
                    'snippet': {'categoryId': '10'},
                    if (durations.containsKey(id))
                      'contentDetails': {'duration': durations[id]},
                  },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'items': [
              for (final id in ['d1', 'd2', 'd3', 'd4', 'd5', 'd6'])
                {
                  'snippet': {
                    'title': id,
                    'resourceId': {'videoId': id},
                  },
                },
            ],
          }),
          200,
        );
      }),
    );
    await auth.initialize();
    await waitFor(() => !auth.syncingGoogle);
    final byId = {
      for (final item in auth.youtubeItemsFor('pl')) item.videoId: item,
    };
    expect(byId['d1']!.duration, const Duration(hours: 1, minutes: 2, seconds: 3));
    expect(byId['d2']!.duration, const Duration(minutes: 3, seconds: 24));
    expect(byId['d3']!.duration, const Duration(seconds: 45));
    expect(byId['d4']!.duration, isNull);
    expect(byId['d5']!.duration, isNull);
    expect(byId['d6']!.duration, isNull);
  });

  test('playlist 26 has individual tracks too', () async {
    final auth = service(
      (r) async => http.Response(
        jsonEncode({
          'items': r.url.path.endsWith('/playlists')
              ? List.generate(
                  26,
                  (i) => {
                    'id': 'pl$i',
                    'contentDetails': {'itemCount': 1},
                  },
                )
              : [
                  {
                    'snippet': {
                      'title': 'Music',
                      'resourceId': {'videoId': 'v'},
                    },
                  },
                ],
        }),
        200,
      ),
    );
    await auth.initialize();
    await waitFor(() => !auth.syncingGoogle);
    expect(auth.youtubeItemsFor('pl25').single.title, 'Music');
  });

  testWidgets(
    'music rows show artist, duration and working play actions',
    (tester) async {
      final played = <String>[];
      final playedAll = <List<YouTubePlaylistItem>>[];
      // Duration is sourced from the videos.list classification call, not from
      // playlistItems (which has no duration field), so the mock supplies it there.
      final auth = AuthService(
        store: store,
        googleSignInFactory: _SignIn.new,
        httpClientFactory: () => MockClient((r) async {
          final path = r.url.path;
          if (path.endsWith('/channels')) {
            return http.Response('{"items":[{"contentDetails":{}}]}', 200);
          }
          if (path.endsWith('/playlists')) {
            return http.Response(
              '{"items":[{"id":"pl","snippet":{"title":"My channel"},"contentDetails":{"itemCount":1}}]}',
              200,
            );
          }
          if (path.endsWith('/videos')) {
            return http.Response(
              '{"items":[{"id":"v","snippet":{"categoryId":"10"},"contentDetails":{"duration":"PT3M24S"}}]}',
              200,
            );
          }
          return http.Response(
            '{"items":[{"snippet":{"title":"First track","resourceId":{"videoId":"v"},"videoOwnerChannelTitle":"Artist","thumbnails":{"medium":{"url":"https://img.test/a.jpg"}}}}]}',
            200,
          );
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PlaylistsScreen(
            auth: auth,
            onPlayTrack: (t) async => played.add(t.videoId),
            onPlayPlaylist: (ts) async => playedAll.add(ts),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('My channel'));
      await tester.pumpAndSettle();
      expect(find.text('First track'), findsOneWidget);
      expect(find.text('Artist · 3:24'), findsOneWidget);
      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      expect(played, ['v']);
      await tester.tap(find.byTooltip('Play all'));
      await tester.pumpAndSettle();
      expect(playedAll.single.single.videoId, 'v');
      expect(find.byType(Image), findsOneWidget);
    },
  );

  test('liked music appears through the official LL playlist', () async {
    final auth = service((r) async {
      if (r.url.path.endsWith('/channels')) {
        return http.Response(
          '{"items":[{"contentDetails":{"relatedPlaylists":{"likes":"LL"}}}]}',
          200,
        );
      }
      if (r.url.path.endsWith('/playlists')) {
        return http.Response(
          '{"items":[{"id":"pl","snippet":{"title":"Own"},"contentDetails":{"itemCount":1}}]}',
          200,
        );
      }
      final liked = r.url.queryParameters['playlistId'] == 'LL';
      return http.Response(
        jsonEncode({
          'items': [
            {
              'snippet': {
                'title': liked ? 'Liked song' : 'Own song',
                'resourceId': {'videoId': 'v'},
              },
            },
          ],
        }),
        200,
      );
    });
    await auth.initialize();
    await waitFor(() => !auth.syncingGoogle);
    expect(
      auth.youtubePlaylists.map((p) => p.id),
      containsAll(<String>['pl', 'LL']),
    );
    expect(
      auth.youtubePlaylists.firstWhere((p) => p.isLikedMusic).itemCount,
      1,
    );
    expect(auth.youtubeItemsFor('LL').single.title, 'Liked song');
    expect(auth.lastGoogleSummary!.playlistCount, 2);
    expect(auth.lastGoogleSummary!.trackCount, 2);
  });

  test('a denied liked-playlist read never fails the sync', () async {
    final auth = service((r) async {
      if (r.url.path.endsWith('/channels')) {
        return http.Response(
          '{"items":[{"contentDetails":{"relatedPlaylists":{"likes":"LL"}}}]}',
          200,
        );
      }
      if (r.url.queryParameters['playlistId'] == 'LL') {
        return http.Response('{"error":{"message":"forbidden"}}', 403);
      }
      if (r.url.path.endsWith('/playlists')) {
        return http.Response(
          '{"items":[{"id":"pl","snippet":{"title":"Own"},"contentDetails":{"itemCount":1}}]}',
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'items': [
            {
              'snippet': {'title': 'Own song', 'resourceId': {'videoId': 'v'}},
            },
          ],
        }),
        200,
      );
    });
    await auth.initialize();
    await waitFor(() => !auth.syncingGoogle);
    expect(auth.googleSyncError, isNull);
    expect(auth.youtubePlaylists.single.id, 'pl');
  });

  testWidgets(
    'YouTube error retries into an empty channel without hiding local lists',
    (tester) async {
      var denied = true;
      final auth = service(
        (_) async => denied
            ? http.Response('{"error":{"message":"quota exceeded"}}', 403)
            : http.Response('{"items":[]}', 200),
      );
      await tester.pumpWidget(MaterialApp(home: PlaylistsScreen(auth: auth)));
      await tester.pumpAndSettle();
      expect(find.textContaining('quota exceeded'), findsOneWidget);
      denied = false;
      await tester.tap(find.byTooltip('Sync YouTube playlists'));
      await tester.pumpAndSettle();
      expect(find.textContaining('quota exceeded'), findsNothing);
      expect(
        find.text('No music found in your own YouTube playlists.'),
        findsOneWidget,
      );
      expect(find.text('No playlists on this device yet.'), findsOneWidget);
    },
  );
}
