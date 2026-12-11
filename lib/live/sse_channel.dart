import 'dart:convert';

import 'package:dio/dio.dart';

import '../data/chat_message.dart';
import 'live_channel.dart';
import 'sse_parser.dart';

class SseChannel extends ReconnectingChannel {
  SseChannel(this._dio, {this.path = '/events', super.backoff});

  final Dio _dio;
  final String path;
  String? _lastEventId;

  @override
  Future<LiveConnection> open() async {
    final cancel = CancelToken();
    try {
      final response = await _dio.get<ResponseBody>(
        path,
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration.zero,
          headers: {
            'accept': 'text/event-stream',
            'cache-control': 'no-cache',
            'last-event-id': ?_lastEventId,
          },
        ),
      );
      final messages = response.data!.stream
          .handleError(
            (_) {},
            test: (e) => e is DioException && CancelToken.isCancel(e),
          )
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .transform(const SseParser())
          .map(_toMessage);
      return LiveConnection(messages, () async => cancel.cancel());
    } on DioException catch (e) {
      switch (e.response?.statusCode) {
        case 401:
          throw LiveAuthException();
        case 429:
          throw LiveRateLimitedException();
      }
      rethrow;
    }
  }

  ChatMessage? _toMessage(SseEvent event) {
    if (event.isComment) return null;
    if (event.id != null) _lastEventId = event.id;
    if (event.event != 'message.created') return null;
    return ChatMessage.fromJson(jsonDecode(event.data) as Map<String, dynamic>);
  }
}
