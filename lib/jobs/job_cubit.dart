import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/chat_api.dart';

enum JobPhase { idle, running, done, timedOut, failed }

class JobState extends Equatable {
  const JobState({this.phase = JobPhase.idle, this.jobId, this.polls = 0});

  final JobPhase phase;
  final String? jobId;
  final int polls;

  @override
  List<Object?> get props => [phase, jobId, polls];
}

class JobCubit extends Cubit<JobState> {
  JobCubit(
    this._api, {
    this.interval = const Duration(seconds: 1),
    this.maxPolls = 20,
  }) : super(const JobState());

  final ChatApi _api;
  final Duration interval;
  final int maxPolls;
  Timer? _timer;
  bool _inFlight = false;

  Future<void> start() async {
    _timer?.cancel();
    emit(const JobState(phase: JobPhase.running));
    try {
      final id = await _api.createJob();
      if (isClosed) return;
      emit(JobState(phase: JobPhase.running, jobId: id));
      _timer = Timer.periodic(interval, (_) => _poll(id));
    } catch (_) {
      if (!isClosed) emit(const JobState(phase: JobPhase.failed));
    }
  }

  Future<void> _poll(String id) async {
    if (_inFlight) return;
    if (state.polls >= maxPolls) {
      return _finish(
        JobState(phase: JobPhase.timedOut, jobId: id, polls: state.polls),
      );
    }
    _inFlight = true;
    try {
      final status = await _api.jobStatus(id);
      if (isClosed || state.jobId != id) return;
      final polls = state.polls + 1;
      if (status == JobStatus.done) {
        _finish(JobState(phase: JobPhase.done, jobId: id, polls: polls));
      } else {
        emit(JobState(phase: JobPhase.running, jobId: id, polls: polls));
      }
    } catch (_) {
      if (!isClosed && state.jobId == id) {
        emit(
          JobState(phase: JobPhase.running, jobId: id, polls: state.polls + 1),
        );
      }
    } finally {
      _inFlight = false;
    }
  }

  void _finish(JobState terminal) {
    _timer?.cancel();
    _timer = null;
    emit(terminal);
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
