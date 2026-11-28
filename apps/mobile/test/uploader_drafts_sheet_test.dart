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

import 'support/drafts_grid_test_actions.dart';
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

Future<void> _openGrid(WidgetTester tester) async {
  await tapVideoEnglishControl(tester, 'uploader-open-drafts');
  expect(find.byKey(draftsGridScreenKey), findsOneWidget);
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
        'drafts grid opens as a full screen with a header '
        '(${locale.languageCode})', (tester) async {
      final fixture = VideoEnglishFixture(locale: locale);
      addTearDown(fixture.dispose);
      await _mount(tester, fixture);
      await _openGrid(tester);

      // A full-screen page replaces the old bottom sheet.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(draftsGridScrollKey), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('publish-drafts-storage')))
              .data,
          subtitle);
      expect(find.byKey(const ValueKey('publish-drafts-empty')),
          findsOneWidget);
      expect(find.byTooltip(close), findsOneWidget);

      await tester.tap(find.byTooltip(close));
      await tester.pumpAndSettle();
      expect(find.byKey(draftsGridScreenKey), findsNothing);
      expect(find.byKey(const ValueKey('uploader-open-drafts')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'storage disclosure stays collapsed until its toggle is tapped '
        '(${locale.languageCode})', (tester) async {
      final semantics = tester.ensureSemantics();
      final fixture = VideoEnglishFixture(locale: locale);
      addTearDown(fixture.dispose);
      await _mount(tester, fixture);
      await _openGrid(tester);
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

  testWidgets('tiles with and without a cover share the same 9:16 tile',
      (tester) async {
    final fixture = VideoEnglishFixture();
    final coveredVideo = fixture.makeVideo('covered.mp4');
    final covered =
        _draft(coveredVideo, id: 'covered', cover: _cover(coveredVideo));
    final plain = _draft(fixture.makeVideo('plain.mp4'), id: 'plain');
    fixture.store.drafts.addAll({covered.id: covered, plain.id: plain});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openGrid(tester);

    expect(find.byKey(const ValueKey('publish-draft-cover-covered')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('publish-draft-cover-plain')), findsNothing);
    final sizes = [
      for (final id in ['covered', 'plain'])
        tester.getSize(find.byKey(ValueKey('publish-draft-tile-$id')))
    ];
    for (final size in sizes) {
      expect(size, sizes.first);
      expect(size.width / size.height, closeTo(9 / 16, 0.01));
    }
    // Both sit side by side in the same grid row.
    expect(tester.getTopLeft(draftGridTile('covered')).dy,
        tester.getTopLeft(draftGridTile('plain')).dy);
    // The coverless tile is a quiet filled tile with the muted type icon.
    final placeholder = find.descendant(
        of: find.byKey(const ValueKey('publish-draft-tile-plain')),
        matching: find.byType(ColoredBox));
    expect(tester.widget<ColoredBox>(placeholder.first).color,
        AppTheme.glassDeep);
    final typeIcon = tester.widget<Icon>(find.descendant(
        of: find.byKey(const ValueKey('publish-draft-tile-plain')),
        matching: find.byType(Icon)));
    expect(typeIcon.color, AppTheme.textMuted);

    // Deleting goes through Select instead of a button on every tile.
    expect(find.byKey(const ValueKey('publish-draft-delete-plain')),
        findsNothing);
    final select = find.byKey(draftsGridSelectKey);
    expect(tester.getSize(select).width,
        greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(tester.getSize(select).height,
        greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(find.descendant(of: select, matching: find.text('Select')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting and opening a tile still work from the new grid',
      (tester) async {
    final fixture = VideoEnglishFixture();
    final removed =
        _draft(fixture.makeVideo('removed.mp4'), id: 'removed', caption: 'ลบ');
    final kept =
        _draft(fixture.makeVideo('kept.mp4'), id: 'kept', caption: 'เปิดต่อ');
    fixture.store.drafts.addAll({removed.id: removed, kept.id: kept});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openGrid(tester);

    await deleteDraftsFromGrid(tester, ['removed']);
    expect(fixture.store.deletes, 1);
    expect(fixture.store.drafts.keys, ['kept']);
    expect(draftGridTile('removed'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(draftsGridDeleteResultKey),
            matching: find.text('Draft deleted')),
        findsOneWidget);

    await tapVideoEnglishControl(tester, 'publish-draft-kept');
    expect(find.byKey(draftsGridScreenKey), findsNothing);
    expect(find.text('Draft opened'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deleted draft tile fades out of the grid', (tester) async {
    // Motion stays on: the deleted tile fades in its cell without taking
    // taps, then leaves the grid; the delete itself is not delayed.
    final fixture = VideoEnglishFixture(reduceMotion: false);
    final removed =
        _draft(fixture.makeVideo('removed.mp4'), id: 'removed', caption: 'ลบ');
    final kept =
        _draft(fixture.makeVideo('kept.mp4'), id: 'kept', caption: 'เปิดต่อ');
    fixture.store.drafts.addAll({removed.id: removed, kept.id: kept});
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await _openGrid(tester);

    await selectDraftsInGrid(tester, ['removed']);
    await tester.tap(find.byKey(draftsGridDeleteSelectedKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(draftsGridDeleteConfirmKey));
    for (var i = 0; i < 10 && fixture.store.deletes == 0; i++) {
      await tester.pump();
    }
    expect(fixture.store.deletes, 1,
        reason: 'The draft is deleted when confirmed.');
    await tester.pump();
    await tester.pump();
    expect(draftGridTile('removed').hitTestable(), findsNothing,
        reason: 'A leaving tile takes no taps.');
    expect(find.byType(PostDeeRowPresence), findsNothing);
    expect(draftGridTile('kept'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-draft-removed'),
        skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('publish-draft-tile-removed'),
        skipOffstage: false), findsNothing);
    expect(draftGridTile('kept'), findsOneWidget);
    expect(fixture.store.drafts.keys, ['kept']);
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    testWidgets(
        'drafts grid fits 320dp at text scale 2.0 (${locale.languageCode})',
        (tester) async {
      final fixture = VideoEnglishFixture(locale: locale, scale: 2);
      final saved = _draft(fixture.makeVideo('สินค้า.mp4'),
          id: 'scaled', caption: 'ร้าน');
      fixture.store.drafts[saved.id] = saved;
      addTearDown(fixture.dispose);
      await _mount(tester, fixture, size: const Size(320, 740));
      await _openGrid(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(draftsGridScrollKey), findsOneWidget);
      // The app bar keeps the title to one line, so at 2x in the square
      // test font it ends in an ellipsis; it must stay on screen.
      final title = find.text(locale.languageCode == 'th'
          ? 'ฉบับร่างในเครื่อง'
          : 'Drafts on this device');
      expect(title.hitTestable(), findsOneWidget);
      final header = find.byKey(const ValueKey('publish-drafts-storage'));
      expectVideoEnglishReadable(tester, header);
      expect(header.hitTestable(), findsOneWidget);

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
      // Deleting needs Select, the tile, then Delete and its confirmation;
      // each must be reachable at this size.
      await selectDraftsInGrid(tester, ['scaled']);
      expect(find.byKey(const ValueKey('publish-draft-check-scaled')),
          findsOneWidget);
      final delete = find.byKey(draftsGridDeleteSelectedKey);
      expect(delete.hitTestable(), findsOneWidget);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.byKey(draftsGridDeleteConfirmKey).hitTestable(),
          findsOneWidget);
      expect(find.byKey(draftsGridDeleteCancelKey).hitTestable(),
          findsOneWidget);
      await tester.tap(find.byKey(draftsGridDeleteCancelKey));
      await tester.pumpAndSettle();
      expect(fixture.store.deletes, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
