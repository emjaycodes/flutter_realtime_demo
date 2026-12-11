import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_realtime_demo/chat/chat_bloc.dart';
import 'package:flutter_realtime_demo/data/chat_api.dart';
import 'package:flutter_realtime_demo/data/chat_message.dart';
import 'package:flutter_realtime_demo/live/live_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockChatApi extends Mock implements ChatApi {}

class FakeLiveChannel implements LiveChannel {
  final messageController = StreamController<ChatMessage>.broadcast();
  final statusController = StreamController<LiveStatus>.broadcast();
  int connects = 0;

  @override
  Stream<ChatMessage> get messages => messageController.stream;

  @override
  Stream<LiveStatus> get status => statusController.stream;

  @override
  void connect() => connects++;

  @override
  void disconnect() {}

  @override
  Future<void> dispose() async {}
}

ChatMessage msg(int id, {String author = 'bot'}) => ChatMessage(
  id: id,
  author: author,
  body: 'm$id',
  createdAt: DateTime.utc(2026, 12, 11),
);

void main() {
  late MockChatApi api;
  late FakeLiveChannel live;

  setUp(() {
    api = MockChatApi();
    live = FakeLiveChannel();
  });

  test('a reconnect catches up and overlap never duplicates', () {
    fakeAsync((async) {
      when(
        () => api.messagesAfter(null, limit: any(named: 'limit')),
      ).thenAnswer((_) async => [msg(1), msg(2)]);
      when(
        () => api.messagesAfter(2, limit: any(named: 'limit')),
      ).thenAnswer((_) async => [msg(2), msg(3)]);
      final bloc = ChatBloc(api, live)..add(const ChatStarted());
      async.flushMicrotasks();

      live.statusController.add(LiveStatus.connected);
      async.flushMicrotasks();
      live.messageController.add(msg(3));
      async.flushMicrotasks();

      expect(bloc.state.messages.map((m) => m.id), [1, 2, 3]);
      verify(() => api.messagesAfter(2, limit: any(named: 'limit'))).called(1);
      bloc.close();
    });
  });

  test('polls every 30s while the stream is down and idle', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 11);
      when(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).thenAnswer((_) async => []);
      final bloc = ChatBloc(api, live, clock: () => start.add(async.elapsed))
        ..add(const ChatStarted());

      async.elapse(const Duration(seconds: 29));
      verify(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).called(1);

      async.elapse(const Duration(seconds: 4));
      verify(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).called(1);
      bloc.close();
    });
  });

  test('polls every 3s while waiting for a reply, then stops waiting', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 11);
      when(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).thenAnswer((_) async => []);
      when(
        () => api.send('me', 'hi'),
      ).thenAnswer((_) async => msg(1, author: 'me'));
      final bloc = ChatBloc(api, live, clock: () => start.add(async.elapsed))
        ..add(const ChatStarted());
      async.flushMicrotasks();
      clearInteractions(api);

      bloc.add(const ChatMessageSent('hi'));
      async.elapse(const Duration(seconds: 12));
      expect(bloc.state.awaitingReply, isTrue);
      verify(
        () => api.messagesAfter(null, limit: any(named: 'limit')),
      ).called(4);

      async.elapse(const Duration(seconds: 60));
      expect(bloc.state.awaitingReply, isFalse);
      bloc.close();
    });
  });

  test('a reply from someone else ends the wait', () {
    fakeAsync((async) {
      when(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).thenAnswer((_) async => []);
      when(
        () => api.send('me', 'hi'),
      ).thenAnswer((_) async => msg(5, author: 'me'));
      final bloc = ChatBloc(api, live)..add(const ChatStarted());
      bloc.add(const ChatMessageSent('hi'));
      async.flushMicrotasks();
      expect(bloc.state.awaitingReply, isTrue);

      live.messageController.add(msg(4));
      async.flushMicrotasks();
      expect(bloc.state.awaitingReply, isTrue);

      live.messageController.add(msg(6));
      async.flushMicrotasks();
      expect(bloc.state.awaitingReply, isFalse);
      bloc.close();
    });
  });

  test('does not poll while the stream is connected', () {
    fakeAsync((async) {
      when(
        () => api.messagesAfter(any(), limit: any(named: 'limit')),
      ).thenAnswer((_) async => []);
      final bloc = ChatBloc(api, live)..add(const ChatStarted());
      async.flushMicrotasks();
      live.statusController.add(LiveStatus.connected);
      async.flushMicrotasks();
      clearInteractions(api);

      async.elapse(const Duration(minutes: 5));
      verifyNever(() => api.messagesAfter(any(), limit: any(named: 'limit')));
      bloc.close();
    });
  });

  test('a sent message never moves the catch-up cursor past a gap', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 11);
      when(
        () => api.messagesAfter(null, limit: any(named: 'limit')),
      ).thenAnswer((_) async => [msg(17)]);
      when(
        () => api.messagesAfter(17, limit: any(named: 'limit')),
      ).thenAnswer((_) async => [msg(18), msg(19, author: 'me')]);
      when(
        () => api.send('me', 'hi'),
      ).thenAnswer((_) async => msg(19, author: 'me'));
      final bloc = ChatBloc(api, live, clock: () => start.add(async.elapsed))
        ..add(const ChatStarted());
      async.flushMicrotasks();

      bloc.add(const ChatMessageSent('hi'));
      async.elapse(const Duration(seconds: 3));

      expect(bloc.state.messages.map((m) => m.id), [17, 18, 19]);
      verifyNever(() => api.messagesAfter(19, limit: any(named: 'limit')));
      bloc.close();
    });
  });

  test('catch-up pages until a short page comes back', () {
    fakeAsync((async) {
      when(
        () => api.messagesAfter(null, limit: 2),
      ).thenAnswer((_) async => [msg(1), msg(2)]);
      when(
        () => api.messagesAfter(2, limit: 2),
      ).thenAnswer((_) async => [msg(3), msg(4)]);
      when(
        () => api.messagesAfter(4, limit: 2),
      ).thenAnswer((_) async => [msg(5)]);
      final bloc = ChatBloc(api, live, pageSize: 2)..add(const ChatStarted());
      async.flushMicrotasks();

      expect(bloc.state.messages.map((m) => m.id), [1, 2, 3, 4, 5]);
      bloc.close();
    });
  });
}
