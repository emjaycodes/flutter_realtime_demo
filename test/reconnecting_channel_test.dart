import 'dart:async';

import 'package:flutter_realtime_demo/live/backoff.dart';
import 'package:flutter_realtime_demo/live/live_channel.dart';
import 'package:flutter_test/flutter_test.dart';

class FlakyChannel extends ReconnectingChannel {
  FlakyChannel({required this.holdOpen})
    : super(
        backoff: Backoff(base: const Duration(milliseconds: 100), jitter: 0),
        stableAfter: const Duration(milliseconds: 300),
      );

  final Duration holdOpen;
  final _clock = Stopwatch()..start();
  final opens = <int>[];

  @override
  Future<LiveConnection> open() async {
    opens.add(_clock.elapsedMilliseconds);
    final controller = StreamController<Never>();
    Timer(holdOpen, controller.close);
    return LiveConnection(controller.stream, () async {});
  }
}

List<int> gaps(List<int> opens) => [
  for (var i = 1; i < opens.length; i++) opens[i] - opens[i - 1],
];

Matcher about(int ms) => inInclusiveRange(ms, ms + 80);

void main() {
  test('a server that accepts and then closes keeps backing off', () async {
    final channel = FlakyChannel(holdOpen: Duration.zero)..connect();
    await Future<void>.delayed(const Duration(milliseconds: 1700));
    await channel.dispose();

    final g = gaps(channel.opens);
    expect(g.length, greaterThanOrEqualTo(4));
    expect(g.take(4), [about(100), about(200), about(400), about(800)]);
  });

  test('a connection that stayed up long enough resets the backoff', () async {
    final channel = FlakyChannel(holdOpen: const Duration(milliseconds: 400))
      ..connect();
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    await channel.dispose();

    final g = gaps(channel.opens);
    expect(g.length, greaterThanOrEqualTo(3));
    expect(g.take(3), everyElement(about(500)));
  });
}
