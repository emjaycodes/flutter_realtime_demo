import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/chat_api.dart';
import '../data/chat_message.dart';
import '../live/live_channel.dart';

part 'chat_event.dart';
part 'chat_state.dart';

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  ChatBloc(
    this._api,
    this._live, {
    this.author = 'me',
    this.tick = const Duration(seconds: 3),
    this.idlePoll = const Duration(seconds: 30),
    this.replyWait = const Duration(seconds: 70),
    this.pageSize = 100,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now,
       super(const ChatState()) {
    on<ChatStarted>(_onStarted);
    on<ChatResumed>(_onResumed);
    on<ChatPaused>(_onPaused);
    on<ChatMessageSent>(_onSent, transformer: droppable());
    on<_LiveMessageReceived>(_onLiveMessage);
    on<_LiveStatusChanged>(_onLiveStatus);
    on<_Ticked>(_onTicked);
    on<_CatchUpRequested>(_onCatchUp, transformer: droppable());

    _messageSub = _live.messages.listen((m) => add(_LiveMessageReceived(m)));
    _statusSub = _live.status.listen((s) => add(_LiveStatusChanged(s)));
  }

  final ChatApi _api;
  final LiveChannel _live;
  final DateTime Function() _now;
  final String author;
  final Duration tick;
  final Duration idlePoll;
  final Duration replyWait;
  final int pageSize;

  late final StreamSubscription<ChatMessage> _messageSub;
  late final StreamSubscription<LiveStatus> _statusSub;
  Timer? _ticker;
  DateTime? _lastCatchUp;
  int? _cursor;
  DateTime? _awaitingSince;
  int _awaitingAfter = 0;

  void _onStarted(ChatStarted event, Emitter<ChatState> emit) {
    add(const _CatchUpRequested());
    add(const ChatResumed());
  }

  void _onResumed(ChatResumed event, Emitter<ChatState> emit) {
    _live.connect();
    _ticker?.cancel();
    _ticker = Timer.periodic(tick, (_) => add(const _Ticked()));
  }

  void _onPaused(ChatPaused event, Emitter<ChatState> emit) {
    _ticker?.cancel();
    _ticker = null;
    _live.disconnect();
  }

  void _onLiveStatus(_LiveStatusChanged event, Emitter<ChatState> emit) {
    final reconnected =
        event.status == LiveStatus.connected &&
        state.live != LiveStatus.connected;
    emit(state.copyWith(live: event.status));
    if (reconnected) add(const _CatchUpRequested());
  }

  void _onLiveMessage(_LiveMessageReceived event, Emitter<ChatState> emit) {
    _merge([event.message], emit);
  }

  void _onTicked(_Ticked event, Emitter<ChatState> emit) {
    final since = _awaitingSince;
    if (since != null && _now().difference(since) > replyWait) {
      _awaitingSince = null;
      emit(state.copyWith(awaitingReply: false));
    }
    if (state.live == LiveStatus.connected) return;
    final interval = state.awaitingReply ? tick : idlePoll;
    final last = _lastCatchUp;
    if (last == null || _now().difference(last) >= interval) {
      add(const _CatchUpRequested());
    }
  }

  Future<void> _onCatchUp(
    _CatchUpRequested event,
    Emitter<ChatState> emit,
  ) async {
    _lastCatchUp = _now();
    try {
      List<ChatMessage> page;
      do {
        page = await _api.messagesAfter(_cursor, limit: pageSize);
        if (page.isEmpty) break;
        _cursor = page.last.id;
        _merge(page, emit);
      } while (page.length == pageSize);
      emit(state.copyWith(loading: false, clearError: true));
    } catch (_) {
      if (state.loading) {
        emit(state.copyWith(loading: false, error: 'Could not load messages.'));
      }
    }
  }

  Future<void> _onSent(ChatMessageSent event, Emitter<ChatState> emit) async {
    final body = event.body.trim();
    if (body.isEmpty) return;
    emit(state.copyWith(sending: true, clearError: true));
    try {
      final sent = await _api.send(author, body);
      _awaitingSince = _now();
      _awaitingAfter = sent.id;
      emit(state.copyWith(sending: false, awaitingReply: true));
      _merge([sent], emit);
    } catch (_) {
      emit(state.copyWith(sending: false, error: 'Message not sent.'));
    }
  }

  void _merge(List<ChatMessage> incoming, Emitter<ChatState> emit) {
    if (incoming.isEmpty) return;
    final replied = incoming.any(
      (m) => m.author != author && m.id > _awaitingAfter,
    );
    if (replied) _awaitingSince = null;
    emit(
      state.copyWith(
        messages: mergeById(state.messages, incoming),
        awaitingReply: state.awaitingReply && !replied,
      ),
    );
  }

  @override
  Future<void> close() async {
    _ticker?.cancel();
    _live.disconnect();
    await _messageSub.cancel();
    await _statusSub.cancel();
    return super.close();
  }
}
