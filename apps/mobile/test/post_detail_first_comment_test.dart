import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/post_result_signal.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/post_first_comment_section.dart';
import 'package:postdee_mobile/features/shared/postdee_copy_feedback.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:video_player/video_player.dart';

// First comment checks (2026-12-18): the API adds `firstComment: { status }`
// to an automatic channel's platform result once it has looked for the
// comment under the post (and pinned it on TikTok). Post details show the
// comment, a copy button and one line per checked channel. Reminder
// channels keep their own card.

const _id = 'first-comment-post';
const _comment = 'ราคา 199 บาท ทักแชทได้เลย\nline.me/ร้านของฉัน';

const _allStatuses = {
  'WAITING': PostFirstCommentStatus.waiting,
  'POSTED': PostFirstCommentStatus.posted,
  'PINNED': PostFirstCommentStatus.pinned,
  'PIN_FAILED': PostFirstCommentStatus.pinFailed,
  'NOT_POSTED': PostFirstCommentStatus.notPosted,
  'UNCONFIRMED': PostFirstCommentStatus.unconfirmed,
};

const _thai = {
  PostFirstCommentStatus.waiting: 'กำลังรอคอมเมนต์แรกขึ้น',
  PostFirstCommentStatus.posted: 'คอมเมนต์แรกขึ้นแล้ว',
  PostFirstCommentStatus.pinned: 'คอมเมนต์แรกขึ้นและปักหมุดแล้ว',
  PostFirstCommentStatus.pinFailed: 'คอมเมนต์แรกขึ้นแล้ว แต่ปักหมุดไม่สำเร็จ',
  PostFirstCommentStatus.notPosted:
      'คอมเมนต์แรกไม่ขึ้น คัดลอกไปวางใต้โพสต์เองได้',
  PostFirstCommentStatus.unconfirmed:
      'ไม่พบคอมเมนต์แรกใต้โพสต์ ถ้าไม่มี คัดลอกไปวางเองได้',
};

const _english = {
  PostFirstCommentStatus.waiting: 'Waiting for the first comment to go up',
  PostFirstCommentStatus.posted: 'First comment is up',
  PostFirstCommentStatus.pinned: 'First comment is up and pinned',
  PostFirstCommentStatus.pinFailed:
      'The first comment is up, but it could not be pinned.',
  PostFirstCommentStatus.notPosted:
      'The first comment did not go up. You can copy it and paste it under the post yourself.',
  PostFirstCommentStatus.unconfirmed:
      'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.',
};

Map<String, Object?> _resultJson(String platform, [Object? firstComment]) => {
      'postId': _id,
      'platform': platform,
      'status': 'PUBLISHED',
      if (firstComment != null) 'firstComment': firstComment,
    };

PostPlatformResult _result(String platform,
        {PostFirstCommentStatus? status,
        String state = 'PUBLISHED',
        String? deliveryMode,
        ReminderState? memberAction}) =>
    PostPlatformResult(
      postId: _id,
      platform: platform,
      status: state,
      firstCommentStatus: status,
      deliveryMode: deliveryMode,
      memberAction: memberAction,
    );

PostSummaryResult _post({
  List<String> platforms = const ['TIKTOK', 'INSTAGRAM_REELS'],
  Map<String, Object?>? settings,
  List<PostPlatformResult> results = const [],
  String status = 'PUBLISHED',
}) =>
    PostSummaryResult(
      id: _id,
      caption: 'แคปชั่นของโพสต์',
      videoS3Key: '',
      platforms: platforms,
      status: status,
      createdAt: DateTime.utc(2026, 12, 18, 9),
      publishedAt: DateTime.utc(2026, 12, 18, 9, 5),
      platformSettings: settings ??
          {
            for (final platform in platforms)
              platform: {
                'caption': 'แคปชั่นของโพสต์',
                'firstComment': _comment,
              },
          },
      platformResults: results,
    );

class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-frame.mp4');

  @override
  Future<void> initialize() async {}
}

Future<void> _open(
  WidgetTester tester,
  PostSummaryResult post, {
  Locale locale = const Locale('th'),
  bool dark = false,
  double textScale = 1,
  Size size = const Size(420, 2400),
  PostDetailReader? loadPost,
  PostResultSignal? signal,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(textScale)),
        child: child!),
    home: PostDetailScreen(
      key: UniqueKey(),
      post: post,
      refreshOnOpen: false,
      loadPost: loadPost,
      postResultSignal: signal,
      createVideoThumbnailController: (_) => _FrameController(),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

String _lineText(WidgetTester tester, String platform) {
  final text =
      tester.widget<Text>(_key('post-detail-first-comment-status-$platform'));
  return _plain(text.textSpan!.toPlainText());
}

Color? _lineColor(WidgetTester tester, String platform) => tester
    .widget<Text>(_key('post-detail-first-comment-status-$platform'))
    .style
    ?.color;

void main() {
  group('parsing firstComment.status', () {
    for (final entry in _allStatuses.entries) {
      test('${entry.key} is read', () {
        final result = PostPlatformResult.fromJson(
            _resultJson('TIKTOK', {'status': entry.key}));
        expect(result.firstCommentStatus, entry.value);
        expect(PostFirstCommentStatus.tryParse({'status': entry.key}),
            entry.value);
        expect(entry.value.apiValue, entry.key);
      });
    }

    test('spacing and letter case do not matter', () {
      expect(PostFirstCommentStatus.tryParse({'status': ' pinned '}),
          PostFirstCommentStatus.pinned);
    });

    test('missing, empty or unknown gives none', () {
      expect(
          PostPlatformResult.fromJson(_resultJson('TIKTOK')).firstCommentStatus,
          isNull);
      for (final raw in <Object?>[
        null,
        'POSTED',
        <String, Object?>{},
        {'status': null},
        {'status': ''},
        {'status': 'CHECKING'},
        {'status': 'UNCHECKED'},
        {'status': 'SOMETHING_NEW'},
        {'status': 3},
        ['POSTED'],
      ]) {
        expect(
            PostPlatformResult.fromJson({
              ..._resultJson('TIKTOK'),
              'firstComment': raw,
            }).firstCommentStatus,
            isNull,
            reason: '$raw');
      }
    });

    test('a post reads each channel\'s status', () {
      final post = PostSummaryResult.fromJson({
        'id': _id,
        'caption': 'c',
        'platforms': ['TIKTOK', 'YOUTUBE_SHORTS', 'THREADS'],
        'status': 'PUBLISHED',
        'createdAt': '2026-12-18T09:00:00.000Z',
        'platformResults': [
          _resultJson('TIKTOK', {'status': 'PIN_FAILED'}),
          _resultJson('YOUTUBE_SHORTS'),
          _resultJson('THREADS', {'status': 'NOT_POSTED'}),
        ],
      });
      expect(post.platformResults.map((r) => r.firstCommentStatus), [
        PostFirstCommentStatus.pinFailed,
        null,
        PostFirstCommentStatus.notPosted,
      ]);
    });
  });

  group('which channels carry a first comment', () {
    test('automatic channels with a saved comment, in post order', () {
      final post = _post(
        platforms: const [
          'THREADS',
          'INSTAGRAM_PERSONAL',
          'YOUTUBE_SHORTS',
          'FACEBOOK_REELS',
          'TIKTOK',
        ],
        settings: {
          'THREADS': {'firstComment': _comment},
          'INSTAGRAM_PERSONAL': {'firstComment': _comment},
          'YOUTUBE_SHORTS': {'firstComment': '  '},
          'FACEBOOK_REELS': {'caption': 'x'},
          'TIKTOK': {'firstComment': ' $_comment '},
        },
      );
      expect(automaticFirstCommentChannels(post).map((p) => p.apiValue),
          ['THREADS', 'TIKTOK']);
      expect(automaticFirstComment(post), _comment);
    });

    test('a reminder channel\'s comment alone is not automatic', () {
      final post = _post(platforms: const [
        'FACEBOOK_GROUP'
      ], settings: {
        'FACEBOOK_GROUP': {'firstComment': _comment, 'note': 'n'},
      });
      expect(automaticFirstCommentChannels(post), isEmpty);
      expect(automaticFirstComment(post), isNull);
    });
  });

  group('post details', () {
    final clipboard = <String>[];

    setUp(() {
      clipboard.clear();
      PostDeeAuthSessionStore.instance
          .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      PostDeeAuthSessionStore.instance.clear();
      AppTheme.applyThemeMode(ThemeMode.dark);
    });

    for (final (locale, copy, label) in [
      (const Locale('th'), _thai, 'คอมเมนต์แรก'),
      (const Locale('en'), _english, 'First comment'),
    ]) {
      for (final status in PostFirstCommentStatus.values) {
        testWidgets('${locale.languageCode}: ${status.apiValue} line',
            (tester) async {
          await _open(
              tester,
              _post(results: [
                _result('TIKTOK', status: status),
                // Not checked yet: no line.
                _result('INSTAGRAM_REELS'),
              ]),
              locale: locale);
          expect(_key('post-detail-first-comment'), findsOneWidget);
          expect(find.text(label), findsOneWidget);
          expect(_key('post-detail-first-comment-text'), findsOneWidget);
          expect(find.text(_comment), findsOneWidget);
          expect(_lineText(tester, 'TIKTOK'), 'TikTok · ${copy[status]}');
          expect(_key('post-detail-first-comment-status-INSTAGRAM_REELS'),
              findsNothing);
          expect(
              _lineColor(tester, 'TIKTOK'),
              switch (status) {
                PostFirstCommentStatus.notPosted => AppTheme.danger,
                PostFirstCommentStatus.unconfirmed => AppTheme.warning,
                _ => AppTheme.textSecondary,
              });
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('one line per checked channel, named by its label',
        (tester) async {
      const platforms = [
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS',
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'THREADS',
      ];
      await _open(
          tester,
          _post(platforms: platforms, results: [
            _result('INSTAGRAM_REELS', status: PostFirstCommentStatus.posted),
            _result('FACEBOOK_REELS', status: PostFirstCommentStatus.notPosted),
            _result('TIKTOK', status: PostFirstCommentStatus.pinned),
            _result('YOUTUBE_SHORTS',
                status: PostFirstCommentStatus.unconfirmed),
            _result('THREADS', status: PostFirstCommentStatus.waiting),
          ]),
          locale: const Locale('en'));
      expect(_lineText(tester, 'INSTAGRAM_REELS'),
          'Instagram Reels · First comment is up');
      expect(_lineText(tester, 'FACEBOOK_REELS'),
          'Facebook Reels · ${_english[PostFirstCommentStatus.notPosted]}');
      expect(_lineText(tester, 'TIKTOK'),
          'TikTok · First comment is up and pinned');
      expect(_lineText(tester, 'YOUTUBE_SHORTS'),
          'YouTube Shorts · ${_english[PostFirstCommentStatus.unconfirmed]}');
      expect(_lineText(tester, 'THREADS'),
          'Threads · Waiting for the first comment to go up');
      // In the post's channel order, and the comment shows once.
      final ys = [
        for (final platform in platforms)
          tester
              .getTopLeft(_key('post-detail-first-comment-status-$platform'))
              .dy,
      ];
      expect(ys, [...ys]..sort());
      expect(find.text(_comment), findsOneWidget);
    });

    testWidgets('sits between the caption and the channels', (tester) async {
      await _open(
          tester,
          _post(results: [
            _result('TIKTOK', status: PostFirstCommentStatus.posted),
          ]));
      final caption = tester.getTopLeft(find.text('แคปชั่น')).dy;
      final heading = tester.getTopLeft(find.text('คอมเมนต์แรก')).dy;
      final channels = tester.getTopLeft(find.text('ช่องทางที่โพสต์')).dy;
      expect(heading, greaterThan(caption));
      expect(heading, lessThan(channels));
    });

    testWidgets('copies the comment exactly and says so', (tester) async {
      await _open(
          tester,
          _post(results: [
            _result('TIKTOK', status: PostFirstCommentStatus.notPosted),
          ]));
      final copy = _key('post-detail-copy-first-comment');
      expect(
          find.descendant(of: copy, matching: find.text('คัดลอกคอมเมนต์แรก')),
          findsOneWidget);
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pump();
      expect(clipboard, [_comment]);
      await tester.pump(const Duration(milliseconds: 600));
      expect(
          tester
              .widget<PostDeeCopyLabel>(find.descendant(
                  of: copy, matching: find.byType(PostDeeCopyLabel)))
              .copied,
          isTrue);
      // The "copied" state goes back after a moment.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<PostDeeCopyLabel>(find.descendant(
                  of: copy, matching: find.byType(PostDeeCopyLabel)))
              .copied,
          isFalse);
    });

    testWidgets('English copy button and no Thai on screen', (tester) async {
      await _open(
          tester,
          _post(settings: {
            'TIKTOK': {'firstComment': 'Price 199. Chat with us!'},
            'INSTAGRAM_REELS': {'firstComment': 'Price 199. Chat with us!'},
          }, results: [
            _result('TIKTOK', status: PostFirstCommentStatus.pinFailed),
            _result('INSTAGRAM_REELS',
                status: PostFirstCommentStatus.unconfirmed),
          ]),
          locale: const Locale('en'));
      expect(
          find.descendant(
              of: _key('post-detail-copy-first-comment'),
              matching: find.text('Copy first comment')),
          findsOneWidget);
      for (final text in tester.widgetList<Text>(find.descendant(
          of: _key('post-detail-first-comment'),
          matching: find.byType(Text)))) {
        expect(text.data ?? text.textSpan?.toPlainText() ?? '',
            isNot(matches(RegExp(r'[฀-๿]'))));
      }
    });

    testWidgets('no section without an automatic first comment',
        (tester) async {
      for (final settings in <Map<String, Object?>>[
        {
          'TIKTOK': {'caption': 'x'},
          'INSTAGRAM_REELS': {'caption': 'y'},
        },
        {
          'TIKTOK': {'firstComment': '   '},
          'INSTAGRAM_REELS': {'firstComment': ''},
        },
        // A channel the post does not go to.
        {
          'THREADS': {'firstComment': _comment},
        },
        {},
      ]) {
        await _open(
            tester,
            _post(settings: settings, results: [
              // A status without a saved comment draws nothing either.
              _result('TIKTOK', status: PostFirstCommentStatus.posted),
            ]));
        expect(_key('post-detail-first-comment'), findsNothing,
            reason: '$settings');
        expect(find.text('คอมเมนต์แรก'), findsNothing);
        expect(find.text('คัดลอกคอมเมนต์แรก'), findsNothing);
      }
    });

    testWidgets('a scheduled post shows the comment before any check',
        (tester) async {
      await _open(
          tester,
          _post(status: 'QUEUED', results: [
            _result('TIKTOK', state: 'PENDING'),
            _result('INSTAGRAM_REELS', state: 'PENDING'),
          ]));
      expect(_key('post-detail-first-comment'), findsOneWidget);
      expect(find.text(_comment), findsOneWidget);
      expect(_key('post-detail-copy-first-comment'), findsOneWidget);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Text &&
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>)
                  .value
                  .startsWith('post-detail-first-comment-status-')),
          findsNothing);
    });

    testWidgets('a reminder-only post keeps its own card and no section',
        (tester) async {
      await _open(
          tester,
          _post(status: 'PUBLISHING', platforms: const [
            'INSTAGRAM_PERSONAL'
          ], settings: {
            'INSTAGRAM_PERSONAL': {
              'caption': 'cap',
              'firstComment': _comment,
              'note': 'โน้ต',
            },
          }, results: [
            _result('INSTAGRAM_PERSONAL',
                state: 'PENDING',
                deliveryMode: 'REMINDER',
                memberAction: ReminderState.due),
          ]));
      expect(_key('reminder-post-card-due'), findsOneWidget);
      expect(_key('post-detail-first-comment'), findsNothing);
      expect(find.text('คัดลอกคอมเมนต์แรก'), findsNothing);
      expect(find.text(_comment), findsNothing);
    });

    testWidgets('a post with both kinds lists only the automatic channel',
        (tester) async {
      await _open(
          tester,
          _post(status: 'PARTIAL_PUBLISHED', platforms: const [
            'TIKTOK',
            'FACEBOOK_PROFILE'
          ], settings: {
            'TIKTOK': {'firstComment': _comment},
            'FACEBOOK_PROFILE': {'firstComment': _comment},
          }, results: [
            _result('TIKTOK', status: PostFirstCommentStatus.notPosted),
            _result('FACEBOOK_PROFILE',
                state: 'PENDING',
                deliveryMode: 'REMINDER',
                memberAction: ReminderState.due),
          ]));
      expect(_key('reminder-post-card-due'), findsOneWidget);
      expect(_key('post-detail-first-comment'), findsOneWidget);
      expect(_lineText(tester, 'TIKTOK'),
          'TikTok · ${_thai[PostFirstCommentStatus.notPosted]}');
      expect(_key('post-detail-first-comment-status-FACEBOOK_PROFILE'),
          findsNothing);
    });

    testWidgets('a result that reaches the app updates the line',
        (tester) async {
      final signal = PostResultSignal();
      addTearDown(signal.close);
      var latest = _post(results: [
        _result('TIKTOK', status: PostFirstCommentStatus.waiting),
      ]);
      await _open(tester, latest,
          loadPost: (_) async => latest, signal: signal);
      expect(_lineText(tester, 'TIKTOK'),
          'TikTok · ${_thai[PostFirstCommentStatus.waiting]}');
      latest = _post(results: [
        _result('TIKTOK', status: PostFirstCommentStatus.notPosted),
      ]);
      signal.notify(_id, ownerUserId: 'owner-a');
      await tester.pumpAndSettle();
      expect(_lineText(tester, 'TIKTOK'),
          'TikTok · ${_thai[PostFirstCommentStatus.notPosted]}');
    });

    for (final (dark, scale, width) in [
      (false, 2.0, 360.0),
      (true, 1.3, 360.0),
    ]) {
      testWidgets('fits at $width dp, ${scale}x text, dark $dark',
          (tester) async {
        await _open(
            tester,
            _post(platforms: const [
              'INSTAGRAM_REELS',
              'YOUTUBE_SHORTS',
            ], results: [
              _result('INSTAGRAM_REELS',
                  status: PostFirstCommentStatus.notPosted),
              _result('YOUTUBE_SHORTS',
                  status: PostFirstCommentStatus.unconfirmed),
            ]),
            dark: dark,
            textScale: scale,
            size: Size(width, 2400));
        expect(tester.takeException(), isNull);
        expect(_lineColor(tester, 'INSTAGRAM_REELS'), AppTheme.danger);
        expect(_lineColor(tester, 'YOUTUBE_SHORTS'), AppTheme.warning);
      });
    }
  });
}
