part of 'chat_bloc.dart';

sealed class ChatEvent {
  const ChatEvent();
}

final class ChatStarted extends ChatEvent {
  const ChatStarted();
}

final class ChatPaused extends ChatEvent {
  const ChatPaused();
}

final class ChatResumed extends ChatEvent {
  const ChatResumed();
}

final class ChatMessageSent extends ChatEvent {
  const ChatMessageSent(this.body);

  final String body;
}

final class _LiveMessageReceived extends ChatEvent {
  const _LiveMessageReceived(this.message);

  final ChatMessage message;
}

final class _LiveStatusChanged extends ChatEvent {
  const _LiveStatusChanged(this.status);

  final LiveStatus status;
}

final class _Ticked extends ChatEvent {
  const _Ticked();
}

final class _CatchUpRequested extends ChatEvent {
  const _CatchUpRequested();
}
