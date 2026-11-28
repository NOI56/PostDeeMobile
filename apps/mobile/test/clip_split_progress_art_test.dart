import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/clip_split_progress.dart';
import 'package:postdee_mobile/features/uploader/clip_split_progress_art.dart';

ClipSplitProgressState _state(int parts,
        {int completed = 0, double fraction = 0, bool cancelled = false}) =>
    ClipSplitProgressState(
      encodedParts: parts,
      draftCount: parts + 1,
      completedParts: completed,
      partFraction: fraction,
      overallFraction: parts == 0 ? 1 : (completed + fraction) / parts,
      cancelled: cancelled,
    );

Widget _app(Widget child, {bool reduceMotion = false}) => MaterialApp(
      locale: const Locale('en'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Center(child: SizedBox(width: 232, child: child)),
          ),
        ),
      ),
    );

Future<void> _pumpArt(WidgetTester tester, ClipSplitProgressState state,
        {bool reduceMotion = false}) =>
    tester.pumpWidget(_app(ClipSplitProgressArt(state: state),
        reduceMotion: reduceMotion));

Finder _piece(int index) => find.byKey(ClipSplitProgressArt.pieceKey(index));

double _fill(WidgetTester tester, int index) =>
    tester.widget<ClipSplitArtPiece>(_piece(index)).fill;

/// The fill is the reported position minus the piece index, so allow for
/// floating-point rounding only.
Matcher _near(double value) => closeTo(value, 1e-12);

/// The first [MaterialApp] frame schedules one more frame of its own; pump
/// it so a later check sees only what the art schedules.
Future<void> _settleFirstFrame(WidgetTester tester) => tester.pump();

/// Played share of the long clip's scrubber, read from the widget and from
/// the solid part's laid-out width, which must agree.
double _played(WidgetTester tester) {
  final source =
      tester.widget<ClipSplitArtSource>(find.byKey(ClipSplitProgressArt.sourceKey));
  final factor = tester
      .widget<FractionallySizedBox>(
          find.byKey(ClipSplitProgressArt.sourcePlayedKey))
      .widthFactor!;
  expect(factor, closeTo(source.played, 1e-12));
  return source.played;
}

List<double> _fills(WidgetTester tester, int count) =>
    [for (var i = 0; i < count; i++) _fill(tester, i)];

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('pieces', () {
    for (final parts in [1, 5, maxClipSplitParts]) {
      testWidgets('$parts cut parts draw $parts pieces', (tester) async {
        await _pumpArt(tester, _state(parts));
        for (var i = 0; i < parts; i++) {
          expect(_piece(i), findsOneWidget);
        }
        expect(_piece(parts), findsNothing);
      });
    }

    testWidgets('a plan with nothing to cut draws one whole solid piece',
        (tester) async {
      await _pumpArt(tester, _state(0));
      expect(_piece(0), findsOneWidget);
      expect(_piece(1), findsNothing);
      expect(_fill(tester, 0), 1);
      await _settleFirstFrame(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    test('the largest plan the app can make is the art maximum', () {
      expect(maxClipSplitParts, 64);
    });
  });

  group('source clip', () {
    testWidgets('the long clip has a play mark and a scrubber',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 2, fraction: .45));
      final ground = tester.getRect(find.byKey(ClipSplitProgressArt.artKey));
      final source =
          tester.getRect(find.byKey(ClipSplitProgressArt.sourceKey));
      expect(find.byKey(ClipSplitProgressArt.sourcePlayKey), findsOneWidget);
      expect(find.byKey(ClipSplitProgressArt.sourcePlayedKey), findsOneWidget);
      // The clip spans the row of pieces: first and last tile sit under it.
      expect(tester.getRect(_piece(0)).left, source.left);
      expect(tester.getRect(_piece(4)).right, closeTo(source.right, .01));
      expect(tester.getRect(_piece(0)).top, greaterThan(source.bottom));
      expect(source.left - ground.left, AppTheme.spaceSm);
      expect(ground.bottom - tester.getRect(_piece(0)).bottom,
          closeTo(AppTheme.spaceSm, .01));
    });

    for (final (name, state, played) in [
      ('start', _state(5), 0.0),
      ('middle', _state(5, completed: 2, fraction: .45), 2.45 / 5),
      ('saving', _state(5, completed: 5), 1.0),
      ('nothing to cut', _state(0), 1.0),
    ]) {
      testWidgets('scrubber played share at $name', (tester) async {
        await _pumpArt(tester, state);
        expect(_played(tester), _near(played));
      });
    }
  });

  group('fill at rest', () {
    testWidgets('finished parts are full, the current one shows its share',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 2, fraction: .45));
      expect(_fills(tester, 5), [1, 1, _near(.45), 0, 0]);
      await _settleFirstFrame(tester);
      expect(_fills(tester, 5), [1, 1, _near(.45), 0, 0]);
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'the first build shows the state with no entrance');
    });

    testWidgets('the start shows every piece empty', (tester) async {
      await _pumpArt(tester, _state(5));
      expect(_fills(tester, 5), [0, 0, 0, 0, 0]);
    });

    testWidgets('saving fills every piece', (tester) async {
      await _pumpArt(tester, _state(5, completed: 5));
      expect(_fills(tester, 5), [1, 1, 1, 1, 1]);
      await _settleFirstFrame(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a stopped split stays where it was', (tester) async {
      await _pumpArt(tester, _state(5, completed: 2, fraction: .45));
      await _pumpArt(
          tester, _state(5, completed: 2, fraction: .45, cancelled: true));
      expect(_fills(tester, 5), [1, 1, _near(.45), 0, 0]);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    test('position and fill follow the reported progress only', () {
      expect(clipSplitArtPosition(_state(5, completed: 2, fraction: .45)),
          closeTo(2.45, 1e-9));
      expect(clipSplitArtPosition(_state(5, completed: 5, fraction: .7)), 5);
      expect(clipSplitArtPosition(_state(0)), 1);
      expect(clipSplitArtPieceCount(_state(0)), 1);
      expect(clipSplitArtPieceCount(_state(7)), 7);
      expect(clipSplitPieceFill(2.45, 1), 1);
      expect(clipSplitPieceFill(2.45, 2), closeTo(.45, 1e-9));
      expect(clipSplitPieceFill(2.45, 3), 0);
    });
  });

  group('motion', () {
    testWidgets('a new value glides there and ends exactly on it',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 1, fraction: .2));
      await _pumpArt(tester, _state(5, completed: 1, fraction: .8));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 50));
      final mid = _fill(tester, 1);
      expect(mid, greaterThan(.2));
      expect(mid, lessThan(.8));
      // The scrubber rides the same scalar as the tiles.
      expect(_played(tester), _near((1 + mid) / 5));
      // Never ahead of what was reported, on any frame of the glide.
      for (var i = 0; i < 120 && tester.binding.hasScheduledFrame; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_fill(tester, 1), lessThanOrEqualTo(.8 + 1e-12));
        expect(_played(tester), lessThanOrEqualTo(1.8 / 5 + 1e-12));
        expect(_played(tester), _near((1 + _fill(tester, 1)) / 5));
        expect(_fill(tester, 2), 0);
        expect(_fill(tester, 0), 1);
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_fill(tester, 1), _near(.8));
      expect(_played(tester), _near(1.8 / 5));
    });

    testWidgets('a glide across a cut fills the finished piece first',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 1, fraction: .9));
      await _pumpArt(tester, _state(5, completed: 2, fraction: .1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_fill(tester, 1), lessThan(1));
      await tester.pumpAndSettle();
      expect(_fills(tester, 5), [1, 1, _near(.1), 0, 0]);
    });

    testWidgets('a rebuild with the same state schedules nothing',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 1, fraction: .2));
      await _pumpArt(tester, _state(5, completed: 1, fraction: .2));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('saving is still: every piece is solid at once',
        (tester) async {
      await _pumpArt(tester, _state(5, completed: 4, fraction: .6));
      await _pumpArt(tester, _state(5, completed: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_fills(tester, 5), [1, 1, 1, 1, 1]);
      expect(_played(tester), 1);
    });

    testWidgets('reduced motion jumps to the reported value', (tester) async {
      await _pumpArt(tester, _state(5, completed: 1, fraction: .2),
          reduceMotion: true);
      await _pumpArt(tester, _state(5, completed: 3, fraction: .5),
          reduceMotion: true);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_fills(tester, 5), [1, 1, 1, _near(.5), 0]);
      expect(_played(tester), _near(3.5 / 5));
    });

    testWidgets('nothing runs after the art is removed', (tester) async {
      await _pumpArt(tester, _state(5, completed: 1, fraction: .2));
      await _pumpArt(tester, _state(5, completed: 2, fraction: .6));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  group('layout', () {
    testWidgets('the art keeps one size through every state', (tester) async {
      final art = find.byKey(ClipSplitProgressArt.artKey);
      await _pumpArt(tester, _state(5));
      final size = tester.getSize(art);
      expect(size, const Size(232, ClipSplitProgressArt.height));
      final source = tester.getRect(find.byKey(ClipSplitProgressArt.sourceKey));
      final row = tester.getRect(_piece(0)).top;
      await _pumpArt(tester, _state(5, completed: 2, fraction: .45));
      expect(tester.getSize(art), size);
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getSize(art), size);
      expect(
          tester.getRect(find.byKey(ClipSplitProgressArt.sourceKey)), source);
      expect(tester.getRect(_piece(0)).top, row);
      await tester.pumpAndSettle();
      expect(tester.getSize(art), size);
      await _pumpArt(tester, _state(5, completed: 5));
      expect(tester.getSize(art), size);
      await _pumpArt(tester, _state(0));
      expect(tester.getSize(art), size);
      expect(
          tester.getRect(find.byKey(ClipSplitProgressArt.sourceKey)), source);
    });

    for (final parts in [1, 5, maxClipSplitParts]) {
      testWidgets('$parts parts fit a 320 px dialog at text scale 1.3',
          (tester) async {
        tester.view.physicalSize = const Size(640, 1136);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          locale: const Locale('th'),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: Scaffold(
                body: AlertDialog(
                  scrollable: true,
                  title: const Text('กำลังเตรียมชุดคลิป'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipSplitProgressStatus(
                          state: _state(parts,
                              completed: parts ~/ 2, fraction: .45)),
                      const SizedBox(height: AppTheme.spaceSm),
                      const Text(
                          'เก็บต้นฉบับเป็นฉบับร่างแล้ว · ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์'),
                      const SizedBox(height: AppTheme.spaceMd),
                      OutlinedButton(
                          onPressed: () {},
                          child: const Text('หยุดเตรียมคลิป')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
        final art = tester.getRect(find.byKey(ClipSplitProgressArt.artKey));
        final bar = tester.getRect(find.byType(LinearProgressIndicator));
        expect(art.height, ClipSplitProgressArt.height);
        expect(art.left, bar.left);
        expect(art.width, bar.width);
        expect(art.width, greaterThan(150));
        // Every piece lies inside the art and keeps a visible width.
        final last = tester.getRect(_piece(parts - 1));
        expect(last.right, lessThanOrEqualTo(art.right + .01));
        for (var i = 0; i < parts; i++) {
          final piece = tester.getRect(_piece(i));
          expect(piece.width, greaterThanOrEqualTo(1.5));
          if (i > 0) {
            expect(piece.left,
                greaterThan(tester.getRect(_piece(i - 1)).right),
                reason: 'pieces are separated by an empty cut');
          }
        }
      });
    }
  });

  testWidgets('the art is hidden from screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpArt(tester, _state(5, completed: 2, fraction: .45));
    final excluded = find.ancestor(
        of: _piece(0), matching: find.byType(ExcludeSemantics));
    expect(excluded, findsWidgets);
    expect(
        tester.widgetList<ExcludeSemantics>(excluded).any((w) => w.excluding),
        isTrue);
    handle.dispose();
  });
}
