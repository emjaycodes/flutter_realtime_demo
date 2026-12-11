import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_realtime_demo/chat/chat_bloc.dart';
import 'package:flutter_realtime_demo/data/chat_api.dart';
import 'package:flutter_realtime_demo/live/backoff.dart';
import 'package:flutter_realtime_demo/live/live_channel.dart';
import 'package:flutter_realtime_demo/live/sse_channel.dart';
import 'package:flutter_realtime_demo/live/ws_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:realtime_server/chat_hub.dart' as server;
import 'package:realtime_server/handlers.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<T> _until<T>(Stream<T> stream, bool Function(T) test) =>
    stream.firstWhere(test).timeout(const Duration(seconds: 5));

void main() {
  late server.ChatHub hub;
  late HttpServer http;
  late Dio dio;
  final fast = Backoff(base: const Duration(milliseconds: 100), jitter: 0);

  Future<void> start({required bool replay}) async {
    hub = server.ChatHub(replay: replay);
    http = await io.serve(
      buildHandler(hub, server.JobStore()),
      InternetAddress.loopbackIPv4,
      0,
    );
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:${http.port}'));
  }

  tearDown(() async {
    await http.close(force: true);
  });

  for (final transport in ['sse', 'ws']) {
    LiveChannel channel() => transport == 'sse'
        ? SseChannel(dio, backoff: fast)
        : WsChannel(Uri.parse('ws://localhost:${http.port}/ws'), backoff: fast);

    test(
      '$transport delivers live messages and reconnects after a drop',
      () async {
        await start(replay: false);
        final live = channel();
        final connected = _until(live.status, (s) => s == LiveStatus.connected);
        live.connect();
        await connected;

        final first = _until(live.messages, (m) => m.body == 'one');
        hub.post(author: 'bot', body: 'one');
        await first;

        final back = live.status
            .skipWhile((s) => s == LiveStatus.connected)
            .firstWhere((s) => s == LiveStatus.connected)
            .timeout(const Duration(seconds: 5));
        hub.dropConnections();
        await back;

        final second = _until(live.messages, (m) => m.body == 'two');
        hub.post(author: 'bot', body: 'two');
        await second;
        await live.dispose();
      },
    );

    test('$transport: the bloc recovers what the stream missed', () async {
      await start(replay: false);
      final live = channel();
      final bloc = ChatBloc(ChatApi(dio), live)..add(const ChatStarted());
      await _until(bloc.stream, (s) => s.live == LiveStatus.connected);

      bloc.add(const ChatPaused());
      await _until(bloc.stream, (s) => s.live == LiveStatus.disconnected);
      hub.post(author: 'bot', body: 'sent while paused');

      bloc.add(const ChatResumed());
      final state = await _until(
        bloc.stream,
        (s) => s.messages.any((m) => m.body == 'sent while paused'),
      );
      expect(state.messages.length, 1);
      await bloc.close();
      await live.dispose();
    });
  }

  test('sse with replay resumes from Last-Event-ID on its own', () async {
    await start(replay: true);
    final live = SseChannel(dio, backoff: fast);
    final connected = _until(live.status, (s) => s == LiveStatus.connected);
    live.connect();
    await connected;
    final first = _until(live.messages, (m) => m.body == 'one');
    hub.post(author: 'bot', body: 'one');
    await first;

    final missed = <String>[];
    final sub = live.messages.listen((m) => missed.add(m.body));
    hub.dropConnections();
    hub.post(author: 'bot', body: 'two');
    await _until(
      live.status.skipWhile((s) => s == LiveStatus.connected),
      (s) => s == LiveStatus.connected,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(missed, ['two']);
    await sub.cancel();
    await live.dispose();
  });

  test('dio: cancelling the subscription leaves the connection open', () async {
    await start(replay: false);
    final cancel = CancelToken();
    final response = await dio.get<ResponseBody>(
      '/events',
      cancelToken: cancel,
      options: Options(responseType: ResponseType.stream),
    );
    final writer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => hub.post(author: 'bot', body: 'tick'),
    );
    final sub = response.data!.stream
        .handleError((_) {}, test: (e) => e is DioException)
        .listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(http.connectionsInfo().active, 1);

    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(http.connectionsInfo().active, 1);

    cancel.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(http.connectionsInfo().active, 0);
    writer.cancel();
  });
}
