import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_channels_english_test.dart'
    show channelEnglishConnections, channelEnglishIsSelected;
import 'uploader_review_english_test.dart'
    show ReviewEnglishFixture, reviewEnglishNextToReview;
import 'uploader_video_english_test.dart'
    show
        videoEnglishOwner,
        tapVideoEnglishControl,
        revealVideoEnglishControl,
        videoEnglishMainScroll;

const _thaiError = 'ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม: Instagram Reels '
    'เชื่อมต่อก่อน หรือเอาออกจากโพสต์นี้';
const _englishError =
    'This draft includes channels that are not connected: Instagram Reels. '
    'Connect them or remove them from this post.';
const _thaiHint = 'ฉบับร่างเลือกไว้แต่ยังไม่ได้เชื่อม: Instagram Reels';
const _englishHint = 'Selected in this draft but not connected: Instagram Reels';
const _expiredThai =
    'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน';
const _noticeKey = ValueKey('uploader-draft-unavailable-notice');
const _hintKey = ValueKey('uploader-draft-unavailable-hint');
const _removeKey = ValueKey('uploader-remove-unavailable-channels');
Color get _warningColor => AppTheme.warning;

/// Every notice on screen that is about the unconnected Instagram Reels.
Finder get _instagramNotices => find.byWidgetPredicate((widget) =>
    widget is PostDeeNotice && widget.message.contains('Instagram Reels'));

/// Boxed error notices, the look of the form's top error box.
Finder get _errorBoxes => find.byWidgetPredicate((widget) =>
    widget is PostDeeNotice &&
    !widget.subtle &&
    widget.icon == Icons.error_outline);

PostDeeNotice _notice(WidgetTester tester, Key key) =>
    tester.widget<PostDeeNotice>(find.byKey(key));

/// Seeds a draft that selected TikTok (connected) and Instagram Reels (not
/// connected now) and opens it; a resumed draft opens on the channels step.
Future<ReviewEnglishFixture> _openDraft(WidgetTester tester, Locale locale,
    {double scale = 1, bool expired = false}) async {
  final fixture = ReviewEnglishFixture(locale: locale, scale: scale);
  addTearDown(fixture.dispose);
  await fixture.seed(
      platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
      scheduledAt: expired
          ? fixture.clock.subtract(const Duration(days: 1)).toUtc()
          : null);
  fixture.connections = [channelEnglishConnections.first];
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
  return fixture;
}

/// Visits the caption and returns to the channels step from the header.
Future<void> _toChannels(WidgetTester tester) async {
  await tapVideoEnglishControl(tester, 'uploader-progress-1');
  await tapVideoEnglishControl(tester, 'uploader-progress-2');
  expect(
      find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
}

/// The quiet hint is the clip step's line about the draft's channels.
Future<void> _toClip(WidgetTester tester) async {
  await tapVideoEnglishControl(tester, 'uploader-progress-0');
  expect(find.byKey(const ValueKey('uploader-step-body-0')), findsOneWidget);
}

void _expectWarning(WidgetTester tester, String message) {
  expect(_instagramNotices, findsOneWidget);
  final notice = _notice(tester, _noticeKey);
  expect(notice.message, message);
  expect(notice.subtle, isFalse);
  expect(notice.color, _warningColor);
  expect(notice.icon, Icons.link_off_rounded);
  expect(_errorBoxes, findsNothing);
}

void _expectBlocked(WidgetTester tester, String message) {
  expect(_instagramNotices, findsOneWidget);
  final notice = _notice(tester, _noticeKey);
  expect(notice.message, message);
  expect(notice.subtle, isFalse);
  expect(notice.icon, Icons.error_outline);
  final context = tester.element(find.byKey(_noticeKey));
  expect(notice.color, Theme.of(context).colorScheme.error);
  // The only error box on the form is the channels-step notice itself, so
  // the form's top error box is not drawn for this case.
  expect(_errorBoxes, findsOneWidget);
  expect(
      find.ancestor(
          of: find.byKey(_noticeKey),
          matching: find.byWidgetPredicate((widget) =>
              widget is Semantics && widget.properties.liveRegion == true)),
      findsWidgets);
}

void _expectInView(WidgetTester tester, Finder finder) {
  final viewport = tester.getRect(videoEnglishMainScroll);
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(viewport.top));
  expect(rect.top, lessThan(viewport.bottom));
}

void main() {
  late AuthSession previous;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: videoEnglishOwner));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  testWidgets(
      'channels step shows one unconnected-channel notice that turns into the '
      'error on Next', (tester) async {
    final fixture = await _openDraft(tester, const Locale('th'));
    await _toChannels(tester);
    _expectWarning(tester, _thaiHint);
    expect(find.byKey(_removeKey), findsOneWidget);

    // Start from the bottom of the step so Next has to bring the notice in.
    final scroll = tester.state<ScrollableState>(videoEnglishMainScroll);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);
    _expectBlocked(tester, _thaiError);
    _expectInView(tester, find.byKey(_noticeKey));
    expect(find.text(_thaiHint), findsNothing);
    expect(find.byKey(_removeKey), findsOneWidget);

    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    _expectBlocked(tester, _englishError);
    await revealVideoEnglishControl(tester, find.byKey(_removeKey));
    expect(find.text('Remove from this post'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing the unconnected channels clears the error and Next '
      'reaches review', (tester) async {
    final fixture = await _openDraft(tester, const Locale('en'));
    await _toChannels(tester);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    _expectBlocked(tester, _englishError);

    await tapVideoEnglishControl(tester, _removeKey.value);
    expect(_instagramNotices, findsNothing);
    expect(find.byKey(_noticeKey), findsNothing);
    expect(_errorBoxes, findsNothing);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    await reviewEnglishNextToReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving the channels step and coming back shows the warning '
      'again', (tester) async {
    await _openDraft(tester, const Locale('th'));
    await _toChannels(tester);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    _expectBlocked(tester, _thaiError);

    await tapVideoEnglishControl(tester, 'uploader-progress-1');
    expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
    expect(_errorBoxes, findsNothing);
    // Channels come before the caption; the header brings the seller back.
    await tapVideoEnglishControl(tester, 'uploader-progress-2');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    _expectWarning(tester, _thaiHint);

    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    _expectBlocked(tester, _thaiError);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, hint, opened) in [
    (const Locale('th'), _thaiHint, 'เปิดฉบับร่างแล้ว'),
    (const Locale('en'), _englishHint, 'Draft opened'),
  ]) {
    testWidgets(
        'opening a draft with an unconnected channel shows quiet lines, not an '
        'error (${locale.languageCode})', (tester) async {
      final fixture = await _openDraft(tester, locale);
      expect(_errorBoxes, findsNothing);
      expect(find.textContaining('บางช่องทางในร่าง'), findsNothing);
      expect(find.textContaining('Some channels in this draft'), findsNothing);
      // The draft opens on the channels step, whose own notice names the
      // channel as a warning; the opened line is quiet.
      _expectWarning(tester, hint);
      final success = tester.widget<PostDeeNotice>(find.ancestor(
          of: find.text(opened), matching: find.byType(PostDeeNotice)));
      expect(success.subtle, isTrue);
      expect(success.icon, Icons.check_circle_outline);
      // On the clip step the same channel is a quiet line, not an error.
      await _toClip(tester);
      expect(_errorBoxes, findsNothing);
      expect(_instagramNotices, findsOneWidget);
      final notice = _notice(tester, _hintKey);
      expect(notice.message, hint);
      expect(notice.subtle, isTrue);
      expect(notice.icon, Icons.link_off_rounded);
      expect(notice.color, _warningColor);
      expect(fixture.store.savedRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('opening a draft whose time has passed still shows the error',
      (tester) async {
    await _openDraft(tester, const Locale('th'), expired: true);
    final error = tester.widget<PostDeeNotice>(find.ancestor(
        of: find.text(_expiredThai), matching: find.byType(PostDeeNotice)));
    expect(error.subtle, isFalse);
    expect(error.icon, Icons.error_outline);
    expect(_errorBoxes, findsOneWidget);
    // The unconnected channel is still only a warning, not a second error.
    final channel = _notice(tester, _noticeKey);
    expect(channel.icon, Icons.link_off_rounded);
    expect(channel.color, _warningColor);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['th', 'en']) {
    testWidgets(
        'narrow 2x keeps both quiet lines and the blocked notice readable '
        '($language)', (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await _openDraft(tester, Locale(language), scale: 2);
      await revealVideoEnglishControl(tester,
          find.text(language == 'th' ? 'เปิดฉบับร่างแล้ว' : 'Draft opened'));
      await _toClip(tester);
      await revealVideoEnglishControl(tester, find.byKey(_hintKey));
      expect(_notice(tester, _hintKey).message,
          language == 'th' ? _thaiHint : _englishHint);
      expect(tester.takeException(), isNull);

      await _toChannels(tester);
      await tapVideoEnglishControl(tester, 'uploader-wizard-next');
      _expectBlocked(tester, language == 'th' ? _thaiError : _englishError);
      await revealVideoEnglishControl(tester, find.byKey(_noticeKey));
      await revealVideoEnglishControl(tester, find.byKey(_removeKey));
      expect(tester.takeException(), isNull);
    });
  }
}
