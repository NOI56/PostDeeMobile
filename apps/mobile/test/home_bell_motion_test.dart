import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

const _swing = ValueKey('home-notifications-bell-swing');
const _badge = ValueKey('home-notifications-badge');

Widget _app({bool active = true, bool reducedMotion = false}) {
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
    home: Scaffold(
      body: HomeScreen(
        isActive: active,
        loadSubscription: () async => const SubscriptionStatusResult(
          userId: 'bell-owner',
          plan: 'PRO',
          status: 'ACTIVE',
          remainingPostsThisMonth: 200,
          monthlyPostLimit: 250,
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: false,
        ),
        loadRecentPosts: () async => const [],
        loadDrafts: () async => const [],
        loadClipGroups: () async => const [],
        loadConnections: () async => const [],
        loadScheduledPosts: () async => const [],
        loadLinkProfile: () async => null,
        loadServiceStatus: () async => const [],
        onCreatePost: () async {},
        onOpenNotifications: () {},
      ),
    ),
  );
}

var _received = DateTime.now();

void _notify() {
  _received = _received.add(const Duration(seconds: 1));
  PostDeeNotificationCenter.instance.add(PostDeeNotification(
    title: 'โพสต์สำเร็จ',
    body: 'คลิปของคุณขึ้นแล้ว',
    receivedAt: _received,
  ));
}

double _angle(WidgetTester tester) {
  final matrix = tester.widget<Transform>(find.byKey(_swing)).transform;
  return math.atan2(matrix.entry(1, 0), matrix.entry(0, 0));
}

double _dotScale(WidgetTester tester) =>
    tester.widget<Transform>(find.byKey(_badge)).transform.entry(0, 0);

/// Lets Home's loads and its one-shot pictures finish.
Future<void> _rest(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pump();
}

void main() {
  setUp(() {
    PostDeeNotificationCenter.instance.clear();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'bell-owner', idToken: 'token'));
  });
  tearDown(() {
    PostDeeNotificationCenter.instance.clear();
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('an unread notification already there is a still dot',
      (tester) async {
    _notify();
    await tester.pumpWidget(_app());
    await tester.pump();
    expect(find.byKey(_badge), findsOneWidget);
    expect(_angle(tester), 0);
    expect(_dotScale(tester), 1);
    await _rest(tester);
    expect(_angle(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a new unread notification swings the bell once',
      (tester) async {
    await tester.pumpWidget(_app());
    await _rest(tester);
    expect(find.byKey(_badge), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final bellSize = tester.getSize(find.byKey(_swing));

    _notify();
    await tester.pump();
    expect(find.byKey(_badge), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 16));
    expect(_angle(tester), isNot(0));
    expect(_dotScale(tester), lessThan(1));

    // The peak stays a few degrees.
    var peak = 0.0;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      peak = math.max(peak, _angle(tester).abs());
    }
    expect(peak * 180 / math.pi, inInclusiveRange(9, 13));
    // Paint only: the button keeps its size.
    expect(tester.getSize(find.byKey(_swing)), bellSize);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(_angle(tester), 0);
    expect(_dotScale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Another notification while one is unread, or a rebuild, plays nothing.
    _notify();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_angle(tester), 0);
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 16));
    expect(_angle(tester), 0);
    expect(_dotScale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('read, then a new unread one, plays again', (tester) async {
    await tester.pumpWidget(_app());
    await _rest(tester);
    _notify();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    PostDeeNotificationCenter.instance.markAllRead();
    await tester.pump();
    expect(find.byKey(_badge), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    _received = DateTime.now().add(const Duration(minutes: 1));
    _notify();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_angle(tester), isNot(0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(_angle(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('an arrival on another tab shows a still dot back on Home',
      (tester) async {
    await tester.pumpWidget(_app(active: false));
    await _rest(tester);
    _notify();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(_badge), findsOneWidget);
    expect(_angle(tester), 0);
    expect(_dotScale(tester), 1);

    await tester.pumpWidget(_app());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(_angle(tester), 0);
      expect(_dotScale(tester), 1);
    }
    await _rest(tester);
  });

  testWidgets('reduced motion shows the settled dot', (tester) async {
    await tester.pumpWidget(_app(reducedMotion: true));
    await tester.pumpAndSettle();
    _notify();
    await tester.pump();
    expect(find.byKey(_badge), findsOneWidget);
    expect(_angle(tester), 0);
    expect(_dotScale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('leaving Home mid-swing leaves nothing running', (tester) async {
    await tester.pumpWidget(_app());
    await _rest(tester);
    _notify();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
