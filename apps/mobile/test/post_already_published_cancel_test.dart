import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';

// Audit 2026-12-03: `DELETE /posts/:id` answers `409 POST_ALREADY_PUBLISHED`
// when at least one channel already has the post. The post is kept (on one
// publisher the channels still waiting are cancelled, on the other nothing
// is), so the app reads it again, keeps it listed and says it was kept,
// without claiming that anything was cancelled.

final _now = DateTime(2030, 11, 3, 10);
const _caption = 'Kept post caption';
const _languages = ['th', 'en', 'vi', 'tl', 'ja'];

const _keptCopy = {
  'th': 'โพสต์นี้ขึ้นแล้วอย่างน้อย 1 ช่องทาง จึงเก็บโพสต์ไว้',
  'en': 'This post is already live on at least one channel, so it was kept.',
  'vi': 'Bài đăng này đã lên ít nhất 1 kênh nên được giữ lại.',
  'tl': 'Live na ang post na ito sa kahit 1 channel, kaya pinanatili ito.',
  'ja': 'この投稿はすでに1つ以上のチャンネルで公開されているため、削除せずに残しました。',
};

const _rawServerMessage =
    'This post already reached at least one platform, so it was kept.';

ApiException _alreadyPublished() => const ApiException(_rawServerMessage,
    statusCode: 409, code: 'POST_ALREADY_PUBLISHED');

PostSummaryResult _latest(String status) => PostSummaryResult(
    id: 'kept-post',
    caption: _caption,
    videoS3Key: 'uploads/kept.mp4',
    platforms: const ['TIKTOK', 'YOUTUBE_SHORTS'],
    status: status,
    createdAt: _now,
    scheduledAt: _now.add(const Duration(hours: 2)),
    updatedAt: _now);

ScheduledPostResult _scheduled() => ScheduledPostResult(
    id: 'kept-post',
    caption: _caption,
    videoS3Key: 'uploads/kept.mp4',
    platforms: const ['TIKTOK', 'YOUTUBE_SHORTS'],
    scheduledAt: _now.add(const Duration(hours: 2)),
    status: 'QUEUED',
    createdAt: _now);

Widget _app(Widget home, String language) => MaterialApp(
      theme: AppTheme.light,
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: home),
    );

class _KeptClient extends PostDeeApiClient {
  int cancels = 0;

  @override
  Future<void> cancelPost(String postId) async {
    cancels++;
    throw _alreadyPublished();
  }
}

/// The destructive button of the open confirmation dialog.
Finder get _confirmCancel => find
    .descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextButton))
    .last;

// The calendar's cancel confirm is the shared status card; its filled button
// cancels.
Finder get _confirmCalendarCancel => find.descendant(
    of: find.byKey(const ValueKey('postdee-system-status-sheet')),
    matching: find.byType(FilledButton));

void main() {
  test('the answer has plain copy in every language, naming no provider', () {
    for (final language in _languages) {
      final message =
          apiErrorMessage(_alreadyPublished(), languageCode: language);
      expect(message, _keptCopy[language], reason: language);
      expect(message, isNot(contains('PostProxy')));
      expect(message, isNot(contains('PostPeer')));
      expect(message, isNot(contains(_rawServerMessage)));
    }
    // It never claims that waiting channels were cancelled: on one publisher
    // nothing is.
    expect(postAlreadyPublishedEnglishMessage.toLowerCase(),
        isNot(contains('cancel')));
    expect(postAlreadyPublishedMessage, isNot(contains('ยกเลิก')));
    // The Thai copy maps back to English for every other language.
    expect(localizeApiErrorMessage(postAlreadyPublishedMessage, 'en'),
        postAlreadyPublishedEnglishMessage);
  });

  group('post detail', () {
    Future<_KeptClient> cancelOn(WidgetTester tester, String language,
        {required PostDetailReader loadPost}) async {
      final client = _KeptClient();
      await tester.pumpWidget(_app(
          PostDetailScreen(
              post: _latest('QUEUED'),
              apiClient: client,
              loadPost: loadPost,
              refreshOnOpen: false,
              now: () => _now),
          language));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(_confirmCancel);
      await tester.pumpAndSettle();
      return client;
    }

    for (final language in _languages) {
      testWidgets('$language: a post still going out elsewhere stays with '
          'the kept message', (tester) async {
        var reads = 0;
        final client = await cancelOn(tester, language, loadPost: (_) async {
          reads++;
          // The other publisher cancels nothing: the post still waits.
          return _latest('QUEUED');
        });
        expect(client.cancels, 1);
        expect(reads, 1, reason: 'the post is read again');
        expect(find.text(_keptCopy[language]!), findsOneWidget);
        expect(find.text(_caption), findsWidgets);
        expect(find.textContaining(_rawServerMessage), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('a post settled by the answer shows its latest state with '
        'the kept message', (tester) async {
      final client = await cancelOn(tester, 'th',
          loadPost: (_) async => _latest('PARTIAL_PUBLISHED'));
      expect(client.cancels, 1);
      expect(find.text(_keptCopy['th']!), findsOneWidget);
      expect(find.text(_caption), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('calendar', () {
    Future<int> cancelOn(WidgetTester tester, String language,
        {required PostDetailReader loadPost}) async {
      var cancels = 0;
      await tester.pumpWidget(_app(
          CalendarScreen(
            now: () => _now,
            loadScheduledPosts: () async => [_scheduled()],
            cancelPost: (_) async {
              cancels++;
              throw _alreadyPublished();
            },
            loadPost: loadPost,
          ),
          language));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(_caption));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_caption));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-action-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(_confirmCalendarCancel);
      await tester.pumpAndSettle();
      return cancels;
    }

    for (final language in _languages) {
      testWidgets('$language: the post stays listed with the kept message',
          (tester) async {
        var reads = 0;
        final cancels = await cancelOn(tester, language, loadPost: (_) async {
          reads++;
          return _latest('QUEUED');
        });
        expect(cancels, 1);
        expect(reads, 1, reason: 'the post is read again');
        expect(find.text(_keptCopy[language]!), findsOneWidget);
        expect(find.text(_caption), findsOneWidget);
        expect(find.textContaining(_rawServerMessage), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('a settled post stays listed with the kept message',
        (tester) async {
      final cancels = await cancelOn(tester, 'th',
          loadPost: (_) async => _latest('PARTIAL_PUBLISHED'));
      expect(cancels, 1);
      expect(find.text(_keptCopy['th']!), findsOneWidget);
      expect(find.text(_caption), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('when the post cannot be read again it stays listed and the '
        'kept message still shows', (tester) async {
      final cancels = await cancelOn(tester, 'en',
          loadPost: (_) async => throw const ApiException('offline'));
      expect(cancels, 1);
      expect(find.text(_keptCopy['en']!), findsOneWidget);
      expect(find.text(_caption), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
