import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/loop_segment.dart';

void main() {
  test('only loops valid intervals and clears B when A is replaced', () {
    final segment = LoopSegment();
    segment.markStart(const Duration(seconds: 5));
    segment.markEnd(const Duration(seconds: 4));
    segment.markEnd(const Duration(milliseconds: 5150));
    expect(segment.end, isNull);
    segment.markEnd(const Duration(seconds: 8));
    expect(segment.reachedEnd(const Duration(seconds: 7)), isFalse);
    expect(segment.reachedEnd(const Duration(seconds: 8)), isTrue);
    segment.markStart(Duration.zero);
    expect(segment.end, isNull);
    segment.clear();
    expect(segment.start, isNull);
  });
}
