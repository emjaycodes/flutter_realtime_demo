import 'package:flutter_realtime_demo/live/sse_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<SseEvent>> _parse(List<String> lines) =>
    Stream.fromIterable(lines).transform(const SseParser()).toList();

void main() {
  test('joins multi-line data and keeps the id and event type', () async {
    final events = await _parse([
      'id: 7',
      'event: message.created',
      'data: {"a":',
      'data: 1}',
      '',
    ]);
    expect(events.single.id, '7');
    expect(events.single.event, 'message.created');
    expect(events.single.data, '{"a":\n1}');
  });

  test('reports comments so the caller can treat them as heartbeats', () async {
    final events = await _parse([': keepalive', '']);
    expect(events.single.isComment, isTrue);
  });

  test('defaults the event type and carries the last id forward', () async {
    final events = await _parse(['id: 3', 'data: a', '', 'data: b', '']);
    expect(events.map((e) => e.event), ['message', 'message']);
    expect(events.map((e) => e.id), ['3', '3']);
  });

  test('ignores a frame with no data, such as a bare retry field', () async {
    expect(await _parse(['retry: 2000', '']), isEmpty);
  });
}
