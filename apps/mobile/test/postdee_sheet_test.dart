import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';

Widget _app({
  required WidgetBuilder sheetBuilder,
  String language = 'th',
  bool showDragHandle = true,
  void Function(Object? result)? onResult,
}) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final result = await showPostDeeSheet<String>(
              context: context,
              showDragHandle: showDragHandle,
              builder: sheetBuilder,
            );
            onResult?.call(result);
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
}

// Material's handle widget is private, so match it by type name.
final _dragHandle = find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_DragHandle',
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  testWidgets('opens with a drag handle on the app surface', (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => const PostDeeSheetHeader(title: 'Title'),
    ));
    await _open(tester);

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor, AppTheme.glass);
    expect(sheet.showDragHandle, isTrue);
    expect(_dragHandle, findsOneWidget);
  });

  testWidgets('showDragHandle false hides the handle', (tester) async {
    await tester.pumpWidget(_app(
      showDragHandle: false,
      sheetBuilder: (_) => const PostDeeSheetHeader(title: 'Title'),
    ));
    await _open(tester);

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isFalse);
    expect(_dragHandle, findsNothing);
  });

  testWidgets('header shows title, subtitle and leading', (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => const PostDeeSheetHeader(
        title: 'Choose language',
        subtitle: 'Used across the app',
        leading: Icon(Icons.language, key: ValueKey('leading')),
      ),
    ));
    await _open(tester);

    expect(find.text('Choose language'), findsOneWidget);
    expect(find.text('Used across the app'), findsOneWidget);
    expect(find.byKey(const ValueKey('leading')), findsOneWidget);

    final title = tester.widget<Text>(find.text('Choose language'));
    expect(title.style?.fontSize, AppTheme.fontHeading);
    expect(title.style?.fontWeight, FontWeight.w700);
    expect(title.style?.color, AppTheme.textPrimary);
    final subtitle = tester.widget<Text>(find.text('Used across the app'));
    expect(subtitle.style?.fontSize, AppTheme.fontCaption);
    expect(subtitle.style?.color, AppTheme.textSecondary);
    expect(subtitle.maxLines, 2);

    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('Choose language')),
      matchesSemantics(label: 'Choose language', isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('close button pops the sheet and returns null', (tester) async {
    Object? result = 'unset';
    await tester.pumpWidget(_app(
      onResult: (value) => result = value,
      sheetBuilder: (_) => const PostDeeSheetHeader(title: 'Title'),
    ));
    await _open(tester);

    final closeSize = tester.getSize(find.byType(IconButton));
    expect(closeSize.width, greaterThanOrEqualTo(48));
    expect(closeSize.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(result, isNull);
  });

  testWidgets('onClose replaces the default pop', (tester) async {
    var closed = 0;
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => PostDeeSheetHeader(
        title: 'Title',
        onClose: () => closed++,
      ),
    ));
    await _open(tester);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(closed, 1);
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('showClose false hides the close button', (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) =>
          const PostDeeSheetHeader(title: 'Title', showClose: false),
    ));
    await _open(tester);

    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('close tooltip is Thai in Thai', (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => const PostDeeSheetHeader(title: 'หัวข้อ'),
    ));
    await _open(tester);

    expect(find.byTooltip('ปิด'), findsOneWidget);
  });

  testWidgets('close tooltip is English in English', (tester) async {
    await tester.pumpWidget(_app(
      language: 'en',
      sheetBuilder: (_) => const PostDeeSheetHeader(title: 'Title'),
    ));
    await _open(tester);

    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('closeLabel overrides the tooltip', (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) =>
          const PostDeeSheetHeader(title: 'Title', closeLabel: 'Done'),
    ));
    await _open(tester);

    expect(find.byTooltip('Done'), findsOneWidget);
  });

  testWidgets('falls back to Thai without PostDee localizations',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: PostDeeSheetHeader(title: 'Title')),
    ));

    expect(find.byTooltip('ปิด'), findsOneWidget);
  });

  testWidgets('long title at 320 dp and text scale 2 does not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const longTitle =
        'ตั้งค่าการแจ้งเตือนสำหรับโพสต์ที่ตั้งเวลาไว้ทั้งหมดในบัญชีนี้ '
        'และทุกช่องทางที่เชื่อมไว้';
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => const PostDeeSheetHeader(
        title: longTitle,
        subtitle: 'คำอธิบายยาวพอสมควรที่ต้องตัดบรรทัดเมื่อจอแคบมาก ๆ '
            'และตัวอักษรใหญ่',
        leading: Icon(Icons.notifications_outlined),
      ),
    ));
    await _open(tester);

    final context = tester.element(find.text(longTitle));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
    expect(MediaQuery.sizeOf(context).width, 320);

    expect(tester.takeException(), isNull);
    final title = tester.widget<Text>(find.text(longTitle));
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
  });

  testWidgets('a scrolling sheet can let its title and subtitle wrap fully',
      (tester) async {
    await tester.pumpWidget(_app(
      sheetBuilder: (_) => const SingleChildScrollView(
        child: PostDeeSheetHeader(
          title: 'Drafts on this device',
          subtitle: 'Kept on this device only.',
          closeKey: ValueKey('sheet-close'),
          titleMaxLines: null,
          subtitleMaxLines: null,
        ),
      ),
    ));
    await _open(tester);

    final title = tester.widget<Text>(find.text('Drafts on this device'));
    expect(title.maxLines, isNull);
    expect(title.overflow, isNull);
    final subtitle =
        tester.widget<Text>(find.text('Kept on this device only.'));
    expect(subtitle.maxLines, isNull);
    expect(find.byKey(const ValueKey('sheet-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('theme', () {
    test('light and dark sheets sit on glass without a tint', () {
      AppTheme.applyThemeMode(ThemeMode.light);
      final lightGlass = AppTheme.glass;
      final light = AppTheme.light.bottomSheetTheme;
      expect(light.modalBackgroundColor, lightGlass);
      expect(light.backgroundColor, lightGlass);
      expect(light.surfaceTintColor, Colors.transparent);
      expect(light.showDragHandle, isNull);
      expect(light.shape, isNull);

      AppTheme.applyThemeMode(ThemeMode.dark);
      final darkGlass = AppTheme.glass;
      final dark = AppTheme.dark.bottomSheetTheme;
      expect(dark.modalBackgroundColor, darkGlass);
      expect(dark.backgroundColor, darkGlass);
      expect(dark.surfaceTintColor, Colors.transparent);
      expect(dark.showDragHandle, isNull);
      expect(dark.shape, isNull);
      expect(darkGlass, isNot(lightGlass));
    });
  });
}
