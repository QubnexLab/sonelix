import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/audio_handler.dart';

void main() {
  test('eq presets produce bounded shaped gains', () {
    final flat = PlayerController.eqPresetGains('flat', 5, -10, 10);
    expect(flat, [0.0, 0.0, 0.0, 0.0, 0.0]);

    final bass = PlayerController.eqPresetGains('bass', 5, -10, 10);
    expect(bass.length, 5);
    expect(bass.first, greaterThan(bass.last));
    expect(bass.every((g) => g >= -10 && g <= 10), isTrue);

    final bright = PlayerController.eqPresetGains('bright', 5, -10, 10);
    expect(bright.last, greaterThan(bright.first));
  });

  test('eq presets interpolate to arbitrary band counts', () {
    final gains = PlayerController.eqPresetGains('vocal', 10, -6, 6);
    expect(gains.length, 10);
    expect(gains.every((g) => g >= -6 && g <= 6), isTrue);
  });
}
