part of 'chat_bloc.dart';

class ChatState extends Equatable {
  const ChatState({
    this.messages = const [],
    this.live = LiveStatus.disconnected,
    this.loading = true,
    this.sending = false,
    this.awaitingReply = false,
    this.error,
  });

  final List<ChatMessage> messages;
  final LiveStatus live;
  final bool loading;
  final bool sending;
  final bool awaitingReply;
  final String? error;

  ChatState copyWith({
    List<ChatMessage>? messages,
    LiveStatus? live,
    bool? loading,
    bool? sending,
    bool? awaitingReply,
    String? error,
    bool clearError = false,
  }) => ChatState(
    messages: messages ?? this.messages,
    live: live ?? this.live,
    loading: loading ?? this.loading,
    sending: sending ?? this.sending,
    awaitingReply: awaitingReply ?? this.awaitingReply,
    error: clearError ? null : error ?? this.error,
  );

  @override
  List<Object?> get props => [
    messages,
    live,
    loading,
    sending,
    awaitingReply,
    error,
  ];
}
