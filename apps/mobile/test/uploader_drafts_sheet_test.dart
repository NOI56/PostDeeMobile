import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_video_english_test.dart';

PublishDraft _draft(PickedVideoFile video,
        {required String id, String caption = '', PublishDraftCover? cover}) =>
    PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: videoEnglishOwner,
      submissionRequestId: 'submit_${List.filled(64, 'b').join()}',
      createdAt: DateTime.utc(2026, 10, 29),
      updatedAt: DateTime.utc(2026, 10, 29),
      videoPath: video.path,
      videoName: video.name,
      videoSizeBytes: video.sizeBytes,
      videoWidth: video.width,
      videoHeight: video.height,
      caption: caption,
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {},
      cover: cover,
    );

PublishDraftCover _cover(PickedVideoFile video) {
  final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/Zb8AAAAASUVORK5CYII=');
  final file = File(
      '${File(video.path).parent.path}${Platform.pathSeparator}cover.png')
    ..writeAsBytesSync(bytes);
  addTearDown(() {
    if (file.existsSync()) file.deleteSync();
  });
  return PublishDraftCover(
      imagePath: file.path,
      sizeBytes: bytes.length,
      design: const CoverDesign(),
      sourceKind: CoverSourceKind.videoFrame);
}

const _toggle = ValueKey('uploader-drafts-storage-toggle');
const _details = ValueKey('uploader-drafts-storage-details');

const _storageThai = [
  'ยังไม่อัปโหลด ไม่ส่งไปแพลตฟอร์ม และไม่ใช้โควตา',
  'แอปคัดลอกวิดีโอและหน้าปกไว้ในพื้นที่แอปของเครื่องนี้ '
      'ร่างไม่ซิงก์ข้ามอุปกรณ์ และอาจรวมอยู่ในข้อมูลสำรองของระบบ',
];
const _storageEnglish = [
  'Not uploaded, not sent to platforms, and no quota used.',
  'The app copies your video and cover into app storage on this device. '
      'Drafts do not sync across devices and may be included in system backups.',
];

Future<void> _mount(WidgetTester tester, VideoEnglishFixture fixture,
    {Size size = const Size(430, 900)}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
}

Future<void> _openSheet(WidgetTester tester) async {
  await tapVideoEnglishControl(tester, 'uploader-open-drafts');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  for (final (locale, title, subtitle, close) in const [
    (
      Locale('th'),
      'ฉบับร่างในเครื่อง',
      'เก็บในเครื่องนี้เท่านั้น ยังไม่อัปโหลดและไม่ใช้เครดิต',
      'ปิด'
    ),
    (
      Locale('en'),
      'Drafts on this device',
      'Kept on this device only. Not uploaded, and no credits used.',
      'Close'
    ),
  ]) {
    testWidgets(
        'drafts sheet opens on the standard sheet with a header '
        '(${locale.languageCode})', (tester) async {
      final fixture = VideoEnglishFixture(locale: locale);
      addTearDown(fixture.dispose);
      await _mount(tester, fixture);
      await _openSheet(tester);

      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.showDragHandle, isTrue);
      expect(sheet.backgroundColor, AppTheme.glass);
      expect(find.text(title), findsOneWidget);
      expect(find.text(subtitle), findsOneWidget);
      expect(find.byTooltip(close), findsOneWidget);

      await tester.tap(find.byTooltip(close));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'storage disclosure stays collapsed until its toggle is tapped '
        '(${locale.languageCode})', (tester) async {
      final semantics = tester.ensureSemantics();
      final fixture = VideoEnglishFixture(locale: locale);
      addTearDown(fixture.dispose);
      await _mount(tester, fixture);
      await _openSheet(tester);
      final paragraphs =
          locale.languageCode == 'th' ? _storageThai : _storageEnglish;

      expect(find.byKey(_details), findsNothing);
      for (final text in paragraphs) {
        expect(find.text(text), findsNothing);
      }
      expect(
          find.text(locale.languageCode == 'th'
              ? 'ฉบับร่างเก็บอย่างไร'
              : 'How drafts are stored'),
          findsOneWidget);
      expect(tester.getSize(find.byKey(_toggle)).height,
          greaterThanOrEqualTo(kMinInteractiveDimension));
      expect(
          tester.getSemantics(find.byKey(_toggle)),
          isSemantics(
              isButton: true,
              hasExpandedState: true,
              isExpanded: false,
              hasTapAction: true,
              label: locale.languageCode == 'th'
                  ? 'ฉบับร่างเก็บอย่างไร'
                  : 'How drafts are stored'));

      await tester.tap(find.byKey(_toggle));
      await tester.pumpAndSettle();
      expect(find.byKey(_details), findsOneWidget);
      for (final text in paragraphs) {
        expect(
            find.descendant(
                of: find.byKey(_details), matching: find.text(text)),
            findsOneWidget);
      }
      expect(tester.getSemantics(find.byKey(_toggle)),
          isSemantics(hasExpandedState: true, isExpanded: true));

      await tester.tap(find.byKey(_toggle));
      await tester.pumpAndSettle();
      expect(find.byKey(_details), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('rows with and without a cover share the same 40x56 tile',
      (tester) async {
    final fixture = VideoEnglishFixture();
    final coveredVideo = fixture.makeVideo('covered.mp4');
    final covered =
        _draft(coveredVideo, id: 'covered', cover: _cover(coveredVideo));
    final plain = _draft(fixture.makeVideo('plain.mp4'), id: 'plain');
    fixture.store.drafts.addAll({covered.id: covered, plain.id: plain});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openSheet(tester);

    expect(find.byKey(const ValueKey('publish-draft-cover-covered')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('publish-draft-cover-plain')), findsNothing);
    for (final id in ['covered', 'plain']) {
      expect(tester.getSize(find.byKey(ValueKey('publish-draft-tile-$id'))),
          const Size(40, 56),
          reason: id);
    }
    // The coverless tile is a quiet filled tile with the muted type icon.
    final placeholder = find.descendant(
        of: find.byKey(const ValueKey('publish-draft-tile-plain')),
        matching: find.byType(DecoratedBox));
    final decoration = tester.widget<DecoratedBox>(placeholder.first).decoration
        as BoxDecoration;
    expect(decoration.color, AppTheme.glassDeep);
    expect(decoration.borderRadius,
        BorderRadius.circular(AppTheme.radiusSm));
    final typeIcon = tester.widget<Icon>(find.descendant(
        of: find.byKey(const ValueKey('publish-draft-tile-plain')),
        matching: find.byType(Icon)));
    expect(typeIcon.color, AppTheme.textMuted);

    final deleteButton = find.byKey(const ValueKey('publish-draft-delete-plain'));
    expect(tester.getSize(deleteButton).width,
        greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(tester.getSize(deleteButton).height,
        greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(tester.widget<IconButton>(deleteButton).tooltip, 'Delete draft');
    final deleteIcon = tester.widget<Icon>(
        find.descendant(of: deleteButton, matching: find.byType(Icon)));
    expect(deleteIcon.color, AppTheme.textSecondary);

    final separators = tester.widgetList<Divider>(find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(Divider)));
    expect(separators, isNotEmpty);
    for (final divider in separators) {
      expect(divider.color, AppTheme.borderSoft);
      expect(divider.height, 1);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting and opening a row still work from the new sheet',
      (tester) async {
    final fixture = VideoEnglishFixture();
    final removed =
        _draft(fixture.makeVideo('removed.mp4'), id: 'removed', caption: 'ลบ');
    final kept =
        _draft(fixture.makeVideo('kept.mp4'), id: 'kept', caption: 'เปิดต่อ');
    fixture.store.drafts.addAll({removed.id: removed, kept.id: kept});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openSheet(tester);

    await tapVideoEnglishControl(tester, 'publish-draft-delete-removed');
    await tapVideoEnglishControl(tester, 'publish-draft-delete-confirm');
    expect(fixture.store.deletes, 1);
    expect(fixture.store.drafts.keys, ['kept']);
    expect(find.byKey(const ValueKey('publish-draft-removed')), findsNothing);

    await tapVideoEnglishControl(tester, 'publish-draft-kept');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Draft opened'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deleted draft row collapses and fades before it leaves',
      (tester) async {
    final fixture = VideoEnglishFixture(reduceMotion: false);
    final removed =
        _draft(fixture.makeVideo('removed.mp4'), id: 'removed', caption: 'ลบ');
    final kept =
        _draft(fixture.makeVideo('kept.mp4'), id: 'kept', caption: 'เปิดต่อ');
    fixture.store.drafts.addAll({removed.id: removed, kept.id: kept});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openSheet(tester);
    const row = ValueKey('publish-draft-removed');
    final fullHeight = tester.getSize(find.byKey(row)).height;

    await tapVideoEnglishControl(tester, 'publish-draft-delete-removed');
    await tester.tap(find.byKey(const ValueKey('publish-draft-delete-confirm')));
    var collapsing = false;
    for (var i = 0; i < 30 && !collapsing; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final rows = find.byKey(row, skipOffstage: false);
      if (fixture.store.deletes == 1 && rows.evaluate().isNotEmpty) {
        final height = tester
            .getSize(find.ancestor(
                of: rows, matching: find.byType(PostDeeRowPresence)))
            .height;
        collapsing = height > 0 && height < fullHeight;
      }
    }
    expect(fixture.store.deletes, 1,
        reason: 'The draft is deleted when confirmed, not after the motion.');
    expect(collapsing, isTrue);
    expect(
        tester
            .widget<IgnorePointer>(find
                .ancestor(
                    of: find.byKey(row, skipOffstage: false),
                    matching: find.byType(IgnorePointer))
                .first)
            .ignoring,
        isTrue,
        reason: 'A leaving row takes no taps.');
    await tester.pumpAndSettle();
    expect(find.byKey(row, skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('publish-draft-kept')), findsOneWidget);
    expect(fixture.store.drafts.keys, ['kept']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with reduced motion a deleted draft row goes at once',
      (tester) async {
    final fixture = VideoEnglishFixture();
    final removed =
        _draft(fixture.makeVideo('removed.mp4'), id: 'removed', caption: 'ลบ');
    final kept =
        _draft(fixture.makeVideo('kept.mp4'), id: 'kept', caption: 'เปิดต่อ');
    fixture.store.drafts.addAll({removed.id: removed, kept.id: kept});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openSheet(tester);
    await tapVideoEnglishControl(tester, 'publish-draft-delete-removed');
    await tester.tap(find.byKey(const ValueKey('publish-draft-delete-confirm')));
    for (var i = 0; i < 10 && fixture.store.deletes == 0; i++) {
      await tester.pump();
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('publish-draft-removed'),
        skipOffstage: false), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    testWidgets(
        'drafts sheet fits 320dp at text scale 2.0 (${locale.languageCode})',
        (tester) async {
      final fixture = VideoEnglishFixture(locale: locale, scale: 2);
      final saved = _draft(fixture.makeVideo('สินค้า.mp4'),
          id: 'scaled', caption: 'ร้าน');
      fixture.store.drafts[saved.id] = saved;
      addTearDown(fixture.dispose);
      await _mount(tester, fixture, size: const Size(320, 740));
      await _openSheet(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('uploader-drafts-scroll')),
          findsOneWidget);
      // The shared PostDeeSheetHeader clamps the title and subtitle to two
      // lines each, so at 2x in the square test font they end in an
      // ellipsis; the full text stays in the semantics label.
      final title = find.text(locale.languageCode == 'th'
          ? 'ฉบับร่างในเครื่อง'
          : 'Drafts on this device');
      expect(title.hitTestable(), findsOneWidget);

      await tester.ensureVisible(find.byKey(_toggle));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_toggle));
      await tester.pumpAndSettle();
      for (final text
          in locale.languageCode == 'th' ? _storageThai : _storageEnglish) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        expectVideoEnglishReadable(tester, find.text(text));
        expect(find.text(text).hitTestable(), findsOneWidget);
      }
      final delete = find.byKey(const ValueKey('publish-draft-delete-scaled'));
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      expect(delete.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
