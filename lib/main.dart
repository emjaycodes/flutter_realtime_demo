import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'chat/chat_bloc.dart';
import 'chat/chat_page.dart';
import 'data/chat_api.dart';
import 'jobs/job_cubit.dart';
import 'live/live_channel.dart';
import 'live/sse_channel.dart';
import 'live/ws_channel.dart';

const _apiUrl = String.fromEnvironment('API_URL');
const _transport = String.fromEnvironment('TRANSPORT', defaultValue: 'sse');

void main() {
  final baseUrl = _apiUrl.isNotEmpty
      ? _apiUrl
      : Platform.isAndroid
      ? 'http://10.0.2.2:8080'
      : 'http://localhost:8080';
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  final api = ChatApi(dio);
  final LiveChannel live = _transport == 'ws'
      ? WsChannel(Uri.parse(baseUrl.replaceFirst('http', 'ws')).resolve('/ws'))
      : SseChannel(dio);

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => ChatBloc(api, live)..add(const ChatStarted()),
        ),
        BlocProvider(create: (_) => JobCubit(api)),
      ],
      child: MaterialApp(
        title: 'Real-time demo',
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        home: const ChatPage(transport: _transport),
      ),
    ),
  );
}
