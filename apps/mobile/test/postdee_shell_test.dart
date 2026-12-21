import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/auth/firebase_account_access_revoker.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/addon_pending_store.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/notifications/push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/notification_entry_prompt.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/templates/templates_screen.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_screen_header.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_label.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_defaults_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/haptic_recorder.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/publish_preflight_fixtures.dart';

Finder _referenceNav() =>
    find.byKey(const ValueKey('postdee-reference-bottom-nav'));

Finder _referenceNavButton(String label) => find.descendant(
      of: _referenceNav(),
      matching: find.bySemanticsLabel(label),
    );

Widget _shellApp(
  PostDeeShell shell, {
  bool disableAnimations = false,
  bool tickerEnabled = true,
  TextDirection? textDirection,
  double? textScale,
  String languageCode = 'en',
}) =>
    MaterialApp(
      theme: AppTheme.dark,
      locale: Locale(languageCode),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          textScaler: textScale == null
              ? MediaQuery.of(context).textScaler
              : TextScaler.linear(textScale),
        ),
        child: TickerMode(
          enabled: tickerEnabled,
          child: textDirection == null
              ? child!
              : Directionality(textDirection: textDirection, child: child!),
        ),
      ),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: shell,
    );

/// Signs in a member who already saw onboarding and, unless [asked] is false,
/// the one-time notification ask at entry.
PostDeeLanguageController _signInShell({bool asked = true}) {
  SharedPreferences.setMockInitialValues({
    'postdee_onboarding_seen': true,
    if (asked) NotificationEntryPromptStore.askedKey: true,
  });
  final sessionStore = PostDeeAuthSessionStore.instance;
  final languageController = PostDeeLanguageController(
    initialLocale: const Locale('en'),
  );
  sessionStore.signIn(
    const AuthSession(
      userId: 'firebase-user-shell',
      idToken: 'firebase-id-token',
      email: 'seller@example.com',
      displayName: 'PostDee Seller',
    ),
  );
  addTearDown(sessionStore.clear);
  addTearDown(languageController.dispose);
  return languageController;
}

Future<void> _confirmEnglishAccountDeletion(WidgetTester tester) async {
  await tester.tap(_referenceNavButton('Account'));
  await tester.pumpAndSettle();
  final delete = find.widgetWithText(OutlinedButton, 'Delete account');
  await tester.scrollUntilVisible(delete, 400,
      scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(delete);
  await tester.pumpAndSettle();
  tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Delete account permanently')).onPressed!();
  await tester.pumpAndSettle();
}

class _ShellDraftStore implements PublishDraftStore {
  final Map<String, PublishDraft> drafts = {};

  @override
  Future<void> deleteAllDrafts() async => drafts.clear();

  @override
  Future<void> deleteDraft(String draftId) async => drafts.remove(draftId);

  @override
  Future<List<PublishDraft>> listDrafts() async => drafts.values.toList();

  @override
  Future<PublishDraft?> loadDraft(String draftId) async => drafts[draftId];

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    final fingerprint = testPublishMediaFingerprint(request);
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: request.id,
      ownerUserId: 'firebase-user-shell',
      submissionRequestId:
          'submit_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      createdAt: request.createdAt,
      updatedAt: request.updatedAt,
      videoPath: request.videoFile.path,
      videoName: request.videoName,
      videoSizeBytes: request.videoFile.lengthSync(),
      videoWidth: request.videoWidth,
      videoHeight: request.videoHeight,
      caption: request.caption,
      aiGuidance: request.aiGuidance,
      watermarkEnabled: request.watermarkEnabled,
      platformApiValues: request.platformApiValues,
      platformSettings: request.platformSettings,
      scheduledAt: request.scheduledAt,
      mediaContentFingerprint: fingerprint,
      uploadedMedia:
          request.uploadedMedia?.mediaContentFingerprint == fingerprint
              ? request.uploadedMedia
              : null,
    );
    drafts[draft.id] = draft;
    return draft;
  }
}

class _CountingClipGroupStore extends TestPublishDraftStore {
  _CountingClipGroupStore() : super(ownerUserId: 'firebase-user-shell');

  var clipGroupReads = 0;

  @override
  Future<List<ClipGroupDraft>> listClipGroups() {
    clipGroupReads++;
    return super.listClipGroups();
  }
}

class _ShellEmailRecoveryGateway
    implements EmailAuthGateway, EmailAccountRecoveryGateway {
  final resets = <String>[];
  @override
  Future<AuthSession> signIn(
          {required String email,
          required String password,
          required bool createAccount}) async =>
      const AuthSession(userId: 'seller', idToken: 'token');
  @override
  Future<void> sendPasswordResetEmail(String email) async => resets.add(email);
  @override
  Future<void> sendEmailVerification() async {}
  @override
  Future<AuthSession> reloadSession() async =>
      const AuthSession(userId: 'seller', idToken: 'token');
}

const _navMotionTabs = {
  'Home': 0,
  'Calendar': 1,
  'Store link': 3,
  'Account': 4
};

Finder _navMotionKey(String kind, int slot) =>
    find.byKey(ValueKey('postdee-nav-icon-$kind-$slot'));

Finder _navMotionIndicator() =>
    find.byKey(const ValueKey('postdee-nav-selected-indicator'));

/// The shared press sink of a nav item (every item sinks as a whole).
Finder _navPressTransform(int slot) => find.descendant(
    of: find.byKey(ValueKey('postdee-nav-press-$slot')),
    matching: find.byKey(const ValueKey('postdee-press-transform')));

double _navMotionScale(WidgetTester tester, int slot) =>
    tester.widget<Transform>(_navPressTransform(slot)).transform.entry(0, 0);

/// What the shared press formula gives for the nav item's laid-out size.
double _navMotionDepth(WidgetTester tester, int slot) =>
    PostDeeMotion.pressDepthFor(tester.getSize(_navPressTransform(slot)));

double _navMotionLift(WidgetTester tester, int slot) =>
    tester.widget<Transform>(_navMotionKey('lift', slot)).transform.entry(1, 3);

Finder _navMotionIcon(String label) => find.descendant(
    of: _referenceNavButton(label), matching: find.byType(Icon));

void _expectNavSquare(WidgetTester tester, Finder finder, double dimension) {
  // Layout size: a tap now sinks the whole item in paint for a moment.
  final size = tester.getSize(finder);
  expect(size.width, closeTo(dimension, .0001));
  expect(size.height, closeTo(dimension, .0001));
}

Color? _navMotionIconColor(WidgetTester tester, String label) =>
    tester.widget<Icon>(_navMotionIcon(label)).color;

void _expectNavMotionSelection(WidgetTester tester, String selected) {
  for (final entry in _navMotionTabs.entries) {
    final active = entry.key == selected;
    _expectNavSquare(
        tester, _navMotionIcon(entry.key), entry.key == 'Calendar' ? 22 : 26);
    expect(_navMotionLift(tester, entry.value), active ? -2 : 0);
    expect(_navMotionKey('halo', entry.value), findsNothing);
    expect(_navMotionIconColor(tester, entry.key),
        active ? AppTheme.navActive : AppTheme.textSecondary);
  }
  expect(tester.getSize(_navMotionIndicator()), const Size(4, 4));
  expect(tester.getCenter(_navMotionIndicator()).dx,
      closeTo(tester.getCenter(_referenceNavButton(selected)).dx, .1));
}

void _resumeNavMotion(WidgetTester tester) {
  final binding = tester.binding;
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

class _NavMotionFixture {
  _NavMotionFixture({ThemeMode mode = ThemeMode.light}) {
    addTearDown(theme.dispose);
    addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
    theme.setThemeMode(mode);
  }

  final language = _signInShell();
  final theme = PostDeeThemeController();
  final drafts = _ShellDraftStore();
  var calendarLoads = 0;
  var recentLoads = 0;
  var subscriptionLoads = 0;
  var videoPicks = 0;
  late final shell = PostDeeShell(
    languageController: language,
    themeController: theme,
    uploaderDraftStore: drafts,
    loadScheduledPosts: () async {
      calendarLoads++;
      return const [];
    },
    loadRecentPosts: () async {
      recentLoads++;
      return const [];
    },
    loadSocialConnections: () async => const [],
    loadSubscription: () async {
      subscriptionLoads++;
      return const SubscriptionStatusResult(
        userId: 'firebase-user-shell',
        plan: 'BASIC',
        status: 'INACTIVE',
        remainingPostsThisMonth: 3,
        monthlyPostLimit: 3,
        canSchedule: false,
        canUseAiCaptions: false,
        canUseAnalytics: false,
      );
    },
    pickVideo: () async {
      videoPicks++;
      return null;
    },
  );

  Widget app({
    bool reduced = false,
    bool ticker = true,
    TextDirection? direction,
    double? textScale,
  }) =>
      _shellApp(shell,
          disableAnimations: reduced,
          tickerEnabled: ticker,
          textDirection: direction,
          textScale: textScale);
}

void main() {
  for (final language in ['en', 'th']) {
    for (final failure in <Object>[
      const ApiException('private provider detail', code: 'UNKNOWN_CODE', statusCode: 400),
      const ApiException('private server detail', statusCode: 503),
      const ApiException('private deadline', code: apiRequestTimeoutCode),
      const SocketException('private host'),
      const AccountAccessRevocationException('private unexpected identity error'),
    ]) {
      testWidgets('account deletion $failure uses $language recovery copy', (tester) async {
        final controller = _signInShell();
        await tester.pumpWidget(_shellApp(PostDeeShell(
          languageController: controller,
          uploaderDraftStore: _ShellDraftStore(),
          loadScheduledPosts: () async => const [],
          checkAccountDeletionReady: () async => failure is! AccountAccessRevocationException,
          accountAccessRevoker: _FailingAccountAccessRevoker('private unexpected identity error', []),
          deleteAccount: () async => throw failure,
        ), languageCode: language));
        await tester.pumpAndSettle();
        await tester.tap(_referenceNavButton(language == 'th' ? 'บัญชี' : 'Account'));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(OutlinedButton,
            language == 'th' ? 'ลบบัญชี' : 'Delete account');
        await tester.scrollUntilVisible(button, 400,
            scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        tester.widget<FilledButton>(find.widgetWithText(FilledButton,
            language == 'th' ? 'ลบบัญชีถาวร' : 'Delete account permanently')).onPressed!();
        await tester.pumpAndSettle();
        // The failure stays on screen in a card until the member closes it.
        expect(find.byType(SnackBar), findsNothing);
        final message = _deletionProblemCardText(tester);
        expect(RegExp(r'[\u0E00-\u0E7F]').hasMatch(message), language == 'th');
        expect(message, isNot(contains('private')));
        expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isTrue);
      });
    }
  }

  testWidgets('bottom nav gives light touch feedback on a real tab change',
      (tester) async {
    final haptics = recordHaptics(tester);
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(haptics, isEmpty);

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick'],
        reason: 'Tapping the tab that is already open changes nothing.');

    await tester.tap(_referenceNavButton('Create post'));
    await tester.pump();
    expect(haptics.last, 'HapticFeedbackType.lightImpact',
        reason: 'The center create button is the main action.');
    await tester.pumpAndSettle();
  });

  testWidgets('bottom nav still changes tabs when platform haptics fail',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        throw PlatformException(code: 'haptics-unavailable');
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    _expectNavMotionSelection(tester, 'Calendar');
    expect(fixture.calendarLoads, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom nav keeps a compact calendar and readable labels',
      (tester) async {
    tester.view.physicalSize = const Size(320, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final tabSize = tester.getSize(_referenceNavButton('Home'));

    void expectNavSizes() {
      for (final label in [..._navMotionTabs.keys, 'Create post']) {
        expect(tester.getSize(_referenceNavButton(label)), tabSize);
        expect(tabSize.height, 84);
        expect(tabSize.width, greaterThanOrEqualTo(48));
        _expectNavSquare(
            tester, _navMotionIcon(label), label == 'Calendar' ? 22 : 26);
        if (label != 'Create post') {
          final text = find.descendant(
              of: _referenceNavButton(label), matching: find.text(label));
          expect(tester.widget<Text>(text).style!.fontSize, 12);
          final labelBox = find.ancestor(
              of: text, matching: find.byType(FittedBox)).first;
          expect(tester.getSize(labelBox).height, 18);
          expect(tester.getRect(text).bottom,
              lessThan(tester.getRect(_navMotionIndicator()).top));
        }
      }
      _expectNavSquare(tester,
          find.byKey(const ValueKey('postdee-nav-create-surface')), 42);
    }

    expectNavSizes();
    for (final label in ['Calendar', 'Store link', 'Account', 'Home']) {
      await tester.tap(_referenceNavButton(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expectNavSizes();
      await tester.pumpAndSettle();
      expectNavSizes();
    }
    final navRect = tester.getRect(_referenceNav());
    final createSurface =
        find.byKey(const ValueKey('postdee-nav-create-surface'));
    final gesture = await tester.startGesture(
        tester.getCenter(_referenceNavButton('Create post')));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.cancel();
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 30));
      final circle = tester.getRect(createSurface);
      expect(navRect.contains(circle.topLeft), isTrue);
      expect(navRect.contains(circle.bottomRight), isTrue);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom nav motion keeps selection feedback finite without halos',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    for (final entry in _navMotionTabs.entries) {
      await tester.tap(_referenceNavButton(entry.key));
      await tester.pumpAndSettle();
      _expectNavMotionSelection(tester, entry.key);
      for (final slot in _navMotionTabs.values) {
        expect(_navMotionScale(tester, slot), 1);
        for (final transform in [
          _navPressTransform(slot),
          _navMotionKey('lift', slot)
        ]) {
          expect(tester.widget<Transform>(transform).transformHitTests,
              isFalse);
        }
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }
    expect(fixture.drafts.drafts, isEmpty);
    expect(fixture.videoPicks, 0);
  });

  testWidgets(
      'bottom nav motion preserves semantics edge taps and cancellation',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      final calendar = _referenceNavButton('Calendar');
      final bounds = tester.getRect(calendar);
      final loads = fixture.calendarLoads;
      final gesture =
          await tester.startGesture(bounds.topLeft + const Offset(2, 40));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 90));
      expect(_navMotionScale(tester, 1), closeTo(_navMotionDepth(tester, 1), .001));
      expect(tester.getRect(calendar), bounds);
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(fixture.calendarLoads, loads);
      expect(tester.getSemantics(calendar),
          isSemantics(label: 'Calendar', isButton: true, hasTapAction: true));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(_navMotionScale(tester, 1), 1);
      expect(fixture.calendarLoads, loads);
      await tester.tapAt(bounds.bottomRight - const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(fixture.calendarLoads, loads + 1,
          reason: 'One native tap activates the existing calendar once.');
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(tester.getRect(calendar), bounds);
      _expectNavMotionSelection(tester, 'Calendar');
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('bottom nav motion updates selection before the finite visual',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      await tester.tap(_referenceNavButton('Calendar'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(tester.getSemantics(_referenceNavButton('Calendar')),
          isSemantics(isSelected: true, hasTapAction: true));
      expect(tester.getSemantics(_referenceNavButton('Home')),
          isSemantics(isSelected: false));
      await tester.pump(const Duration(milliseconds: 80));
      _expectNavSquare(tester, _navMotionIcon('Calendar'), 22);
      expect(_navMotionLift(tester, 1), inExclusiveRange(-2, 0));
      expect(_navMotionKey('halo', 1), findsNothing);
      expect(_navMotionIconColor(tester, 'Calendar'),
          isNot(AppTheme.textSecondary));
      expect(
          _navMotionIconColor(tester, 'Calendar'), isNot(AppTheme.navActive));
      expect(tester.getSize(_navMotionIndicator()).width, greaterThan(4));
      await tester.pumpAndSettle();
      _expectNavMotionSelection(tester, 'Calendar');
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'bottom nav motion rapid retarget keeps tab state and final target',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final home = tester.state(find.byType(HomeScreen));
    final calendar =
        tester.state(find.byType(CalendarScreen, skipOffstage: false));
    final profile =
        tester.state(find.byType(ProfileScreen, skipOffstage: false));
    await tester.tap(_referenceNavButton('Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final interrupted = _navMotionLift(tester, 4);
    final indicatorX = tester.getCenter(_navMotionIndicator()).dx;
    expect(interrupted, inExclusiveRange(-2, 0));
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pump();
    expect(_navMotionLift(tester, 4), closeTo(interrupted, .0001));
    expect(tester.getCenter(_navMotionIndicator()).dx, closeTo(indicatorX, .1));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    _expectNavMotionSelection(tester, 'Home');
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(tester.state(find.byType(HomeScreen)), same(home));
    expect(tester.state(find.byType(CalendarScreen, skipOffstage: false)),
        same(calendar));
    expect(tester.state(find.byType(ProfileScreen, skipOffstage: false)),
        same(profile));
    for (final label in _navMotionTabs.keys) {
      expect(_referenceNavButton(label), findsOneWidget);
    }
    expect(find.byType(UploaderScreen), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  group('tab fade-through', () {
    Finder fade() => find.byKey(const ValueKey('postdee-tab-fade'));
    RenderPostDeeFade fadeBox(WidgetTester tester) =>
        tester.renderObject<RenderPostDeeFade>(fade());

    void expectAtRest(WidgetTester tester) {
      final box = fadeBox(tester);
      expect(box.opacity, 1);
      expect(box.isFading, isFalse);
      expect(box.debugLayer, isNull,
          reason: 'A resting tab carries no leftover opacity layer.');
    }

    testWidgets('the incoming tab fades in while the nav bar stays put',
        (tester) async {
      final fixture = _NavMotionFixture();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expectAtRest(tester);
      expect(find.descendant(of: fade(), matching: _referenceNav()),
          findsNothing);

      await tester.tap(_referenceNavButton('Calendar'));
      await tester.pump();
      expect(fadeBox(tester).opacity, lessThan(1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(fadeBox(tester).opacity, inExclusiveRange(0, 1));
      expect(fadeBox(tester).isFading, isTrue);
      await tester.pumpAndSettle();
      expectAtRest(tester);
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);

      await tester.tap(_referenceNavButton('Calendar'));
      await tester.pump();
      expect(fadeBox(tester).opacity, 1,
          reason: 'Tapping the open tab again does not animate.');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final block in ['reduced', 'ticker']) {
      testWidgets('with $block motion the tab changes at once',
          (tester) async {
        final fixture = _NavMotionFixture();
        await tester.pumpWidget(fixture.app(
            reduced: block == 'reduced', ticker: block != 'ticker'));
        await tester.pumpAndSettle();
        await tester.tap(_referenceNavButton('Account'));
        await tester.pump();
        expectAtRest(tester);
        expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 5);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a tap on the incoming tab reaches it mid-fade',
        (tester) async {
      final fixture = _NavMotionFixture();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(_referenceNavButton('Calendar'));
      await tester.pumpAndSettle();

      await tester.tap(_referenceNavButton('Home'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(fadeBox(tester).isFading, isTrue);
      await tester.tap(find.bySemanticsLabel('Notifications'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('bottom nav motion reduced start keeps static feedback usable',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app(reduced: true));
    await tester.pumpAndSettle();
    final account = _referenceNavButton('Account');
    final gesture = await tester.startGesture(tester.getCenter(account));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 90));
    expect(_navMotionScale(tester, 4), 1);
    await gesture.up();
    await tester.pump();
    _expectNavMotionSelection(tester, 'Account');
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 5);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final block in ['reduced', 'ticker', 'background']) {
    testWidgets('bottom nav motion $block settles every in-flight feedback',
        (tester) async {
      addTearDown(() => _resumeNavMotion(tester));
      final fixture = _NavMotionFixture();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final shellState = tester.state(find.byType(PostDeeShell));
      final create = _referenceNavButton('Create post');
      final createSurface =
          find.byKey(const ValueKey('postdee-nav-create-surface'));
      final createIdleWidth = tester.getRect(createSurface).width;
      await tester.tap(_referenceNavButton('Account'));
      await tester.pump();
      final ordinaryGesture = await tester.startGesture(
          tester.getCenter(_referenceNavButton('Calendar')),
          pointer: 31);
      final createGesture =
          await tester.startGesture(tester.getCenter(create), pointer: 32);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 90));
      expect(_navMotionScale(tester, 1), closeTo(_navMotionDepth(tester, 1), .001));
      expect(tester.getRect(createSurface).width, lessThan(createIdleWidth));
      expect(_navMotionLift(tester, 4), inExclusiveRange(-2, 0));
      expect(tester.getSize(_navMotionIndicator()).width, greaterThan(4));
      if (block == 'background') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.scheduleForcedFrame();
        await tester.pump();
      } else {
        await tester.pumpWidget(fixture.app(
            reduced: block == 'reduced', ticker: block != 'ticker'));
      }
      _expectNavMotionSelection(tester, 'Account');
      expect(_navMotionScale(tester, 1), 1);
      expect(
          tester.getRect(createSurface).width, closeTo(createIdleWidth, .0001));
      expect(tester.state(find.byType(PostDeeShell)), same(shellState));
      expect(find.byType(UploaderScreen), findsNothing);
      await ordinaryGesture.cancel();
      await createGesture.cancel();
      if (block == 'background') {
        _resumeNavMotion(tester);
        await tester.pump();
      } else {
        await tester.pumpWidget(fixture.app());
      }
      await tester.pump(const Duration(milliseconds: 40));
      _expectNavMotionSelection(tester, 'Account');
      expect(_navMotionScale(tester, 1), 1);
      expect(
          tester.getRect(createSurface).width, closeTo(createIdleWidth, .0001));
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen), findsNothing);
      expect(fixture.drafts.drafts, isEmpty);
      expect(fixture.videoPicks, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'bottom nav motion disposes held controls without stale callbacks',
      (tester) async {
    for (final label in ['Calendar', 'Create post']) {
      final fixture = _NavMotionFixture();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      final loads = fixture.calendarLoads;
      final gesture = await tester
          .startGesture(tester.getCenter(_referenceNavButton(label)));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 90));
      if (label == 'Calendar') {
        expect(_navMotionScale(tester, 1), closeTo(_navMotionDepth(tester, 1), .001));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(fixture.calendarLoads, loads);
      expect(fixture.drafts.drafts, isEmpty);
      expect(fixture.videoPicks, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('bottom nav motion keeps RTL and 2x text at 320dp in $mode',
        (tester) async {
      tester.view.physicalSize = const Size(320, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _NavMotionFixture(mode: mode);
      await tester
          .pumpWidget(fixture.app(direction: TextDirection.rtl, textScale: 2));
      await tester.pumpAndSettle();
      final bounds = {
        for (final label in _navMotionTabs.keys)
          label: tester.getRect(_referenceNavButton(label)),
      };
      expect(
          bounds['Home']!.center.dx, greaterThan(bounds['Account']!.center.dx));
      for (final label in ['Account', 'Calendar', 'Store link', 'Home']) {
        await tester.tap(_referenceNavButton(label));
        await tester.pumpAndSettle();
        _expectNavMotionSelection(tester, label);
        for (final entry in bounds.entries) {
          expect(tester.getRect(_referenceNavButton(entry.key)), entry.value);
          expect(entry.value.width, greaterThanOrEqualTo(48));
          expect(entry.value.height, 84);
        }
        expect(tester.takeException(), isNull);
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('bottom nav motion keeps the center composer visually separate',
      (tester) async {
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    final create = _referenceNavButton('Create post');
    final surface = find.byKey(const ValueKey('postdee-nav-create-surface'));
    final bounds = tester.getRect(create);
    final width = tester.getRect(surface).width;
    for (final effect in ['feedback', 'selection', 'lift', 'halo']) {
      expect(_navMotionKey(effect, 2), findsNothing);
    }
    expect(find.descendant(of: create, matching: find.text('Create post')),
        findsNothing);
    expect(find.descendant(of: create, matching: _navMotionIndicator()),
        findsNothing);
    final decoration =
        tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
    expect(decoration.color, AppTheme.accent);
    expect(decoration.boxShadow ?? const <BoxShadow>[], isEmpty);
    final gesture = await tester.startGesture(bounds.center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getRect(surface).width, closeTo(width * _navMotionDepth(tester, 2), .02));
    expect(tester.getRect(create), bounds);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsOneWidget);
    expect(_referenceNav(), findsNothing);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(tester.getRect(create), bounds);
    expect(tester.getRect(surface).width, closeTo(width, .01));
    _expectNavMotionSelection(tester, 'Home');
    expect(fixture.videoPicks, 0);
    expect(fixture.drafts.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom nav motion created while paused resumes without replay',
      (tester) async {
    addTearDown(() => _resumeNavMotion(tester));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.scheduleForcedFrame();
    final fixture = _NavMotionFixture();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    _expectNavMotionSelection(tester, 'Home');
    expect(tester.binding.hasScheduledFrame, isFalse);
    _resumeNavMotion(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    _expectNavMotionSelection(tester, 'Home');
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home create shares the guarded composer and awaits its return',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    var returned = false;
    final first = home.onCreatePost!().then((_) => returned = true);
    unawaited(home.onCreatePost!());
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsOneWidget);
    expect(returned, isFalse);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    await first;
    expect(returned, isTrue);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
  });

  testWidgets('Home resumes the persisted draft and excludes another owner',
      (tester) async {
    final languageController = _signInShell();
    final draftStore = _ShellDraftStore();
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'home-owned',
      ownerUserId: 'firebase-user-shell',
      submissionRequestId: 'submit_${List.filled(64, 'a').join()}',
      createdAt: DateTime.utc(2026, 10, 10),
      updatedAt: DateTime.utc(2026, 10, 11),
      videoPath: '/not-present/clip.mp4',
      videoName: 'clip.mp4',
      videoSizeBytes: 128,
      caption: 'ร่างที่บันทึกในเครื่องนี้',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {},
    );
    final otherDraft = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'home-other',
      ownerUserId: 'other-owner',
      submissionRequestId: 'submit_${List.filled(64, 'b').join()}',
      createdAt: DateTime.utc(2026, 10, 10),
      updatedAt: DateTime.utc(2026, 10, 12),
      videoPath: '/not-present/other.mp4',
      videoName: 'other.mp4',
      videoSizeBytes: 128,
      caption: 'ข้อมูลบัญชีอื่น',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {},
    );
    draftStore.drafts.addAll({draft.id: draft, otherDraft.id: otherDraft});
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: draftStore,
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    expect(await home.loadDrafts!(), [draft]);
    await home.onResumeDraft!(otherDraft);
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsNothing);
    final resume = home.onResumeDraft!(draft);
    await tester.pumpAndSettle();
    expect(
      tester.widget<UploaderScreen>(find.byType(UploaderScreen)).initialDraftId,
      draft.id,
    );
    expect(find.text("This draft's video could not be found on this device."),
        findsWidgets);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    await resume;
  });

  for (final languageCode in ['th', 'en']) {
    for (final captioned in [true, false]) {
      testWidgets(
          'Home names a ${captioned ? 'captioned' : 'captionless'} clip set '
          'from its record in $languageCode', (tester) async {
        final languageController = _signInShell();
        final store = _CountingClipGroupStore();
        final partTime = DateTime.utc(2026, 10, 10, 12);
        final recordTime = DateTime.utc(2026, 10, 12, 12, 2);
        PublishDraft part(String id, {bool source = false}) => PublishDraft(
              version: publishDraftManifestVersion,
              id: id,
              ownerUserId: 'firebase-user-shell',
              submissionRequestId: 'submit_${List.filled(64, 'c').join()}',
              createdAt: partTime,
              updatedAt: partTime,
              videoPath: '/not-present/$id.mp4',
              videoName: 'source.mp4',
              videoSizeBytes: 128,
              caption: '',
              aiGuidance: '',
              watermarkEnabled: false,
              platformApiValues: const {'TIKTOK'},
              clipGroupId: 'set',
              isClipGroupSource: source,
            );
        store.drafts.addAll({
          'source': part('source', source: true),
          'part-1': part('part-1'),
        });
        store.groups['set'] = ClipGroupDraft(
          id: 'set',
          ownerUserId: 'firebase-user-shell',
          sourceDraftId: 'source',
          title: 'source.mp4',
          sharedCaption: captioned ? 'rfdd' : '',
          deliveryMode: ClipGroupDeliveryMode.immediate,
          createdAt: partTime,
          updatedAt: recordTime,
          revision: 1,
          items: [
            ClipGroupItem(
                draftId: 'part-1',
                index: 0,
                sourceStartSeconds: 0,
                sourceEndSeconds: 60,
                platformApiValues: const {'TIKTOK'}),
          ],
        );
        await tester.pumpWidget(_shellApp(
            PostDeeShell(
              languageController: languageController,
              uploaderDraftStore: store,
              loadRecentPosts: () async => const [],
              loadScheduledPosts: () async => const [],
              loadSocialConnections: () async => const [],
            ),
            languageCode: languageCode));
        await tester.pumpAndSettle();
        final thai = languageCode == 'th';
        final expected = captioned
            ? 'rfdd'
            : draftSaveTimeTitle(
                draftSavedAtLabel(recordTime, now: DateTime.now(), thai: thai),
                isGroup: true,
                thai: thai);
        expect(find.text(expected), findsOneWidget);
        expect(
            find.text(draftSaveTimeTitle(
                draftSavedAtLabel(partTime, now: DateTime.now(), thai: thai),
                isGroup: true,
                thai: thai)),
            findsNothing);
        // One refresh reads the clip-set records once, with the drafts.
        expect(store.clipGroupReads, 1);
        final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
        expect(home.loadClipGroups, isNotNull);
        final resume = home.onResumeDraft!(store.drafts['source']!);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<UploaderScreen>(find.byType(UploaderScreen))
              .initialDraftId,
          'source',
        );
        await tester.tap(find.byKey(const ValueKey('uploader-close')));
        await tester.pumpAndSettle();
        await resume;
      });
    }
  }

  testWidgets('Home shows a clip set made in the composer as soon as it closes',
      (tester) async {
    final languageController = _signInShell();
    final store = _CountingClipGroupStore();
    PublishDraft part(String id, String group, DateTime time,
            {bool source = false}) =>
        PublishDraft(
          version: publishDraftManifestVersion,
          id: id,
          ownerUserId: 'firebase-user-shell',
          submissionRequestId: 'submit_${List.filled(64, 'd').join()}',
          createdAt: time,
          updatedAt: time,
          videoPath: '/not-present/$id.mp4',
          videoName: 'source.mp4',
          videoSizeBytes: 128,
          caption: '',
          aiGuidance: '',
          watermarkEnabled: false,
          platformApiValues: const {'TIKTOK'},
          clipGroupId: group,
          isClipGroupSource: source,
        );
    void addSet(String id, String caption, DateTime time) {
      store.drafts.addAll({
        '$id-source': part('$id-source', id, time, source: true),
        '$id-part': part('$id-part', id, time),
      });
      store.groups[id] = ClipGroupDraft(
        id: id,
        ownerUserId: 'firebase-user-shell',
        sourceDraftId: '$id-source',
        title: 'source.mp4',
        sharedCaption: caption,
        deliveryMode: ClipGroupDeliveryMode.immediate,
        createdAt: time,
        updatedAt: time,
        revision: 1,
        items: [
          ClipGroupItem(
              draftId: '$id-part',
              index: 0,
              sourceStartSeconds: 0,
              sourceEndSeconds: 60,
              platformApiValues: const {'TIKTOK'}),
        ],
      );
    }

    addSet('older', 'ชุดเดิม', DateTime.utc(2026, 10, 10, 12));
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: store,
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    expect(find.text('ชุดเดิม'), findsOneWidget);

    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final composer = home.onCreatePost!();
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsOneWidget);
    // The composer splits a clip while it is open.
    addSet('newer', 'ชุดใหม่', DateTime.utc(2026, 10, 12, 12));
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    await composer;

    expect(find.byType(UploaderScreen), findsNothing);
    expect(find.text('ชุดใหม่'), findsOneWidget);
    expect(find.text('ชุดเดิม'), findsNothing);
  });

  testWidgets('Home clip-set records stay with the signed-in owner',
      (tester) async {
    final languageController = _signInShell();
    final store = _CountingClipGroupStore();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: store,
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    PostDeeAuthSessionStore.instance.clear();
    expect(await home.loadClipGroups!(), isEmpty);
  });

  testWidgets('a failed post reopens one guarded composer with its content',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final again = home.onPostAgain!(PostAgainRequest(
        caption: 'Retained caption', platformApiValues: const {'TIKTOK'}));
    unawaited(home.onPostAgain!(PostAgainRequest(
        caption: 'Duplicate', platformApiValues: const {'YOUTUBE_SHORTS'})));
    await tester.pumpAndSettle();
    final composer = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(composer.initialCaption, 'Retained caption');
    expect(composer.initialPlatformApiValues, {'TIKTOK'});
    expect(composer.initialDraftId, isNull);
    expect(composer.initialVideoPath, isNull);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    await again;
    expect(find.byType(UploaderScreen), findsNothing);
  });

  // Review 2026-12-10 (finding 1): a retry of Account 2's failed post opened
  // the composer without its account, so it posted to Account 1.
  testWidgets('post again from a failed post keeps its account set',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final failed = PostSummaryResult(
      id: 'shop-two-post', caption: 'Fresh vegetables',
      videoS3Key: 'old-upload', platforms: const ['INSTAGRAM_REELS'],
      status: 'FAILED', createdAt: DateTime(2026, 12, 10), accountSet: 2,
      platformResults: const [PostPlatformResult(postId: 'shop-two-post',
          platform: 'INSTAGRAM_REELS', status: 'FAILED')],
    );
    unawaited(Navigator.of(tester.element(find.byType(HomeScreen))).push<void>(
        MaterialPageRoute(builder: (_) => PostDetailScreen(
          post: failed, refreshOnOpen: false, loadPost: (_) async => failed,
          onPostAgain: home.onPostAgain,
        ))));
    await tester.pumpAndSettle();
    final again = find.byKey(const ValueKey('post-detail-post-again'));
    await tester.ensureVisible(again);
    await tester.pumpAndSettle();
    await tester.tap(again);
    await tester.pumpAndSettle();
    final composer = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(composer.initialAccountSet, 2);
    expect(composer.initialAccountSetRequired, isTrue);
    expect(composer.initialCaption, 'Fresh vegetables');
    expect(composer.initialPlatformApiValues, {'INSTAGRAM_REELS'});
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('post again from a post without an account set keeps the '
      'current choice', (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final again = home.onPostAgain!(PostAgainRequest(
        caption: 'Older post', platformApiValues: const {'TIKTOK'}));
    await tester.pumpAndSettle();
    final composer = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(composer.initialAccountSet, isNull);
    expect(composer.initialAccountSetRequired, isFalse);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    await again;
  });

  testWidgets('post-again Finish closes the old failed detail; Cancel returns to it',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final failed = PostSummaryResult(
      id: 'old-failed-post', caption: 'Retry this caption',
      videoS3Key: 'old-upload', platforms: const ['TIKTOK'], status: 'FAILED',
      createdAt: DateTime(2026, 11, 1),
      platformResults: const [PostPlatformResult(postId: 'old-failed-post',
          platform: 'TIKTOK', status: 'FAILED')],
    );
    unawaited(Navigator.of(tester.element(find.byType(HomeScreen))).push<void>(
        MaterialPageRoute(builder: (_) => PostDetailScreen(
          post: failed, refreshOnOpen: false, loadPost: (_) async => failed,
          onPostAgain: home.onPostAgain,
        ))));
    await tester.pumpAndSettle();
    final again = find.byKey(const ValueKey('post-detail-post-again'));
    await tester.ensureVisible(again);
    await tester.pumpAndSettle();
    await tester.tap(again);
    await tester.pumpAndSettle();
    final cancelled = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsOneWidget);
    expect(find.byType(UploaderScreen), findsNothing);

    await tester.ensureVisible(again);
    await tester.pumpAndSettle();
    await tester.tap(again);
    await tester.pumpAndSettle();
    final active = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    // Completion from the cancelled attempt must not pop the new composer.
    cancelled.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsOneWidget);
    active.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsNothing);
    expect(find.byType(PostDetailScreen), findsNothing);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(_referenceNav(), findsOneWidget);
  });

  testWidgets('a request captured before an account change cannot open a composer',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final request = PostAgainRequest(
        caption: 'Other account content', platformApiValues: const {'TIKTOK'});
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: 'replacement-owner', idToken: 'replacement-token'));
    await home.onPostAgain!(request);
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsNothing);
  });

  testWidgets('Home calendar action reuses the existing calendar tab',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final calendarState = tester.state(
      find.byType(CalendarScreen, skipOffstage: false),
    );
    tester.widget<HomeScreen>(find.byType(HomeScreen)).onOpenCalendar!();
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
    expect(tester.state(find.byType(CalendarScreen)), same(calendarState));
    expect(_referenceNav(), findsOneWidget);
  });

  testWidgets('English Home Manage opens connections and refreshes on return',
      (tester) async {
    final languageController = _signInShell();
    var connectionReads = 0;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async {
        connectionReads++;
        return const [];
      },
    )));
    await tester.pumpAndSettle();
    expect(connectionReads, 1);
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final manage = find.byKey(const ValueKey('home-manage-connections'));
    await tester.ensureVisible(manage);
    await tester.pumpAndSettle();
    // With nothing connected yet the action reads as the next step.
    expect(find.descendant(of: manage, matching: find.text('Connect')),
        findsOneWidget);
    await tester.tap(manage);
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionsScreen), findsOneWidget);
    expect(find.text('Connect channels'), findsOneWidget);
    expect(
      tester
          .widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false))
          .isActive,
      isFalse,
    );
    home.onOpenConnections!();
    await home.onCreatePost!();
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionsScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
    expect(connectionReads, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionsScreen), findsNothing);
    expect(tester.widget<HomeScreen>(find.byType(HomeScreen)).isActive, isTrue);
    expect(connectionReads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home state is replaced when the signed-in owner changes',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final previousState = tester.state(find.byType(HomeScreen));
    PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(userId: 'new-home-owner', idToken: 'new-token'),
    );
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(HomeScreen)), isNot(same(previousState)));
    expect(find.byKey(const ValueKey('home-new-home-owner')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home upcoming loader excludes explicitly foreign-owned posts',
      (tester) async {
    final languageController = _signInShell();
    ScheduledPostResult scheduled(String id, String? owner) =>
        ScheduledPostResult(
          id: id,
          userId: owner,
          caption: id,
          videoS3Key: '$id.mp4',
          platforms: const ['YOUTUBE_SHORTS'],
          scheduledAt: DateTime.utc(2027, 1, 1),
          status: 'QUEUED',
          createdAt: DateTime.utc(2026, 10, 11),
        );
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => [
        scheduled('mine', 'firebase-user-shell'),
        scheduled('foreign', 'other-owner'),
        scheduled('legacy', null),
      ],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    final posts = await home.loadScheduledPosts!();
    expect(posts.map((post) => post.id), ['mine', 'legacy']);
    expect(find.text('foreign'), findsNothing);
  });

  for (final origin in ['Home', 'Account', 'Calendar']) {
    testWidgets(
        '$origin composer return refreshes only the visible package snapshot',
        (tester) async {
      final languageController = _signInShell();
      var isPro = true;
      var subscriptionLoads = 0;
      await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: languageController,
        uploaderDraftStore: _ShellDraftStore(),
        loadRecentPosts: () async => const [],
        loadScheduledPosts: () async => const [],
        loadSocialConnections: () async => const [],
        loadSubscription: () async {
          subscriptionLoads++;
          return SubscriptionStatusResult(
            userId: 'firebase-user-shell',
            plan: isPro ? 'PRO' : 'BASIC',
            status: isPro ? 'ACTIVE' : 'INACTIVE',
            monthlyPostLimit: isPro ? 250 : 3,
            remainingPostsThisMonth: isPro ? 250 : 0,
            canSchedule: isPro,
            canUseAiCaptions: isPro,
            canUseAnalytics: isPro,
          );
        },
      )));
      await tester.pumpAndSettle();
      final home = find.byType(HomeScreen, skipOffstage: false);
      final profile = find.byType(ProfileScreen, skipOffstage: false);
      final homeState = tester.state(home);
      final profileState = tester.state(profile);
      await tester.tap(_referenceNavButton(origin));
      await tester.pumpAndSettle();
      final loadsBeforeComposer = subscriptionLoads;
      await tester.tap(_referenceNavButton('Create post'));
      await tester.pumpAndSettle();
      expect(subscriptionLoads, loadsBeforeComposer);

      isPro = false;
      await tester.tap(find.byKey(const ValueKey('uploader-close')));
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
      expect(tester.state(home), same(homeState));
      expect(tester.state(profile), same(profileState));
      expect(subscriptionLoads,
          loadsBeforeComposer + (origin == 'Calendar' ? 0 : 1));
      if (origin == 'Home') {
        expect(find.text('Basic plan'), findsOneWidget);
        expect(find.text('0 post credits left'), findsOneWidget);
        expect(find.text('Pro plan'), findsNothing);
      } else if (origin == 'Account') {
        expect(find.byKey(const ValueKey('profile-plan-free')), findsOneWidget);
        expect(find.textContaining('Monthly: 0 of 3 left'), findsOneWidget);
        expect(find.text('Pro plan', skipOffstage: false), findsOneWidget);
      } else {
        expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
        expect(find.text('Pro plan', skipOffstage: false), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'shares fresh package and quota across profile paywall returns and tab activation',
      (tester) async {
    final languageController = _signInShell();
    var backend = const SubscriptionStatusResult(
      userId: 'firebase-user-shell',
      plan: 'FREE',
      status: 'ACTIVE',
      monthlyPostLimit: 3,
      remainingPostsThisMonth: 0,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );
    final loadedPlans = <String>[];
    await tester.pumpWidget(_shellApp(PostDeeShell(
      uploaderDraftStore: _ShellDraftStore(),
      languageController: languageController,
      loadRecentPosts: () async => const [],
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
      loadSubscription: () async {
        loadedPlans.add(backend.plan);
        return backend;
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Basic plan'), findsOneWidget);
    expect(find.text('0 post credits left'), findsOneWidget);

    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final viewPlans = find.byKey(const ValueKey('profile-view-plans'));
    await tester.scrollUntilVisible(
      viewPlans,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ProfileScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-plan-free')), findsOneWidget);
    expect(find.textContaining('Monthly: 0 of 3 left'), findsOneWidget);

    final loadsBeforePaywall = loadedPlans.length;
    await tester.tap(viewPlans);
    await tester.pumpAndSettle();
    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(
        find.byKey(const ValueKey('paywall-subscription-error')), findsNothing);
    expect(loadedPlans.length, greaterThan(loadsBeforePaywall));
    backend = const SubscriptionStatusResult(
      userId: 'firebase-user-shell',
      plan: 'PRO',
      status: 'ACTIVE',
      monthlyPostLimit: 250,
      remainingPostsThisMonth: 247,
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: true,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-plan-pro')), findsOneWidget);
    expect(find.textContaining('Monthly: 247 of 250 left'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-plan-free')), findsNothing);

    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Pro plan'), findsOneWidget);
    expect(find.text('247 post credits left'), findsOneWidget);

    backend = const SubscriptionStatusResult(
      userId: 'firebase-user-shell',
      plan: 'BASIC',
      status: 'ACTIVE',
      monthlyPostLimit: 3,
      remainingPostsThisMonth: 2,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-plan-free')), findsOneWidget);
    expect(find.textContaining('Monthly: 2 of 3 left'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-plan-pro')), findsNothing);
    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Basic plan'), findsOneWidget);
    expect(find.text('2 post credits left'), findsOneWidget);
    expect(loadedPlans, containsAll(['FREE', 'PRO', 'BASIC']));
    expect(PostDeeAuthSessionStore.instance.session.stableUserId,
        'firebase-user-shell');
    expect(tester.takeException(), isNull);
  });

  testWidgets('email form provides safe password recovery feedback',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    PostDeeAuthSessionStore.instance.clear();
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    addTearDown(language.dispose);
    final gateway = _ShellEmailRecoveryGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
        uploaderDraftStore: _ShellDraftStore(),
        languageController: language,
        emailAuthGateway: gateway)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login-email-sign-in')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, ' seller@example.com ');
    await tester.tap(find.byKey(const ValueKey('email-forgot-password')));
    await tester.pumpAndSettle();
    expect(gateway.resets, ['seller@example.com']);
    expect(
      find.text(
        'If an account exists for this email, you will receive a password reset link. Check your inbox and spam folder.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('login legal links open the existing legal documents',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    PostDeeAuthSessionStore.instance.clear();
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    addTearDown(language.dispose);
    await tester.pumpWidget(_shellApp(PostDeeShell(
        uploaderDraftStore: _ShellDraftStore(), languageController: language)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login-terms')));
    await tester.tap(find.byKey(const ValueKey('login-terms')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
            .document,
        PostDeeLegalDocuments.termsOfService);
    expect(find.text('Terms of service'), findsOneWidget);
    expect(find.textContaining('Facebook Page Reels'), findsOneWidget);
    expect(find.textContaining('Full terms: https://postdee.link/terms/en'), findsOneWidget);
    expect(find.text('ข้อกำหนดการใช้บริการ'), findsNothing);
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login-privacy')));
    await tester.tap(find.byKey(const ValueKey('login-privacy')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
            .document,
        PostDeeLegalDocuments.privacyPolicy);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.textContaining('Drafts on this device'), findsOneWidget);
    expect(find.textContaining('Full policy: https://postdee.link/privacy/en'), findsOneWidget);
    expect(find.text('นโยบายความเป็นส่วนตัว'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-privacy')), findsOneWidget);
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
  });
  testWidgets('a fresh sign-in for the same owner rebuilds the shop screen',
      (tester) async {
    final language = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language, uploaderDraftStore: _ShellDraftStore())));
    await tester.pumpAndSettle();
    final shop = find.byType(LinkInBioScreen, skipOffstage: false);
    final before = tester.state(shop);
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'firebase-user-shell', idToken: 'new-token'));
    await tester.pumpAndSettle();
    expect(identical(tester.state(shop), before), isFalse);
  });

  testWidgets(
      'a late bell initialization cannot open notifications for a later account',
      (tester) async {
    final language = _signInShell();
    final ready = Completer<void>();
    final gateway = _FakePushMessagingGateway()..initialization = ready.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        pushMessagingGateway: gateway)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pump();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'b', idToken: 'b'));
    ready.complete();
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsNothing);
  });

  testWidgets('account transitions clear the shared notification history',
      (tester) async {
    final language = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language, uploaderDraftStore: _ShellDraftStore())));
    await tester.pumpAndSettle();
    PostDeeNotificationCenter.instance.add(PostDeeNotification(
        title: 'private A', body: 'body', receivedAt: DateTime(2026)));
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'b', idToken: 'b'));
    expect(PostDeeNotificationCenter.instance.items, isEmpty);
  });

  testWidgets('late account deletion cannot sign out a replacement account',
      (tester) async {
    final language = _signInShell();
    final deleted = Completer<void>();
    var cleanupCalls = 0;
    await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        checkAccountDeletionReady: () async => true,
        deleteAccount: () => deleted.future,
        deleteLocalPublishDrafts: () async {
          cleanupCalls++;
        })));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(button, 400,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    tester
        .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Delete account permanently'))
        .onPressed!();
    await tester.pump();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'b', idToken: 'b'));
    deleted.complete();
    await tester.pumpAndSettle();
    expect(PostDeeAuthSessionStore.instance.session.userId, 'b');
    expect(cleanupCalls, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets(
      'a session switch during local deletion cleanup preserves the replacement account pending purchase',
      (tester) async {
    final language = _signInShell();
    final cleanupStarted = Completer<void>();
    final releaseCleanup = Completer<void>();
    await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        checkAccountDeletionReady: () async => true,
        deleteAccount: () async {},
        deleteLocalPublishDrafts: () async {
          cleanupStarted.complete();
          await releaseCleanup.future;
        })));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(button, 400,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    tester
        .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Delete account permanently'))
        .onPressed!();
    await tester.pump();
    await cleanupStarted.future;
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'replacement-owner', idToken: 'dummy-b'));
    final replacement = SharedPreferencesAddonPendingStore();
    await replacement.save(AddonPendingRecord(
        productId: 'postdee_post100_caption50', intentId: 'keep-owner-b'));
    releaseCleanup.complete();
    await tester.pumpAndSettle();
    expect((await replacement.load())!.intentId, 'keep-owner-b');
    expect(
        PostDeeAuthSessionStore.instance.session.userId, 'replacement-owner');
  });
  testWidgets('opens one full screen composer without a hidden uploader',
      (tester) async {
    final languageController = _signInShell();
    var connectionLoads = 0;
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
          languageController: languageController,
          uploaderDraftStore: _ShellDraftStore(),
          loadSocialConnections: () async {
            connectionLoads += 1;
            return const [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
    expect(connectionLoads, 1,
        reason:
            'Home reads the connection summary without creating an uploader.');

    final createAction = tester
        .widget<Semantics>(
          _referenceNavButton('Create post'),
        )
        .properties
        .onTap!;
    createAction();
    createAction();
    await tester.pumpAndSettle();

    expect(find.byType(UploaderScreen, skipOffstage: false), findsOneWidget);
    expect(_referenceNav(), findsNothing);
    expect(connectionLoads, 2,
        reason:
            'Only the visible composer makes an additional connection read.');
    expect(
      ModalRoute.of(tester.element(find.byType(UploaderScreen)))?.settings.name,
      '/create-post',
    );
    expect(find.byKey(const ValueKey('uploader-close')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
  });

  testWidgets(
      'calendar hands immediate partial activity to detail without a fake schedule',
      (tester) async {
    final languageController = _signInShell();
    final now = DateTime.now();
    final post = CalendarPostResult(
        id: 'immediate-partial',
        caption: 'Immediate partial',
        userId: 'firebase-user-shell',
        videoS3Key: 'uploads/clip.mp4',
        platforms: const ['YOUTUBE_SHORTS'],
        status: 'PARTIAL_PUBLISHED',
        createdAt: now,
        publishedAt: now);
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      loadCalendarPosts: () async => [post],
      uploaderDraftStore: _ShellDraftStore(),
    )));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    final calendar = tester.widget<CalendarScreen>(find.byType(CalendarScreen));
    calendar.onOpenCalendarPostDetail!(post);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<PostDetailScreen>(find.byType(PostDetailScreen));
    expect(detail.post.id, post.id);
    expect(detail.post.scheduledAt, isNull);
    expect(detail.post.status, 'PARTIAL_PUBLISHED');
  });

  testWidgets('calendar starts the composer and returns to the same calendar',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
          languageController: languageController,
          uploaderDraftStore: _ShellDraftStore(),
          loadScheduledPosts: () async => const [],
          loadSocialConnections: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    final calendarState = tester.state(find.byType(CalendarScreen));
    final calendar = tester.widget<CalendarScreen>(find.byType(CalendarScreen));
    calendar.onAddPost!();
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsNothing);
    expect(find.byType(UploaderScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
    expect(tester.state(find.byType(CalendarScreen)), same(calendarState));
  });

  testWidgets('calendar passes the chosen date into a new composer',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    final calendarState = tester.state(find.byType(CalendarScreen));
    final calendar = tester.widget<CalendarScreen>(find.byType(CalendarScreen));
    final today = DateTime.now();
    final chosen = DateTime(today.year, today.month, today.day + 3);
    calendar.onAddPostForDate!(chosen);
    await tester.pumpAndSettle();
    final uploader = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(uploader.initialScheduleDate, chosen);
    expect(uploader.initialDraftId, isNull);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
    expect(tester.state(find.byType(CalendarScreen)), same(calendarState));
  });

  testWidgets('calendar passes the account set on screen into a new composer',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadScheduledPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    final calendar = tester.widget<CalendarScreen>(find.byType(CalendarScreen));
    expect(calendar.loadSocialConnections, isNotNull);
    final today = DateTime.now();
    final chosen = DateTime(today.year, today.month, today.day + 2);
    calendar.onAddPostForDateInAccountSet!(chosen, 2);
    await tester.pumpAndSettle();
    final uploader = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(uploader.initialScheduleDate, chosen);
    expect(uploader.initialAccountSet, 2);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
  });

  testWidgets('composer callbacks close only their own active route',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
          languageController: languageController,
          uploaderDraftStore: _ShellDraftStore(),
          loadSocialConnections: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    final oldUploader = tester.widget<UploaderScreen>(
      find.byType(UploaderScreen),
    );
    oldUploader.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);

    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    oldUploader.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(find.byType(UploaderScreen), findsOneWidget);
    expect(_referenceNav(), findsNothing);
    final activeUploader = tester.widget<UploaderScreen>(
      find.byType(UploaderScreen),
    );
    activeUploader.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('owner changes close ordinary private routes above the shell',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(
      _shellApp(PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController)),
    );
    await tester.pumpAndSettle();
    final profile = tester.widget<ProfileScreen>(
      find.byType(ProfileScreen, skipOffstage: false),
    );
    profile.onOpenTemplates();
    await tester.pumpAndSettle();
    expect(find.byType(TemplatesScreen), findsOneWidget);

    PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'refreshed-id-token',
        email: 'seller@example.com',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TemplatesScreen), findsOneWidget);

    unawaited(
        Navigator.of(tester.element(find.byType(TemplatesScreen))).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Private child route')),
      ),
    ));
    await tester.pumpAndSettle();
    PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(
        userId: 'different-shell-user',
        idToken: 'different-id-token',
        email: 'other@example.com',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TemplatesScreen, skipOffstage: false), findsNothing);
    expect(find.text('Private child route', skipOffstage: false), findsNothing);
    expect(_referenceNav(), findsOneWidget);
    expect(ModalRoute.of(tester.element(_referenceNav()))?.isFirst, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing the signed-in owner closes the active composer',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
          languageController: languageController,
          uploaderDraftStore: _ShellDraftStore(),
          loadSocialConnections: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    final oldUploader = tester.widget<UploaderScreen>(
      find.byType(UploaderScreen),
    );
    unawaited(
        Navigator.of(tester.element(find.byType(UploaderScreen))).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Composer child route')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Composer child route'), findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(
        userId: 'different-shell-user',
        idToken: 'different-id-token',
        email: 'other@example.com',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(UploaderScreen, skipOffstage: false), findsNothing);
    expect(find.text('Composer child route'), findsNothing);
    expect(_referenceNav(), findsOneWidget);
    oldUploader.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(_referenceNav(), findsOneWidget);
  });

  for (final width in const [360.0, 393.0]) {
    for (final textScale in const [1.45, 2.0]) {
      testWidgets(
          'login actions fit ${width}dp with ${textScale}x accessibility text',
          (tester) async {
        SharedPreferences.setMockInitialValues({
          'postdee_onboarding_seen': true,
        });
        tester.view.physicalSize = Size(width, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sessionStore = PostDeeAuthSessionStore.instance;
        final languageController = PostDeeLanguageController(
          initialLocale: const Locale('th'),
        );
        sessionStore.clear();
        addTearDown(sessionStore.clear);
        addTearDown(languageController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('th'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            localizationsDelegates: const [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: PostDeeLocalizations.supportedLocales,
            home: PostDeeShell(
                uploaderDraftStore: _ShellDraftStore(),
                languageController: languageController),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('เข้าสู่ระบบด้วย Google'), findsOneWidget);
        final googleButton = find.ancestor(
          of: find.byKey(const ValueKey('google-sign-in-logo')),
          matching: find.byType(FilledButton),
        );
        expect(tester.getSize(googleButton).height, greaterThanOrEqualTo(54));
        expect(tester.takeException(), isNull);

        final scrollable = find.byType(SingleChildScrollView);
        for (var attempt = 0; attempt < 8; attempt += 1) {
          await tester.drag(scrollable, const Offset(0, -260));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.text('เข้าสู่ระบบด้วยอีเมล'), findsOneWidget);
      });
    }
  }

  testWidgets('language switches refresh the registered token for the current session',
      (tester) async {
    final language = _signInShell();
    final registrations = <String>[];
    final gateway = FirebasePushMessagingGateway(
      client: _ShellFirebaseMessagingClient(),
      sessionStore: PostDeeAuthSessionStore.instance,
      center: PostDeeNotificationCenter(),
      registerBoundToken: (_, binding) async {
        binding.ensureCurrent();
        registrations.add(language.locale!.languageCode);
      },
    );
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    expect(registrations, ['en']);
    await language.setLocale(const Locale('th'));
    await tester.pumpAndSettle();
    expect(registrations, ['en', 'th']);
    await language.setLocale(const Locale('vi'));
    await tester.pumpAndSettle();
    await language.setLocale(const Locale('fil', 'PH'));
    await tester.pumpAndSettle();
    expect(registrations, ['en', 'th', 'vi', 'tl']);
    PostDeeAuthSessionStore.instance.clear();
    await language.setLocale(const Locale('en'));
    await tester.pumpAndSettle();
    expect(registrations, ['en', 'th', 'vi', 'tl']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first entry asks for notifications once on this phone',
      (tester) async {
    final language = _signInShell(asked: false);
    final first = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      key: const ValueKey('first-launch'),
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: first,
    )));
    await tester.pumpAndSettle();
    expect(first.initializeCalls, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(NotificationEntryPromptStore.askedKey), isTrue);

    // The next launch on the same phone does not ask again.
    final next = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      key: const ValueKey('next-launch'),
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: next,
    )));
    await tester.pumpAndSettle();
    expect(next.initializeCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed entry ask stays quiet and keeps Home usable',
      (tester) async {
    final language = _signInShell(asked: false);
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pump();
    initialization.completeError(StateError('optional push failed'));
    await tester.pumpAndSettle();
    expect(gateway.initializeCalls, 1);
    expect(_referenceNav(), findsOneWidget);
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sign-in screen does not ask for notifications',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    PostDeeAuthSessionStore.instance.clear();
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    addTearDown(language.dispose);
    final gateway = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsNothing);
    expect(gateway.initializeCalls, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(NotificationEntryPromptStore.askedKey), isNull);
  });

  testWidgets('a member already asked at entry is asked again only by the bell',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'postdee_onboarding_seen': true,
      NotificationEntryPromptStore.askedKey: true,
    });
    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    final pushGateway = _FakePushMessagingGateway();
    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          pushMessagingGateway: pushGateway,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(pushGateway.initializeCalls, 0);
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    expect(pushGateway.initializeCalls, 1);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsOneWidget);
  });

  testWidgets(
      'English notification initialization failure shows translated toast',
      (tester) async {
    final language = _signInShell();
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    expect(gateway.initializeCalls, 0);
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pump();
    initialization.completeError(StateError('opaque-notification-error'));
    await tester.pumpAndSettle();
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsOneWidget);
    expect(find.textContaining('opaque-notification-error'), findsNothing);
    expect(gateway.initializeCalls, 1);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bell opens notifications while the permission check runs',
      (tester) async {
    final language = _signInShell();
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    expect(gateway.initializeCalls, 1);
    expect(initialization.isCompleted, isFalse);
    expect(find.byType(NotificationsScreen), findsOneWidget);

    initialization.complete();
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeat bell taps open only one notifications list',
      (tester) async {
    final language = _signInShell();
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();

    final openNotifications =
        tester.widget<HomeScreen>(find.byType(HomeScreen)).onOpenNotifications!;
    openNotifications();
    openNotifications();
    await tester.pump();
    openNotifications();
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen, skipOffstage: false),
        findsOneWidget);
    expect(gateway.initializeCalls, 1);

    initialization.complete();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen, skipOffstage: false), findsNothing);

    // Once closed, the bell opens the list again.
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(gateway.initializeCalls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a late permission failure for an old account shows no toast',
      (tester) async {
    final language = _signInShell();
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);

    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'b', idToken: 'b'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen, skipOffstage: false), findsNothing);
    initialization.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a team reply in the notification list opens the support chat',
      (tester) async {
    final language = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: _FakePushMessagingGateway(),
    )));
    await tester.pumpAndSettle();
    PostDeeNotificationCenter.instance.add(PostDeeNotification(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        receivedAt: DateTime.now(),
        type: supportReplyPushType));
    addTearDown(PostDeeNotificationCenter.instance.clear);

    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The PostDee team replied'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SupportChatScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'the support chat asks for notifications through the shell gateway',
      (tester) async {
    final language = _signInShell();
    final gateway = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('profile-support-chat-row'));
    await tester.scrollUntilVisible(row, 300,
        scrollable: find
            .descendant(
                of: find.byType(ProfileScreen),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final chat =
        tester.widget<SupportChatScreen>(find.byType(SupportChatScreen));
    expect(chat.requestReplyNotifications, isNotNull);
    expect(gateway.initializeCalls, 0, reason: 'opening the chat asks nothing');
    await chat.requestReplyNotifications!();
    expect(gateway.initializeCalls, 1);

    // Optional here, like after a queued post: a failure shows no toast.
    final failure = Completer<void>();
    gateway.initialization = failure.future;
    final pending = chat.requestReplyNotifications!();
    failure.completeError(StateError('offline'));
    await pending;
    await tester.pump();
    expect(gateway.initializeCalls, 2);
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chat opened from a reply notification asks the same way',
      (tester) async {
    final language = _signInShell();
    final gateway = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    PostDeeNotificationCenter.instance.add(PostDeeNotification(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        receivedAt: DateTime.now(),
        type: supportReplyPushType));
    addTearDown(PostDeeNotificationCenter.instance.clear);
    await tester.tap(find.bySemanticsLabel('Notifications'));
    await tester.pumpAndSettle();
    final afterBell = gateway.initializeCalls;
    await tester.tap(find.text('The PostDee team replied'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final chat =
        tester.widget<SupportChatScreen>(find.byType(SupportChatScreen));
    await chat.requestReplyNotifications!();
    expect(gateway.initializeCalls, afterBell + 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Thai notification initialization failure keeps the original toast',
      (tester) async {
    final language = _signInShell();
    await language.setLocale(const Locale('th'));
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        pushMessagingGateway: gateway,
      ),
    ));
    await tester.pumpAndSettle();
    expect(gateway.initializeCalls, 0);
    await tester.tap(find.bySemanticsLabel('แจ้งเตือน'));
    await tester.pump();
    initialization.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('เปิดการแจ้งเตือนไม่สำเร็จ กรุณาลองอีกครั้ง'),
        findsOneWidget);
    expect(gateway.initializeCalls, 1);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final languageCode in ['th', 'en']) {
    testWidgets(
        'real notification registration failure shows $languageCode toast',
        (tester) async {
      final language = _signInShell();
      await language.setLocale(Locale(languageCode));
      var registrations = 0;
      final gateway = FirebasePushMessagingGateway(
        client: _ShellFirebaseMessagingClient(),
        sessionStore: PostDeeAuthSessionStore.instance,
        center: PostDeeNotificationCenter(),
        registerBoundToken: (_, __) async {
          registrations += 1;
          throw StateError('opaque-notification-registration-error');
        },
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        locale: Locale(languageCode),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          languageController: language,
          uploaderDraftStore: _ShellDraftStore(),
          pushMessagingGateway: gateway,
        ),
      ));
      await tester.pumpAndSettle();
      expect(registrations, 1);
      await tester.tap(find.bySemanticsLabel(
          languageCode == 'th' ? 'แจ้งเตือน' : 'Notifications'));
      await tester.pumpAndSettle();

      expect(
          find.text(languageCode == 'th'
              ? 'เปิดการแจ้งเตือนไม่สำเร็จ กรุณาลองอีกครั้ง'
              : 'Could not turn on notifications. Please try again.'),
          findsOneWidget);
      expect(find.textContaining('opaque-notification-registration-error'),
          findsNothing);
      expect(registrations, 2);
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a slow permission answer opens notifications without a failure toast',
      (tester) async {
    final language = _signInShell();
    final answer = Completer<bool>();
    var registrations = 0;
    final gateway = FirebasePushMessagingGateway(
      client: _ShellFirebaseMessagingClient(permissionAnswer: answer.future),
      sessionStore: PostDeeAuthSessionStore.instance,
      center: PostDeeNotificationCenter(),
      registerBoundToken: (_, __) async => registrations += 1,
    );
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    expect(registrations, 0);

    await tester.tap(find.bySemanticsLabel('Notifications'));
    // The first-time system prompt stays open longer than the app's budget.
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    answer.complete(true);
    await tester.pumpAndSettle();

    expect(registrations, 1);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notification failure uses the locale when initialization finishes',
      (tester) async {
    final language = _signInShell();
    await language.setLocale(const Locale('th'));
    final initialization = Completer<void>();
    final gateway = _FakePushMessagingGateway()
      ..initialization = initialization.future;
    final shell = PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    );
    await tester.pumpWidget(AnimatedBuilder(
      animation: language,
      builder: (context, _) => MaterialApp(
        theme: AppTheme.dark,
        locale: language.locale,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: shell,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('แจ้งเตือน'));
    await tester.pump();
    await language.setLocale(const Locale('en'));
    await tester.pumpAndSettle();
    initialization.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Could not turn on notifications. Please try again.'),
        findsOneWidget);
    expect(find.text('เปิดการแจ้งเตือนไม่สำเร็จ กรุณาลองอีกครั้ง'), findsNothing);
    expect(gateway.initializeCalls, 1);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the email sign-in form from the login gate',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    sessionStore.clear();
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    final brandMark = tester.widget<Image>(
      find.byKey(const ValueKey('login-brand-mark')),
    );
    expect(
      (brandMark.image as AssetImage).assetName,
      'assets/images/brand/postdee_mark.png',
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('login-brand-mark-box'))),
      const Size.square(64),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('login-brand-gap'))).width,
      4,
    );

    await tester.tap(find.byKey(const ValueKey('login-email-sign-in')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('email-sign-in-form')), findsOneWidget);
  });

  testWidgets('uses docked bottom navigation in the approved tab order',
      (tester) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BottomNavigationBar), findsNothing);
    final referenceNav =
        find.byKey(const ValueKey('postdee-reference-bottom-nav'));
    expect(referenceNav, findsOneWidget);
    for (final label in [
      'Home',
      'Calendar',
      'Create post',
      'Store link',
      'Account'
    ]) {
      expect(
        find.descendant(
          of: referenceNav,
          matching: find.bySemanticsLabel(label),
        ),
        findsOneWidget,
      );
    }

    final homeX = tester.getCenter(_referenceNavButton('Home')).dx;
    final storeLinkX = tester.getCenter(_referenceNavButton('Store link')).dx;
    final createX = tester.getCenter(_referenceNavButton('Create post')).dx;
    final calendarX = tester.getCenter(_referenceNavButton('Calendar')).dx;
    final accountX = tester.getCenter(_referenceNavButton('Account')).dx;
    expect(homeX, lessThan(calendarX));
    expect(calendarX, lessThan(createX));
    expect(createX, lessThan(storeLinkX));
    expect(storeLinkX, lessThan(accountX));

    final createButton = _referenceNavButton('Create post');
    expect(
      find.descendant(of: referenceNav, matching: find.text('Create post')),
      findsNothing,
      reason: 'The center upload action is icon-only in the approved design.',
    );
    expect(
      tester
          .widget<Tooltip>(find.descendant(
            of: createButton,
            matching: find.byType(Tooltip),
          ))
          .message,
      'Create post',
      reason: 'The unlabeled action keeps its accessible name and tooltip.',
    );
    expect(
      find.descendant(
        of: createButton,
        matching: find.byIcon(Icons.add_rounded),
      ),
      findsOneWidget,
      reason:
          'Create post starts by uploading a video, so use the upload icon.',
    );
    expect(
      find.ancestor(
        of: createButton,
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
      reason: 'The circular create button must not be clipped by the nav.',
    );

    final navSurface = tester.widget<Material>(
      find.byKey(const ValueKey('postdee-nav-surface')),
    );
    expect(navSurface.color, AppTheme.navSurface);
    expect(navSurface.color!.a, 1);
    expect(navSurface.elevation, 0);
    // A flat hairline along the rounded top edge keeps white cards that
    // scroll underneath from merging with the white nav.
    final navShape = navSurface.shape! as RoundedRectangleBorder;
    expect(navShape.side.color, AppTheme.border);
    expect(navShape.side.width, 1);
    expect(
      navShape.borderRadius,
      const BorderRadius.vertical(top: Radius.circular(AppTheme.radiusLg)),
    );
    final hairline = navShape.side.width;
    final surfaceRect = tester.getRect(
      find.byKey(const ValueKey('postdee-nav-surface')),
    );
    final viewportSize =
        tester.view.physicalSize / tester.view.devicePixelRatio;
    final bottomSafeArea =
        tester.view.padding.bottom / tester.view.devicePixelRatio;
    // The surface reaches exactly one hairline past the left, right and
    // bottom screen edges, so only the top edge line is visible.
    expect(surfaceRect.left, -hairline);
    expect(surfaceRect.right, viewportSize.width + hairline);
    expect(surfaceRect.bottom, viewportSize.height + hairline);
    expect(
      tester.getBottomLeft(_referenceNavButton('Home')).dy,
      viewportSize.height - bottomSafeArea,
      reason: 'The opaque surface fills the bottom safe area as well.',
    );
    final outerNav = tester.widget(referenceNav);
    if (outerNav is DecoratedBox && outerNav.decoration is BoxDecoration) {
      expect(
        (outerNav.decoration as BoxDecoration).boxShadow ?? const <BoxShadow>[],
        isEmpty,
      );
    }
    for (final decoratedBox in tester.widgetList<DecoratedBox>(
      find.descendant(of: referenceNav, matching: find.byType(DecoratedBox)),
    )) {
      if (decoratedBox.decoration case final BoxDecoration decoration) {
        expect(decoration.boxShadow ?? const <BoxShadow>[], isEmpty);
      }
    }
    expect(
      find.descendant(of: referenceNav, matching: find.byType(BackdropFilter)),
      findsNothing,
      reason: 'The approved bar has an opaque surface instead of blur.',
    );

    final createSurface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('postdee-nav-create-surface')),
    );
    final createDecoration = createSurface.decoration as BoxDecoration;
    expect(createDecoration.shape, BoxShape.circle);
    expect(createDecoration.color, AppTheme.accent);
    expect(createDecoration.gradient, isNull);
    expect(createDecoration.boxShadow ?? const <BoxShadow>[], isEmpty);
    final navRect = tester.getRect(referenceNav);
    final createRect = tester.getRect(
      find.byKey(const ValueKey('postdee-nav-create-surface')),
    );
    expect(navRect.contains(createRect.topLeft), isTrue);
    expect(navRect.contains(createRect.bottomRight), isTrue);

    const tabIndices = {
      'Home': 0,
      'Calendar': 3,
      'Store link': 1,
      'Account': 5,
    };
    final selectedIndicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    for (final currentTab in tabIndices.entries) {
      await tester.tap(_referenceNavButton(currentTab.key));
      await tester.pumpAndSettle();

      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index,
          currentTab.value);
      expect(selectedIndicator, findsOneWidget);
      for (final label in [...tabIndices.keys, 'Create post']) {
        final button = _referenceNavButton(label);
        expect(
          tester.getSemantics(button),
          isSemantics(
            label: label,
            isButton: true,
            hasTapAction: true,
            isSelected: label == currentTab.key,
            hasSelectedState: true,
          ),
        );
      }
      expect(tester.getSize(selectedIndicator), const Size(4, 4));
      expect(
        tester.getCenter(selectedIndicator).dx,
        closeTo(tester.getCenter(_referenceNavButton(currentTab.key)).dx, 0.1),
        reason: 'The shared running dot settles beneath the selected tab.',
      );
      expect(
        find.descendant(
          of: _referenceNavButton('Create post'),
          matching: selectedIndicator,
        ),
        findsNothing,
        reason: 'The center composer action has no selection dot.',
      );
    }

    // Finishing the composer returns to Home and its selected destination.
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsNothing);
    final uploader = tester.widget<UploaderScreen>(
      find.byType(UploaderScreen),
    );
    expect(uploader.onPublishFinished, isNotNull);
    uploader.onPublishFinished!();
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(_referenceNav(), findsOneWidget);
    expect(selectedIndicator, findsOneWidget);
    for (final label in [...tabIndices.keys, 'Create post']) {
      expect(
        tester.getSemantics(_referenceNavButton(label)),
        isSemantics(isSelected: label == 'Home'),
      );
    }
    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(selectedIndicator, findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
      'running dot slides and stretches before settling on the selected tab',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _shellApp(PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: _signInShell())),
    );
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    final homeX = tester.getCenter(_referenceNavButton('Home')).dx;
    final calendarX = tester.getCenter(_referenceNavButton('Calendar')).dx;
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(tester.getCenter(indicator).dx, closeTo(homeX, 0.1));

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final movingRect = tester.getRect(indicator);
    expect(movingRect.center.dx, greaterThan(homeX));
    expect(movingRect.center.dx, lessThan(calendarX));
    expect(movingRect.width, greaterThan(4));
    expect(movingRect.height, 4);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
    expect(
      tester.getSemantics(_referenceNavButton('Calendar')),
      isSemantics(isSelected: true),
      reason: 'The page and accessibility state update before motion finishes.',
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(tester.getCenter(indicator).dx, closeTo(calendarX, 0.1));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets(
      'running dot retargets rapid taps without jumping or selecting an old tab',
      (tester) async {
    await tester.pumpWidget(
      _shellApp(PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: _signInShell())),
    );
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    await tester.tap(_referenceNavButton('Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final interruptedX = tester.getCenter(indicator).dx;

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pump();
    expect(tester.getCenter(indicator).dx, closeTo(interruptedX, 0.1));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();

    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(
      tester.getCenter(indicator).dx,
      closeTo(tester.getCenter(_referenceNavButton('Home')).dx, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'running dot stays absent in the composer and returns after finishing',
      (tester) async {
    await tester.pumpWidget(
      _shellApp(PostDeeShell(
        languageController: _signInShell(),
        uploaderDraftStore: _ShellDraftStore(),
        loadSocialConnections: () async => const [],
      )),
    );
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsNothing);
    expect(indicator, findsNothing);

    tester
        .widget<UploaderScreen>(find.byType(UploaderScreen))
        .onPublishFinished!();
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(indicator, findsOneWidget);
    await tester.tap(_referenceNavButton('Store link'));
    await tester.pumpAndSettle();
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(
      tester.getCenter(indicator).dx,
      closeTo(tester.getCenter(_referenceNavButton('Store link')).dx, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('running dot updates immediately when animations are disabled',
      (tester) async {
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: _signInShell()),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    await tester.tap(_referenceNavButton('Account'));
    await tester.pump();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 5);
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(
      tester.getCenter(indicator).dx,
      closeTo(tester.getCenter(_referenceNavButton('Account')).dx, 0.1),
    );
    await tester.pump(const Duration(milliseconds: 130));
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('running dot stops when reduced motion is enabled mid-flight',
      (tester) async {
    final shell = PostDeeShell(
        uploaderDraftStore: _ShellDraftStore(),
        languageController: _signInShell());
    await tester.pumpWidget(_shellApp(shell));
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    await tester.tap(_referenceNavButton('Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(indicator).width, greaterThan(4));

    await tester.pumpWidget(_shellApp(shell, disableAnimations: true));
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 5);
    expect(tester.getSize(indicator), const Size(4, 4));
    final accountX = tester.getCenter(_referenceNavButton('Account')).dx;
    expect(tester.getCenter(indicator).dx, closeTo(accountX, 0.1));
    await tester.pump(const Duration(milliseconds: 130));
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(tester.getCenter(indicator).dx, closeTo(accountX, 0.1));

    await tester.pumpWidget(_shellApp(shell));
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(indicator).width, greaterThan(4));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
    expect(tester.getSize(indicator), const Size(4, 4));
    expect(
      tester.getCenter(indicator).dx,
      closeTo(tester.getCenter(_referenceNavButton('Calendar')).dx, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('running dot aligns with RTL tabs at 320dp and 2x text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: _signInShell()),
        textDirection: TextDirection.rtl,
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();
    final indicator =
        find.byKey(const ValueKey('postdee-nav-selected-indicator'));
    expect(
      tester.getCenter(_referenceNavButton('Home')).dx,
      greaterThan(tester.getCenter(_referenceNavButton('Account')).dx),
    );
    for (final label in ['Home', 'Account', 'Home']) {
      await tester.tap(_referenceNavButton(label));
      await tester.pumpAndSettle();
      expect(tester.getSize(indicator), const Size(4, 4));
      expect(
        tester.getCenter(indicator).dx,
        closeTo(tester.getCenter(_referenceNavButton(label)).dx, 0.1),
      );
      expect(tester.getSize(_referenceNavButton(label)).width,
          greaterThanOrEqualTo(48));
      expect(tester.getSize(_referenceNavButton(label)).height,
          greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    }
  });

  for (final disableAnimations in [false, true]) {
    testWidgets(
        'create action keeps its tap target and honors reduced motion $disableAnimations',
        (tester) async {
      await tester.pumpWidget(
        _shellApp(
          PostDeeShell(
            languageController: _signInShell(),
            uploaderDraftStore: _ShellDraftStore(),
            loadSocialConnections: () async => const [],
          ),
          disableAnimations: disableAnimations,
        ),
      );
      await tester.pumpAndSettle();
      final createButton = _referenceNavButton('Create post');
      final createSurface =
          find.byKey(const ValueKey('postdee-nav-create-surface'));
      final hitRect = tester.getRect(createButton);
      final idleWidth = tester.getRect(createSurface).width;
      expect(hitRect.width, greaterThanOrEqualTo(48));
      expect(hitRect.height, greaterThanOrEqualTo(48));
      final gesture = await tester.startGesture(hitRect.center);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getRect(createButton), hitRect);
      expect(find.byType(UploaderScreen), findsNothing);
      if (disableAnimations) {
        expect(tester.getRect(createSurface).width, idleWidth);
      } else {
        expect(tester.getRect(createSurface).width, lessThan(idleWidth));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen), findsOneWidget);
      expect(_referenceNav(), findsNothing);

      await tester.tap(find.byKey(const ValueKey('uploader-close')));
      await tester.pumpAndSettle();
      expect(tester.getRect(createSurface).width, closeTo(idleWidth, 0.1));
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(
        find.descendant(
          of: createButton,
          matching:
              find.byKey(const ValueKey('postdee-nav-selected-indicator')),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'opens profile links from home and nav while keeping navigation visible',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    expect(_referenceNav(), findsOneWidget);
    final linkShortcut =
        find.byKey(const ValueKey('home-link-in-bio-shortcut'));
    await tester.ensureVisible(linkShortcut);
    await tester.tap(linkShortcut);
    await tester.pumpAndSettle();

    final linkTitle = find.byKey(const ValueKey('link-in-bio-title'));
    expect(linkTitle, findsOneWidget);
    expect(find.byKey(const ValueKey('link-in-bio-content')), findsOneWidget);
    // The tab's first page is a tab root, like Home, Calendar and Account.
    expect(find.byKey(const ValueKey('link-in-bio-back')), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(_referenceNav(), findsOneWidget);

    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();

    expect(_referenceNav(), findsOneWidget);
    expect(linkShortcut, findsOneWidget);
    await tester.tap(_referenceNavButton('Store link'));
    await tester.pumpAndSettle();
    expect(linkTitle, findsOneWidget);
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsNothing);
    expect(linkTitle, findsNothing);
    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    expect(linkTitle, findsOneWidget);
  });

  testWidgets('Store link tab title lines up with the Calendar tab title',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    sessionStore.signIn(const AuthSession(
      userId: 'link-title-user',
      idToken: 'link-title-token',
    ));
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    final calendarTitle = tester.getRect(find.text('Post calendar'));
    await tester.tap(_referenceNavButton('Store link'));
    await tester.pumpAndSettle();
    final linkHeader = find.ancestor(
        of: find.byKey(const ValueKey('link-in-bio-title')),
        matching: find.byType(PostDeeScreenHeader));
    expect(linkHeader, findsOneWidget);
    final linkTitle =
        tester.getRect(find.byKey(const ValueKey('link-in-bio-title')));
    expect(linkTitle.left, moreOrLessEquals(calendarTitle.left));
    expect(linkTitle.center.dy,
        moreOrLessEquals(calendarTitle.center.dy, epsilon: 1));
    expect(find.byKey(const ValueKey('link-in-bio-more')), findsOneWidget);
  });

  testWidgets('opens profile from the reference bottom navigation',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    expect(_referenceNavButton('Account'), findsOneWidget);
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();

    // Profile is now a tab, so its content shows with the nav still visible.
    expect(find.text('Account and profile'), findsOneWidget);
    expect(find.text('PostDee Seller'), findsOneWidget);
    expect(_referenceNavButton('Account'), findsOneWidget);
  });

  testWidgets('deletes the account then returns to the login gate',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    const ownerDrafts = SharedPreferencesLinkInBioDraftStore(
      ownerUserId: 'firebase-user-shell',
    );
    const otherDrafts = SharedPreferencesLinkInBioDraftStore(
      ownerUserId: 'another-user',
    );
    await ownerDrafts.saveDraft(LinkInBioDraft.defaults());
    await otherDrafts.saveDraft(LinkInBioDraft.defaults());

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    var deleteCalls = 0;
    final deletionCalls = <String>[];

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    const styleStore = SharedPreferencesCaptionWritingStyleStore();
    await styleStore.save(
      'firebase-user-shell',
      const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(tone: CaptionWritingTone.friendly),
      ),
    );
    final preferences = await SharedPreferences.getInstance();
    const ownerStyleKey =
        'postdee.caption_writing_style.v1.firebase-user-shell';
    const otherStyleKey = 'postdee.caption_writing_style.v1.another-user';
    final otherStyle = jsonEncode(
      const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(tone: CaptionWritingTone.playful),
      ).toJson(),
    );
    await preferences.setString(otherStyleKey, otherStyle);
    // The profile draft and the AI-consent mark of each account.
    const ownerProfileKeys = [
      'postdee.profile.display_name.firebase-user-shell',
      'postdee.profile.store_name.firebase-user-shell',
      'postdee.profile.account_email.firebase-user-shell',
    ];
    for (final key in ownerProfileKeys) {
      await preferences.setString(key, 'owner value');
    }
    await preferences.setString(
        'postdee.profile.display_name.another-user', 'Other name');
    const ownerConsentKey =
        'postdee.ai_caption_consent.v1.firebase-user-shell';
    const otherConsentKey = 'postdee.ai_caption_consent.v1.another-user';
    await preferences.setBool(ownerConsentKey, true);
    await preferences.setBool(otherConsentKey, true);

    final keysBeforeDefaults = preferences.getKeys();
    const defaultsStore = SharedPreferencesPlatformPublishDefaultsStore();
    final defaultsScope = PlatformPublishDefaultsScope.fromConnection(
      apiBaseUrl: 'https://staging.example.test',
      ownerUserId: 'firebase-user-shell',
      platform: SocialPlatform.youtubeShorts,
      connection: const SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        connectionId: 'local-youtube',
        externalAccountId: 'youtube-owner',
      ),
    )!;
    await defaultsStore.save(
      defaultsScope,
      PlatformPublishDefaults.fromSettings(SocialPlatform.youtubeShorts,
          const PlatformPublishSettings(youtubeMadeForKids: false)),
    );
    final rememberedKeys = preferences.getKeys().difference(keysBeforeDefaults);
    expect(rememberedKeys, hasLength(1));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          checkAccountDeletionReady: () async {
            deletionCalls.add('ready');
            return false;
          },
          accountAccessRevoker: _RecordingAccountAccessRevoker(deletionCalls),
          deleteAccount: () async {
            deleteCalls += 1;
            deletionCalls.add('delete');
          },
          loadLocalPublishDraftDeleter: () async {
            deletionCalls.add('capture-local-drafts');
            return () async {
              deletionCalls.add('local-drafts');
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();

    final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(
      deleteButton,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete account permanently'),
        )
        .onPressed!();
    await tester.pumpAndSettle();

    expect(deleteCalls, 1);
    expect(await ownerDrafts.loadDraft(), isNull);
    expect(await otherDrafts.loadDraft(), isNotNull);
    expect(preferences.getString(ownerStyleKey), isNull);
    expect(preferences.getString(otherStyleKey), otherStyle);
    expect(preferences.getKeys().intersection(rememberedKeys), isEmpty);
    for (final key in ownerProfileKeys) {
      expect(preferences.getString(key), isNull, reason: key);
    }
    expect(preferences.getString('postdee.profile.display_name.another-user'),
        'Other name');
    expect(preferences.getBool(ownerConsentKey), isNull);
    expect(preferences.getBool(otherConsentKey), isTrue);
    expect(deletionCalls, [
      'capture-local-drafts',
      'ready',
      'revoke',
      'delete',
      'local-drafts',
    ]);
    // Back on the login gate after the account is removed.
    expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('postdee-undo-toast')),
      findsOneWidget,
    );
    final toastRect = tester.getRect(
      find.byKey(const ValueKey('postdee-undo-toast')),
    );
    final viewSize = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(toastRect.width, greaterThan(0));
    expect(toastRect.height, greaterThan(0));
    expect(toastRect.left, greaterThanOrEqualTo(0));
    expect(toastRect.top, greaterThanOrEqualTo(0));
    expect(toastRect.right, lessThanOrEqualTo(viewSize.width));
    expect(toastRect.bottom, lessThanOrEqualTo(viewSize.height));
    final toast = tester.widget<SnackBar>(
      find.byKey(const ValueKey('postdee-undo-toast')),
    );
    expect(toast.behavior, SnackBarBehavior.floating);
    expect(find.byType(SnackBarAction), findsNothing);
    expect(find.text('Account deleted and signed out'), findsOneWidget);
    expect(find.byKey(const ValueKey('postdee-toast-icon-success')),
        findsOneWidget);
    expect(find.text('Undo'), findsNothing);
    expect(find.text('เลิกทำ'), findsNothing);
  });

  testWidgets(
    'still signs out and warns when local draft cleanup cannot finish',
    (tester) async {
      SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

      final sessionStore = PostDeeAuthSessionStore.instance;
      final languageController = PostDeeLanguageController(
        initialLocale: const Locale('en'),
      );
      sessionStore.signIn(
        const AuthSession(
          userId: 'firebase-user-shell',
          idToken: 'firebase-id-token',
          email: 'seller@example.com',
          displayName: 'PostDee Seller',
        ),
      );
      addTearDown(sessionStore.clear);
      addTearDown(languageController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('en'),
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: PostDeeLocalizations.supportedLocales,
          home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController,
            checkAccountDeletionReady: () async => true,
            deleteAccount: () async {},
            deleteLocalPublishDrafts: () async {
              throw const FileSystemException('disk unavailable');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_referenceNavButton('Account'));
      await tester.pumpAndSettle();
      final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
      await tester.scrollUntilVisible(
        deleteButton,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Delete account permanently'),
          )
          .onPressed!();
      await tester.pumpAndSettle();

      expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
      expect(
        find.text(
          'Account deleted, but some data is still on this phone. Uninstall the app to remove it.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('preserves caption styles when remote account deletion fails',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);
    const styleStore = SharedPreferencesCaptionWritingStyleStore();
    await styleStore.save(
      'firebase-user-shell',
      const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(tone: CaptionWritingTone.friendly),
      ),
    );
    final preferences = await SharedPreferences.getInstance();
    const otherStyleKey = 'postdee.caption_writing_style.v1.another-user';
    final otherStyle = jsonEncode(
      const CaptionWritingStyleProfile(
        style: CaptionWritingStyle(tone: CaptionWritingTone.playful),
      ).toJson(),
    );
    await preferences.setString(otherStyleKey, otherStyle);
    const ownerConsentKey =
        'postdee.ai_caption_consent.v1.firebase-user-shell';
    await preferences.setBool(ownerConsentKey, true);
    var localCleanupCalls = 0;

    await tester.pumpWidget(
      _shellApp(
        PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          checkAccountDeletionReady: () async => true,
          deleteAccount: () async => throw const ApiException(
            'remote cleanup failed',
            statusCode: 503,
            code: 'ACCOUNT_MEDIA_CLEANUP_FAILED',
          ),
          deleteLocalPublishDrafts: () async {
            localCleanupCalls += 1;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(
      deleteButton,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete account permanently'),
        )
        .onPressed!();
    await tester.pumpAndSettle();

    expect(sessionStore.session.stableUserId, 'firebase-user-shell');
    expect(localCleanupCalls, 0);
    expect(
      (await styleStore.load('firebase-user-shell')).style.tone,
      CaptionWritingTone.friendly,
    );
    expect(preferences.getString(otherStyleKey), otherStyle);
    // The account still exists, so its AI consent stays.
    expect(preferences.getBool(ownerConsentKey), isTrue);
    expect(
      find.text('Could not delete your videos. Your account still exists. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('retries deletion without revoking Apple when identity is gone',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    final deletionCalls = <String>[];
    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          checkAccountDeletionReady: () async {
            deletionCalls.add('ready');
            return true;
          },
          accountAccessRevoker: _RecordingAccountAccessRevoker(deletionCalls),
          deleteAccount: () async => deletionCalls.add('delete'),
          deleteLocalPublishDrafts: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(
      deleteButton,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete account permanently'),
        )
        .onPressed!();
    await tester.pumpAndSettle();

    expect(deletionCalls, ['ready', 'delete']);
    expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
  });

  for (final code in [
    'ACCOUNT_DELETION_UNAVAILABLE',
    'ACCOUNT_REAUTHENTICATION_REQUIRED',
    'ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE',
    'ACCOUNT_DELETION_NEEDS_REVIEW',
  ]) {
    testWidgets(
        'does not revoke Apple access when deletion preflight fails: $code',
        (tester) async {
      SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
      final sessionStore = PostDeeAuthSessionStore.instance;
      final languageController = PostDeeLanguageController(
        initialLocale: const Locale('en'),
      );
      final deletionCalls = <String>[];
      sessionStore.signIn(
        const AuthSession(
          userId: 'firebase-user-shell',
          idToken: 'firebase-id-token',
          email: 'seller@example.com',
        ),
      );
      addTearDown(sessionStore.clear);
      addTearDown(languageController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('en'),
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: PostDeeLocalizations.supportedLocales,
          home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController,
            checkAccountDeletionReady: () async {
              deletionCalls.add('ready');
              throw ApiException(
                'unavailable',
                statusCode: switch (code) {
                  'ACCOUNT_REAUTHENTICATION_REQUIRED' => 403,
                  'ACCOUNT_DELETION_NEEDS_REVIEW' => 409,
                  _ => 503,
                },
                code: code,
              );
            },
            accountAccessRevoker: _RecordingAccountAccessRevoker(deletionCalls),
            deleteAccount: () async => deletionCalls.add('delete'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_referenceNavButton('Account'));
      await tester.pumpAndSettle();
      final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
      await tester.scrollUntilVisible(
        deleteButton,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Delete account permanently'),
          )
          .onPressed!();
      await tester.pumpAndSettle();

      expect(deletionCalls, ['ready']);
      expect(sessionStore.session.isSignedIn, isTrue);
      if (code == 'ACCOUNT_DELETION_UNAVAILABLE') {
        expect(find.text('Account deletion is unavailable. Please try again later.'),
            findsOneWidget);
      }
      if (code == 'ACCOUNT_DELETION_NEEDS_REVIEW') {
        expect(
            find.text(
                'Our team needs to check your account before it can be deleted. Nothing has been deleted yet. Please contact the team and we will finish the deletion for you.'),
            findsOneWidget);
      }
    });
  }

  testWidgets('explains how to reauthenticate before retrying deletion',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          checkAccountDeletionReady: () async => false,
          accountAccessRevoker: _RecordingAccountAccessRevoker(<String>[]),
          deleteAccount: () async => throw const ApiException(
            'reauthentication required',
            statusCode: 401,
            code: 'ACCOUNT_REAUTHENTICATION_REQUIRED',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Account'));
    await tester.pumpAndSettle();
    final deleteButton = find.widgetWithText(OutlinedButton, 'Delete account');
    await tester.scrollUntilVisible(
      deleteButton,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete account permanently'),
        )
        .onPressed!();
    await tester.pumpAndSettle();

    expect(
      find.text(
        'For your safety, confirm your identity again. Tap Delete account again and follow the steps.',
      ),
      findsOneWidget,
    );
    expect(sessionStore.session.isSignedIn, isTrue);
  });

  for (final failure in [
    (code: 'ACCOUNT_MEDIA_CLEANUP_UNAVAILABLE',
        text: 'Video deletion is unavailable. Please try again later.'),
    (code: 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE',
        text: 'Channel disconnection is unavailable. Please try again later.'),
    (code: 'ACCOUNT_SOCIAL_CLEANUP_FAILED',
        text: 'Could not disconnect all channels. Your account has not been deleted. Please try again.'),
    (code: 'ACCOUNT_IDENTITY_DELETE_FAILED',
        text: 'Your data was deleted, but your sign-in could not be removed. Please tap Delete account again.'),
    (code: 'UNKNOWN_PROVIDER_CODE', text: 'Could not delete your account. Please try again.'),
  ]) {
    testWidgets('English deletion failure preserves the account: ${failure.code}',
        (tester) async {
      final language = _signInShell();
      var cleanupCalls = 0;
      var deletes = 0;
      await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        checkAccountDeletionReady: () async => true,
        deleteAccount: () async {
          deletes++;
          throw ApiException('Unrecognized provider detail', code: failure.code);
        },
        deleteLocalPublishDrafts: () async => cleanupCalls++,
      )));
      await tester.pumpAndSettle();
      await _confirmEnglishAccountDeletion(tester);
      expect(find.text(failure.text), findsOneWidget);
      expect(PostDeeAuthSessionStore.instance.session.stableUserId,
          'firebase-user-shell');
      expect(deletes, 1);
      expect(cleanupCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  for (final failure in [
    (raw: 'Apple ไม่ส่งรหัสยืนยัน กรุณาลองลบบัญชีอีกครั้ง',
        text: 'Could not confirm with Apple. Please try deleting your account again.'),
    (raw: 'ถอนสิทธิ์ Sign in with Apple ไม่สำเร็จ บัญชียังไม่ถูกลบ กรุณาลองใหม่',
        text: 'Could not revoke Sign in with Apple access. Your account has not been deleted. Please try again.'),
    (raw: 'Unrecognized revocation detail', text: 'Could not delete your account. Please try again.'),
  ]) {
    testWidgets('English deletion revocation failure keeps the account with safe copy: ${failure.raw}',
        (tester) async {
      final language = _signInShell();
      var deletes = 0;
      final calls = <String>[];
      await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        checkAccountDeletionReady: () async => false,
        accountAccessRevoker: _FailingAccountAccessRevoker(failure.raw, calls),
        deleteAccount: () async => deletes++,
        deleteLocalPublishDrafts: () async {},
      )));
      await tester.pumpAndSettle();
      await _confirmEnglishAccountDeletion(tester);
      expect(find.text(failure.text), findsOneWidget);
      expect(deletes, 0);
      expect(calls, ['revoke']);
      expect(PostDeeAuthSessionStore.instance.session.stableUserId,
          'firebase-user-shell');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pending deletion failure uses the current locale', (tester) async {
    final language = _signInShell();
    await language.setLocale(const Locale('th'));
    final result = Completer<void>();
    var deletes = 0;
    final shell = PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      checkAccountDeletionReady: () async => true,
      deleteAccount: () {
        deletes++;
        return result.future;
      },
      deleteLocalPublishDrafts: () async {},
    );
    await tester.pumpWidget(AnimatedBuilder(
      animation: language,
      builder: (context, _) => MaterialApp(
        locale: language.locale,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: shell,
      ),
    ));
    await tester.pumpAndSettle();
    tester.widget<ProfileScreen>(
        find.byType(ProfileScreen, skipOffstage: false)).onDeleteAccount();
    // The progress dialog spins until the result, so pump fixed frames.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(deletes, 1);
    await language.setLocale(const Locale('en'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Deleting your account'), findsOneWidget);
    result.completeError(StateError('opaque-delete-error'));
    await tester.pumpAndSettle();
    expect(find.text('Could not delete your account. Please try again.'),
        findsOneWidget);
    expect(find.textContaining('opaque-delete-error'), findsNothing);
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isTrue);
    expect(find.byKey(const ValueKey('account-deletion-progress')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account deletion shows progress and keeps the screen on',
      (tester) async {
    final screenStates = <bool>[];
    final originalSetter = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (keepOn) async => screenStates.add(keepOn);
    addTearDown(() {
      PostDeeScreenAwake.setter = originalSetter;
      PostDeeScreenAwake.resetHoldsForTest();
    });
    final language = _signInShell();
    final result = Completer<void>();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      checkAccountDeletionReady: () async => true,
      deleteAccount: () => result.future,
      deleteLocalPublishDrafts: () async {},
    )));
    await tester.pumpAndSettle();
    tester.widget<ProfileScreen>(
        find.byType(ProfileScreen, skipOffstage: false)).onDeleteAccount();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final progress = find.byKey(const ValueKey('account-deletion-progress'));
    expect(progress, findsOneWidget);
    expect(find.text('Deleting your account'), findsOneWidget);
    expect(
        find.text(
            'This may take a while. Please keep the app open until it finishes.'),
        findsOneWidget);
    expect(PostDeeScreenAwake.activeHolds, 1);
    expect(screenStates, [true]);

    // Neither Back nor a tap outside closes it while the deletion runs.
    await tester.binding.handlePopRoute();
    await tester.tapAt(const Offset(4, 4));
    await tester.pump(const Duration(milliseconds: 500));
    expect(progress, findsOneWidget);

    result.complete();
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(PostDeeScreenAwake.activeHolds, 0);
    expect(screenStates, [true, false]);
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
    expect(find.text('Account deleted and signed out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final timeout in <Object>[
    const ApiException('private deadline',
        code: apiRequestTimeoutCode, statusCode: 408),
    TimeoutException('private deadline'),
  ]) {
    testWidgets('a deletion deadline after the request says it may still finish: '
        '${timeout.runtimeType}', (tester) async {
      final originalSetter = PostDeeScreenAwake.setter;
      PostDeeScreenAwake.resetHoldsForTest();
      PostDeeScreenAwake.setter = (_) async {};
      addTearDown(() {
        PostDeeScreenAwake.setter = originalSetter;
        PostDeeScreenAwake.resetHoldsForTest();
      });
      final language = _signInShell();
      var cleanupCalls = 0;
      await tester.pumpWidget(_shellApp(PostDeeShell(
        languageController: language,
        uploaderDraftStore: _ShellDraftStore(),
        checkAccountDeletionReady: () async => true,
        deleteAccount: () async => throw timeout,
        deleteLocalPublishDrafts: () async => cleanupCalls++,
      )));
      await tester.pumpAndSettle();
      await _confirmEnglishAccountDeletion(tester);
      expect(
          find.text('Your account may still be being deleted. Please wait a '
              'minute, then tap Delete account again to check.'),
          findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      expect(find.byKey(const ValueKey('account-deletion-progress')),
          findsNothing);
      expect(PostDeeScreenAwake.activeHolds, 0);
      // Nothing on the phone is cleared or signed out on an unknown result.
      expect(cleanupCalls, 0);
      expect(PostDeeAuthSessionStore.instance.session.stableUserId,
          'firebase-user-shell');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a deadline before the delete request keeps the plain retry copy',
      (tester) async {
    final language = _signInShell();
    var deletes = 0;
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      checkAccountDeletionReady: () async => throw const ApiException(
          'private deadline',
          code: apiRequestTimeoutCode,
          statusCode: 408),
      deleteAccount: () async => deletes++,
      deleteLocalPublishDrafts: () async {},
    )));
    await tester.pumpAndSettle();
    await _confirmEnglishAccountDeletion(tester);
    expect(deletes, 0);
    expect(find.textContaining('may still be being deleted'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    final message = _deletionProblemCardText(tester);
    expect(message, contains('Please try again.'));
    expect(message, isNot(contains('private')));
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps reference bottom nav buttons touch-friendly',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController),
      ),
    );
    await tester.pumpAndSettle();

    final homeSize = tester.getSize(_referenceNavButton('Home'));
    final createSize = tester.getSize(_referenceNavButton('Create post'));
    final profileSize = tester.getSize(_referenceNavButton('Account'));

    expect(homeSize.width, greaterThanOrEqualTo(44));
    expect(homeSize.height, greaterThanOrEqualTo(44));
    expect(createSize.width, greaterThanOrEqualTo(44));
    expect(createSize.height, greaterThanOrEqualTo(44));
    expect(profileSize.width, greaterThanOrEqualTo(44));
    expect(profileSize.height, greaterThanOrEqualTo(44));
  });

  for (final width in const [320.0, 360.0, 393.0, 411.0]) {
    for (final textScale in const [1.45, 2.0]) {
      testWidgets(
          'shows Thai bottom nav labels at ${width}dp with ${textScale}x text',
          (tester) async {
        SharedPreferences.setMockInitialValues({
          'postdee_onboarding_seen': true,
        });
        tester.view.physicalSize = Size(width, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sessionStore = PostDeeAuthSessionStore.instance;
        final languageController = PostDeeLanguageController(
          initialLocale: const Locale('th'),
        );
        sessionStore.signIn(
          const AuthSession(
            userId: 'firebase-user-shell',
            idToken: 'firebase-id-token',
            email: 'seller@example.com',
            displayName: 'PostDee Seller',
          ),
        );
        addTearDown(sessionStore.clear);
        addTearDown(languageController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            locale: const Locale('th'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            localizationsDelegates: const [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: PostDeeLocalizations.supportedLocales,
            home: PostDeeShell(
                uploaderDraftStore: _ShellDraftStore(),
                languageController: languageController),
          ),
        );
        await tester.pumpAndSettle();

        final navRect = tester.getRect(_referenceNav());
        for (final label in const [
          'หน้าหลัก',
          'ปฏิทิน',
          'สร้างโพสต์',
          'ลิงก์ร้าน',
          'บัญชี',
        ]) {
          final button = _referenceNavButton(label);
          expect(button, findsOneWidget);
          final buttonRect = tester.getRect(button);
          expect(buttonRect.width, greaterThanOrEqualTo(44));
          expect(buttonRect.height, greaterThanOrEqualTo(44));
          final visibleLabel = find.descendant(
            of: _referenceNav(),
            matching: find.text(label),
          );
          if (label == 'สร้างโพสต์') {
            expect(visibleLabel, findsNothing);
            continue;
          }
          expect(visibleLabel, findsOneWidget);
          final labelRect = tester.getRect(visibleLabel);
          expect(labelRect.left, greaterThanOrEqualTo(navRect.left));
          expect(labelRect.right, lessThanOrEqualTo(navRect.right));
          expect(labelRect.top, greaterThanOrEqualTo(navRect.top));
          expect(labelRect.bottom, lessThanOrEqualTo(navRect.bottom));
          expect(labelRect.left, greaterThanOrEqualTo(buttonRect.left));
          expect(labelRect.right, lessThanOrEqualTo(buttonRect.right));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sending a post never asks for notification permission',
      (tester) async {
    final language = _signInShell();
    final gateway = _FakePushMessagingGateway();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: language,
      uploaderDraftStore: _ShellDraftStore(),
      pushMessagingGateway: gateway,
    )));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    // Owner 2026-12-10: the prompt comes at the start, not mid-upload.
    final uploader = tester.widget<UploaderScreen>(find.byType(UploaderScreen));
    expect(uploader.onPostAccepted, isNull);
    expect(gateway.initializeCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens and refreshes calendar after a scheduled post succeeds',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'postdee_onboarding_seen': true,
      NotificationEntryPromptStore.askedKey: true,
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    var calendarLoadCount = 0;
    CreatePostRequest? createdPostRequest;
    var scheduledPosts = <ScheduledPostResult>[];
    var preparationCalls = 0;
    final pushGateway = _FakePushMessagingGateway();
    final tempDirectory = Directory.systemTemp.createTempSync(
      'postdee-shell-upload-',
    );
    addTearDown(() => tempDirectory.deleteSync(recursive: true));
    final videoFile = File(
      '${tempDirectory.path}${Platform.pathSeparator}scheduled-shell.mp4',
    )..writeAsBytesSync([1, 2, 3, 4]);

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          languageController: languageController,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          probePublishMedia: probeValidPublishMedia,
          loadSocialConnections: () async => const [
            SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              externalAccountId: 'tiktok-seller',
            ),
          ],
          loadSubscription: () async => const SubscriptionStatusResult(
            userId: 'seller-pro',
            plan: 'PRO',
            status: 'ACTIVE',
            phoneVerified: true,
            requiresPhoneVerification: false,
            canUseFreePostQuota: false,
            canSchedule: true,
            canUseAiCaptions: true,
            canUseAnalytics: true,
          ),
          pickVideo: () async => PickedVideoFile(
            name: 'scheduled-shell.mp4',
            path: videoFile.path,
            sizeBytes: videoFile.lengthSync(),
            width: 1080,
            height: 1920,
          ),
          prepareTikTokVideo: (request) async {
            preparationCalls++;
            expect(request.inputFile.path, videoFile.path);
            return testPrepareTikTokVideo(request);
          },
          createUpload: (request) async {
            expect(preparationCalls, 1);
            expect(request.width, 1080);
            expect(request.height, 1920);
            return const UploadResult(
              id: 'upload-1',
              videoS3Key: 'uploads/scheduled-shell.mp4',
              storageProvider: 'mock',
            );
          },
          uploadVideoFile: (_, __) async {},
          checkPublishingReadiness: () async {},
          createPost: (request) async {
            createdPostRequest = request;
            scheduledPosts = [
              ScheduledPostResult(
                id: 'post-shell',
                caption: 'Scheduled shell clip',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                scheduledAt: request.scheduledAt!,
                status: 'QUEUED',
                createdAt: DateTime(2026, 6, 1),
              ),
            ];

            return QueuedPostResult(
              id: 'post-shell',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            );
          },
          uploaderDraftStore: _ShellDraftStore(),
          pushMessagingGateway: pushGateway,
          loadScheduledPosts: () async {
            calendarLoadCount += 1;
            return scheduledPosts;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();

    // The wizard walks channels, clip, caption, then review.
    final selectAll =
        find.byKey(const ValueKey('uploader-select-all-platforms'));
    await tester.scrollUntilVisible(
      selectAll,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(selectAll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pumpAndSettle();

    final pickVideoButton =
        find.byKey(const ValueKey('uploader-video-preview-picker'));
    await tester.ensureVisible(pickVideoButton);
    await tester.pumpAndSettle();
    await tester.tap(pickVideoButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pumpAndSettle();

    final captionField = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.enterText(captionField, 'Scheduled shell clip');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pumpAndSettle();

    final scheduleButton =
        find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(
      scheduleButton,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();

    expect(pushGateway.initializeCalls, 0);
    await tester.tap(find.byKey(const ValueKey('publish-review-confirm')));
    await tester.pumpAndSettle();

    expect(createdPostRequest?.scheduledAt, isNotNull);
    // The permission prompt belongs to the start, never to sending.
    expect(pushGateway.initializeCalls, 0);
    expect(preparationCalls, 1);
    expect(find.text('Post scheduled'), findsOneWidget);
    expect(find.text('ตั้งเวลาโพสต์แล้ว'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('publish-flow-finish')));
    await tester.pumpAndSettle();
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    // The suggested schedule is tomorrow, so open the post's own day: the
    // calendar starts on today, and on a Sunday tomorrow is in the next week.
    final scheduledLocal = createdPostRequest!.scheduledAt!.toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final scheduledDay = find.byKey(ValueKey(
      'calendar-day-${scheduledLocal.year}-'
      '${twoDigits(scheduledLocal.month)}-${twoDigits(scheduledLocal.day)}',
    ));
    if (scheduledDay.evaluate().isEmpty) {
      await tester.tap(find.byKey(const ValueKey('calendar-next-period')));
      await tester.pumpAndSettle();
    }
    await tester.tap(scheduledDay);
    await tester.pumpAndSettle();
    expect(calendarLoadCount, greaterThanOrEqualTo(2));
    expect(find.text('Scheduled shell clip'), findsOneWidget);
  });

  testWidgets('refreshes calendar whenever the user returns to its tab',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    var calendarLoadCount = 0;

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          loadScheduledPosts: () async {
            calendarLoadCount += 1;
            return const [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Home reads its next-post summary. The inactive calendar adds no read.
    expect(calendarLoadCount, 1);

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    expect(calendarLoadCount, 2);

    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(calendarLoadCount, 3,
        reason: 'Only the reactivated Home refreshes its next-post summary.');
    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    expect(calendarLoadCount, 4);
  });

  testWidgets('opens published calendar posts in the detail screen',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    final today = DateTime.now();
    final publishedAt = DateTime(today.year, today.month, today.day, 19, 25);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          loadScheduledPosts: () async => [
            ScheduledPostResult(
              id: 'published-calendar-post',
              caption: 'Published calendar clip',
              videoS3Key: 'uploads/published.mp4',
              platforms: const ['YOUTUBE_SHORTS'],
              scheduledAt: publishedAt,
              publishedAt: publishedAt,
              status: 'PUBLISHED',
              createdAt: publishedAt.subtract(const Duration(minutes: 10)),
              platformResults: [
                PostPlatformResult(
                  postId: 'published-calendar-post',
                  platform: 'YOUTUBE_SHORTS',
                  status: 'PUBLISHED',
                  externalPostId: 'https://youtube.example/private-video',
                  publishedAt: publishedAt,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Published calendar clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Published calendar clip'));
    await tester.pumpAndSettle();

    expect(find.text('Post details'), findsOneWidget);
    expect(find.text('Delivered'), findsNWidgets(2));
  });

  testWidgets('refreshes latest home posts whenever the user returns home',
      (tester) async {
    SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    var recentPostsLoadCount = 0;

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
          uploaderDraftStore: _ShellDraftStore(),
          languageController: languageController,
          loadRecentPosts: () async {
            recentPostsLoadCount += 1;
            return const [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(recentPostsLoadCount, 1);

    await tester.tap(_referenceNavButton('Calendar'));
    await tester.pumpAndSettle();
    expect(recentPostsLoadCount, 1);

    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(recentPostsLoadCount, 2);
  });

  testWidgets('retired analytics stays absent after publishing and fresh sign-in',
      (tester) async {
    final languageController = _signInShell();
    await tester.pumpWidget(_shellApp(PostDeeShell(
      languageController: languageController,
      uploaderDraftStore: _ShellDraftStore(),
      loadSubscription: () async => const SubscriptionStatusResult(
          userId: 'firebase-user-shell',
          plan: 'PRO',
          status: 'ACTIVE',
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: true),
      loadRecentPosts: () async => const [],
      loadSocialConnections: () async => const [],
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('analytics-scroll'), skipOffstage: false),
        findsNothing);
    await tester.tap(_referenceNavButton('Create post'));
    await tester.pumpAndSettle();
    tester
        .widget<UploaderScreen>(find.byType(UploaderScreen))
        .onPublishFinished!();
    await tester.pumpAndSettle();
    expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
    expect(find.byKey(const ValueKey('analytics-scroll'), skipOffstage: false),
        findsNothing);
    PostDeeAuthSessionStore.instance.signIn(
      const AuthSession(userId: 'firebase-user-shell', idToken: 'fresh-session'),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('analytics-scroll'), skipOffstage: false),
        findsNothing);
    await tester.tap(_referenceNavButton('Home'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('analytics-scroll'), skipOffstage: false),
        findsNothing);
  });

  testWidgets('shows first-run onboarding once, then goes to home',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final pushGateway = _FakePushMessagingGateway();

    final sessionStore = PostDeeAuthSessionStore.instance;
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );

    sessionStore.signIn(
      const AuthSession(
        userId: 'firebase-user-shell',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);
    addTearDown(languageController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: PostDeeLocalizations.supportedLocales,
        home: PostDeeShell(
            uploaderDraftStore: _ShellDraftStore(),
            languageController: languageController,
            pushMessagingGateway: pushGateway),
      ),
    );
    await tester.pumpAndSettle();

    // First run: the three-step intro shows before the main shell.
    expect(find.text('Connect your channels once'), findsOneWidget);
    expect(pushGateway.initializeCalls, 0,
        reason: 'the notification ask waits until onboarding ends');
    expect(find.text('เชื่อมช่องทางครั้งเดียว'), findsNothing);
    expect(_referenceNav(), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('One video. Every channel.'), findsOneWidget);
    expect(find.text('คลิปเดียว โพสต์ได้ทุกที่'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Plan posts in one place'), findsOneWidget);
    expect(find.text('วางแผนโพสต์ในที่เดียว'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();

    // "เริ่มใช้งาน" lands on the main shell and persists the seen flag.
    expect(_referenceNav(), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('postdee_onboarding_seen'), isTrue);
    // Home asks for notification permission once, right at the start.
    expect(pushGateway.initializeCalls, 1);
  });
}

class _RecordingAccountAccessRevoker implements AccountAccessRevoker {
  _RecordingAccountAccessRevoker(this.calls);

  final List<String> calls;

  @override
  Future<void> revokeBeforeAccountDeletion() async {
    calls.add('revoke');
  }
}

class _FailingAccountAccessRevoker implements AccountAccessRevoker {
  _FailingAccountAccessRevoker(this.message, this.calls);
  final String message;
  final List<String> calls;

  @override
  Future<void> revokeBeforeAccountDeletion() async {
    calls.add('revoke');
    throw AccountAccessRevocationException(message);
  }
}

class _ShellFirebaseMessagingClient implements FirebaseMessagingClient {
  _ShellFirebaseMessagingClient({this.permissionAnswer});

  /// A pending first-time prompt; permission is already granted when null.
  final Future<bool>? permissionAnswer;

  @override
  Future<bool> hasPermission() async => permissionAnswer == null;

  @override
  Future<bool> requestPermission() => permissionAnswer ?? Future.value(true);

  @override
  Future<String?> getToken() async => 'device-token';

  @override
  Future<void> deleteToken() async {}

  @override
  Future<PushNotificationMessage?> getInitialMessage() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Stream<PushNotificationMessage> get onForegroundMessage =>
      const Stream<PushNotificationMessage>.empty();

  @override
  Stream<PushNotificationMessage> get onMessageOpenedApp =>
      const Stream<PushNotificationMessage>.empty();
}

class _FakePushMessagingGateway implements PushMessagingGateway {
  int initializeCalls = 0;
  Future<void>? initialization;

  @override
  Future<void> initialize() async {
    initializeCalls += 1;
    await initialization;
  }

  @override
  Future<void> dispose() async {}
}

/// The text of the account deletion problem card (title and message).
String _deletionProblemCardText(WidgetTester tester) {
  final card = find.byKey(const ValueKey('postdee-system-status-sheet'));
  expect(card, findsOneWidget);
  return tester
      .widgetList<Text>(find.descendant(of: card, matching: find.byType(Text)))
      .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
      .join(' ');
}
