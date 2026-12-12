import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/models.dart';
import 'package:ytm_mobile/src/theme/theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('song cards stay playable (null-id regression)', () {
    test('a Song target carries the full track, not just an id', () {
      final target = CardTarget.fromJson({
        'Song': {
          'id': 'abc123',
          'title': 'A song',
          'artists': [
            {'name': 'Singer', 'id': 'a1'},
          ],
          'thumbs': const [],
        },
      });

      expect(target.type, TargetType.song);
      expect(target.track, isNotNull);
      expect(target.track!.id, 'abc123');
      expect(target.track!.title, 'A song');
    });
  });

  group('radio response decoding', () {
    test('parses the engine track list', () {
      final dto = RadioDto.fromJson({
        'tracks': [
          {
            'id': 'v1',
            'title': 'First',
            'artists': const [],
            'thumbs': const [],
          },
          {
            'id': 'v2',
            'title': 'Second',
            'artists': const [],
            'thumbs': const [],
          },
        ],
      });

      expect(dto.tracks.map((t) => t.id), ['v1', 'v2']);
      expect(dto.tracks.first.title, 'First');
    });
  });

  group('synced lyrics decoding', () {
    test('parses timed lines', () {
      final dto = LyricsDto.fromJson({
        'source': 'LRCLib',
        'synced': true,
        'lines': [
          {'start_ms': 1000, 'dur_ms': 900, 'text': 'hello', 'instrumental': false},
          {'start_ms': 2500, 'dur_ms': 500, 'text': 'world', 'instrumental': false},
        ],
      });

      expect(dto.synced, isTrue);
      expect(dto.lines, hasLength(2));
      expect(dto.lines[1].startMs, 2500);
      expect(dto.lines[1].text, 'world');
    });
  });

  group('brightness toggle', () {
    test('system + dark toggles to light instead of staying dark', () async {
      SharedPreferences.setMockInitialValues({});
      final binding = TestWidgetsFlutterBinding.instance;
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;

      final controller = ThemeController.instance;
      await controller.setBrightnessMode(BrightnessMode.system);
      expect(controller.effectiveBrightness, Brightness.dark);

      await controller.toggleBrightness();

      expect(controller.brightnessMode, BrightnessMode.light);
      expect(controller.effectiveBrightness, Brightness.light);

      await controller.toggleBrightness();
      expect(controller.brightnessMode, BrightnessMode.dark);
      await controller.setBrightnessMode(BrightnessMode.system);
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    });

    test('six distinct palettes remain available', () {
      final names = ThemeController.instance.availableThemeNames;
      expect(names, containsAll(['YTM-RS', 'Apple Music', 'Material 3',
        'Fluent', 'Spicy', 'Classic', 'ytm-rs Studio']));
      expect(names.toSet(), hasLength(names.length));
    });
  });
}
