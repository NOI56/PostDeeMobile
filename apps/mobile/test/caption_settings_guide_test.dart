import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/captions/caption_settings_guide_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'uploader_caption_english_test.dart';

class _MemoryGuideStore implements CaptionSettingsGuideStore {
  final seen = <String>{};
  final reads = <String>[];
  final marks = <String>[];
  Object? readError;

  @override
  Future<bool> hasSeen(String ownerUserId) async {
    reads.add(ownerUserId);
    if (readError != null) throw readError!;
    return seen.contains(ownerUserId);
  }

  @override
  Future<void> markSeen(String ownerUserId) async {
    marks.add(ownerUserId);
    seen.add(ownerUserId);
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder get _guide => _key('caption-settings-guide');
Finder get _guideButton => _key('caption-settings-guide-button');

Future<CaptionEnglishFixture> _mount(WidgetTester tester,
    {Locale locale = const Locale('en'),
    Size size = const Size(430, 1100),
    double scale = 1,
    bool dark = false,
    CaptionQuotaResult? aiQuota}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fixture = CaptionEnglishFixture(locale: locale, scale: scale, dark: dark);
  if (aiQuota != null) fixture.aiQuota = aiQuota;
  addTearDown(fixture.dispose);
  await fixture.mount(tester, expandAi: false);
  await tester.pumpAndSettle();
  return fixture;
}

void _expectInsideScreen(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final screen = Offset.zero & tester.view.physicalSize;
  expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight - const Offset(0.01, 0.01)),
      isTrue,
      reason: '$rect should be inside $screen');
}

void main() {
  late _MemoryGuideStore guides;
  CaptionSettingsGuideStore? previousOverride;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: captionEnglishOwner, idToken: 'caption-guide-test'));
    guides = _MemoryGuideStore();
    previousOverride = debugCaptionSettingsGuideStoreOverride;
    debugCaptionSettingsGuideStoreOverride = guides;
  });
  tearDown(() {
    debugCaptionSettingsGuideStoreOverride = previousOverride;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets(
      'a first caption visit is covered until the settings button is tapped',
      (tester) async {
    final fixture = await _mount(tester);
    expect(guides.reads, [captionEnglishOwner]);
    expect(_guide, findsOneWidget);
    expect(_guideButton.hitTestable(), findsOneWidget);
    expect(find.text('Set up more caption options here'), findsOneWidget);
    expect(
        find.text('Choose the language and writing style, '
            'and tell AI what kind of caption you want.'),
        findsOneWidget);
    // The copy sits on the real button, and nothing else can be tapped.
    expect(tester.getCenter(_guideButton),
        tester.getCenter(_key('uploader-ai-settings-button')));
    for (final key in [
      'uploader-ai-generate-button',
      'uploader-caption-field',
      'uploader-platform-captions-toggle',
      'uploader-progress-0',
    ]) {
      expect(_key(key).hitTestable(), findsNothing, reason: key);
    }
    await tester.tap(_key('uploader-ai-generate-button'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-target-sheet'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(guides.marks, isEmpty);

    await tester.tap(_guideButton);
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
    expect(_guide, findsNothing);
    expect(guides.marks, [captionEnglishOwner]);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-settings-sheet'), findsNothing);
    expect(_guide, findsNothing);
    expect(_key('uploader-ai-generate-button').hitTestable(), findsOneWidget);
    expect(_key('uploader-ai-settings-button').hitTestable(), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);
  });

  testWidgets(
      '"Got it" closes the guide without opening the settings, for good',
      (tester) async {
    final fixture = await _mount(tester);
    final dismiss = _key('caption-settings-guide-dismiss');
    expect(dismiss.hitTestable(), findsOneWidget);
    expect(find.descendant(of: dismiss, matching: find.text('Got it')),
        findsOneWidget);

    await tester.tap(dismiss);
    await tester.pumpAndSettle();
    expect(_guide, findsNothing);
    expect(_key('uploader-ai-settings-sheet'), findsNothing);
    expect(guides.marks, [captionEnglishOwner]);
    // Typing or asking AI works at once, with nothing sent or spent.
    expect(_key('uploader-caption-field').hitTestable(), findsOneWidget);
    expect(_key('uploader-ai-generate-button').hitTestable(), findsOneWidget);
    expect(_key('uploader-ai-settings-button').hitTestable(), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploadRequests, isEmpty);

    // It does not come back on the next visit.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(_key('uploader-progress-1'));
    await tester.pumpAndSettle();
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(_guide, findsNothing);
  });

  testWidgets('an account that has seen it goes straight to the caption step',
      (tester) async {
    guides.seen.add(captionEnglishOwner);
    await _mount(tester);
    expect(_guide, findsNothing);
    expect(_key('uploader-ai-generate-button').hitTestable(), findsOneWidget);
    expect(_key('uploader-ai-settings-button').hitTestable(), findsOneWidget);
  });

  testWidgets('the guide is asked for each account, not once per phone',
      (tester) async {
    guides.seen.add('someone-else');
    await _mount(tester);
    expect(_guide, findsOneWidget);
  });

  testWidgets('Back leaves the step and the guide returns on the next visit',
      (tester) async {
    await _mount(tester);
    expect(_guide, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_guide, findsNothing);
    expect(guides.marks, isEmpty);

    await tester.tap(_key('uploader-progress-1'));
    await tester.pumpAndSettle();
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(_guide, findsOneWidget);
    expect(_guideButton.hitTestable(), findsOneWidget);
  });

  testWidgets('a failed read never covers the caption step', (tester) async {
    guides.readError = StateError('preferences unavailable');
    await _mount(tester);
    expect(_guide, findsNothing);
    expect(_key('uploader-ai-generate-button').hitTestable(), findsOneWidget);
  });

  testWidgets('a free plan is guided to the settings too', (tester) async {
    await _mount(tester,
        aiQuota: const CaptionQuotaResult(
            plan: 'BASIC',
            quota: RealClipCaptionQuota(
                limit: 0, usedThisMonth: 0, remainingThisMonth: 0)));
    expect(_guide, findsOneWidget);
    await tester.tap(_guideButton);
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
    expect(_key('uploader-caption-language'), findsOneWidget);
  });

  for (final (code, title, message, dismiss) in [
    (
      'th',
      'ตั้งค่าแคปชั่นเพิ่มเติมได้ที่นี่',
      'เลือกภาษา สไตล์การเขียน และบอก AI ว่าอยากได้แคปชั่นแบบไหน',
      'เข้าใจแล้ว'
    ),
    (
      'vi',
      'Thiết lập thêm cho chú thích tại đây',
      'Chọn ngôn ngữ, phong cách viết và cho AI biết bạn muốn chú thích như thế nào.',
      'Đã hiểu'
    ),
    (
      'tl',
      'Mag-set ng iba pang opsyon ng caption dito',
      'Pumili ng wika at estilo ng pagsulat, at sabihin sa AI kung anong klaseng caption ang gusto mo.',
      'OK'
    ),
  ]) {
    testWidgets('the guide speaks $code', (tester) async {
      await _mount(tester, locale: Locale(code));
      expect(findDisplayText(title), findsOneWidget);
      expect(findDisplayText(message), findsOneWidget);
      expect(
          find.descendant(
              of: _key('caption-settings-guide-dismiss'),
              matching: findDisplayText(dismiss)),
          findsOneWidget);
      final button = tester.widget<IconButton>(_guideButton);
      expect(
          button.tooltip,
          tester
              .widget<IconButton>(_key('uploader-ai-settings-button'))
              .tooltip);
    });
  }

  for (final (label, size, scale, dark) in [
    ('small phone with large text', const Size(360, 640), 2.0, false),
    ('small phone in dark mode', const Size(360, 640), 1.3, true),
  ]) {
    testWidgets('the explanation and button stay on screen: $label',
        (tester) async {
      await _mount(tester,
          locale: const Locale('th'), size: size, scale: scale, dark: dark);
      expect(tester.takeException(), isNull);
      expect(_guideButton.hitTestable(), findsOneWidget);
      _expectInsideScreen(tester, _guideButton);
      _expectInsideScreen(tester, _key('caption-settings-guide-bubble'));
      _expectInsideScreen(tester, _key('caption-settings-guide-dismiss'));
      await tester.tap(_guideButton);
      await tester.pumpAndSettle();
      expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('SharedPreferencesCaptionSettingsGuideStore', () {
    test('remembers each account separately and forgets a deleted one',
        () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesCaptionSettingsGuideStore();
      expect(await store.hasSeen('owner-a'), isFalse);
      await store.markSeen('owner-a');
      expect(await store.hasSeen('owner-a'), isTrue);
      expect(await store.hasSeen('owner-b'), isFalse);
      await store.clearForDeletedAccount('owner-a');
      expect(await store.hasSeen('owner-a'), isFalse);
    });

    test('an unknown account is never guided', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesCaptionSettingsGuideStore();
      expect(await store.hasSeen(''), isTrue);
      await store.markSeen('');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  });
}
