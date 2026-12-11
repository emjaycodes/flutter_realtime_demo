import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

import 'package:realtime_server/chat_hub.dart';
import 'package:realtime_server/handlers.dart';

Future<void> main(List<String> args) async {
  final hub = ChatHub(replay: !args.contains('--no-replay'));
  final jobs = JobStore();

  if (args.contains('--bot')) {
    var count = 0;
    Timer.periodic(const Duration(seconds: 8), (_) {
      hub.post(author: 'bot', body: 'Automated message ${++count}');
    });
  }

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(buildHandler(hub, jobs));

  final port = int.parse(Platform.environment['PORT'] ?? '8080');
  final server = await io.serve(handler, InternetAddress.anyIPv4, port);
  stdout.writeln(
    'Listening on http://${server.address.host}:${server.port} '
    '(replay: ${hub.replay})',
  );
}
