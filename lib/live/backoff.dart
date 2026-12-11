import 'dart:math';

class Backoff {
  Backoff({
    this.base = const Duration(seconds: 1),
    this.max = const Duration(seconds: 30),
    this.jitter = 0.25,
    Random? random,
  }) : _random = random ?? Random();

  final Duration base;
  final Duration max;
  final double jitter;
  final Random _random;

  Duration delay(int attempt, {bool linear = false}) {
    final n = attempt < 1 ? 1 : attempt;
    final maxMs = max.inMilliseconds;
    final baseMs = linear
        ? base.inMilliseconds * n
        : base.inMilliseconds * pow(2, min(n - 1, 30));
    final capped = min(baseMs, maxMs).toInt();
    final spread = (capped * jitter).round();
    final offset = spread == 0 ? 0 : _random.nextInt(spread * 2 + 1) - spread;
    return Duration(milliseconds: (capped + offset).clamp(100, maxMs));
  }
}
