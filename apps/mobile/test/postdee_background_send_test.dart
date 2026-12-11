import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/platform/postdee_background_send.dart';

/// The Dart side of the sending notification (BackgroundSendService.kt):
/// owner decision 2026-12-11, a member may leave the app while a post is
/// prepared and sent.
void main() {
  // Each call is [method, arguments], so maps compare by content.
  late List<List<Object?>> calls;
  late BackgroundSendCall previousCall;
  late bool Function() previousSupported;
  Object? startAnswer;

  const sending = BackgroundSendStatus(
      title: 'PostDee is sending your post',
      text: 'Uploading video',
      percent: 40);

  Map<String, Object?> argumentsOf(List<Object?> call) =>
      call[1]! as Map<String, Object?>;

  setUp(() {
    calls = [];
    startAnswer = true;
    previousCall = PostDeeBackgroundSend.call;
    previousSupported = PostDeeBackgroundSend.supported;
    PostDeeBackgroundSend.supported = () => true;
    PostDeeBackgroundSend.call = (method, [arguments]) async {
      calls.add([method, arguments]);
      if (method == 'start') {
        final answer = startAnswer;
        if (answer is Exception) throw answer;
        return answer;
      }
      return null;
    };
  });

  tearDown(() {
    PostDeeBackgroundSend.call = previousCall;
    PostDeeBackgroundSend.supported = previousSupported;
    PostDeeBackgroundSend.resetForTest();
  });

  test('where it is not supported nothing is asked of the platform', () async {
    PostDeeBackgroundSend.supported = () => false;
    expect(await PostDeeBackgroundSend.begin(sending), isNull);
    await PostDeeBackgroundSend.clearNotice();
    expect(calls, isEmpty);
    expect(PostDeeBackgroundSend.isSupported, isFalse);
  });

  test('begin starts the service with the first status', () async {
    final session = await PostDeeBackgroundSend.begin(sending);
    expect(session, isNotNull);
    expect(calls, [
      [
        'start',
        {
          'title': 'PostDee is sending your post',
          'text': 'Uploading video',
          'percent': 40,
        }
      ],
    ]);
  });

  test('a refused or failed start leaves the send in the foreground only',
      () async {
    startAnswer = false;
    expect(await PostDeeBackgroundSend.begin(sending), isNull);
    startAnswer = Exception('ForegroundServiceStartNotAllowedException');
    expect(await PostDeeBackgroundSend.begin(sending), isNull);
  });

  test('a moving percent is sent at most once a second, a new step at once',
      () async {
    var now = DateTime(2026, 12, 11, 10);
    await withClock(Clock(() => now), () async {
      final session = (await PostDeeBackgroundSend.begin(sending))!;
      calls.clear();

      session.update(sending);
      expect(calls, isEmpty, reason: 'nothing changed');

      session.update(const BackgroundSendStatus(
          title: 'PostDee is sending your post',
          text: 'Uploading video',
          percent: 41));
      expect(calls, isEmpty,
          reason: 'Android drops notification updates that come too often');

      now = now.add(const Duration(milliseconds: 1000));
      session.update(const BackgroundSendStatus(
          title: 'PostDee is sending your post',
          text: 'Uploading video',
          percent: 42));
      expect(calls.single[0], 'update');
      expect(argumentsOf(calls.single)['percent'], 42);

      calls.clear();
      now = now.add(const Duration(milliseconds: 10));
      session.update(const BackgroundSendStatus(
          title: 'PostDee is sending your post',
          text: 'Creating post',
          percent: 42));
      expect(argumentsOf(calls.single)['text'], 'Creating post',
          reason: 'a new step shows at once');
    });
  });

  test('a moving bar without a percent is sent as null', () async {
    final session = (await PostDeeBackgroundSend.begin(
        const BackgroundSendStatus(title: 't', text: 'x')))!;
    expect(argumentsOf(calls.single)['percent'], isNull);
    session.update(const BackgroundSendStatus(title: 't', text: 'y'));
    expect(calls.last, [
      'update',
      {'title': 't', 'text': 'y', 'percent': null}
    ]);
  });

  test('end stops the service once and may leave a notice', () async {
    final session = (await PostDeeBackgroundSend.begin(sending))!;
    calls.clear();
    await session.end(
        notice: const BackgroundSendNotice(
            title: 'Could not send post',
            text: 'Your draft is still on this device.',
            needsAttention: true));
    expect(calls, [
      [
        'stop',
        {
          'noticeTitle': 'Could not send post',
          'noticeText': 'Your draft is still on this device.',
          'noticeNeedsAttention': true,
        }
      ],
    ]);
    expect(session.isEnded, isTrue);

    await session.end();
    session.update(const BackgroundSendStatus(
        title: 'PostDee is sending your post', text: 'later', percent: 90));
    expect(calls, hasLength(1), reason: 'an ended session sends nothing');
  });

  test('end without a notice only stops the service', () async {
    final session = (await PostDeeBackgroundSend.begin(sending))!;
    calls.clear();
    await session.end();
    expect(calls, [
      ['stop', <String, Object?>{}]
    ]);
  });

  test('a new send ends the one still open, so one notification shows',
      () async {
    final first = (await PostDeeBackgroundSend.begin(sending))!;
    calls.clear();
    final second = await PostDeeBackgroundSend.begin(sending);
    expect(first.isEnded, isTrue);
    expect(second, isNotNull);
    expect(calls.map((call) => call[0]), ['stop', 'start']);
  });

  test('platform errors never reach the send', () async {
    final session = (await PostDeeBackgroundSend.begin(sending))!;
    PostDeeBackgroundSend.call = (method, [arguments]) async =>
        throw Exception('MissingPluginException');
    session.update(const BackgroundSendStatus(
        title: 'PostDee is sending your post', text: 'Creating post'));
    await Future<void>.delayed(Duration.zero);
    await session.end();
    await PostDeeBackgroundSend.clearNotice();
  });

  test('clearNotice asks the platform to remove a left notice', () async {
    await PostDeeBackgroundSend.clearNotice();
    expect(calls, [
      ['clearNotice', null]
    ]);
  });
}
