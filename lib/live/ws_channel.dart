import 'dart:convert';
import 'dart:io';

import '../data/chat_message.dart';
import 'live_channel.dart';

class WsChannel extends ReconnectingChannel {
  WsChannel(
    this.uri, {
    this.pingInterval = const Duration(seconds: 20),
    super.backoff,
  }) : super(idleTimeout: null);

  final Uri uri;
  final Duration pingInterval;

  @override
  Future<LiveConnection> open() async {
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(uri.toString());
    } on WebSocketException catch (e) {
      if (e.httpStatusCode == 401) throw LiveAuthException();
      if (e.httpStatusCode == 429) throw LiveRateLimitedException();
      rethrow;
    }
    socket.pingInterval = pingInterval;
    final messages = socket.map((raw) {
      final json = jsonDecode(raw as String) as Map<String, dynamic>;
      if (json['type'] != 'message.created') return null;
      return ChatMessage.fromJson(json['message'] as Map<String, dynamic>);
    });
    return LiveConnection(messages, socket.close);
  }
}
