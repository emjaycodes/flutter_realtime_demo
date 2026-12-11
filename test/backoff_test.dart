import 'package:flutter_realtime_demo/live/backoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final backoff = Backoff(jitter: 0);

  test('doubles from the base and caps at the max', () {
    final delays = [for (var i = 1; i <= 7; i++) backoff.delay(i).inSeconds];
    expect(delays, [1, 2, 4, 8, 16, 30, 30]);
  });

  test('stays finite after thousands of attempts', () {
    expect(backoff.delay(5000), const Duration(seconds: 30));
  });

  test('grows linearly when rate limited', () {
    final delays = [
      for (var i = 1; i <= 4; i++) backoff.delay(i, linear: true).inSeconds,
    ];
    expect(delays, [1, 2, 3, 4]);
  });

  test('jitter stays within 25 percent of the base delay', () {
    final jittered = Backoff();
    for (var i = 0; i < 200; i++) {
      final ms = jittered.delay(3).inMilliseconds;
      expect(ms, inInclusiveRange(3000, 5000));
    }
  });
}
