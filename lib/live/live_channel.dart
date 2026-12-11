import 'dart:async';

import '../data/chat_message.dart';
import 'backoff.dart';

enum LiveStatus { disconnected, connecting, connected, unauthorized }

class LiveAuthException implements Exception {}

class LiveRateLimitedException implements Exception {}

class LiveConnection {
  const LiveConnection(this.messages, this.close);

  final Stream<ChatMessage?> messages;
  final Future<void> Function() close;
}

abstract interface class LiveChannel {
  Stream<ChatMessage> get messages;
  Stream<LiveStatus> get status;
  void connect();
  void disconnect();
  Future<void> dispose();
}

abstract class ReconnectingChannel implements LiveChannel {
  ReconnectingChannel({
    Backoff? backoff,
    this.idleTimeout = const Duration(seconds: 45),
    this.stableAfter = const Duration(seconds: 10),
  }) : _backoff = backoff ?? Backoff();

  final Backoff _backoff;
  final Duration? idleTimeout;
  final Duration stableAfter;
  final _messages = StreamController<ChatMessage>.broadcast();
  final _status = StreamController<LiveStatus>.broadcast();

  StreamSubscription<ChatMessage?>? _subscription;
  LiveConnection? _connection;
  Timer? _retryTimer;
  Timer? _stableTimer;
  int _attempt = 0;
  int _session = 0;
  bool _wanted = false;
  bool _disposed = false;

  @override
  Stream<ChatMessage> get messages => _messages.stream;

  @override
  Stream<LiveStatus> get status => _status.stream;

  Future<LiveConnection> open();

  @override
  void connect() {
    if (_disposed) return;
    _wanted = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _start();
  }

  @override
  void disconnect() {
    _wanted = false;
    _session++;
    _retryTimer?.cancel();
    _retryTimer = null;
    _teardown();
    _emit(LiveStatus.disconnected);
  }

  @override
  Future<void> dispose() async {
    disconnect();
    _disposed = true;
    await _messages.close();
    await _status.close();
  }

  Future<void> _start() async {
    final session = ++_session;
    _teardown();
    _emit(LiveStatus.connecting);
    try {
      final connection = await open();
      if (session != _session) {
        await connection.close();
        return;
      }
      _connection = connection;
      _emit(LiveStatus.connected);
      _stableTimer = Timer(stableAfter, () => _attempt = 0);
      final idle = idleTimeout;
      final stream = idle == null
          ? connection.messages
          : connection.messages.timeout(idle);
      _subscription = stream.listen(
        (message) {
          if (message != null) _messages.add(message);
        },
        onError: (_) => _dropped(session),
        onDone: () => _dropped(session),
        cancelOnError: true,
      );
    } on LiveAuthException {
      if (session != _session) return;
      _wanted = false;
      _teardown();
      _emit(LiveStatus.unauthorized);
    } on LiveRateLimitedException {
      if (session != _session) return;
      _dropped(session, linear: true);
    } catch (_) {
      if (session != _session) return;
      _dropped(session);
    }
  }

  void _dropped(int session, {bool linear = false}) {
    if (session != _session) return;
    _teardown();
    _emit(LiveStatus.disconnected);
    if (!_wanted || _disposed) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(_backoff.delay(++_attempt, linear: linear), _start);
  }

  void _teardown() {
    _stableTimer?.cancel();
    _stableTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _connection?.close();
    _connection = null;
  }

  void _emit(LiveStatus status) {
    if (!_status.isClosed) _status.add(status);
  }
}
