import 'package:fake_async/fake_async.dart';
import 'package:flutter_realtime_demo/data/chat_api.dart';
import 'package:flutter_realtime_demo/jobs/job_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockChatApi extends Mock implements ChatApi {}

void main() {
  late MockChatApi api;

  setUp(() {
    api = MockChatApi();
    when(() => api.createJob()).thenAnswer((_) async => 'job-1');
  });

  test('stops polling at the first terminal status', () {
    fakeAsync((async) {
      var calls = 0;
      when(() => api.jobStatus('job-1')).thenAnswer(
        (_) async => ++calls < 3 ? JobStatus.pending : JobStatus.done,
      );
      final cubit = JobCubit(api)..start();
      async.elapse(const Duration(seconds: 10));

      expect(cubit.state.phase, JobPhase.done);
      expect(cubit.state.polls, 3);
      verify(() => api.jobStatus('job-1')).called(3);
      cubit.close();
    });
  });

  test('gives up after the poll limit', () {
    fakeAsync((async) {
      when(
        () => api.jobStatus('job-1'),
      ).thenAnswer((_) async => JobStatus.pending);
      final cubit = JobCubit(api, maxPolls: 5)..start();
      async.elapse(const Duration(minutes: 1));

      expect(cubit.state.phase, JobPhase.timedOut);
      verify(() => api.jobStatus('job-1')).called(5);
      cubit.close();
    });
  });
}
