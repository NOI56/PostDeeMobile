import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/auth/account_deletion_reauthenticator.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Launch audit B5 (2026-12-08): the server deletes an account only within
/// five minutes of a sign-in, so Account signs Google and email members in
/// again between "ลบบัญชีถาวร" and the deletion.
const _owner = AuthSession(
    userId: 'deletion-owner',
    idToken: 'fixture-token',
    email: 'seller@example.com',
    displayName: 'Seller');

class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
          userId: 'deletion-owner',
          plan: 'BASIC',
          status: 'INACTIVE',
          canSchedule: false,
          canUseAiCaptions: false,
          canUseAnalytics: false);
}

class _Drafts implements ProfileDraftStore {
  @override
  Future<ProfileDraft?> load() async => null;

  @override
  Future<void> save(ProfileDraft draft) async {}

  @override
  Future<void> clear() async {}
}

class _FakeReauthenticator implements AccountDeletionReauthenticator {
  _FakeReauthenticator(this.method);

  static const correctPassword = 'right-pass';

  final AccountDeletionReauthMethod method;
  Object? planError;
  Completer<void>? planGate;

  /// Answers for the next Google attempts; null signs in.
  final googleAnswers = <Object?>[];
  final calls = <String>[];

  @override
  Future<AccountDeletionReauthPlan> plan() async {
    calls.add('plan');
    await planGate?.future;
    final error = planError;
    if (error != null) throw error;
    return AccountDeletionReauthPlan(method,
        email: method == AccountDeletionReauthMethod.none
            ? null
            : 'seller@example.com');
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    calls.add('google');
    final answer = googleAnswers.isEmpty ? null : googleAnswers.removeAt(0);
    if (answer != null) throw answer;
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    calls.add('password:$password');
    if (password != correctPassword) {
      throw const AccountReauthenticationException(
          AccountReauthenticationFailure.wrongPassword);
    }
  }
}

class _Fixture {
  final language = PostDeeLanguageController(initialLocale: const Locale('th'));
  final theme = PostDeeThemeController();
  int deletions = 0;

  Widget app({
    AccountDeletionReauthenticator? reauthenticator,
    String languageCode = 'th',
  }) {
    language.setLocale(Locale(languageCode));
    return MaterialApp(
      locale: Locale(languageCode),
      theme: AppTheme.light.copyWith(platform: TargetPlatform.android),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: Scaffold(
        body: ProfileScreen(
          languageController: language,
          themeController: theme,
          apiClient: _Api(),
          profileDraftStore: _Drafts(),
          onOpenTemplates: () {},
          onDeleteAccount: () => deletions++,
          accountDeletionReauthenticator: reauthenticator,
        ),
      ),
    );
  }

  void dispose() {
    language.dispose();
    theme.dispose();
  }
}

Finder get _dialog =>
    find.byKey(const ValueKey('account-deletion-reauth-dialog'));
Finder get _confirm =>
    find.byKey(const ValueKey('account-deletion-reauth-confirm'));
Finder get _cancel =>
    find.byKey(const ValueKey('account-deletion-reauth-cancel'));
Finder get _message =>
    find.byKey(const ValueKey('account-deletion-reauth-message'));
Finder get _password =>
    find.byKey(const ValueKey('account-deletion-reauth-password'));

Future<void> _confirmDeletion(WidgetTester tester,
    {String delete = 'ลบบัญชี',
    String permanently = 'ลบบัญชีถาวร'}) async {
  final button = find.widgetWithText(OutlinedButton, delete);
  await tester.scrollUntilVisible(button, 400);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  final sheet = find.byKey(const ValueKey('delete-account-confirm-sheet'));
  final confirm = find.descendant(
      of: sheet, matching: find.widgetWithText(FilledButton, permanently));
  await tester.scrollUntilVisible(confirm, 200,
      scrollable:
          find.descendant(of: sheet, matching: find.byType(Scrollable)));
  await tester.tap(confirm);
  await tester.pumpAndSettle();
}

void main() {
  late _Fixture fixture;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    PostDeeAuthSessionStore.instance.signIn(_owner);
    fixture = _Fixture();
  });
  tearDown(() {
    fixture.dispose();
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('a Google member chooses Google again, then the deletion starts',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.google);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    expect(_dialog, findsOneWidget);
    expect(find.text('ยืนยันตัวตน'), findsOneWidget);
    expect(find.text('seller@example.com'), findsOneWidget);
    expect(_password, findsNothing);
    expect(fixture.deletions, 0);

    await tester.tap(find.text('ยืนยันกับ Google'));
    await tester.pumpAndSettle();

    expect(reauth.calls, ['plan', 'google']);
    expect(_dialog, findsNothing);
    expect(fixture.deletions, 1);
  });

  testWidgets('an email member types the password, then the deletion starts',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.password);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    expect(_password, findsOneWidget);
    await tester.enterText(_password, 'right-pass');
    await tester.tap(find.text('ยืนยันและลบบัญชี'));
    await tester.pumpAndSettle();

    expect(reauth.calls, ['plan', 'password:right-pass']);
    expect(_dialog, findsNothing);
    expect(fixture.deletions, 1);
  });

  testWidgets('a wrong password stays explained in the dialog and deletes nothing',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.password);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_message).data, 'กรอกรหัสผ่านก่อน');
    expect(reauth.calls, ['plan']);

    await tester.enterText(_password, 'nope');
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    // It does not go away by itself like a toast.
    await tester.pump(const Duration(seconds: 10));
    expect(tester.widget<Text>(_message).data,
        'รหัสผ่านไม่ถูกต้อง ลองใหม่อีกครั้ง');
    expect(_dialog, findsOneWidget);
    expect(fixture.deletions, 0);

    await tester.enterText(_password, 'right-pass');
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(reauth.calls,
        ['plan', 'password:nope', 'password:right-pass']);
    expect(fixture.deletions, 1);
  });

  testWidgets('another Google account is refused, then the right one deletes',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.google)
      ..googleAnswers.add(const AccountReauthenticationException(
          AccountReauthenticationFailure.wrongAccount));
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_message).data,
        'บัญชี Google ที่เลือกไม่ตรงกับบัญชีนี้ ลองเลือกใหม่อีกครั้ง');
    expect(_dialog, findsOneWidget);
    expect(fixture.deletions, 0);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(reauth.calls, ['plan', 'google', 'google']);
    expect(fixture.deletions, 1);
  });

  testWidgets('closing the Google sheet keeps the dialog with a calm line',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.google)
      ..googleAnswers.add(const AccountReauthenticationException(
          AccountReauthenticationFailure.canceled));
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    final message = tester.widget<Text>(_message);
    expect(message.data, 'ยังไม่ได้ยืนยัน บัญชียังไม่ถูกลบ');
    expect(message.style?.color, AppTheme.textSecondary);
    expect(_dialog, findsOneWidget);
    expect(fixture.deletions, 0);
  });

  testWidgets('cancel deletes nothing and leaves a calm note on Account',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.password);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    await tester.tap(_cancel);
    await tester.pumpAndSettle();

    expect(_dialog, findsNothing);
    expect(find.text('ยังไม่ได้ลบบัญชี'), findsOneWidget);
    expect(reauth.calls, ['plan']);
    expect(fixture.deletions, 0);
    // Account is still there and the delete button works again.
    final delete = find.widgetWithText(OutlinedButton, 'ลบบัญชี');
    expect(tester.widget<OutlinedButton>(delete).onPressed, isNotNull);
  });

  testWidgets('a failed check shows a card that stays until OK',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.google)
      ..planError = const AccountReauthenticationException(
          AccountReauthenticationFailure.network);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('ยังไม่ได้ลบบัญชี'), findsOneWidget);
    expect(
        find.text('ดำเนินการไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่'),
        findsOneWidget);
    expect(_dialog, findsNothing);

    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();
    expect(find.text('ยังไม่ได้ลบบัญชี'), findsNothing);
    expect(fixture.deletions, 0);
  });

  testWidgets('the delete button waits while the check runs', (tester) async {
    final gate = Completer<void>();
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.none)
      ..planGate = gate;
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    final delete = find.widgetWithText(OutlinedButton, 'ลบบัญชี');
    expect(tester.widget<OutlinedButton>(delete).onPressed, isNull);
    expect(fixture.deletions, 0);

    gate.complete();
    await tester.pumpAndSettle();
    expect(fixture.deletions, 1);
    expect(tester.widget<OutlinedButton>(delete).onPressed, isNotNull);
  });

  testWidgets('a sign-in change during the check deletes nothing',
      (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.google);
    await tester.pumpWidget(fixture.app(reauthenticator: reauth));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: 'someone-else', idToken: 'other', email: 'b@example.com'));
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(fixture.deletions, 0);
  });

  testWidgets('nothing to ask (mock sign-in, Apple device, recent sign-in) '
      'deletes without a prompt', (tester) async {
    await tester.pumpWidget(fixture.app(
        reauthenticator: const NoopAccountDeletionReauthenticator()));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    expect(_dialog, findsNothing);
    expect(fixture.deletions, 1);
  });

  testWidgets('the default with Firebase off keeps mock deletion unchanged',
      (tester) async {
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();

    await _confirmDeletion(tester);
    expect(_dialog, findsNothing);
    expect(fixture.deletions, 1);
  });

  testWidgets('English members read the dialog in English', (tester) async {
    final reauth = _FakeReauthenticator(AccountDeletionReauthMethod.password);
    await tester.pumpWidget(
        fixture.app(reauthenticator: reauth, languageCode: 'en'));
    await tester.pumpAndSettle();

    await _confirmDeletion(tester,
        delete: 'Delete account', permanently: 'Delete account permanently');
    expect(find.text('Confirm your identity'), findsOneWidget);
    expect(
        find.text('For your safety, enter the password for this account '
            'again. Your account is deleted right after.'),
        findsOneWidget);
    await tester.enterText(_password, 'nope');
    await tester.tap(find.text('Confirm and delete'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_message).data,
        'Wrong password. Please try again.');

    await tester.tap(_cancel);
    await tester.pumpAndSettle();
    expect(find.text('Your account was not deleted'), findsOneWidget);
    expect(fixture.deletions, 0);
  });
}
