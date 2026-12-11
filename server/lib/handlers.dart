import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'chat_hub.dart';

const _json = {'content-type': 'application/json'};

Handler buildHandler(
  ChatHub hub,
  JobStore jobs, {
  Duration keepAlive = const Duration(seconds: 15),
}) {
  final router = Router()
    ..get('/messages', (Request request) {
      final after = int.tryParse(request.url.queryParameters['after'] ?? '');
      final limit = int.tryParse(request.url.queryParameters['limit'] ?? '');
      final body = hub
          .after(after, limit: (limit ?? 100).clamp(1, 100))
          .map((m) => m.toJson())
          .toList();
      return Response.ok(jsonEncode(body), headers: _json);
    })
    ..post('/messages', (Request request) async {
      final json = jsonDecode(await request.readAsString());
      if (json is! Map<String, dynamic> || json['body'] is! String) {
        return Response.badRequest(body: 'body is required');
      }
      final message = hub.post(
        author: json['author'] as String? ?? 'anonymous',
        body: json['body'] as String,
      );
      return Response.ok(jsonEncode(message.toJson()), headers: _json);
    })
    ..get('/events', (Request request) => _sse(request, hub, keepAlive))
    ..get(
      '/ws',
      webSocketHandler(
        (WebSocketChannel socket, String? protocol) => _socket(socket, hub),
        pingInterval: const Duration(seconds: 20),
      ),
    )
    ..post('/jobs', (Request request) {
      return Response.ok(jsonEncode({'id': jobs.create()}), headers: _json);
    })
    ..get('/jobs/<id>', (Request request, String id) {
      final status = jobs.status(id);
      if (status == null) return Response.notFound('no such job');
      return Response.ok(
        jsonEncode({'id': id, 'status': status.name}),
        headers: _json,
      );
    })
    ..post('/admin/drop', (Request request) {
      hub.dropConnections();
      return Response.ok('dropped');
    });

  return router.call;
}

String _frame(ChatMessage message) =>
    'id: ${message.id}\n'
    'event: message.created\n'
    'data: ${jsonEncode(message.toJson())}\n\n';

Response _sse(Request request, ChatHub hub, Duration keepAlive) {
  final lastId = int.tryParse(request.headers['last-event-id'] ?? '');
  late final StreamController<List<int>> controller;
  StreamSubscription<ChatMessage>? created;
  StreamSubscription<void>? drops;
  Timer? ping;

  void write(String text) {
    if (!controller.isClosed) controller.add(utf8.encode(text));
  }

  controller = StreamController<List<int>>(
    onListen: () {
      write('retry: 2000\n\n');
      created = hub.created.listen((m) => write(_frame(m)));
      if (hub.replay && lastId != null) {
        hub.after(lastId, limit: 500).forEach((m) => write(_frame(m)));
      }
      drops = hub.drops.listen((_) => controller.close());
      ping = Timer.periodic(keepAlive, (_) => write(': keepalive\n\n'));
    },
    onCancel: () async {
      ping?.cancel();
      await created?.cancel();
      await drops?.cancel();
    },
  );

  return Response.ok(
    controller.stream,
    headers: {'content-type': 'text/event-stream', 'cache-control': 'no-cache'},
    context: {'shelf.io.buffer_output': false},
  );
}

void _socket(WebSocketChannel socket, ChatHub hub) {
  final created = hub.created.listen((m) {
    socket.sink.add(
      jsonEncode({'type': 'message.created', 'message': m.toJson()}),
    );
  });
  final drops = hub.drops.listen((_) => socket.sink.close());
  socket.stream.listen(
    (raw) {
      final json = jsonDecode(raw as String);
      if (json is Map<String, dynamic> &&
          json['type'] == 'send' &&
          json['body'] is String) {
        hub.post(
          author: json['author'] as String? ?? 'anonymous',
          body: json['body'] as String,
        );
      }
    },
    onDone: () {
      created.cancel();
      drops.cancel();
    },
  );
}
