import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/native/engine_client.dart';

void main() {
  test('callers share the starting worker and can restart after disposal', () async {
    final first = EngineClient.start();
    expect(EngineClient.start(), same(first));
    final canceled = expectLater(first.ready, throwsA(isA<EngineException>()));
    first.dispose();
    await canceled;

    final replacement = EngineClient.start();
    addTearDown(replacement.dispose);
    await replacement.ready.timeout(const Duration(seconds: 10));
    expect(EngineClient.start(), same(replacement));
    await expectLater(first.invoke('ping', {}), throwsA(isA<EngineException>()));
  });
}
