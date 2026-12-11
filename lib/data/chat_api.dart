import 'package:dio/dio.dart';

import 'chat_message.dart';

enum JobStatus { pending, done }

class ChatApi {
  ChatApi(this._dio);

  final Dio _dio;

  Future<List<ChatMessage>> messagesAfter(int? id, {int limit = 100}) async {
    final response = await _dio.get<List<dynamic>>(
      '/messages',
      queryParameters: {'after': ?id, 'limit': limit},
    );
    return response.data!
        .cast<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
  }

  Future<ChatMessage> send(String author, String body) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/messages',
      data: {'author': author, 'body': body},
    );
    return ChatMessage.fromJson(response.data!);
  }

  Future<String> createJob() async {
    final response = await _dio.post<Map<String, dynamic>>('/jobs');
    return response.data!['id'] as String;
  }

  Future<JobStatus> jobStatus(String id) async {
    final response = await _dio.get<Map<String, dynamic>>('/jobs/$id');
    return JobStatus.values.byName(response.data!['status'] as String);
  }
}
