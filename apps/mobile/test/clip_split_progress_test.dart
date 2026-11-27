import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/clip_split_progress.dart';
import 'package:postdee_mobile/features/uploader/clip_split_progress_art.dart';

Future<void> _pump(
    WidgetTester tester, ClipSplitProgressState state, Locale locale) {
  return tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: Scaffold(body: ClipSplitProgressStatus(state: state)),
  ));
}

double? _barValue(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .value;

void main() {
  const start = ClipSplitProgressState(encodedParts: 5, draftCount: 6);

  test('counts only the parts that are cut, before and during cutting', () {
    expect(start.currentPart, 1);
    expect(start.isSaving, isFalse);
    final midway = start.withProgress(const ClipSegmentProgress(
        completedParts: 1,
        totalParts: 5,
        partFraction: .426,
        overallFraction: .3));
    expect(midway.currentPart, 2);
    expect(midway.encodedParts, 5);
    expect(midway.partPercent, 42);
    final saving = midway.withProgress(const ClipSegmentProgress(
        completedParts: 5, totalParts: 5, partFraction: 0, overallFraction: 1));
    expect(saving.isSaving, isTrue);
    expect(saving.withCancelled().cancelled, isTrue);
    expect(saving.withCancelled().isSaving, isTrue);
  });

  test('never shows 100% before a part is verified', () {
    final almost = start.withProgress(const ClipSegmentProgress(
        completedParts: 0,
        totalParts: 5,
        partFraction: 1,
        overallFraction: .2));
    expect(almost.partPercent, 99);
  });

  test('a plan with only full-length drafts goes straight to saving', () {
    const fullOnly = ClipSplitProgressState(encodedParts: 0, draftCount: 1);
    expect(fullOnly.isSaving, isTrue);
  });

  test('keeping the original comes first; it is neither cutting nor saving',
      () {
    const keeping = ClipSplitProgressState(
        encodedParts: 5, draftCount: 6, savingSource: true);
    expect(keeping.isSaving, isFalse);
    expect(keeping.currentPart, 1);
    expect(keeping.withCancelled().savingSource, isTrue);
    expect(keeping.withCancelled().cancelled, isTrue);
    final cutting = keeping.withSourceSaved();
    expect(cutting.savingSource, isFalse);
    expect(cutting.encodedParts, 5);
    expect(cutting.draftCount, 6);
    // Stopped while the original was kept: the flag survives the step.
    expect(keeping.withCancelled().withSourceSaved().cancelled, isTrue);
    const fullOnly = ClipSplitProgressState(
        encodedParts: 0, draftCount: 1, savingSource: true);
    expect(fullOnly.isSaving, isFalse);
    expect(fullOnly.withSourceSaved().isSaving, isTrue);
  });

  for (final (locale, text) in [
    (const Locale('th'), 'กำลังเตรียมตัดคลิป...'),
    (const Locale('en'), 'Getting ready to cut...'),
    (const Locale('vi'), 'Đang chuẩn bị cắt video...'),
    (const Locale('tl'), 'Inihahanda ang paghati ng clip...'),
  ]) {
    testWidgets(
        '${locale.languageCode}: keeping the original shows the picture '
        'and a moving bar', (tester) async {
      await _pump(
          tester,
          const ClipSplitProgressState(
              encodedParts: 5, draftCount: 6, savingSource: true),
          locale);
      expect(find.byKey(ClipSplitProgressArt.artKey), findsOneWidget);
      expect(find.text(text), findsOneWidget);
      expect(_barValue(tester), isNull);
    });
  }

  for (final (locale, cutting, saving) in [
    (
      const Locale('th'),
      'กำลังตัดตอนที่ 2 จาก 5 · 42%',
      'กำลังบันทึกร่าง 6 รายการ'
    ),
    (const Locale('en'), 'Cutting part 2 of 5 · 42%', 'Saving 6 drafts'),
  ]) {
    testWidgets('${locale.languageCode}: shows the part percent, then saving',
        (tester) async {
      await _pump(tester, start, locale);
      expect(
          find.textContaining(
              locale.languageCode == 'th' ? '1 จาก 5 · 0%' : '1 of 5 · 0%'),
          findsOneWidget);
      expect(_barValue(tester), 0);

      await _pump(
          tester,
          start.withProgress(const ClipSegmentProgress(
              completedParts: 1,
              totalParts: 5,
              partFraction: .42,
              overallFraction: .3)),
          locale);
      expect(find.text(cutting), findsOneWidget);
      expect(_barValue(tester), closeTo(.3, 1e-9));

      await _pump(
          tester,
          start.withProgress(const ClipSegmentProgress(
              completedParts: 5,
              totalParts: 5,
              partFraction: 0,
              overallFraction: 1)),
          locale);
      expect(find.text(saving), findsOneWidget);
      // Saving has no measurable steps, so the bar animates instead.
      expect(_barValue(tester), isNull);
    });
  }

  testWidgets('the picture sits above the bar; bar and status stay as they are',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
        tester,
        start.withProgress(const ClipSegmentProgress(
            completedParts: 1,
            totalParts: 5,
            partFraction: .42,
            overallFraction: .3)),
        const Locale('en'));
    final art = tester.getRect(find.byKey(ClipSplitProgressArt.artKey));
    final bar = tester.getRect(find.byType(LinearProgressIndicator));
    final status = tester.getRect(
        find.byKey(const ValueKey('uploader-clip-split-progress-status')));
    expect(art.bottom + AppTheme.spaceMd, bar.top);
    expect(art.left, bar.left);
    expect(art.right, bar.right);
    expect(status.top, greaterThan(bar.bottom));
    expect(find.byType(ClipSplitArtPiece), findsNWidgets(5));
    expect(
        tester.getSemantics(
            find.byKey(const ValueKey('uploader-clip-split-progress-status'))),
        isSemantics(label: 'Cutting part 2 of 5 · 42%'));
    expect(tester.getSemantics(find.byType(LinearProgressIndicator)),
        isSemantics(value: '30'));
    handle.dispose();
  });

  test('a part made again carries its attempt and clears when it moves on',
      () {
    final retrying = start.withProgress(const ClipSegmentProgress(
        completedParts: 1,
        totalParts: 5,
        partFraction: 0,
        overallFraction: .39,
        partAttempt: 2));
    expect(retrying.partAttempt, 2);
    expect(retrying.partPercent, 0);
    expect(retrying.isRetryingPart, isTrue);
    expect(retrying.withCancelled().partAttempt, 2);
    final switched = start.withProgress(const ClipSegmentProgress(
        completedParts: 1,
        totalParts: 5,
        partFraction: 0,
        overallFraction: .39,
        methodChanged: true));
    expect(switched.isRetryingPart, isTrue);
    final next = retrying.withProgress(const ClipSegmentProgress(
        completedParts: 2, totalParts: 5, partFraction: 0, overallFraction: .4));
    expect(next.partAttempt, 1);
    expect(next.isRetryingPart, isFalse);
    // Saving the drafts is not a retry.
    final saving = retrying.withProgress(const ClipSegmentProgress(
        completedParts: 5,
        totalParts: 5,
        partFraction: 0,
        overallFraction: 1,
        partAttempt: 2));
    expect(saving.isRetryingPart, isFalse);
  });

  for (final (locale, attempt, anotherWay) in [
    (
      const Locale('th'),
      'กำลังลองตัดตอนนี้อีกแบบ (ครั้งที่ 2)',
      'กำลังลองอีกวิธี'
    ),
    (
      const Locale('en'),
      'Trying this part another way (attempt 2)',
      'Trying another way'
    ),
  ]) {
    testWidgets(
        '${locale.languageCode}: a part made again says why its percent '
        'started over', (tester) async {
      const retryKey = ValueKey('uploader-clip-split-progress-retry');
      final cutting = start.withProgress(const ClipSegmentProgress(
          completedParts: 1,
          totalParts: 5,
          partFraction: .99,
          overallFraction: .39));
      await _pump(tester, cutting, locale);
      expect(find.byKey(retryKey), findsNothing);

      await _pump(
          tester,
          cutting.withProgress(const ClipSegmentProgress(
              completedParts: 1,
              totalParts: 5,
              partFraction: 0,
              overallFraction: .39,
              partAttempt: 2)),
          locale);
      expect(
          find.textContaining(
              locale.languageCode == 'th' ? '2 จาก 5 · 0%' : '2 of 5 · 0%'),
          findsOneWidget);
      expect(find.text(attempt), findsOneWidget);
      final status = tester.getRect(
          find.byKey(const ValueKey('uploader-clip-split-progress-status')));
      expect(tester.getRect(find.byKey(retryKey)).top,
          greaterThanOrEqualTo(status.bottom));
      expect(_barValue(tester), closeTo(.39, 1e-9));

      await _pump(
          tester,
          cutting.withProgress(const ClipSegmentProgress(
              completedParts: 1,
              totalParts: 5,
              partFraction: 0,
              overallFraction: .39,
              methodChanged: true)),
          locale);
      expect(find.text(anotherWay), findsOneWidget);

      // The part is done: the line goes away.
      await _pump(
          tester,
          cutting.withProgress(const ClipSegmentProgress(
              completedParts: 2,
              totalParts: 5,
              partFraction: 0,
              overallFraction: .4)),
          locale);
      expect(find.byKey(retryKey), findsNothing);
    });
  }

  testWidgets('one draft uses the singular English wording', (tester) async {
    await _pump(
        tester,
        const ClipSplitProgressState(encodedParts: 0, draftCount: 1),
        const Locale('en'));
    expect(find.text('Saving 1 draft'), findsOneWidget);
  });
}
