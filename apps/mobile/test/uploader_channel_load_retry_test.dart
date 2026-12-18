import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_channels_english_test.dart'
    show
        ChannelsEnglishFixture,
        channelEnglishConnections,
        channelEnglishIsSelected,
        channelEnglishRow;
import 'uploader_review_english_test.dart' show ReviewEnglishFixture;
import 'uploader_video_english_test.dart'
    show tapVideoEnglishControl, videoEnglishOwner;

const _failed = 'Could not check connected channels. Please try again.';
const _waiting = 'Checking connected channels. Please wait.';
const _draftNotChecked = 'Could not check channels selected in this draft: ';
const _draftNoticeKey = ValueKey('uploader-draft-unavailable-notice');

/// Boxed error notices, the look of the form's top error box.
Finder get _errorBoxes => find.byWidgetPredicate((widget) =>
    widget is PostDeeNotice &&
    !widget.subtle &&
    widget.icon == Icons.error_outline);

/// The status card's bold line carries its colour; the card has no leading
/// status icon (owner decision 2026-12-01).
Color? _statusIconColor(WidgetTester tester) =>
    tester.widget<Text>(find.text(_failed)).style?.color;

Color _errorColor(WidgetTester tester) => Theme.of(
        tester.element(find.byKey(const ValueKey('uploader-step-platforms'))))
    .colorScheme
    .error;

void main() {
  late AuthSession previous;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: videoEnglishOwner));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  testWidgets('one failed channel read is retried once without an error',
      (tester) async {
    var calls = 0;
    final fixture = ChannelsEnglishFixture()
      ..respondConnections = () async {
        calls++;
        // A dropped connection, as after returning from a browser.
        if (calls == 1) throw StateError('connection closed before headers');
        return List.of(channelEnglishConnections);
      };
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(find.text(_failed), findsNothing);
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    expect(channelEnglishRow('TIKTOK'), findsOneWidget);
    expect(fixture.connectionReads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a server error is retried once as well', (tester) async {
    var calls = 0;
    final fixture = ChannelsEnglishFixture()
      ..respondConnections = () async {
        calls++;
        if (calls == 1) {
          throw const ApiException('Service unavailable', statusCode: 503);
        }
        return List.of(channelEnglishConnections);
      };
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(find.text(_failed), findsNothing);
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    expect(fixture.connectionReads, 2);
  });

  testWidgets('a refused channel read is not retried', (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connectionError = const ApiException('Forbidden', statusCode: 403);
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(find.text(_failed), findsOneWidget);
    expect(fixture.connectionReads, 1);
  });

  testWidgets(
      'a second failure is named once, by the status card, also after Next',
      (tester) async {
    final fixture = ChannelsEnglishFixture()
      ..connectionError = StateError('offline');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);

    expect(fixture.connectionReads, 2);
    expect(find.text(_failed), findsOneWidget);
    expect(_statusIconColor(tester), isNot(_errorColor(tester)));

    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    // No top error box repeating the card; the card itself turns red.
    expect(_errorBoxes, findsNothing);
    expect(find.text(_failed), findsOneWidget);
    expect(_statusIconColor(tester), _errorColor(tester));
    expect(fixture.connectionReads, 2);

    fixture.connectionError = null;
    await tapVideoEnglishControl(tester, 'uploader-retry-connections');
    expect(find.text(_failed), findsNothing);
    expect(find.text('Connected 4/4 channels'), findsOneWidget);
    expect(fixture.connectionReads, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Next pressed during the check gives way to its failure',
      (tester) async {
    final pending = Completer<List<SocialConnectionResult>>();
    final fixture = ChannelsEnglishFixture()..connectionGate = pending.future;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(find.text(_waiting), findsOneWidget);

    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();

    expect(fixture.connectionReads, 2);
    expect(find.text(_waiting), findsNothing);
    expect(_errorBoxes, findsNothing);
    expect(find.text(_failed), findsOneWidget);
    expect(_statusIconColor(tester), _errorColor(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'draft channels that cannot be checked are listed in the status card only',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.seed(platforms: {'TIKTOK', 'YOUTUBE_SHORTS'});
    fixture.connectionError = StateError('offline');
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await fixture.openChannels(tester);

    expect(fixture.connectionReads, 2);
    expect(find.text(_failed), findsOneWidget);
    final draftLine = find.textContaining(_draftNotChecked);
    expect(draftLine, findsOneWidget);
    final named = tester.widget<Text>(draftLine).data!;
    expect(named, contains('TikTok'));
    expect(named, contains('YouTube Shorts'));
    expect(find.byKey(_draftNoticeKey), findsNothing);

    await tapVideoEnglishControl(tester, 'uploader-wizard-next');
    expect(_errorBoxes, findsNothing);
    expect(find.text(_failed), findsOneWidget);
    expect(find.textContaining(_draftNotChecked), findsOneWidget);

    fixture.connectionError = null;
    await tapVideoEnglishControl(tester, 'uploader-retry-connections');
    expect(find.text(_failed), findsNothing);
    expect(find.textContaining(_draftNotChecked), findsNothing);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    expect(channelEnglishIsSelected(tester, 'YOUTUBE_SHORTS'), isTrue);
    expect(tester.takeException(), isNull);
  });
}
