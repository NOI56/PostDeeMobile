import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/motion/postdee_motion_tokens.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_rolling_count.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';
import 'package:postdee_mobile/features/uploader/post_quota_strip.dart';

SubscriptionStatusResult _subscription({
  String plan = 'PRO',
  int remaining = 200,
  int limit = 250,
  int addon = 0,
  int? available,
}) =>
    SubscriptionStatusResult(
      userId: 'roll-owner',
      plan: plan,
      status: 'ACTIVE',
      monthlyPostLimit: limit,
      usedPostsThisMonth: limit - remaining,
      remainingPostsThisMonth: remaining,
      addonPostUnits: addon,
      availablePostUnits: available,
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false,
    );

Widget _app(Widget body, {bool reducedMotion = false}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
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
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: child!,
    ),
    home: Scaffold(body: body),
  );
}

Widget _strip(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 340, child: child),
    );

/// Whether the rolling count found by [textKey] is painting a roll.
bool _rolling(WidgetTester tester, Key textKey) {
  final count = find.ancestor(
    of: find.byKey(textKey),
    matching: find.byType(PostDeeRollingCount),
  );
  expect(count, findsOneWidget);
  final paint = tester.widget<CustomPaint>(find
      .descendant(of: count, matching: find.byType(CustomPaint))
      .first);
  return paint.foregroundPainter != null;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(PostDeeMotion.countRoll);
  await tester.pump(const Duration(seconds: 1));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final fonts = FontLoader('Anuphan')
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-Bold.ttf'));
    await fonts.load();
  });
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  group('post credit strip', () {
    const total = ValueKey('uploader-post-quota-total');

    testWidgets('first build is still and a new balance rolls once',
        (tester) async {
      await tester.pumpWidget(_app(_strip(
          PostQuotaStrip(subscription: _subscription(available: 800)))));
      await tester.pump();
      expect(find.text('เหลือ 800 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, total), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(_app(_strip(
          PostQuotaStrip(subscription: _subscription(available: 799)))));
      expect(find.text('เหลือ 799 เครดิตโพสต์'), findsOneWidget);
      expect(find.text('เหลือ 800 เครดิตโพสต์'), findsNothing);
      expect(_rolling(tester, total), isTrue);

      await _settle(tester);
      expect(_rolling(tester, total), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion jumps', (tester) async {
      await tester.pumpWidget(_app(
          _strip(PostQuotaStrip(subscription: _subscription(available: 800))),
          reducedMotion: true));
      await tester.pumpWidget(_app(
          _strip(PostQuotaStrip(subscription: _subscription(available: 799))),
          reducedMotion: true));
      expect(find.text('เหลือ 799 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, total), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('AI credit strip', () {
    const progressKey = ValueKey('uploader-ai-caption-quota-progress');

    Widget strip(int remaining, {bool reducedMotion = false}) => _app(
          _strip(CaptionQuotaStrip(
            plan: 'STARTER',
            quota: RealClipCaptionQuota(
              limit: 50,
              usedThisMonth: 50 - remaining,
              remainingThisMonth: remaining,
            ),
          )),
          reducedMotion: reducedMotion,
        );

    double barValue(WidgetTester tester) =>
        tester.widget<LinearProgressIndicator>(find.byKey(progressKey)).value!;

    Key headlineKey(WidgetTester tester) => tester
        .widget<PostDeeRollingCount>(find.byType(PostDeeRollingCount))
        .textKey!;

    testWidgets('first build is still', (tester) async {
      await tester.pumpWidget(strip(38));
      await tester.pump();
      expect(find.text('เหลือ 38 เครดิต AI'), findsOneWidget);
      expect(_rolling(tester, headlineKey(tester)), isFalse);
      expect(barValue(tester), closeTo(.76, 1e-9));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the balance rolls and the bar follows to the new value',
        (tester) async {
      await tester.pumpWidget(strip(38));
      await tester.pumpWidget(strip(28));
      expect(find.text('เหลือ 28 เครดิต AI'), findsOneWidget);
      expect(find.text('เหลือ 38 เครดิต AI'), findsNothing);
      expect(_rolling(tester, headlineKey(tester)), isTrue);
      // A screen reader hears only the final share.
      final progress =
          tester.widget<LinearProgressIndicator>(find.byKey(progressKey));
      expect(progress.semanticsValue, '56%');
      expect(progress.semanticsLabel,
          'เหลือ 28 เครดิต AI สำหรับแคปชั่น · รายเดือนเหลือ 28 จาก 50 เครดิต');

      await tester.pump(const Duration(milliseconds: 60));
      final middle = barValue(tester);
      expect(middle, lessThan(.76));
      expect(middle, greaterThan(.56));
      expect(
          tester
              .widget<LinearProgressIndicator>(find.byKey(progressKey))
              .semanticsValue,
          '56%');

      await _settle(tester);
      expect(barValue(tester), .56);
      expect(_rolling(tester, headlineKey(tester)), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion jumps the balance and the bar',
        (tester) async {
      await tester.pumpWidget(strip(38, reducedMotion: true));
      await tester.pumpWidget(strip(28, reducedMotion: true));
      expect(find.text('เหลือ 28 เครดิต AI'), findsOneWidget);
      expect(_rolling(tester, headlineKey(tester)), isFalse);
      expect(barValue(tester), .56);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('Home plan line', () {
    const subtitle = ValueKey('home-plan-subtitle');

    setUp(() => PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'roll-owner', idToken: 'token')));
    tearDown(PostDeeAuthSessionStore.instance.clear);

    HomeScreen home(SubscriptionStatusResult Function() current) => HomeScreen(
          loadSubscription: () async => current(),
          loadRecentPosts: () async => const [],
          loadDrafts: () async => const [],
          loadClipGroups: () async => const [],
          loadConnections: () async => const [],
          loadScheduledPosts: () async => const [],
          loadLinkProfile: () async => null,
          loadServiceStatus: () async => const [],
          onCreatePost: () async {},
        );

    Future<void> refresh(WidgetTester tester) async {
      await tester
          .widget<RefreshIndicator>(
              find.byKey(const ValueKey('home-pull-refresh')))
          .onRefresh();
    }

    testWidgets('a refreshed balance rolls; the first one does not',
        (tester) async {
      var available = 800;
      await tester.pumpWidget(
          _app(home(() => _subscription(addon: 600, available: available))));
      await tester.pump();
      await tester.pump();
      expect(find.text('เหลือ 800 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, subtitle), isFalse);

      available = 799;
      await refresh(tester);
      await tester.pump();
      expect(find.text('เหลือ 799 เครดิตโพสต์'), findsOneWidget);
      expect(find.text('เหลือ 800 เครดิตโพสต์'), findsNothing);
      expect(_rolling(tester, subtitle), isTrue);

      await _settle(tester);
      expect(_rolling(tester, subtitle), isFalse);
      // The existing finders still read the plain line.
      expect(tester.widget<Text>(find.byKey(subtitle)).data,
          'เหลือ 799 เครดิตโพสต์');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('reduced motion shows the new balance at once',
        (tester) async {
      var available = 800;
      await tester.pumpWidget(_app(
          home(() => _subscription(addon: 600, available: available)),
          reducedMotion: true));
      await tester.pumpAndSettle();
      available = 799;
      await refresh(tester);
      await tester.pump();
      expect(find.text('เหลือ 799 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, subtitle), isFalse);
      await tester.pumpAndSettle();
    });
  });

  group('Account plan card', () {
    const headline = ValueKey('profile-plan-credits-headline');
    const bar = ValueKey('profile-plan-monthly-progress');
    const loadingCard = ValueKey('profile-subscription-loading');
    const errorCard = ValueKey('profile-subscription-error');

    setUp(() => PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'roll-owner', idToken: 'token')));
    tearDown(PostDeeAuthSessionStore.instance.clear);

    /// A ProfileScreen whose plan reads wait for [_PlanReads.answer].
    Future<_PlanReads> pumpProfile(WidgetTester tester,
        {bool reducedMotion = false}) async {
      final reads = _PlanReads(tester, reducedMotion: reducedMotion);
      addTearDown(reads.dispose);
      await reads.pump(active: true);
      return reads;
    }

    double barValue(WidgetTester tester) =>
        tester.widget<LinearProgressIndicator>(find.byKey(bar)).value!;

    testWidgets('first load shows the loading card, then a still card',
        (tester) async {
      final reads = await pumpProfile(tester);
      expect(find.byKey(loadingCard), findsOneWidget);
      expect(find.byKey(headline), findsNothing);

      await reads.answer(_subscription(remaining: 200));
      expect(find.byKey(loadingCard), findsNothing);
      expect(find.text('เหลือ 200 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, headline), isFalse);
      expect(barValue(tester), .8);
      await reads.rest();
      expect(_rolling(tester, headline), isFalse);
      expect(barValue(tester), .8);
    });

    testWidgets(
        'a refresh keeps the card on screen and rolls to the new balance',
        (tester) async {
      final reads = await pumpProfile(tester);
      await reads.answer(_subscription(remaining: 200));
      await reads.rest();
      final card = find.byKey(const ValueKey('profile-plan-pro'));
      final cardElement = tester.element(card);

      // The tab becomes active again: the old plan stays while it reloads.
      await reads.pump(active: false);
      await reads.pump(active: true);
      expect(reads.pending, 1);
      expect(find.byKey(loadingCard), findsNothing);
      expect(find.text('เหลือ 200 เครดิตโพสต์'), findsOneWidget);

      await reads.answer(_subscription(remaining: 150));
      expect(find.byKey(loadingCard), findsNothing);
      expect(tester.element(card), same(cardElement));
      expect(find.text('เหลือ 150 เครดิตโพสต์'), findsOneWidget);
      expect(find.text('เหลือ 200 เครดิตโพสต์'), findsNothing);
      expect(_rolling(tester, headline), isTrue);
      expect(
          tester.widget<LinearProgressIndicator>(find.byKey(bar)).semanticsValue,
          '60%');

      await tester.pump(const Duration(milliseconds: 60));
      final middle = barValue(tester);
      expect(middle, lessThan(.8));
      expect(middle, greaterThan(.6));

      await _settle(tester);
      expect(barValue(tester), .6);
      expect(_rolling(tester, headline), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // The app coming back to the foreground refreshes the same way.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(reads.pending, 1);
      expect(find.byKey(loadingCard), findsNothing);
      await reads.answer(_subscription(remaining: 149));
      expect(find.text('เหลือ 149 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, headline), isTrue);
      await _settle(tester);
      expect(barValue(tester), 149 / 250);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a failed refresh shows the error card as before',
        (tester) async {
      final reads = await pumpProfile(tester);
      await reads.answer(_subscription(remaining: 200));
      await reads.rest();
      await reads.pump(active: false);
      await reads.pump(active: true);
      await reads.fail();
      expect(find.byKey(errorCard), findsOneWidget);
      expect(find.byKey(headline), findsNothing);
      expect(find.byKey(loadingCard), findsNothing);
    });

    testWidgets('a new plan tier swaps the card without a roll',
        (tester) async {
      final reads = await pumpProfile(tester);
      await reads.answer(_subscription(remaining: 200));
      await reads.rest();
      await reads.pump(active: false);
      await reads.pump(active: true);
      await reads.answer(_subscription(plan: 'STARTER', remaining: 100, limit: 120));
      expect(find.byKey(const ValueKey('profile-plan-pro')), findsNothing);
      expect(find.byKey(const ValueKey('profile-plan-starter')), findsOneWidget);
      expect(find.text('เหลือ 100 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, headline), isFalse);
      expect(barValue(tester), 100 / 120);
    });

    testWidgets('an account switch shows the loading card, never the old '
        'balance', (tester) async {
      final reads = await pumpProfile(tester);
      await reads.answer(_subscription(remaining: 200));
      await reads.rest();

      PostDeeAuthSessionStore.instance
          .signIn(const AuthSession(userId: 'other-owner', idToken: 'token-b'));
      await tester.pump();
      expect(find.byKey(loadingCard), findsOneWidget);
      expect(find.text('เหลือ 200 เครดิตโพสต์'), findsNothing);
      expect(find.byKey(headline), findsNothing);

      await reads.answer(_subscription(remaining: 40));
      expect(find.byKey(loadingCard), findsNothing);
      expect(find.text('เหลือ 40 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, headline), isFalse);
    });

    testWidgets('reduced motion jumps the balance and the bar',
        (tester) async {
      final reads = await pumpProfile(tester, reducedMotion: true);
      await reads.answer(_subscription(remaining: 200));
      await reads.rest();
      await reads.pump(active: false);
      await reads.pump(active: true);
      expect(find.byKey(loadingCard), findsNothing);
      await reads.answer(_subscription(remaining: 150));
      expect(find.text('เหลือ 150 เครดิตโพสต์'), findsOneWidget);
      expect(_rolling(tester, headline), isFalse);
      expect(barValue(tester), .6);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}

/// Hosts ProfileScreen with plan reads that wait until answered.
class _PlanReads {
  _PlanReads(this.tester, {required this.reducedMotion});

  final WidgetTester tester;
  final bool reducedMotion;
  final _waiting = <Completer<SubscriptionStatusResult>>[];
  final language = PostDeeLanguageController(initialLocale: const Locale('th'));
  final theme = PostDeeThemeController(
      initialMode: ThemeMode.light, preferenceStore: _Themes());

  int get pending => _waiting.where((read) => !read.isCompleted).length;

  Future<void> pump({required bool active}) async {
    await tester.pumpWidget(_app(
      ProfileScreen(
        isActive: active,
        languageController: language,
        themeController: theme,
        onOpenTemplates: () {},
        onDeleteAccount: () {},
        onSignOut: () {},
        apiClient: _Api(),
        loadSubscription: () {
          final read = Completer<SubscriptionStatusResult>();
          _waiting.add(read);
          return read.future;
        },
        profileDraftStore: _Drafts(),
        verifyPhone: (_) async => null,
      ),
      reducedMotion: reducedMotion,
    ));
    await tester.pump();
  }

  Completer<SubscriptionStatusResult> get _latest =>
      _waiting.lastWhere((read) => !read.isCompleted);

  Future<void> answer(SubscriptionStatusResult result) async {
    _latest.complete(result);
    await tester.pump();
    await tester.pump();
  }

  Future<void> fail() async {
    _latest.completeError(StateError('offline'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> rest() async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  void dispose() {
    for (final read in _waiting) {
      if (!read.isCompleted) read.completeError(StateError('closed'));
    }
    language.dispose();
    theme.dispose();
  }
}

class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];
}

class _Drafts implements ProfileDraftStore {
  @override
  Future<ProfileDraft?> load() async => null;
  @override
  Future<void> save(ProfileDraft draft) async {}
  @override
  Future<void> clear() async {}
}

class _Themes implements PostDeeThemePreferenceStore {
  @override
  Future<ThemeMode?> loadThemeMode() async => null;
  @override
  Future<void> saveThemeMode(ThemeMode mode) async {}
}
