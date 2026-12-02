import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

import 'support/line_break_expectations.dart';

/// Top posts on the stats screen (2026-12-02): each row shows the post's
/// small server still and opens the post's details; under the totals a note
/// says what the numbers count.

const _stillUrl = 'https://media.example.test/uploads/u1/post-thumbnail/a.jpg';

Future<PostStatsSummaryResult> _summary(PostStatsRange range, [int? _]) async =>
    PostStatsSummaryResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      'totals': const {'views': 1500, 'likes': 150, 'comments': 4, 'shares': 1},
      'days': const [],
      'platforms': const [],
    });

Future<PostStatsPostsResult> _posts(PostStatsRange range, [int? _]) async =>
    PostStatsPostsResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      'posts': [
        {
          'postId': 'post-top',
          'captionPreview': 'Top clip of the week',
          'thumbnailUrl': _stillUrl,
          'totals': const {'views': 1200},
          'platforms': const [],
        },
        // A post without a still, or from a server before `thumbnailUrl`.
        {
          'postId': 'post-second',
          'captionPreview': 'Second clip',
          'totals': const {'views': 300},
          'platforms': const [],
        },
      ],
    });

Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
          data: const MediaQueryData(
              size: Size(430, 2400), disableAnimations: true),
          child: home),
    );

Future<void> _tallView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('each top post shows its server still, else a placeholder',
      (tester) async {
    await _tallView(tester);
    await tester.pumpWidget(
        _app(PostStatsScreen(loadSummary: _summary, loadPosts: _posts)));
    await tester.pumpAndSettle();

    final still =
        find.byKey(const ValueKey('post-stats-still-thumbnail-post-top'));
    expect(still, findsOneWidget);
    expect(((tester.widget<Image>(still).image as ResizeImage).imageProvider
                as NetworkImage)
            .url,
        _stillUrl);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('post-stats-post-post-top')),
            matching: still),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-stats-still-thumbnail-post-second')),
        findsNothing);
    expect(
        find.byKey(const ValueKey('post-stats-still-placeholder-post-second')),
        findsOneWidget);
  });

  testWidgets('a tap opens the post\'s details by its id', (tester) async {
    await _tallView(tester);
    final read = <String>[];
    await tester.pumpWidget(_app(PostStatsScreen(
      loadSummary: _summary,
      loadPosts: _posts,
      loadPost: (postId) async {
        read.add(postId);
        return PostSummaryResult(
          id: postId,
          caption: 'Second clip in full',
          videoS3Key: 'uploads/u1/post-second.mp4',
          platforms: const ['TIKTOK'],
          status: 'PUBLISHED',
          createdAt: DateTime.utc(2026, 11, 28),
          publishedAt: DateTime.utc(2026, 11, 28, 1),
        );
      },
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('post-stats-post-post-second')));
    await tester.pumpAndSettle();

    expect(find.byType(PostDetailLoaderScreen), findsOneWidget);
    expect(find.byType(PostDetailScreen), findsOneWidget);
    expect(read, isNotEmpty);
    expect(read.toSet(), {'post-second'});
    expect(find.text('Second clip in full'), findsWidgets);
  });

  testWidgets('a note under the totals says what the numbers count',
      (tester) async {
    await _tallView(tester);
    await tester.pumpWidget(
        _app(PostStatsScreen(loadSummary: _summary, loadPosts: _posts)));
    await tester.pumpAndSettle();

    final note = find.byKey(const ValueKey('post-stats-source-note'));
    expect(note, findsOneWidget);
    expect(
        findDisplayText(
            'นับเฉพาะโพสต์ที่ส่งผ่าน PostDee ยอดอาจช้ากว่าในแอปเล็กน้อย'),
        findsOneWidget);
    // Right under the totals card, above the posts.
    final totals = tester
        .getBottomLeft(find.byKey(const ValueKey('post-stats-totals')));
    final noteTop = tester.getTopLeft(note);
    final posts =
        tester.getTopLeft(find.byKey(const ValueKey('post-stats-posts')));
    expect(noteTop.dy, greaterThan(totals.dy));
    expect(noteTop.dy, lessThan(posts.dy));
  });

  testWidgets('English and Vietnamese note', (tester) async {
    await _tallView(tester);
    await tester.pumpWidget(_app(
        PostStatsScreen(loadSummary: _summary, loadPosts: _posts),
        locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(
        find.text('Counts posts sent through PostDee only. Numbers may be '
            'a little behind each app.'),
        findsOneWidget);

    await tester.pumpWidget(_app(
        PostStatsScreen(loadSummary: _summary, loadPosts: _posts),
        locale: const Locale('vi')));
    await tester.pumpAndSettle();
    expect(
        find.text('Chỉ tính các bài đăng gửi qua PostDee. Số liệu có thể chậm '
            'hơn một chút so với trong từng ứng dụng.'),
        findsOneWidget);
  });

  test('a still link must be a plain http(s) link', () {
    PostStatsPostResult? parse(Object? url) => PostStatsPostResult.tryParse({
          'postId': 'p1',
          'captionPreview': '',
          'thumbnailUrl': url,
        });
    expect(parse(_stillUrl)?.thumbnailUrl, Uri.parse(_stillUrl));
    expect(parse(null)?.thumbnailUrl, isNull);
    expect(parse(42)?.thumbnailUrl, isNull);
    expect(parse('javascript:alert(1)')?.thumbnailUrl, isNull);
    expect(parse('https://user:secret@media.example.test/a.jpg')?.thumbnailUrl,
        isNull);
    expect(parse('/relative/a.jpg')?.thumbnailUrl, isNull);
  });
}
