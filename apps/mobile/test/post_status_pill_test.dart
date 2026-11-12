import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_status.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';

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
      english: 'Queued',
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
}
