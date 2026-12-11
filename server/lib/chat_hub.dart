import 'dart:async';

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.author,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final String author;
  final String body;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'author': author,
    'body': body,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class ChatHub {
  ChatHub({this.replay = true, this.historyLimit = 500});

  final bool replay;
  final int historyLimit;
  final _messages = <ChatMessage>[];
  final _created = StreamController<ChatMessage>.broadcast();
  final _drops = StreamController<void>.broadcast();
  int _nextId = 1;

  Stream<ChatMessage> get created => _created.stream;
  Stream<void> get drops => _drops.stream;

  ChatMessage post({required String author, required String body}) {
    final message = ChatMessage(
      id: _nextId++,
      author: author,
      body: body,
      createdAt: DateTime.now(),
    );
    _messages.add(message);
    if (_messages.length > historyLimit) _messages.removeAt(0);
    _created.add(message);
    return message;
  }

  List<ChatMessage> after(int? id, {int limit = 100}) {
    final start = id ?? 0;
    return _messages.where((m) => m.id > start).take(limit).toList();
  }

  void dropConnections() => _drops.add(null);

  Future<void> close() async {
    await _created.close();
    await _drops.close();
  }
}

enum JobStatus { pending, done }

class JobStore {
  JobStore({this.duration = const Duration(seconds: 6)});

  final Duration duration;
  final _readyAt = <String, DateTime>{};
  int _nextId = 1;

  String create() {
    final id = 'job-${_nextId++}';
    _readyAt[id] = DateTime.now().add(duration);
    return id;
  }

  JobStatus? status(String id) {
    final readyAt = _readyAt[id];
    if (readyAt == null) return null;
    return DateTime.now().isBefore(readyAt)
        ? JobStatus.pending
        : JobStatus.done;
  }
}
