import 'dart:async';

class SseEvent {
  const SseEvent({this.id, required this.event, required this.data});

  const SseEvent.comment() : id = null, event = '', data = '';

  final String? id;
  final String event;
  final String data;

  bool get isComment => event.isEmpty;
}

class SseParser extends StreamTransformerBase<String, SseEvent> {
  const SseParser();

  @override
  Stream<SseEvent> bind(Stream<String> lines) async* {
    String? id;
    String? event;
    final data = <String>[];

    await for (final line in lines) {
      if (line.isEmpty) {
        if (data.isNotEmpty) {
          yield SseEvent(
            id: id,
            event: event == null || event.isEmpty ? 'message' : event,
            data: data.join('\n'),
          );
        }
        event = null;
        data.clear();
        continue;
      }
      if (line.startsWith(':')) {
        yield const SseEvent.comment();
        continue;
      }

      final colon = line.indexOf(':');
      final field = colon == -1 ? line : line.substring(0, colon);
      var value = colon == -1 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);

      switch (field) {
        case 'id':
          id = value;
        case 'event':
          event = value;
        case 'data':
          data.add(value);
      }
    }
  }
}
