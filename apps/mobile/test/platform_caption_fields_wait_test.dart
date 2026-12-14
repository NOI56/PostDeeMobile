import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/ai_caption_wait_art.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';

// The wait art in the separate captions' channel boxes (owner pick
// 2026-12-14, sample option 1): while AI writes a channel's caption, that
// channel's box shows the same moving art as the main caption field, and the
// seller's text steps aside until the wait ends.

const _tiktokText = 'ครีมกันแดดตัวนี้ทาแล้วไม่วอก\n#กันแดด';
const _instagramText = 'ข้อความ Instagram ของร้าน';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!),
      home: Scaffold(
          body: SingleChildScrollView(
              child: SizedBox(width: 360, child: child))),
    );

Widget _fields(
  AiCaptionWaitStage? stage, {
  Map<SocialPlatform, String> captions = const {
    SocialPlatform.tiktok: _tiktokText,
    SocialPlatform.instagramReels: _instagramText,
  },
  Set<SocialPlatform> waiting = const {SocialPlatform.tiktok},
  Duration delay = Duration.zero,
  bool reduced = false,
}) =>
    _app(
        PlatformCaptionFields(
          captions: captions,
          visiblePlatforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.instagramReels,
          ],
          readOnly: stage != null,
          onChanged: (_, __) {},
          validationMessage: (_) => null,
          aiWaitStage: stage,
          aiWaitPlatforms: waiting,
          aiWaitDelay: delay,
        ),
        reduced: reduced);

Finder _field(SocialPlatform platform) =>
    find.byKey(ValueKey('uploader-caption-${platform.apiValue}'));

Finder _editable(SocialPlatform platform) =>
    find.descendant(of: _field(platform), matching: find.byType(EditableText));

double _textAlpha(WidgetTester tester, SocialPlatform platform) =>
    tester.widget<EditableText>(_editable(platform)).style.color!.a;

Finder get _art => find.byKey(AiCaptionWaitOverlay.artKey);

InputDecoration _decoration(WidgetTester tester, SocialPlatform platform) =>
    tester.widget<TextField>(_field(platform)).decoration!;

/// Lets the overlay measure the field, then runs its entrance.
Future<void> _settleEntrance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(PostDeeMotion.stateChange + const Duration(milliseconds: 16));
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets(
      'only the box AI writes shows the art on its text rows, and its text '
      'steps aside without changing the box size', (tester) async {
    await tester.pumpWidget(_fields(null));
    await tester.pumpAndSettle();
    final tiktokSize = tester.getSize(_field(SocialPlatform.tiktok));
    final instagramSize = tester.getSize(_field(SocialPlatform.instagramReels));
    final fullAlpha = _textAlpha(tester, SocialPlatform.tiktok);
    expect(fullAlpha, greaterThan(0.5));
    expect(_art, findsNothing);

    await tester.pumpWidget(_fields(AiCaptionWaitStage.preparing));
    await _settleEntrance(tester);
    expect(_art, findsOneWidget);
    final editable = _editable(SocialPlatform.tiktok);
    expect(tester.getTopLeft(_art), tester.getTopLeft(editable));
    expect(tester.getSize(_art).width, tester.getSize(editable).width);
    // A three-row box draws three lines, so the art stays on its rows.
    expect(tester.widget<AiCaptionWaitArt>(_art).lineCount, 3);
    expect(tester.getSize(_art).height,
        lessThanOrEqualTo(tester.getSize(editable).height));

    expect(_textAlpha(tester, SocialPlatform.tiktok), 0,
        reason: 'The seller\'s text steps aside while the art plays');
    expect(_textAlpha(tester, SocialPlatform.instagramReels), fullAlpha,
        reason: 'AI is not writing Instagram, so its text stays');
    expect(tester.getSize(_field(SocialPlatform.tiktok)), tiktokSize);
    expect(tester.getSize(_field(SocialPlatform.instagramReels)), instagramSize);
    // The text is still there, only not drawn.
    expect(tester.widget<TextField>(_field(SocialPlatform.tiktok)).controller!.text,
        _tiktokText);

    await tester.pumpWidget(_fields(AiCaptionWaitStage.writing));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<AiCaptionWaitArt>(_art).stage,
        AiCaptionWaitStage.writing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('when the wait ends the art goes and the text comes back',
      (tester) async {
    await tester.pumpWidget(_fields(null));
    await tester.pumpAndSettle();
    final fullAlpha = _textAlpha(tester, SocialPlatform.tiktok);

    await tester.pumpWidget(_fields(AiCaptionWaitStage.writing));
    await _settleEntrance(tester);
    expect(_art, findsOneWidget);

    await tester.pumpWidget(_fields(null));
    await tester.pump();
    await tester.pump(PostDeeMotion.stateChange + const Duration(milliseconds: 16));
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    expect(_textAlpha(tester, SocialPlatform.tiktok), fullAlpha);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty box floats its label and drops its hint while it waits',
      (tester) async {
    const captions = {SocialPlatform.tiktok: '', SocialPlatform.instagramReels: ''};
    await tester.pumpWidget(_fields(null, captions: captions));
    await tester.pumpAndSettle();
    final hint = _decoration(tester, SocialPlatform.tiktok).hintText;
    expect(hint, isNotNull);

    await tester.pumpWidget(
        _fields(AiCaptionWaitStage.preparing, captions: captions));
    await _settleEntrance(tester);
    expect(_decoration(tester, SocialPlatform.tiktok).hintText, isNull);
    expect(_decoration(tester, SocialPlatform.tiktok).floatingLabelBehavior,
        FloatingLabelBehavior.always);
    expect(find.text(hint!), findsOneWidget,
        reason: 'Only the Instagram box still shows the hint');
    expect(tester.takeException(), isNull);
  });

  testWidgets('every box AI writes gets the art, each with its own delay',
      (tester) async {
    await tester.pumpWidget(_fields(AiCaptionWaitStage.preparing,
        waiting: const {SocialPlatform.tiktok, SocialPlatform.instagramReels},
        delay: const Duration(milliseconds: 250)));
    await _settleEntrance(tester);
    final arts = tester.widgetList<AiCaptionWaitArt>(find.byType(AiCaptionWaitArt));
    expect(arts, hasLength(2));
    expect(arts.map((art) => art.delay),
        everyElement(const Duration(milliseconds: 250)));
    expect(_textAlpha(tester, SocialPlatform.instagramReels), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without motion the box shows still lines and no frames run',
      (tester) async {
    await tester.pumpWidget(_fields(null, reduced: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
        _fields(AiCaptionWaitStage.writing, reduced: true));
    await tester.pump();
    await tester.pump();
    expect(_art, findsOneWidget);
    final painter = tester
        .widget<CustomPaint>(find.byKey(AiCaptionWaitArt.linesKey))
        .painter! as AiCaptionWaitPainter;
    expect(painter.frame.lines, [1, 1, 1]);
    expect(_textAlpha(tester, SocialPlatform.tiktok), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
