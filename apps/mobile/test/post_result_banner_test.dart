import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/post_result_banner.dart';
import 'package:postdee_mobile/features/notifications/post_result_channels.dart';
import 'package:postdee_mobile/features/shared/post_delivery_outcome.dart';
import 'package:postdee_mobile/features/shared/postdee_notice_card.dart';

import 'support/line_break_expectations.dart';

// A post result that arrives while the app is open drops down from the top
// of the screen, like the phone's own notification would when the app is
// closed (owner request 2026-12-06: a quiet status on the post page is easy
// to miss after the member has moved on).

final _navigatorKey = GlobalKey<NavigatorState>();

Widget _app({bool disableAnimations = false}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(412, 915),
      padding: const EdgeInsets.only(top: 24),
      viewPadding: const EdgeInsets.only(top: 24),
      disableAnimations: disableAnimations,
    ),
    child: MaterialApp(
      navigatorKey: _navigatorKey,
      theme: AppTheme.light,
      home: const Scaffold(body: SizedBox.expand()),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(412, 915)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

OverlayState _overlay() => _navigatorKey.currentState!.overlay!;

PushNotificationMessage _result(String? outcome,
        {String? postId = 'post-1',
        String title = 'ส่งคลิปสำเร็จบางช่องทาง',
        String body = 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'}) =>
    PushNotificationMessage(
      title: title,
      body: body,
      postId: postId,
      userId: 'owner',
      type: 'publish_result',
      outcome: outcome,
    );

final _banner = find.byKey(const ValueKey('post-result-banner'));

void main() {
  group('tone', () {
    for (final (outcome, tone) in [
      ('PUBLISHED', PostResultBannerTone.success),
      ('published', PostResultBannerTone.success),
      ('PARTIAL_PUBLISHED', PostResultBannerTone.partial),
      (' FAILED ', PostResultBannerTone.failed),
      (null, PostResultBannerTone.info),
      ('', PostResultBannerTone.info),
      ('SOMETHING_NEW', PostResultBannerTone.info),
    ]) {
      test('outcome "$outcome" reads as ${tone.name}', () {
        expect(postResultBannerToneFor(outcome), tone);
      });
    }
  });

  testWidgets('drops down at the top with the push text and its tone icon',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PARTIAL_PUBLISHED'),
        onOpenPost: (_) {});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(_banner, findsOneWidget);
    expect(findDisplayText('ส่งคลิปสำเร็จบางช่องทาง'), findsOneWidget);
    expect(findDisplayText('บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-result-banner-icon-partial')),
        findsOneWidget);
    final rect = tester.getRect(_banner);
    // Below the status bar, in the top part of the screen, inset from the
    // sides like a notification card.
    expect(rect.top, greaterThanOrEqualTo(24));
    expect(rect.bottom, lessThan(915 / 3));
    expect(rect.left, greaterThan(0));
    expect(rect.right, lessThan(412));
  });

  for (final (outcome, tone) in [
    ('PUBLISHED', 'success'),
    ('PARTIAL_PUBLISHED', 'partial'),
    ('FAILED', 'failed'),
    (null, null),
  ]) {
    testWidgets('a $outcome result has the $tone mark on its picture',
        (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app());
      final presenter = PostResultBannerPresenter();
      addTearDown(presenter.dispose);

      presenter.showMessage(_overlay(), _result(outcome), onOpenPost: (_) {});
      await tester.pumpAndSettle();

      expect(find.byType(PostDeeNoticeBadge),
          tone == null ? findsNothing : findsOneWidget);
      if (tone != null) {
        expect(find.byKey(ValueKey('post-result-banner-icon-$tone')),
            findsOneWidget);
      }
    });
  }

  testWidgets('a tap opens that post and closes the banner', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('FAILED', postId: ' post-9 '),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.tap(_banner);
    await tester.pumpAndSettle();

    expect(opened, ['post-9']);
    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('a result without a post only closes on a tap', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('FAILED', postId: '  '),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.tap(_banner);
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(_banner, findsNothing);
  });

  testWidgets('leaves by itself after a few seconds', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PUBLISHED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    await tester.pump(postResultBannerVisibleFor - const Duration(seconds: 1));
    expect(_banner, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('a swipe up puts it away', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);
    final opened = <String>[];

    presenter.showMessage(_overlay(), _result('PUBLISHED'),
        onOpenPost: opened.add);
    await tester.pumpAndSettle();
    await tester.fling(_banner, const Offset(0, -200), 1000);
    await tester.pumpAndSettle();

    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
    expect(opened, isEmpty);
  });

  testWidgets('a newer result replaces the one on screen', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED', title: 'first'),
        onOpenPost: (_) {});
    await tester.pumpAndSettle();
    presenter.showMessage(_overlay(), _result('PUBLISHED', title: 'second'),
        onOpenPost: (_) {});
    await tester.pumpAndSettle();

    expect(_banner, findsOneWidget);
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('hide removes it at once (sign-out, account change)',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    presenter.hide();
    await tester.pump();

    expect(_banner, findsNothing);
    expect(presenter.isShowing, isFalse);
  });

  testWidgets('stays above a page opened after it', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    unawaited(_navigatorKey.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: SizedBox.expand()))));
    await tester.pumpAndSettle();

    expect(_banner.hitTestable(), findsOneWidget);
  });

  testWidgets('the rest of the screen stays touchable', (tester) async {
    _phone(tester);
    var taps = 0;
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: _navigatorKey,
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: TextButton(
              onPressed: () => taps += 1, child: const Text('under')),
        ),
      ),
    ));
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();
    await tester.tap(find.text('under'));

    expect(taps, 1);
    expect(_banner, findsOneWidget);
  });

  testWidgets('with animations off it appears without sliding',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(disableAnimations: true));
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('PUBLISHED'), onOpenPost: (_) {});
    await tester.pump();
    await tester.pump();

    expect(tester.getRect(_banner).top, greaterThanOrEqualTo(24));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('is read out and offered as a button to screen readers',
      (tester) async {
    _phone(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    final presenter = PostResultBannerPresenter();
    addTearDown(presenter.dispose);

    presenter.showMessage(_overlay(), _result('FAILED'), onOpenPost: (_) {});
    await tester.pumpAndSettle();

    final node = tester.getSemantics(_banner);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    // Without the word joiners that keep Thai compounds on one line.
    expect(node.getSemanticsData().label.replaceAll('\u2060', ''),
        contains('ส่งคลิปสำเร็จบางช่องทาง'));
    semantics.dispose();
  });

  // The clip card (owner's pick 2026-12-22): the banner shows the post it is
  // about, read when the push arrives.
  group('with its post', () {
    Future<PostResultBannerPresenter> show(
        WidgetTester tester, String outcome, Future<PostSummaryResult?> post,
        {PushNotificationMessage? message}) async {
      _phone(tester);
      await tester.pumpWidget(_app());
      final presenter = PostResultBannerPresenter();
      addTearDown(presenter.dispose);
      presenter.showMessage(_overlay(), message ?? _result(outcome),
          onOpenPost: (_) {}, loadPost: (_) => post);
      return presenter;
    }

    Finder mark(String platform, String state) =>
        find.byKey(ValueKey('post-result-banner-channel-$platform-$state'));

    testWidgets('counts the channels, shows the caption and marks each one',
        (tester) async {
      await show(
          tester,
          'PARTIAL_PUBLISHED',
          Future.value(_post({
            'TIKTOK': 'PUBLISHED',
            'YOUTUBE_SHORTS': 'PUBLISHED',
            'INSTAGRAM_REELS': 'FAILED',
            'FACEBOOK_REELS': 'PUBLISHED',
          }, caption: 'รีวิวกระเป๋าผ้า\n#กระเป๋า')));
      await tester.pumpAndSettle();

      expect(findDisplayText('ส่งได้ 3 จาก 4 ช่องทาง'), findsOneWidget);
      expect(find.text('รีวิวกระเป๋าผ้า #กระเป๋า'), findsOneWidget);
      expect(find.text('ดูรายละเอียด'), findsOneWidget);
      expect(mark('TIKTOK', 'sent'), findsOneWidget);
      expect(mark('INSTAGRAM_REELS', 'failed'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-result-banner-icon-partial')),
          findsNothing,
          reason: 'Each channel already has its own mark.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a post sent everywhere says so', (tester) async {
      await show(tester, 'PUBLISHED',
          Future.value(_post({'TIKTOK': 'PUBLISHED', 'THREADS': 'PUBLISHED'})));
      await tester.pumpAndSettle();
      expect(findDisplayText('ส่งครบ 2 ช่องทางแล้ว'), findsOneWidget);
      expect(find.text('ดูผลลัพธ์'), findsOneWidget);
      expect(find.byType(PostDeeNoticeBadge), findsNWidgets(2));
    });

    testWidgets('waits a moment for the post, then shows the push text',
        (tester) async {
      final post = Completer<PostSummaryResult?>();
      final presenter = await show(tester, 'PUBLISHED', post.future);
      await tester.pump(
          postResultBannerLoadWait - const Duration(milliseconds: 100));
      expect(presenter.isShowing, isFalse);

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(findDisplayText('ส่งคลิปสำเร็จบางช่องทาง'), findsOneWidget);

      // A slow answer still fills the card in.
      post.complete(_post({'TIKTOK': 'PUBLISHED', 'THREADS': 'PUBLISHED'}));
      await tester.pumpAndSettle();
      expect(findDisplayText('ส่งครบ 2 ช่องทางแล้ว'), findsOneWidget);
    });

    testWidgets('a post that cannot be read leaves the push text',
        (tester) async {
      final post = Completer<PostSummaryResult?>();
      await show(tester, 'FAILED', post.future);
      post.completeError(const ApiException('offline'));
      await tester.pumpAndSettle();
      expect(findDisplayText('ส่งคลิปสำเร็จบางช่องทาง'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-result-banner-icon-failed')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a post read after sign-out shows nothing', (tester) async {
      final post = Completer<PostSummaryResult?>();
      final presenter = await show(tester, 'PUBLISHED', post.future);
      presenter.hide();
      post.complete(_post({'TIKTOK': 'PUBLISHED'}));
      await tester.pumpAndSettle();
      await tester.pump(postResultBannerLoadWait);
      expect(_banner, findsNothing);
    });

    testWidgets('a newer result drops the one still being read',
        (tester) async {
      final post = Completer<PostSummaryResult?>();
      final presenter = await show(tester, 'PUBLISHED', post.future);
      presenter.showMessage(_overlay(), _result('FAILED', title: 'newer'),
          onOpenPost: (_) {});
      post.complete(_post({'TIKTOK': 'PUBLISHED'}));
      await tester.pumpAndSettle();
      await tester.pump(postResultBannerLoadWait);
      expect(_banner, findsOneWidget);
      expect(find.text('newer'), findsOneWidget);
    });

    testWidgets('screen readers hear each channel and its result',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, 'PARTIAL_PUBLISHED',
          Future.value(_post({'TIKTOK': 'PUBLISHED', 'THREADS': 'FAILED'})));
      await tester.pumpAndSettle();
      final label = tester.getSemantics(_banner).getSemanticsData().label;
      expect(label, contains('TikTok: ส่งสำเร็จ'));
      expect(label, contains('Threads: ส่งไม่สำเร็จ'));
      semantics.dispose();
    });

    for (final language in postDeeUiLanguages) {
      testWidgets('five channels fit a small phone in ${language.code}',
          (tester) async {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final scale in [1.0, 1.3, 2.0]) {
          AppTheme.applyThemeMode(ThemeMode.light);
          await tester.pumpWidget(MaterialApp(
            key: ValueKey(scale),
            navigatorKey: _navigatorKey,
            theme: AppTheme.light,
            locale: Locale(language.code),
            supportedLocales: PostDeeLocalizations.supportedLocales,
            localizationsDelegates: const [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: const Scaffold(body: SizedBox.expand()),
          ));
          await tester.pumpAndSettle();
          final presenter = PostResultBannerPresenter();
          presenter.showMessage(_overlay(), _result('PARTIAL_PUBLISHED'),
              onOpenPost: (_) {},
              loadPost: (_) async => _post({
                    'TIKTOK': 'PUBLISHED',
                    'YOUTUBE_SHORTS': 'PUBLISHED',
                    'INSTAGRAM_REELS': 'FAILED',
                    'FACEBOOK_REELS': 'PUBLISHED',
                    'THREADS': 'PUBLISHED',
                  }));
          await tester.pumpAndSettle();
          expect(find.byType(PostDeeNoticeBadge), findsNWidgets(5));
          expect(tester.takeException(), isNull, reason: '$scale');
          presenter.dispose();
          await tester.pump();
        }
      });
    }
  });

  group('words', () {
    PostResultSummary summary(String? outcome, PostSummaryResult? post,
            {String type = 'publish_result'}) =>
        postResultSummaryFor(
            PushNotificationMessage(
                title: 'push title',
                body: 'push body',
                postId: 'post-1',
                type: type,
                outcome: outcome),
            post,
            languageCode: 'en');

    test('keep the push text while a result is not known', () {
      final result = summary(
          'PARTIAL_PUBLISHED',
          _post({'TIKTOK': 'PUBLISHED', 'THREADS': 'FAILED'},
              errors: {'THREADS': publishResultUnconfirmedError}));
      expect(result.title, 'push title');
      expect(result.detail, 'push body');
      expect(result.channels.last.state, PostResultChannelState.unknown,
          reason: 'The clip may be there: never shown as failed.');
    });

    test('keep the push text when a channel is still sending', () {
      final result = summary('PUBLISHED',
          _post({'TIKTOK': 'PUBLISHED', 'THREADS': 'PUBLISHING'}));
      expect(result.title, 'push title');
      expect(result.channels.last.state, PostResultChannelState.unknown);
    });

    test('keep "open TikTok to post it" for a TikTok draft', () {
      final result = summary(
          'PUBLISHED',
          _post({'TIKTOK': 'PUBLISHED', 'THREADS': 'PUBLISHED'},
              outcomes: {'TIKTOK': 'DRAFT'}));
      expect(result.title.replaceAll('\u00a0', ' '),
          'Sent to all 2 channels');
      expect(result.detail, 'push body');
      expect(result.detailIsCaption, isFalse);
    });

    test('one channel keeps the push title with the caption', () {
      final result = summary('PUBLISHED', _post({'TIKTOK': 'PUBLISHED'}));
      expect(result.title, 'push title');
      expect(result.detail, 'caption');
      expect(result.detailIsCaption, isTrue);
    });

    test('a failed post names no channel as sent', () {
      final result = summary(
          'FAILED', _post({'TIKTOK': 'FAILED', 'THREADS': 'FAILED'}));
      expect(result.title, 'push title');
      expect(result.actionLabel, 'See details');
      expect(result.channels.map((channel) => channel.state).toSet(),
          {PostResultChannelState.failed});
    });

    test('a due reminder or first comment keeps its own text, no channels',
        () {
      for (final type in ['post_reminder', 'first_comment_not_posted']) {
        final result =
            summary(null, _post({'TIKTOK': 'PUBLISHED'}), type: type);
        expect(result.title, 'push title', reason: type);
        expect(result.detail, 'push body', reason: type);
        expect(result.channels, isEmpty, reason: type);
      }
    });

    test('leaves out channels the member posts by hand', () {
      final result = summary('PUBLISHED',
          _post({'TIKTOK': 'PUBLISHED', 'INSTAGRAM_PERSONAL': 'PENDING'}));
      expect(result.channels, hasLength(1));
      expect(result.detail, 'caption');
    });
  });
}

PostSummaryResult _post(
  Map<String, String> statuses, {
  String caption = 'caption',
  Map<String, String> errors = const {},
  Map<String, String> outcomes = const {},
}) =>
    PostSummaryResult(
      id: 'post-1',
      caption: caption,
      videoS3Key: 'videos/clip.mp4',
      platforms: statuses.keys.toList(),
      status: 'PUBLISHED',
      createdAt: DateTime.utc(2026, 12, 22),
      platformResults: [
        for (final MapEntry(key: platform, value: status) in statuses.entries)
          PostPlatformResult(
              postId: 'post-1',
              platform: platform,
              status: status,
              errorMessage: errors[platform],
              deliveryOutcome: outcomes[platform]),
      ],
    );
