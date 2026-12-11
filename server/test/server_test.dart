import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

import 'package:realtime_server/chat_hub.dart';
import 'package:realtime_server/handlers.dart';

Future<HttpServer> _serve(ChatHub hub) =>
    io.serve(buildHandler(hub, JobStore()), InternetAddress.loopbackIPv4, 0);

Future<List<int>> _replayedIds(HttpServer server, {required int lastId}) async {
  final client = http.Client();
  final request = http.Request(
    'GET',
    Uri.parse('http://localhost:${server.port}/events'),
  )..headers['last-event-id'] = '$lastId';
  final response = await client.send(request);
  final ids = <int>[];
  final sub = response.stream
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .where((line) => line.startsWith('id: '))
      .listen((line) => ids.add(int.parse(line.substring(4))));
  await Future<void>.delayed(const Duration(milliseconds: 200));
  await sub.cancel();
  client.close();
  return ids;
}

void main() {
  test('GET /messages returns only messages after the cursor', () async {
    final hub = ChatHub();
    final server = await _serve(hub);
    for (var i = 0; i < 5; i++) {
      hub.post(author: 'a', body: 'm$i');
    }
    final response = await http.get(
      Uri.parse('http://localhost:${server.port}/messages?after=3'),
    );
    final ids = (jsonDecode(response.body) as List).map((m) => m['id']);
    expect(ids, [4, 5]);
    await server.close(force: true);
  });

  test('SSE replays missed events when the server keeps history', () async {
    final hub = ChatHub();
    final server = await _serve(hub);
    for (var i = 0; i < 4; i++) {
      hub.post(author: 'a', body: 'm$i');
    }
    expect(await _replayedIds(server, lastId: 2), [3, 4]);
    await server.close(force: true);
  });

  test('SSE ignores Last-Event-ID when the server keeps no history', () async {
    final hub = ChatHub(replay: false);
    final server = await _serve(hub);
    for (var i = 0; i < 4; i++) {
      hub.post(author: 'a', body: 'm$i');
    }
    expect(await _replayedIds(server, lastId: 2), isEmpty);
    await server.close(force: true);
  });

  test('jobs report pending, then done', () async {
    final jobs = JobStore(duration: const Duration(milliseconds: 50));
    final id = jobs.create();
    expect(jobs.status(id), JobStatus.pending);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(jobs.status(id), JobStatus.done);
  });
}
