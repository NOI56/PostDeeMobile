import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_status.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';
import 'package:postdee_mobile/features/shared/postdee_publishing_motion.dart';

PostSummaryResult _post(String status, {DateTime? scheduledAt}) =>
    PostSummaryResult(
      id: 'pill-$status',
      caption: 'Pill caption',
      videoS3Key: 'uploads/pill.mp4',
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: DateTime.utc(2026, 11, 1),
      scheduledAt: scheduledAt,
    );

Widget _app(Widget child, {double textScale = 1, double width = 320}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 600),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Center(child: SizedBox(width: width, child: child)),
        ),
      ),
    );

void main() {
  final cases = <String, ({PostSummaryResult post, String thai, String english, IconData icon})>{
    'delivered': (
      post: _post('PUBLISHED'),
      thai: 'ส่งสำเร็จ',
      english: 'Delivered',
      icon: Icons.check_circle_outline,
    ),
    'failed': (
      post: _post('FAILED'),
      thai: 'ส่งไม่สำเร็จ',
      english: 'Failed',
      icon: Icons.error_outline,
    ),
    'scheduled': (
      post: _post('QUEUED', scheduledAt: DateTime.utc(2026, 11, 20)),
      thai: 'รอส่ง',
      english: 'Scheduled',
      icon: Icons.schedule,
    ),
    'queued': (
      post: _post('QUEUED'),
      thai: 'รอส่ง',
      english: 'Waiting to send',
      icon: Icons.hourglass_top,
    ),
  };

  for (final entry in cases.entries) {
    for (final languageCode in const ['th', 'en']) {
      testWidgets(
          'status pill shows icon and label for ${entry.key} posts ($languageCode)',
          (tester) async {
        final info = postStatusInfo(entry.value.post,
            languageCode: languageCode, compact: true);
        await tester.pumpWidget(_app(PostStatusPill(info: info, compact: true)));
        final label =
            languageCode == 'th' ? entry.value.thai : entry.value.english;
        expect(find.text(label), findsOneWidget);
        expect(find.byIcon(entry.value.icon), findsOneWidget);
        final icon = tester.widget<Icon>(find.byIcon(entry.value.icon));
        expect(icon.color, info.foreground);
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, info.foreground);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('status pill fits a 320dp row at 2x text next to a flexing title',
      (tester) async {
    final info = postStatusInfo(_post('FAILED'), compact: true);
    await tester.pumpWidget(_app(
      Row(children: [
        const Expanded(
          child: Text('A long caption that has to give way to the status pill',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        PostStatusPill(info: info, compact: true),
      ]),
      textScale: 2,
    ));
    expect(find.text('ส่งไม่สำเร็จ'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('status change on screen', () {
    final failed = postStatusInfo(_post('FAILED'), compact: true);
    final delivered = postStatusInfo(_post('PUBLISHED'), compact: true);

    Widget host(PostStatusInfo info,
            {bool reduced = false, double textScale = 1}) =>
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 600),
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduced,
            ),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  child: Row(children: [
                    const Expanded(
                      child: Text('A long caption next to the status pill',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    PostStatusPill(info: info, compact: true),
                  ]),
                ),
              ),
            ),
          ),
        );

    Finder pill() => find.byType(PostDeePublishingBadge);
    Color fill(WidgetTester tester) => (tester
            .widget<DecoratedBox>(find
                .descendant(of: pill(), matching: find.byType(DecoratedBox))
                .first)
            .decoration as BoxDecoration)
        .color!;
    double opacityOf(WidgetTester tester, String text) {
      final fades = tester.widgetList<FadeTransition>(find.ancestor(
          of: find.text(text), matching: find.byType(FadeTransition)));
      return fades.fold(1.0, (value, fade) => value * fade.opacity.value);
    }

    testWidgets('word, colour and width cross-fade instead of snapping',
        (tester) async {
      await tester.pumpWidget(host(failed));
      // The first build does not animate: full opacity, final colour and
      // the resting width on the very first frame.
      final fromWidth = tester.getSize(pill()).width;
      expect(opacityOf(tester, 'ส่งไม่สำเร็จ'), 1);
      expect(fill(tester), failed.background);
      await tester.pumpAndSettle();
      expect(tester.getSize(pill()).width, fromWidth);
      await tester.pumpWidget(host(delivered));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('ส่งไม่สำเร็จ'), findsOneWidget);
      expect(find.text('ส่งสำเร็จ'), findsOneWidget);
      expect(opacityOf(tester, 'ส่งไม่สำเร็จ'), inExclusiveRange(0, 1));
      expect(opacityOf(tester, 'ส่งสำเร็จ'), inExclusiveRange(0, 1));
      expect(fill(tester), isNot(failed.background));
      expect(fill(tester), isNot(delivered.background));
      final midWidth = tester.getSize(pill()).width;
      await tester.pumpAndSettle();
      final toWidth = tester.getSize(pill()).width;
      expect(fromWidth, isNot(toWidth));
      expect(midWidth,
          inExclusiveRange(toWidth < fromWidth ? toWidth : fromWidth,
              toWidth < fromWidth ? fromWidth : toWidth));
      expect(find.text('ส่งไม่สำเร็จ'), findsNothing);
      expect(find.text('ส่งสำเร็จ'), findsOneWidget);
      expect(fill(tester), delivered.background);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a change mid-row never overflows at 320dp and 2x text',
        (tester) async {
      await tester.pumpWidget(host(delivered, textScale: 2));
      await tester.pumpWidget(host(failed, textScale: 2));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion shows the new status at once',
        (tester) async {
      await tester.pumpWidget(host(failed, reduced: true));
      await tester.pumpWidget(host(delivered, reduced: true));
      expect(find.text('ส่งไม่สำเร็จ'), findsNothing);
      expect(find.text('ส่งสำเร็จ'), findsOneWidget);
      expect(fill(tester), delivered.background);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}
