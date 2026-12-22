import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_list.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_drafts_screen.dart';

const _owner = 'drafts-grid-owner';
final _now = DateTime.utc(2026, 11, 18, 10);

PublishDraft _draft(String id,
        {String caption = '',
        int sizeBytes = 100 * 1024 * 1024,
        DateTime? savedAt,
        String? groupId,
        bool isSource = false}) =>
    PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: _owner,
      submissionRequestId: 'submit_${List.filled(64, 'c').join()}',
      createdAt: savedAt ?? _now,
      updatedAt: savedAt ?? _now,
      videoPath: '/drafts/$id/video.mp4',
      videoName: '$id.mp4',
      videoSizeBytes: sizeBytes,
      videoWidth: 720,
      videoHeight: 1280,
      caption: caption,
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'TIKTOK'},
      clipGroupId: groupId,
      isClipGroupSource: isSource,
    );

ClipGroupDraftListEntry _entry(PublishDraft draft) =>
    ClipGroupDraftListEntry([draft]);

class _Harness {
  _Harness(this.entries);

  List<ClipGroupDraftListEntry> entries;
  final opened = <String>[];
  final deleteCalls = <List<String>>[];
  int failNext = 0;
  bool cancelDelete = false;
  Object? deleteError;

  Future<PublishDraftsDeleteResult?> delete(
      List<ClipGroupDraftListEntry> chosen) async {
    deleteCalls.add([for (final entry in chosen) entry.primaryDraft.id]);
    if (cancelDelete) return null;
    if (deleteError case final error?) throw error;
    final failing = failNext;
    failNext = 0;
    final removed = chosen.skip(failing).map((e) => e.primaryDraft.id).toSet();
    entries = entries
        .where((entry) => !removed.contains(entry.primaryDraft.id))
        .toList();
    return PublishDraftsDeleteResult(
        deleted: removed.length, failed: failing, entries: entries);
  }

  Widget app({Locale locale = const Locale('th'), double textScale = 1}) =>
      MaterialApp(
        theme: AppTheme.light,
        locale: locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open-grid'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PublishDraftsScreen(
                          entries: entries,
                          now: () => _now,
                          onOpen: (entry) =>
                              opened.add(entry.primaryDraft.id),
                          onDelete: delete,
                        ))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
}

Future<void> _open(WidgetTester tester, _Harness harness,
    {Locale locale = const Locale('th'),
    double textScale = 1,
    Size size = const Size(393, 873)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(harness.app(locale: locale, textScale: textScale));
  await tester.tap(find.byKey(const ValueKey('open-grid')));
  await tester.pumpAndSettle();
}

Finder _tile(String id) => find.byKey(ValueKey('publish-draft-$id'));
Finder _check(String id) => find.byKey(ValueKey('publish-draft-check-$id'));
const _select = ValueKey('publish-drafts-select');
const _selectAll = ValueKey('publish-drafts-select-all');
const _deleteSelected = ValueKey('publish-drafts-delete-selected');
const _confirm = ValueKey('publish-drafts-delete-confirm');
const _cancel = ValueKey('publish-drafts-delete-cancel');

void main() {
  late _Harness harness;

  setUp(() {
    harness = _Harness([
      _entry(_draft('a', caption: 'ลดราคา 50% วันนี้')),
      _entry(_draft('b')),
      _entry(_draft('c', savedAt: _now.subtract(const Duration(days: 1)))),
      _entry(_draft('d')),
    ]);
  });

  testWidgets('drafts show as a 3-column grid of equal 9:16 tiles',
      (tester) async {
    await _open(tester, harness);
    expect(find.text('ฉบับร่างในเครื่อง'), findsOneWidget);
    final sizes = [
      for (final id in ['a', 'b', 'c', 'd']) tester.getSize(_tile(id))
    ];
    for (final size in sizes) {
      expect(size, sizes.first);
      expect(size.width / size.height, closeTo(9 / 16, 0.01));
    }
    expect(tester.getTopLeft(_tile('a')).dy, tester.getTopLeft(_tile('c')).dy);
    expect(tester.getTopLeft(_tile('d')).dy,
        greaterThan(tester.getTopLeft(_tile('a')).dy));
    // Never deleted automatically: no "7 วัน" countdown, only the save time.
    expect(find.textContaining(RegExp(r'^\d+ วัน$')), findsNothing);
    expect(find.textContaining('วันนี้'), findsWidgets);
    expect(find.byKey(const ValueKey('publish-drafts-storage')), findsOneWidget);
    expect(find.textContaining('ใช้พื้นที่ประมาณ 400 MB'), findsOneWidget);
    expect(_check('a'), findsNothing);
    expect(find.byKey(_deleteSelected), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a draft closes the grid and opens it', (tester) async {
    await _open(tester, harness);
    await tester.tap(_tile('c'));
    await tester.pumpAndSettle();
    expect(harness.opened, ['c']);
    expect(find.byKey(const ValueKey('publish-drafts-screen')), findsNothing);
  });

  testWidgets('select, then one confirmation deletes every chosen draft',
      (tester) async {
    await _open(tester, harness);
    await tester.tap(find.byKey(_select));
    await tester.pumpAndSettle();
    expect(find.text('เลือกฉบับร่าง'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byKey(_deleteSelected)).onPressed,
        isNull);

    await tester.tap(_tile('a'));
    await tester.tap(_tile('c'));
    await tester.pumpAndSettle();
    expect(harness.opened, isEmpty, reason: 'taps select while selecting');
    expect(find.text('เลือกแล้ว 2'), findsOneWidget);
    expect(find.text('ลบ (2)'), findsOneWidget);

    await tester.tap(find.byKey(_deleteSelected));
    await tester.pumpAndSettle();
    expect(find.text('ลบ 2 ฉบับร่าง?'), findsOneWidget);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();

    expect(harness.deleteCalls, [
      ['a', 'c']
    ]);
    expect(_tile('a'), findsNothing);
    expect(_tile('c'), findsNothing);
    expect(_tile('b'), findsOneWidget);
    expect(find.text('ลบแล้ว 2 ฉบับร่าง'), findsOneWidget);
    expect(find.byKey(_deleteSelected), findsNothing,
        reason: 'selection ends after a full delete');
  });

  testWidgets('Cancel in the confirmation deletes nothing', (tester) async {
    await _open(tester, harness);
    await tester.longPress(_tile('b'));
    await tester.pumpAndSettle();
    expect(find.text('เลือกแล้ว 1'), findsOneWidget);
    await tester.tap(find.byKey(_deleteSelected));
    await tester.pumpAndSettle();
    expect(find.text('ลบฉบับร่างนี้?'), findsOneWidget);
    await tester.tap(find.byKey(_cancel));
    await tester.pumpAndSettle();
    expect(harness.deleteCalls, isEmpty);
    expect(_tile('b'), findsOneWidget);
    expect(find.text('เลือกแล้ว 1'), findsOneWidget);
  });

  testWidgets('select all and select none, and back leaves selection first',
      (tester) async {
    await _open(tester, harness);
    await tester.tap(find.byKey(_select));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_selectAll));
    await tester.pumpAndSettle();
    expect(find.text('ลบ (4)'), findsOneWidget);
    expect(find.text('เลิกเลือกทั้งหมด'), findsOneWidget);
    await tester.tap(find.byKey(_selectAll));
    await tester.pumpAndSettle();
    expect(find.text('ลบ (0)'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-drafts-screen')), findsOneWidget,
        reason: 'back ends selection instead of closing');
    expect(find.byKey(_deleteSelected), findsNothing);
    await tester.tap(find.byKey(const ValueKey('publish-drafts-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-drafts-screen')), findsNothing);
  });

  testWidgets('a partial failure says how many were deleted and keeps the rest',
      (tester) async {
    await _open(tester, harness);
    await tester.tap(find.byKey(_select));
    await tester.pumpAndSettle();
    await tester.tap(_tile('a'));
    await tester.tap(_tile('b'));
    await tester.tap(_tile('d'));
    await tester.pumpAndSettle();
    harness.failNext = 1;
    await tester.tap(find.byKey(_deleteSelected));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.text('ลบได้ 2 จาก 3 ฉบับร่าง ลองลบที่เหลืออีกครั้ง'),
        findsOneWidget);
    expect(_tile('a'), findsOneWidget, reason: 'the failed draft stays');
    expect(find.text('เลือกแล้ว 1'), findsOneWidget,
        reason: 'the failed draft stays selected for a retry');
  });

  testWidgets('a cancelled delete keeps every draft and the selection',
      (tester) async {
    harness.cancelDelete = true;
    await _open(tester, harness);
    await tester.longPress(_tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_deleteSelected));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(harness.deleteCalls, [
      ['a']
    ]);
    expect(_tile('a'), findsOneWidget);
    expect(find.text('เลือกแล้ว 1'), findsOneWidget);
  });

  testWidgets('a delete that breaks says so and can be tried again',
      (tester) async {
    harness.deleteError = StateError('private detail');
    await _open(tester, harness);
    await tester.longPress(_tile('a'));
    await tester.pumpAndSettle();
    Future<void> delete() async {
      await tester.tap(find.byKey(_deleteSelected));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_confirm));
      await tester.pumpAndSettle();
    }

    await delete();
    expect(find.text('ลบฉบับร่างไม่สำเร็จ'), findsOneWidget);
    expect(find.textContaining('private detail'), findsNothing);
    expect(_tile('a'), findsOneWidget);
    expect(tester.takeException(), isNull);

    harness.deleteError = null;
    await delete();
    expect(find.text('ลบฉบับร่างแล้ว'), findsOneWidget);
    expect(_tile('a'), findsNothing);
  });

  testWidgets('a clip set is one tile with a clip count and a whole-set warning',
      (tester) async {
    harness = _Harness([
      ClipGroupDraftListEntry([
        _draft('source', groupId: 'g1', isSource: true),
        _draft('part1', groupId: 'g1'),
        _draft('part2', groupId: 'g1'),
      ]),
      _entry(_draft('single')),
    ]);
    await _open(tester, harness);
    expect(find.byKey(const ValueKey('publish-draft-group-source')),
        findsOneWidget);
    await tester.longPress(_tile('source'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_deleteSelected));
    await tester.pumpAndSettle();
    expect(find.textContaining('ชุดคลิปจะถูกลบทั้งชุด'), findsOneWidget);
  });

  testWidgets('empty drafts show a friendly empty state without Select',
      (tester) async {
    harness = _Harness([]);
    await _open(tester, harness);
    expect(find.byKey(const ValueKey('publish-drafts-empty')), findsOneWidget);
    expect(find.text('ยังไม่มีฉบับร่าง'), findsOneWidget);
    expect(find.byKey(_select), findsNothing);
  });

  for (final locale in const [Locale('en'), Locale('vi'), Locale('tl')]) {
    testWidgets('selection copy is translated (${locale.languageCode})',
        (tester) async {
      await _open(tester, harness, locale: locale);
      await tester.tap(find.byKey(_select));
      await tester.pumpAndSettle();
      await tester.tap(_tile('a'));
      await tester.tap(_tile('b'));
      await tester.pumpAndSettle();
      final delete = switch (locale.languageCode) {
        'en' => 'Delete (2)',
        'vi' => 'Xóa (2)',
        _ => 'Burahin (2)',
      };
      expect(find.text(delete), findsOneWidget);
      await tester.tap(find.byKey(_deleteSelected));
      await tester.pumpAndSettle();
      final title = switch (locale.languageCode) {
        'en' => 'Delete 2 drafts?',
        'vi' => 'Xóa 2 bản nháp?',
        _ => 'Burahin ang 2 draft?',
      };
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('fits a 320 px phone with 2x text (dark=$dark)',
        (tester) async {
      AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
      addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
      await _open(tester, harness,
          textScale: 2, size: const Size(320, 640));
      await tester.tap(find.byKey(_select));
      await tester.pumpAndSettle();
      await tester.tap(_tile('a'));
      await tester.pumpAndSettle();
      expect(find.byKey(_deleteSelected).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(_deleteSelected));
      await tester.pumpAndSettle();
      expect(find.byKey(_confirm).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
