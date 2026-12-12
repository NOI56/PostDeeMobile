import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/android_clip_picker.dart';

import 'uploader_video_english_test.dart'
    show
        PreparingClipFake,
        VideoEnglishFixture,
        openVideoEnglishClipStep,
        scrollToVideoEnglishClipCard,
        tapVideoEnglishControl;

// Owner request 2026-12-10: a clip kept only online (Google Photos) takes a
// while to arrive because the phone downloads it first. The preparing card
// marks where the clip comes from and the bar says it is downloading, with
// the percentage, so the wait does not look like a hang.

const _sourceKey = ValueKey('uploader-clip-preparing-source');
const _noteKey = ValueKey('uploader-clip-preparing-note');
const _readySourceKey = ValueKey('uploader-video-preview-source');

Future<PreparingClipFake> _pickPreparing(
  WidgetTester tester, {
  required String locale,
  required PickedClipSource source,
  String name = 'คลิปออนไลน์.mp4',
}) async {
  final preparing = PreparingClipFake(name, source: source);
  final fixture = VideoEnglishFixture(locale: Locale(locale))
    ..pickClip = () async => preparing.clip;
  addTearDown(fixture.dispose);
  await fixture.mount(tester);
  await openVideoEnglishClipStep(tester);
  await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
  return preparing;
}

Future<void> _finish(WidgetTester tester, PreparingClipFake preparing) async {
  preparing.clip.cancel();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a Google Photos clip is marked and says it is downloading',
      (tester) async {
    final preparing = await _pickPreparing(tester,
        locale: 'th', source: PickedClipSource.googlePhotos);

    expect(find.byKey(const ValueKey('uploader-clip-preparing')),
        findsOneWidget);
    final badge = find.byKey(_sourceKey);
    expect(badge, findsOneWidget);
    expect(find.descendant(of: badge, matching: find.text('Google Photos')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_noteKey),
            matching: find.text('กำลังดาวน์โหลดคลิปจาก Google Photos...')),
        findsOneWidget);
    expect(find.text('กำลังดาวน์โหลดคลิปจาก Google Photos 0%'), findsOneWidget);
    expect(find.text('กำลังเตรียมคลิป...'), findsNothing);

    preparing.progress.value = 0.45;
    await tester.pump();
    expect(find.text('กำลังดาวน์โหลดคลิปจาก Google Photos 45%'),
        findsOneWidget);
    expect(find.text('45%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _finish(tester, preparing);
  });

  // Owner request 2026-12-13: on a real phone the photo picker downloads the
  // clip behind its own dialog first, so the preparing card showed the mark
  // for only a second or two. The ready card now keeps it.
  testWidgets('the mark stays on the card once the clip is in the app',
      (tester) async {
    final preparing = PreparingClipFake('คลิปออนไลน์.mp4',
        source: PickedClipSource.googlePhotos);
    final fixture = VideoEnglishFixture(locale: const Locale('th'))
      ..pickClip = () async => preparing.clip;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await openVideoEnglishClipStep(tester);
    await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
    expect(find.byKey(_sourceKey), findsOneWidget);

    preparing.ready.complete(fixture.makeVideo('คลิปออนไลน์.mp4'));
    await tester.pumpAndSettle();

    expect(find.byKey(_sourceKey), findsNothing);
    expect(find.byKey(_noteKey), findsNothing);
    expect(find.textContaining('ดาวน์โหลด'), findsNothing);
    final mark = find.byKey(_readySourceKey);
    expect(mark, findsOneWidget);
    expect(find.descendant(of: mark, matching: find.text('Google Photos')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-video-preview-open')),
            matching: mark),
        findsOneWidget);
    expect(find.text('เลือกคลิปแล้ว'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clip on the phone has no mark once it is in the app',
      (tester) async {
    final preparing = PreparingClipFake('คลิปในเครื่อง.mp4');
    final fixture = VideoEnglishFixture(locale: const Locale('th'))
      ..pickClip = () async => preparing.clip;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await openVideoEnglishClipStep(tester);
    await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');

    preparing.ready.complete(fixture.makeVideo('คลิปในเครื่อง.mp4'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('uploader-video-preview-open')),
        findsOneWidget);
    expect(find.byKey(_readySourceKey), findsNothing);
    expect(find.textContaining('Google Photos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing to a clip on the phone takes the mark away',
      (tester) async {
    final online = PreparingClipFake('คลิปออนไลน์.mp4',
        source: PickedClipSource.googlePhotos);
    final fixture = VideoEnglishFixture(locale: const Locale('th'))
      ..pickClip = () async => online.clip;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await openVideoEnglishClipStep(tester);
    await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
    online.ready.complete(fixture.makeVideo('คลิปออนไลน์.mp4'));
    await tester.pumpAndSettle();
    expect(find.byKey(_readySourceKey), findsOneWidget);

    final phone = PreparingClipFake('คลิปในเครื่อง.mp4');
    fixture.pickClip = () async => phone.clip;
    await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
    phone.ready.complete(fixture.makeVideo('คลิปในเครื่อง.mp4'));
    await tester.pumpAndSettle();
    await scrollToVideoEnglishClipCard(tester);

    expect(find.text('คลิปในเครื่อง.mp4'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-video-preview-open')),
        findsOneWidget);
    expect(find.byKey(_readySourceKey), findsNothing);
    expect(find.textContaining('Google Photos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, label) in [
    ('en', 'Online clip'),
    ('ja', 'Google フォト'),
  ]) {
    testWidgets('the ready card names where the clip came from in $locale',
        (tester) async {
      final preparing = PreparingClipFake('clip.mp4',
          source: locale == 'en'
              ? PickedClipSource.online
              : PickedClipSource.googlePhotos);
      final fixture = VideoEnglishFixture(locale: Locale(locale))
        ..pickClip = () async => preparing.clip;
      addTearDown(fixture.dispose);
      await fixture.mount(tester);
      await openVideoEnglishClipStep(tester);
      await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
      preparing.ready.complete(fixture.makeVideo('clip.mp4'));
      await tester.pumpAndSettle();

      expect(
          find.descendant(
              of: find.byKey(_readySourceKey), matching: find.text(label)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without a known size the bar still says it is downloading',
      (tester) async {
    final preparing = await _pickPreparing(tester,
        locale: 'th', source: PickedClipSource.googlePhotos);

    preparing.progress.value = null;
    await tester.pump();
    expect(find.text('กำลังดาวน์โหลดคลิปจาก Google Photos...'),
        findsNWidgets(2));
    await _finish(tester, preparing);
  });

  testWidgets('a clip on the phone keeps the plain preparing state',
      (tester) async {
    final preparing = await _pickPreparing(tester,
        locale: 'th', source: PickedClipSource.phone);

    expect(find.byKey(const ValueKey('uploader-clip-preparing')),
        findsOneWidget);
    expect(find.byKey(_sourceKey), findsNothing);
    expect(find.byKey(_noteKey), findsNothing);
    expect(find.text('กำลังเตรียมคลิป...'), findsOneWidget);
    expect(find.textContaining('ดาวน์โหลด'), findsNothing);
    await _finish(tester, preparing);
  });

  testWidgets('another online storage is not called Google Photos',
      (tester) async {
    final preparing = await _pickPreparing(tester,
        locale: 'th', source: PickedClipSource.online);

    expect(
        find.descendant(
            of: find.byKey(_sourceKey), matching: find.text('คลิปออนไลน์')),
        findsOneWidget);
    expect(find.text('กำลังดาวน์โหลดคลิปจากที่เก็บออนไลน์ 0%'),
        findsOneWidget);
    expect(find.textContaining('Google Photos'), findsNothing);
    await _finish(tester, preparing);
  });

  for (final (locale, badge, bar) in [
    ('en', 'Google Photos', 'Downloading the clip from Google Photos 45%'),
    ('ja', 'Google フォト', 'Google フォトからクリップをダウンロード中 45%'),
    ('es', 'Google Fotos', 'Descargando el clip de Google Fotos 45%'),
  ]) {
    testWidgets('Google Photos download reads in $locale', (tester) async {
      final preparing = await _pickPreparing(tester,
          locale: locale,
          source: PickedClipSource.googlePhotos,
          name: 'clip.mp4');

      preparing.progress.value = 0.45;
      await tester.pump();
      expect(
          find.descendant(of: find.byKey(_sourceKey), matching: find.text(badge)),
          findsOneWidget);
      expect(find.text(bar), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _finish(tester, preparing);
    });
  }
}
