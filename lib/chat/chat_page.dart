import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../jobs/job_cubit.dart';
import '../live/live_channel.dart';
import 'chat_bloc.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.transport});

  final String transport;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final chat = context.read<ChatBloc>();
    _lifecycle = AppLifecycleListener(
      onHide: () => chat.add(const ChatPaused()),
      onShow: () => chat.add(const ChatResumed()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _input.dispose();
    super.dispose();
  }

  void _send() {
    context.read<ChatBloc>().add(ChatMessageSent(_input.text));
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chat over ${widget.transport.toUpperCase()}'),
        actions: const [_LiveBadge(), SizedBox(width: 12)],
      ),
      body: Column(
        children: [
          const _JobBar(),
          Expanded(
            child: BlocBuilder<ChatBloc, ChatState>(
              builder: (context, state) {
                if (state.loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state.error != null && state.messages.isEmpty) {
                  return Center(child: Text(state.error!));
                }
                final messages = state.messages.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    return ListTile(
                      dense: true,
                      title: Text(m.body),
                      subtitle: Text('#${m.id} · ${m.author}'),
                    );
                  },
                );
              },
            ),
          ),
          BlocSelector<ChatBloc, ChatState, bool>(
            selector: (state) => state.awaitingReply,
            builder: (context, awaiting) => awaiting
                ? const LinearProgressIndicator(minHeight: 2)
                : const SizedBox(height: 2),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(onPressed: _send, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<ChatBloc, ChatState, (LiveStatus, bool)>(
      selector: (state) => (state.live, state.awaitingReply),
      builder: (context, value) {
        final (live, awaiting) = value;
        final (label, color) = switch (live) {
          LiveStatus.connected => ('Live', Colors.green),
          LiveStatus.connecting => ('Connecting', Colors.orange),
          LiveStatus.unauthorized => ('Signed out', Colors.red),
          LiveStatus.disconnected => (
            awaiting ? 'Polling 3s' : 'Polling 30s',
            Colors.grey,
          ),
        };
        return Chip(
          label: Text(label),
          avatar: CircleAvatar(backgroundColor: color, radius: 5),
        );
      },
    );
  }
}

class _JobBar extends StatelessWidget {
  const _JobBar();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JobCubit, JobState>(
      builder: (context, state) {
        final text = switch (state.phase) {
          JobPhase.idle => 'No job running',
          JobPhase.running => 'Processing, poll ${state.polls}',
          JobPhase.done => 'Done after ${state.polls} polls',
          JobPhase.timedOut => 'Gave up after ${state.polls} polls',
          JobPhase.failed => 'Could not start the job',
        };
        return ListTile(
          title: Text(text),
          trailing: FilledButton.tonal(
            onPressed: state.phase == JobPhase.running
                ? null
                : context.read<JobCubit>().start,
            child: const Text('Start job'),
          ),
        );
      },
    );
  }
}
