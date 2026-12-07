import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';

void main() {
  testWidgets('profile can request and refresh email verification',
      (tester) async {
    final store = PostDeeAuthSessionStore.instance;
    store.signIn(const AuthSession(
        userId: 'seller', idToken: 'token', email: 'seller@example.com'));
    addTearDown(store.clear);
    var sends = 0;
    var refreshes = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: Scaffold(
          body: ProfileScreen(
        languageController: PostDeeLanguageController(),
        themeController: PostDeeThemeController(),
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        apiClient: _ProfileApiClient(),
        profileDraftStore: _MemoryProfileDraftStore(),
        onSendEmailVerification: () async {
          sends += 1;
          return true;
        },
        onRefreshEmailVerification: () async {
          refreshes += 1;
          store.signIn(const AuthSession(
              userId: 'seller',
              idToken: 'fresh-token',
              email: 'seller@example.com',
              emailVerified: true));
          return true;
        },
      )),
    ));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('profile-send-email-verification')));
    await tester.pumpAndSettle();
    expect(sends, 1);
    await tester
        .tap(find.byKey(const ValueKey('profile-refresh-email-verification')));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    expect(store.session.emailVerified, isTrue);
    expect(find.byKey(const ValueKey('profile-send-email-verification')),
        findsNothing);
  });
  testWidgets('phone verification refreshes the token and entitlement',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore
        .signIn(const AuthSession(userId: 'seller', idToken: 'old-token'));
    addTearDown(sessionStore.clear);
    final api = _ProfileApiClient();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: Scaffold(
          body: ProfileScreen(
        languageController: PostDeeLanguageController(),
        themeController: PostDeeThemeController(),
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        apiClient: api,
        profileDraftStore: _MemoryProfileDraftStore(),
        verifyPhone: (_) async {
          api.verified = true;
          return const AuthSession(userId: 'seller', idToken: 'fresh-token');
        },
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('ยังไม่ยืนยัน'), findsOneWidget);
    await tester.tap(find.text('ยืนยันเบอร์โทร'));
    await tester.pumpAndSettle();
    expect(sessionStore.session.idToken, 'fresh-token');
    expect(api.subscriptionLoads, 2);
    expect(find.text('ยืนยันแล้ว'), findsOneWidget);
  });
  testWidgets(
      'profile saved toast sits right on the tab bar and leaves after 2 s',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-token',
        email: 'seller@example.com',
        displayName: 'ชื่อเดิม',
      ),
    );
    addTearDown(sessionStore.clear);
    const navKey = ValueKey('test-tab-bar');

    // Same host shape as the shell: the tab bar overlays the body.
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('th'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: Scaffold(
          extendBody: true,
          body: ProfileScreen(
            languageController: PostDeeLanguageController(),
            themeController: PostDeeThemeController(),
            onOpenTemplates: () {},
            onDeleteAccount: () {},
            apiClient: _ProfileApiClient(),
            profileDraftStore: _MemoryProfileDraftStore(),
          ),
          bottomNavigationBar: const SizedBox(
              key: navKey, height: AppTheme.navBarHeight),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('edit-profile-display-name')),
      'มีนา',
    );
    await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
    await tester.pumpAndSettle();

    final toast = find.byKey(const ValueKey('postdee-undo-toast'));
    expect(toast, findsOneWidget);
    expect(tester.widget<SnackBar>(toast).duration, const Duration(seconds: 2));
    final gap = tester.getTopLeft(find.byKey(navKey)).dy -
        tester.getRect(toast).bottom;
    expect(gap, inInclusiveRange(0, profileSavedToastBottomGap + 1));

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(toast, findsNothing);
  });

  testWidgets('edits the profile and can undo the local change',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-token',
        email: 'seller@example.com',
        displayName: 'ชื่อเดิม',
        emailVerified: false,
      ),
    );
    addTearDown(sessionStore.clear);
    final draftStore = _MemoryProfileDraftStore();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('th'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: Scaffold(
          body: ProfileScreen(
            languageController: PostDeeLanguageController(),
            themeController: PostDeeThemeController(),
            onOpenTemplates: () {},
            onDeleteAccount: () {},
            apiClient: _ProfileApiClient(),
            profileDraftStore: draftStore,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();

    expect(find.text('แก้ไขโปรไฟล์'), findsOneWidget);
    expect(find.text('อีเมลยังไม่ยืนยัน'), findsOneWidget);
    expect(find.text('บันทึกเฉพาะในอุปกรณ์นี้'), findsOneWidget);
    expect(
      find.text(
        'เครื่องอื่นจะยังเห็นชื่อเดิม',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('จะแสดงบนหน้าโปรไฟล์ลิงก์'),
      findsNothing,
    );
    expect(find.text('ยืนยันแล้ว'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('edit-profile-display-name')),
      'มีนา',
    );
    // Only the website shows the store name, so the phone editor has no
    // field for it.
    expect(find.byKey(const ValueKey('edit-profile-store-name')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
    await tester.pumpAndSettle();

    expect(find.text('มีนา'), findsOneWidget);
    expect(draftStore.saved?.storeName, '');
    expect(draftStore.saved?.accountEmail, 'seller@example.com');
    expect(find.byKey(const ValueKey('postdee-undo-toast')), findsOneWidget);

    await tester.tap(find.text('เลิกทำ'));
    await tester.pumpAndSettle();

    expect(find.text('ชื่อเดิม'), findsOneWidget);
    expect(draftStore.saved?.displayName, 'ชื่อเดิม');
  });
}

class _MemoryProfileDraftStore implements ProfileDraftStore {
  ProfileDraft? saved;

  @override
  Future<void> clear() async => saved = null;

  @override
  Future<ProfileDraft?> load() async => saved;

  @override
  Future<void> save(ProfileDraft draft) async => saved = draft;
}

class _ProfileApiClient extends PostDeeApiClient {
  bool verified = false;
  int subscriptionLoads = 0;
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    subscriptionLoads += 1;
    return SubscriptionStatusResult(
      userId: 'seller',
      plan: 'BASIC',
      status: 'ACTIVE',
      phoneVerified: verified,
      requiresPhoneVerification: false,
      canUseFreePostQuota: true,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );
  }
}
