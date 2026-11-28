import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_list.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_drafts_screen.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('drafts-grid-delete-capture');
const _owner = 'drafts-motion-owner';
final _now = DateTime.utc(2026, 11, 18, 10);

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

PublishDraft _draft(String id) => PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: _owner,
      submissionRequestId: 'submit_${List.filled(64, 'c').join()}',
      createdAt: _now,
      updatedAt: _now,
      videoPath: '/drafts/$id/video.mp4',
      videoName: '$id.mp4',
      videoSizeBytes: 10 * 1024 * 1024,
      videoWidth: 720,
      videoHeight: 1280,
      caption: '',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'TIKTOK'},
    );

class _Harness {
  _Harness(Iterable<String> ids)
      : entries = [for (final id in ids) ClipGroupDraftListEntry([_draft(id)])];

  List<ClipGroupDraftListEntry> entries;
  Set<String> failing = const {};

  Future<PublishDraftsDeleteResult?> delete(
      List<ClipGroupDraftListEntry> chosen) async {
    final removed = {
      for (final entry in chosen)
        if (!failing.contains(entry.primaryDraft.id)) entry.primaryDraft.id,
    };
    entries = entries
        .where((entry) => !removed.contains(entry.primaryDraft.id))
        .toList();
    return PublishDraftsDeleteResult(
        deleted: removed.length,
        failed: chosen.length - removed.length,
        entries: entries);
  }
}

Future<_Harness> _open(WidgetTester tester, Iterable<String> ids,
    {bool reducedMotion = false, bool dark = false}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previous = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
  addTearDown(() => AppTheme.applyThemeMode(previous));
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  final harness = _Harness(ids);
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: PublishDraftsScreen(
        entries: harness.entries,
        now: () => _now,
        onOpen: (_) {},
        onDelete: harness.delete,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return harness;
}

Finder _tile(String id) => find.byKey(ValueKey('publish-draft-$id'));

/// Selects [ids] and confirms the delete, stopping at the frame the result
/// arrives.
Future<void> _delete(WidgetTester tester, List<String> ids) async {
  await tester.tap(find.byKey(const ValueKey('publish-drafts-select')));
  await tester.pumpAndSettle();
  for (final id in ids) {
    await tester.tap(_tile(id));
    await tester.pump();
  }
  await tester.tap(find.byKey(const ValueKey('publish-drafts-delete-selected')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('publish-drafts-delete-confirm')));
  await tester.pump(); // dialog result
  await tester.pump(); // delete result
}

double _opacity(WidgetTester tester, String id) => tester
    .widget<PostDeeFade>(find
        .ancestor(of: _tile(id), matching: find.byType(PostDeeFade))
        .first)
    .opacity;

void main() {
  testWidgets('a deleted tile fades and shrinks, then the rest slide over',
      (tester) async {
    await _open(tester, ['a', 'b', 'c', 'd']);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'nothing plays on first build');
    final before = {
      for (final id in ['a', 'b', 'c', 'd']) id: tester.getTopLeft(_tile(id)),
    };

    await _delete(tester, ['b']);
    // The draft is already gone from the data and the selection ended.
    expect(find.byKey(const ValueKey('publish-drafts-delete-selected')),
        findsNothing);
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_tile('b'), findsOneWidget, reason: 'still fading in its cell');
    expect(_opacity(tester, 'b'), inExclusiveRange(0, 1));
    double paintedWidth(String id) =>
        tester.getTopRight(_tile(id)).dx - tester.getTopLeft(_tile(id)).dx;
    expect(paintedWidth('b'), lessThan(paintedWidth('a')),
        reason: 'it shrinks a little');
    expect(tester.getTopLeft(_tile('c')), before['c'],
        reason: 'the rest wait until it has left');
    // A remaining tile still takes taps while the other one leaves.
    expect(_tile('c').hitTestable(), findsOneWidget);
    expect(_tile('b').hitTestable(), findsNothing);

    await tester.pump(PostDeeMotion.stateChange ~/ 2 +
        const Duration(milliseconds: 1));
    await tester.pump();
    expect(_tile('b'), findsNothing);
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    final c = tester.getTopLeft(_tile('c'));
    expect(c.dx, lessThan(before['c']!.dx));
    expect(c.dx, greaterThan(before['b']!.dx), reason: 'sliding into place');

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_tile('c')), before['b']);
    expect(tester.getTopLeft(_tile('d')), before['c']);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a draft that failed to delete stays fully visible',
      (tester) async {
    final harness = await _open(tester, ['a', 'b', 'c']);
    harness.failing = {'c'};
    await _delete(tester, ['b', 'c']);
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_opacity(tester, 'c'), 1);
    expect(_opacity(tester, 'b'), lessThan(1));
    await tester.pumpAndSettle();
    expect(_tile('b'), findsNothing);
    expect(_tile('c'), findsOneWidget);
    expect(_opacity(tester, 'c'), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('deleting every draft shows the empty state after the fade',
      (tester) async {
    await _open(tester, ['a']);
    await _delete(tester, ['a']);
    await tester.pumpAndSettle();
    expect(_tile('a'), findsNothing);
    expect(find.byKey(const ValueKey('publish-drafts-empty')), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion removes the tile at once', (tester) async {
    await _open(tester, ['a', 'b', 'c'], reducedMotion: true);
    final b = tester.getTopLeft(_tile('b'));
    await _delete(tester, ['b']);
    expect(_tile('b'), findsNothing);
    expect(tester.getTopLeft(_tile('c')), b);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('capture deleting a draft (${dark ? 'dark' : 'light'})',
        (tester) async {
      await _fonts(tester);
      await _open(tester, ['a', 'b', 'c', 'd', 'e'], dark: dark);
      final name = dark ? 'b-dark' : 'b-light';
      await tester.tap(find.byKey(const ValueKey('publish-drafts-select')));
      await tester.pumpAndSettle();
      await tester.tap(_tile('b'));
      await tester.pumpAndSettle();
      await _capture(tester, '$name-1-before');
      await tester
          .tap(find.byKey(const ValueKey('publish-drafts-delete-selected')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey('publish-drafts-delete-confirm')));
      await tester.pump();
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, '$name-2-fading');
      await tester.pump(PostDeeMotion.stateChange ~/ 2 +
          const Duration(milliseconds: 1));
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, '$name-3-sliding');
      await tester.pumpAndSettle();
      await _capture(tester, '$name-4-settled');
    });
  }
}
