import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_channels_english_test.dart'
    show
        ChannelsEnglishFixture,
        channelEnglishConnections,
        channelEnglishIsSelected;
import 'uploader_review_english_test.dart'
    show ReviewEnglishFixture, reviewEnglishNextToReview;
import 'uploader_video_english_test.dart'
    show videoEnglishOwner, tapVideoEnglishControl, revealVideoEnglishControl;

const _thaiError = 'ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม: Instagram Reels '
    'เชื่อมต่อก่อน หรือเอาออกจากโพสต์นี้';
const _englishError =
    'This draft includes channels that are not connected: Instagram Reels. '
    'Connect them or remove them from this post.';
const _genericThai = 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
const _genericEnglish = 'Connect and select at least 1 channel first.';
const _removeKey = ValueKey('uploader-remove-unavailable-channels');

/// Opens a saved draft that selected TikTok (connected) and Instagram Reels
/// (not connected now). A resumed draft opens on the channels step; the
/// seller visits the caption and comes back to it from the header.
Future<ReviewEnglishFixture> _openDraftOnChannels(
    WidgetTester tester, Locale locale) async {
  final fixture = ReviewEnglishFixture(locale: locale);
  addTearDown(fixture.dispose);
  await fixture.seed(platforms: {'TIKTOK', 'INSTAGRAM_REELS'});
  fixture.connections = [channelEnglishConnections.first];
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
  await tapVideoEnglishControl(tester, 'uploader-progress-1');
  await tapVideoEnglishControl(tester, 'uploader-progress-2');
  expect(
      find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
  expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
  return fixture;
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
      'Next names the unconnected draft channel and both ways out in Thai and English',
      (tester) async {
    final fixture = await _openDraftOnChannels(tester, const Locale('th'));
    expect(find.text('ฉบับร่างเลือกไว้แต่ยังไม่ได้เชื่อม: Instagram Reels'),
        findsOneWidget);
    expect(find.text('เชื่อมต่อแล้ว 1 ช่องทาง'), findsOneWidget);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.text(_thaiError), findsOneWidget);
    expect(find.text(_genericThai), findsNothing);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsNothing);

    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    await revealVideoEnglishControl(tester, find.text(_englishError));
    expect(find.text(_englishError), findsOneWidget);
    expect(find.text(_genericEnglish), findsNothing);
    expect(find.text('Remove from this post'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'removing unconnected draft channels keeps the connected selection and '
      'lets Next reach review', (tester) async {
    final fixture = await _openDraftOnChannels(tester, const Locale('en'));
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.text(_englishError), findsOneWidget);

    await tapVideoEnglishControl(tester, _removeKey.value);
    expect(find.textContaining('Selected in this draft but not connected'),
        findsNothing);
    expect(find.text(_englishError), findsNothing);
    expect(find.byKey(_removeKey), findsNothing);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    expect(find.text('1 channel selected'), findsOneWidget);

    await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
    expect(fixture.store.savedRequests.last.platformApiValues, {'TIKTOK'});

    if (find
        .byKey(const ValueKey('uploader-step-platforms'))
        .evaluate()
        .isEmpty) {
      await tapVideoEnglishControl(tester, 'uploader-progress-2');
    }
    await reviewEnglishNextToReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing selected without unconnected draft channels keeps the '
      'generic sentence', (tester) async {
    final fixture = ChannelsEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(find.byKey(_removeKey), findsNothing);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.text(_genericThai), findsOneWidget);
    expect(find.textContaining('ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม'),
        findsNothing);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text(_genericEnglish), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
