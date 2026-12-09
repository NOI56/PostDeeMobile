import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';
import 'package:postdee_mobile/features/uploader/publish_separate_schedule.dart';

final _now = DateTime(2026, 11, 14, 10, 0);
DateTime _clock() => _now;

const _switchKey = ValueKey('uploader-separate-schedule-switch');
const _confirmKey = ValueKey('platform-schedule-sheet-confirm');
const _errorKey = ValueKey('platform-schedule-sheet-error');

ValueKey<String> _rowKey(SocialPlatform platform) =>
    ValueKey('uploader-separate-schedule-row-${platform.apiValue}');

Widget _host(
  Widget child, {
  Locale locale = const Locale('th'),
  bool dark = false,
  double textScale = 1,
}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

class _SheetProbe {
  bool completed = false;
  PlatformScheduleSheetResult? result;
}

Future<_SheetProbe> _openSheet(
  WidgetTester tester, {
  SocialPlatform platform = SocialPlatform.tiktok,
  DateTime? scheduledAt,
  String? plan = 'PRO',
  int? maxAheadDays,
  Locale locale = const Locale('th'),
  bool dark = false,
  double textScale = 1,
}) async {
  final probe = _SheetProbe();
  await tester.pumpWidget(_host(
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open-sheet'),
        onPressed: () async {
          probe.result = await showPlatformScheduleSheet(
            context: context,
            platform: platform,
            scheduledAt: scheduledAt,
            now: _clock,
            schedulePlan: plan,
            scheduleMaxAheadDays: maxAheadDays,
          );
          probe.completed = true;
        },
        child: const Text('open'),
      ),
    ),
    locale: locale,
    dark: dark,
    textScale: textScale,
  ));
  await tester.tap(find.byKey(const ValueKey('open-sheet')));
  await tester.pumpAndSettle();
  return probe;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

FilledButton _confirm(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(_confirmKey));

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('PublishSeparateScheduleSwitch', () {
    testWidgets('reports changes', (tester) async {
      final changes = <bool>[];
      await tester.pumpWidget(_host(PublishSeparateScheduleSwitch(
        value: false,
        onChanged: changes.add,
      )));
      expect(find.text('ตั้งเวลาแยกตามช่องทาง'), findsOneWidget);
      expect(find.text('แต่ละช่องทางเลือกวันและเวลาของตัวเองได้'),
          findsNothing);
      await tester.tap(find.byKey(_switchKey));
      await tester.pump();
      expect(changes, [true]);
      expect(
          find.byKey(const ValueKey('uploader-separate-schedule-locked-hint')),
          findsNothing);
    });

    testWidgets('is disabled with a locked hint', (tester) async {
      await tester.pumpWidget(_host(const PublishSeparateScheduleSwitch(
        value: true,
        onChanged: null,
        lockedHint: publishSeparateScheduleLockedMessage,
      )));
      final tile = tester.widget<SwitchListTile>(find.byKey(_switchKey));
      expect(tile.onChanged, isNull);
      expect(tile.value, isTrue);
      expect(find.text('ร่างนี้เริ่มส่งแล้ว จึงเปลี่ยนรูปแบบการตั้งเวลาไม่ได้'),
          findsOneWidget);
    });
  });

  group('PublishSeparateScheduleRows', () {
    final later = DateTime(2026, 11, 15, 18, 30).toUtc();
    final past = DateTime(2026, 11, 14, 9, 0).toUtc();
    final rows = [
      const PublishSeparateScheduleRow(platform: SocialPlatform.tiktok),
      PublishSeparateScheduleRow(
          platform: SocialPlatform.youtubeShorts, scheduledAt: later),
      PublishSeparateScheduleRow(
          platform: SocialPlatform.instagramReels,
          scheduledAt: later,
          accepted: true),
      PublishSeparateScheduleRow(
          platform: SocialPlatform.facebookReels, scheduledAt: past),
    ];

    String valueOf(WidgetTester tester, SocialPlatform platform) =>
        tester
            .widget<Text>(find.byKey(ValueKey(
                'uploader-separate-schedule-row-${platform.apiValue}-value')))
            .data!;

    testWidgets('show post now, a formatted time, sent and a past time',
        (tester) async {
      final edited = <SocialPlatform>[];
      await tester.pumpWidget(_host(PublishSeparateScheduleRows(
          rows: rows, now: _clock, onEdit: edited.add)));

      expect(valueOf(tester, SocialPlatform.tiktok), 'โพสต์เลย');
      expect(valueOf(tester, SocialPlatform.youtubeShorts),
          postDeeDateTime(later, languageCode: 'th', now: _now));
      expect(valueOf(tester, SocialPlatform.youtubeShorts), '15 พ.ย. · 18:30');
      expect(valueOf(tester, SocialPlatform.instagramReels), 'PostDee รับแล้ว');
      expect(
          find.descendant(
              of: find.byKey(_rowKey(SocialPlatform.instagramReels)),
              matching: find.byIcon(Icons.check_circle)),
          findsOneWidget);
      for (final platform in SocialPlatform.values.take(4)) {
        expect(find.text(platform.label), findsOneWidget);
      }

      final pastText = tester.widget<Text>(find.byKey(const ValueKey(
          'uploader-separate-schedule-row-FACEBOOK_REELS-value')));
      final error = Theme.of(tester.element(find.byKey(
              _rowKey(SocialPlatform.facebookReels))))
          .colorScheme
          .error;
      expect(pastText.style?.color, error);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey(
                  'uploader-separate-schedule-row-YOUTUBE_SHORTS-value')))
              .style
              ?.color,
          isNot(error));
      // Colour is not the only cue: the past row carries a labelled icon.
      expect(
          tester
              .widget<Icon>(find.descendant(
                  of: find.byKey(_rowKey(SocialPlatform.facebookReels)),
                  matching: find.byIcon(Icons.error_outline)))
              .semanticLabel,
          'เวลาผ่านไปแล้ว');
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      // An accepted row has no tap target at all.
      await tester.tap(find.byKey(_rowKey(SocialPlatform.instagramReels)),
          warnIfMissed: false);
      await tester.pump();
      expect(edited, isEmpty);

      await tester.tap(find.byKey(_rowKey(SocialPlatform.youtubeShorts)));
      await tester.pump();
      await tester.tap(find.byKey(_rowKey(SocialPlatform.facebookReels)));
      await tester.pump();
      expect(edited,
          [SocialPlatform.youtubeShorts, SocialPlatform.facebookReels]);
    });

    testWidgets('a null onEdit disables every row', (tester) async {
      await tester.pumpWidget(_host(
          PublishSeparateScheduleRows(rows: rows, now: _clock, onEdit: null)));
      await tester.tap(find.byKey(_rowKey(SocialPlatform.tiktok)));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('showPlatformScheduleSheet', () {
    testWidgets('returns post now', (tester) async {
      final probe = await _openSheet(tester,
          scheduledAt: DateTime(2026, 11, 16, 12, 0).toUtc());
      expect(find.text('เวลาโพสต์ · TikTok'), findsOneWidget);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-now');
      await _tapKey(tester, 'platform-schedule-sheet-confirm');
      expect(probe.completed, isTrue);
      expect(probe.result, isNotNull);
      expect(probe.result!.scheduledAt, isNull);
    });

    testWidgets('opens with the current value and returns it unchanged',
        (tester) async {
      final current = DateTime(2026, 11, 16, 12, 0).toUtc();
      final probe = await _openSheet(tester, scheduledAt: current);
      expect(
          find.byKey(const ValueKey('platform-schedule-sheet-schedule-summary')),
          findsOneWidget);
      await _tapKey(tester, 'platform-schedule-sheet-confirm');
      expect(probe.result!.scheduledAt, current);
      expect(probe.result!.scheduledAt!.isUtc, isTrue);
    });

    testWidgets('schedule starts at tomorrow 18:30 local', (tester) async {
      final probe = await _openSheet(tester);
      expect(
          find.byKey(const ValueKey('platform-schedule-sheet-schedule-summary')),
          findsNothing);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-later');
      await _tapKey(tester, 'platform-schedule-sheet-confirm');
      expect(probe.result!.scheduledAt, DateTime(2026, 11, 15, 18, 30).toUtc());
      expect(probe.result!.scheduledAt!.isUtc, isTrue);
    });

    testWidgets('returns a quick day and a quick time in UTC', (tester) async {
      final probe = await _openSheet(tester);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-later');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-day-today');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-time-1200');
      await _tapKey(tester, 'platform-schedule-sheet-confirm');
      expect(probe.result!.scheduledAt, DateTime(2026, 11, 14, 12, 0).toUtc());
    });

    testWidgets('blocks a time that is not in the future', (tester) async {
      final probe = await _openSheet(tester);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-later');
      expect(find.byKey(_errorKey), findsNothing);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-day-today');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-time-0900');
      expect(find.byKey(_errorKey), findsOneWidget);
      expect(find.text('เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต'), findsOneWidget);
      expect(_confirm(tester).onPressed, isNull);
      await tester.tap(find.byKey(_confirmKey), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(probe.completed, isFalse);

      // Choosing post now clears the problem.
      await _tapKey(tester, 'platform-schedule-sheet-schedule-now');
      expect(find.byKey(_errorKey), findsNothing);
      expect(_confirm(tester).onPressed, isNotNull);
    });

    testWidgets(
        'the last allowed day moves the time to the latest allowed one',
        (tester) async {
      // _now is 14 Nov 10:00 and Pro allows 15 days: 29 Nov ends at 10:00.
      final probe = await _openSheet(tester, locale: const Locale('en'));
      await _tapKey(tester, 'platform-schedule-sheet-schedule-later');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-day-custom');
      await tester.tap(find.text('29').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      expect(find.byKey(_errorKey), findsNothing);

      // A later time picked by hand is still refused.
      await _tapKey(tester, 'platform-schedule-sheet-schedule-time-1200');
      expect(find.byKey(_errorKey), findsOneWidget);
      expect(
          find.text(
              'You can schedule posts up to 15 days ahead. Choose another time.'),
          findsOneWidget);
      expect(_confirm(tester).onPressed, isNull);

      await _tapKey(tester, 'platform-schedule-sheet-schedule-day-custom');
      await tester.tap(find.text('29').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      await _tapKey(tester, 'platform-schedule-sheet-confirm');
      expect(probe.result!.scheduledAt, DateTime(2026, 11, 29, 10, 0).toUtc());
    });

    testWidgets('blocks a restored time beyond the plan limit',
        (tester) async {
      await _openSheet(tester,
          plan: 'STARTER',
          scheduledAt: DateTime(2026, 12, 10, 12, 0).toUtc());
      expect(find.byKey(_errorKey), findsOneWidget);
      expect(find.text('ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 10 วัน กรุณาเลือกเวลาใหม่'),
          findsOneWidget);
      expect(_confirm(tester).onPressed, isNull);
    });

    // _now is 2026-11-14 10:00 local. The app table: Starter 10 days, Pro
    // 15, Business 30; a server number (maxScheduleAheadDays) wins.
    for (final (plan, serverDays, at, allowed, days) in [
      ('STARTER', null, DateTime(2026, 11, 24, 9), true, 10),
      ('STARTER', null, DateTime(2026, 11, 25, 12), false, 10),
      ('PRO', null, DateTime(2026, 11, 29, 9), true, 15),
      ('PRO', null, DateTime(2026, 11, 30, 12), false, 15),
      ('BUSINESS', null, DateTime(2026, 12, 14, 9), true, 30),
      ('STARTER', 20, DateTime(2026, 12, 2, 12), true, 20),
      ('BUSINESS', 5, DateTime(2026, 11, 21, 12), false, 5),
    ]) {
      testWidgets(
          '$plan (server days $serverDays) ${allowed ? 'allows' : 'refuses'} $at',
          (tester) async {
        await _openSheet(tester,
            plan: plan,
            maxAheadDays: serverDays,
            scheduledAt: at.toUtc());
        final name = '${plan[0]}${plan.substring(1).toLowerCase()}';
        expect(find.text('แพ็กเกจ $name ตั้งเวลาล่วงหน้าได้สูงสุด $days วัน'),
            findsOneWidget);
        if (allowed) {
          expect(find.byKey(_errorKey), findsNothing);
          expect(_confirm(tester).onPressed, isNotNull);
        } else {
          expect(
              find.text(
                  'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด $days วัน กรุณาเลือกเวลาใหม่'),
              findsOneWidget);
          expect(_confirm(tester).onPressed, isNull);
        }
      });
    }

    testWidgets('the plan limit line reads in English', (tester) async {
      await _openSheet(tester,
          plan: 'PRO',
          locale: const Locale('en'),
          scheduledAt: DateTime(2026, 11, 16, 12, 0).toUtc());
      expect(find.text('Pro: schedule up to 15 days ahead'), findsOneWidget);
    });

    testWidgets('returns null when dismissed', (tester) async {
      final probe = await _openSheet(tester,
          scheduledAt: DateTime(2026, 11, 16, 12, 0).toUtc());
      await _tapKey(tester, 'platform-schedule-sheet-schedule-now');
      await _tapKey(tester, 'platform-schedule-sheet-close');
      expect(probe.completed, isTrue);
      expect(probe.result, isNull);
    });
  });

  group('PublishSchedulePanel separate slots', () {
    testWidgets('the separate body replaces the shared controls',
        (tester) async {
      await tester.pumpWidget(_host(PublishSchedulePanel(
        now: _clock,
        selectedDate: DateTime(2026, 11, 15),
        selectedTime: const TimeOfDay(hour: 18, minute: 30),
        scheduled: true,
        scheduleAvailable: false,
        onPostNow: () {},
        onSchedule: () {},
        onQuickDaySelected: (_) {},
        onTimeSelected: (_) {},
        onPickCustomTime: () {},
        onPickCustomDate: () {},
        separateSwitch:
            PublishSeparateScheduleSwitch(value: true, onChanged: (_) {}),
        separateBody: const SizedBox(key: ValueKey('separate-body')),
      )));
      expect(find.text('ตั้งเวลาโพสต์'), findsOneWidget);
      expect(find.byKey(_switchKey), findsOneWidget);
      expect(find.byKey(const ValueKey('separate-body')), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-schedule-now')), findsNothing);
      expect(find.byKey(const ValueKey('uploader-schedule-summary')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-schedule-day-today')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-schedule-access-hint')),
          findsOneWidget);
    });

    testWidgets('the switch stays above the shared controls when off',
        (tester) async {
      await tester.pumpWidget(_host(PublishSchedulePanel(
        now: _clock,
        selectedDate: null,
        selectedTime: null,
        scheduled: false,
        onPostNow: () {},
        onSchedule: () {},
        onQuickDaySelected: (_) {},
        onTimeSelected: (_) {},
        onPickCustomTime: () {},
        onPickCustomDate: () {},
        separateSwitch:
            PublishSeparateScheduleSwitch(value: false, onChanged: (_) {}),
      )));
      final switchTop = tester.getTopLeft(find.byKey(_switchKey)).dy;
      final modeTop = tester
          .getTopLeft(find.byKey(const ValueKey('uploader-schedule-now')))
          .dy;
      expect(switchTop, lessThan(modeTop));
    });
  });

  group('copy in every interface language', () {
    const cases = {
      'th': (
        title: 'ตั้งเวลาแยกตามช่องทาง',
        sent: 'PostDee รับแล้ว',
        now: 'โพสต์เลย',
        sheet: 'เวลาโพสต์ · TikTok',
        confirm: 'ใช้เวลานี้',
      ),
      'en': (
        title: 'Schedule each channel separately',
        sent: 'Received by PostDee',
        now: 'Post now',
        sheet: 'Post time · TikTok',
        confirm: 'Use this time',
      ),
      'vi': (
        title: 'Lên lịch riêng cho từng kênh',
        sent: 'PostDee đã nhận',
        now: 'Đăng ngay',
        sheet: 'Thời gian đăng · TikTok',
        confirm: 'Dùng thời gian này',
      ),
      'tl': (
        title: 'Hiwalay na iskedyul sa bawat channel',
        sent: 'Natanggap ng PostDee',
        now: 'I-post ngayon',
        sheet: 'Oras ng pag-post · TikTok',
        confirm: 'Gamitin ang oras na ito',
      ),
    };
    for (final MapEntry(key: code, value: copy) in cases.entries) {
      testWidgets('$code renders its own copy', (tester) async {
        await tester.pumpWidget(_host(
          Column(children: [
            const PublishSeparateScheduleSwitch(
              value: true,
              onChanged: null,
              lockedHint: publishSeparateScheduleLockedMessage,
            ),
            PublishSeparateScheduleRows(
              rows: [
                const PublishSeparateScheduleRow(
                    platform: SocialPlatform.tiktok),
                PublishSeparateScheduleRow(
                    platform: SocialPlatform.youtubeShorts,
                    scheduledAt: DateTime(2026, 11, 15, 18, 30).toUtc(),
                    accepted: true),
              ],
              now: _clock,
              onEdit: (_) {},
            ),
          ]),
          locale: Locale(code),
        ));
        expect(find.text(copy.title), findsOneWidget);
        expect(find.text(copy.sent), findsOneWidget);
        expect(find.text(copy.now), findsOneWidget);
        if (code != 'th') {
          expect(find.textContaining('ร่างนี้'), findsNothing);
          expect(find.textContaining('ช่องทาง'), findsNothing);
        }

        await _openSheet(tester, locale: Locale(code));
        expect(find.text(copy.sheet), findsOneWidget);
        expect(find.text(copy.confirm), findsOneWidget);
      });
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
        'nothing overflows at 320 px with text scale 1.3 in Thai '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(
        Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLg),
          child: PostDeeCard(
            padding: const EdgeInsets.all(AppTheme.spaceMd),
            child: PublishSchedulePanel(
              now: _clock,
              selectedDate: null,
              selectedTime: null,
              scheduled: false,
              schedulePlan: 'PRO',
              onPostNow: () {},
              onSchedule: () {},
              onQuickDaySelected: (_) {},
              onTimeSelected: (_) {},
              onPickCustomTime: () {},
              onPickCustomDate: () {},
              separateSwitch: const PublishSeparateScheduleSwitch(
                value: true,
                onChanged: null,
                lockedHint: publishSeparateScheduleLockedMessage,
              ),
              separateBody: PublishSeparateScheduleRows(
                rows: [
                  for (final platform in SocialPlatform.values.take(4))
                    PublishSeparateScheduleRow(
                      platform: platform,
                      scheduledAt: platform == SocialPlatform.tiktok
                          ? null
                          : DateTime(2027, 12, 28, 18, 30).toUtc(),
                      accepted: platform == SocialPlatform.instagramReels,
                    ),
                ],
                now: _clock,
                onEdit: (_) {},
              ),
            ),
          ),
        ),
        dark: dark,
        textScale: 1.3,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _openSheet(tester,
          platform: SocialPlatform.instagramReels,
          dark: dark,
          textScale: 1.3);
      await _tapKey(tester, 'platform-schedule-sheet-schedule-later');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-day-today');
      await _tapKey(tester, 'platform-schedule-sheet-schedule-time-0900');
      expect(find.byKey(_errorKey), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(_host(
        SizedBox(
          height: 640,
          child: PublishFlowScreen(
            platforms: SocialPlatform.values.take(4).toList(),
            isScheduled: true,
            separateSchedule: {
              for (final platform in SocialPlatform.values.take(4))
                platform: platform == SocialPlatform.tiktok
                    ? null
                    : DateTime(2027, 12, 28, 18, 30).toUtc(),
            },
            readSeparatePosts: () => [
              for (final platform in SocialPlatform.values.take(4))
                QueuedPostResult(
                  id: 'post-${platform.apiValue}',
                  videoS3Key: 'uploads/shared.mp4',
                  platforms: [platform.apiValue],
                  status: 'QUEUED',
                ),
            ],
            publish: (_) async => const QueuedPostResult(
              id: 'post-FACEBOOK_REELS',
              videoS3Key: 'uploads/shared.mp4',
              platforms: ['FACEBOOK_REELS'],
              status: 'QUEUED',
            ),
          ),
        ),
        dark: dark,
        textScale: 1.3,
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
