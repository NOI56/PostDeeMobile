import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/monitoring/postdee_handled_problems.dart';

void main() {
  tearDown(() => PostDeeHandledProblems.configure(null));

  const problem = PostDeeHandledProblem(
      'preview_open_failed', {'attempts': '2', 'view': 'texture'});

  test('a problem reaches the configured error report with its labels',
      () async {
    final recorded = <PostDeeHandledProblem>[];
    final stacks = <StackTrace>[];
    PostDeeHandledProblems.configure((problem, stackTrace) async {
      recorded.add(problem);
      stacks.add(stackTrace);
    });

    await PostDeeHandledProblems.report(problem);

    expect(recorded.single.kind, 'preview_open_failed');
    expect(recorded.single.details, {'attempts': '2', 'view': 'texture'});
    expect(recorded.single.toString(),
        'PostDeeHandledProblem(preview_open_failed) attempts=2 view=texture');
    expect(stacks.single.toString(), isNotEmpty);
  });

  test('nothing is sent while error reports are off', () async {
    expect(PostDeeHandledProblems.isConfigured, isFalse);
    await expectLater(PostDeeHandledProblems.report(problem), completes);
  });

  test('a report that fails never reaches the caller', () async {
    PostDeeHandledProblems.configure(
        (_, __) async => throw StateError('offline'));
    await expectLater(PostDeeHandledProblems.report(problem), completes);

    PostDeeHandledProblems.configure((_, __) => throw StateError('broken'));
    await expectLater(PostDeeHandledProblems.report(problem), completes);
  });
}
