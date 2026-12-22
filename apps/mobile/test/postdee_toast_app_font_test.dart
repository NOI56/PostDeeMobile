import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_toast.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });

  // Measured in another font, "ดูแพ็กเกจ" was taken for a long label and
  // dropped under the message, leaving a hole beside it (2026-12-22).
  for (final (label, below) in [
    ('ดูแพ็กเกจ', false),
    ('See plans', false),
    ('Tingnan ang lahat ng plano', true),
  ]) {
    testWidgets('"$label" ${below ? 'goes under' : 'stays beside'} the message',
        (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AppTheme.applyThemeMode(ThemeMode.light);
      final messenger = GlobalKey<ScaffoldMessengerState>();
      await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: messenger,
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox.expand()),
      ));
      messenger.currentState!.showSnackBar(postDeeToast(const Text('message'),
          icon: Icons.workspace_premium_rounded,
          actionLabel: label,
          onAction: () {}));
      await tester.pumpAndSettle();

      final message = tester.getRect(find.text('message'));
      final button = tester.getRect(find.text(label));
      if (below) {
        expect(button.top, greaterThan(message.bottom));
      } else {
        expect(button.center.dy, moreOrLessEquals(message.center.dy, epsilon: 2));
      }
    });
  }
}
