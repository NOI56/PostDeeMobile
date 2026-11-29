import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/firebase_bootstrap.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/auth/auth_message_localization.dart';

Widget _app(String language, String message) => MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
          builder: (context) => Text(localizeAuthMessage(context, message))),
    );

void main() {
  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets('$language Firebase bootstrap failure uses customer copy',
        (tester) async {
      final result = await initializeFirebaseForPostDee(
        enableFirebaseAuth: true,
        hasInitializedApps: () => false,
        initializeApp: () async =>
            throw StateError('Original error: private configuration path'),
      );
      await tester.pumpWidget(_app(language, result.errorMessage!));
      await tester.pumpAndSettle();
      expect(
          find.text(switch (language) {
            'th' => 'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
            'vi' => 'Hiện chưa thể đăng nhập. Vui lòng thử lại sau.',
            'tl' => 'Hindi pa makapag-sign in ngayon. Subukan muli mamaya.',
            _ => 'Sign-in is not available right now. Please try again later.',
          }),
          findsOneWidget);
      expect(find.textContaining('Original error'), findsNothing);
      expect(find.textContaining('private configuration'), findsNothing);
    });

    for (final message in [
      'Firebase Auth is enabled but Firebase is not configured. Original error: PlatformException(secret path)',
      'Apple Sign-In is not configured yet',
      'Firebase Auth is enabled but not initialized.',
      'Google Sign-In authenticate is not supported on this platform',
    ]) {
      testWidgets('$language auth setup message: $message', (tester) async {
        await tester.pumpWidget(_app(language, message));
        await tester.pumpAndSettle();
        expect(find.text(message), findsNothing);
        final text = tester.widget<Text>(find.byType(Text)).data!;
        expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(text), language == 'th');
        expect(text, isNot(contains('Firebase')));
      });
    }
  }
}
