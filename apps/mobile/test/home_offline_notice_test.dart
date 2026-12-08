import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_load_health.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';

/// Launch audit 2026-12-08, B15: offline, Home showed up to six error boxes
/// in three styles. Reads that cannot reach PostDee together now show one
/// notice with one "Try again" for everything; a read that fails alone keeps
/// its card's own retry.
class _HomeData {
  final calls = <String, int>{};
  final failing = <String, Object>{};

  Future<T> read<T>(String name, T value) async {
    calls[name] = (calls[name] ?? 0) + 1;
    final error = failing[name];
    if (error != null) throw error;
    return value;
  }

  void failAll(Object error) {
    for (final name in ['plan', 'posts', 'connections', 'queue', 'shop']) {
      failing[name] = error;
    }
  }

  HomeScreen home() => HomeScreen(
        loadSubscription: () => read(
          'plan',
          const SubscriptionStatusResult(
            userId: 'offline-owner',
            plan: 'PRO',
            status: 'ACTIVE',
            remainingPostsThisMonth: 248,
            canSchedule: true,
            canUseAiCaptions: true,
            canUseAnalytics: false,
          ),
        ),
        loadRecentPosts: () => read('posts', <PostSummaryResult>[
          PostSummaryResult(
            id: 'post-kept',
            caption: 'โพสต์ที่อ่านได้',
            videoS3Key: '',
            platforms: const ['YOUTUBE_SHORTS'],
            status: 'PUBLISHED',
            createdAt: DateTime.utc(2026, 10, 11),
          ),
        ]),
        loadDrafts: () async => <PublishDraft>[],
        loadConnections: () => read('connections', <SocialConnectionResult>[
          const SocialConnectionResult(
              platform: 'YOUTUBE_SHORTS', connected: true),
        ]),
        loadScheduledPosts: () => read('queue', <PostSummaryResult>[]),
        loadLinkProfile: () => read<LinkInBioProfileResult?>('shop', null),
        loadServiceStatus: () async => const [],
        onCreatePost: () async {},
      );
}

Widget _app(HomeScreen home, {Locale locale = const Locale('th')}) =>
    MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(body: home),
    );

final _notice = find.byKey(const ValueKey('home-offline-notice'));

const _cardErrors = [
  'home-plan-retry',
  'home-latest-posts-error',
  'home-retry-connections',
  'home-retry-upcoming',
  'home-shop-retry',
  'home-refresh-status',
];

Future<void> _expectNoCardErrors(WidgetTester tester) async {
  for (final key in _cardErrors) {
    expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
  }
  for (final text in [
    'ตรวจสอบแพ็กเกจไม่ได้',
    'โหลดโพสต์ล่าสุดไม่สำเร็จ',
    'ตรวจสอบช่องทางไม่ได้',
    'โหลดโพสต์ที่ตั้งเวลาไว้ไม่สำเร็จ',
    'ตรวจสอบลิงก์ร้านไม่ได้',
  ]) {
    expect(find.text(text), findsNothing, reason: text);
  }
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'offline-owner', idToken: 'token')));
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets('offline from the start: one notice, no card errors',
      (tester) async {
    final data = _HomeData()..failAll(const SocketException('offline'));
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();

    expect(_notice, findsOneWidget);
    expect(
        find.descendant(
            of: _notice,
            matching: find.text(
                'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่')),
        findsOneWidget);
    await _expectNoCardErrors(tester);
    // Nothing made up stands in for what could not be read.
    expect(find.text('แพ็กเกจ Basic'), findsNothing);
    expect(find.text('ยังไม่มีโพสต์'), findsNothing);
    expect(find.textContaining('เชื่อมต่อแล้ว'), findsNothing);
    // The Store link tile still opens Store link.
    expect(find.byKey(const ValueKey('home-link-in-bio-shortcut')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one "Try again" reloads everything and the notice goes',
      (tester) async {
    final data = _HomeData()..failAll(const SocketException('offline'));
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();
    expect(_notice, findsOneWidget);
    final before = Map<String, int>.of(data.calls);

    data.failing.clear();
    await tester
        .tap(find.descendant(of: _notice, matching: find.text('ลองใหม่')));
    await tester.pumpAndSettle();

    expect(_notice, findsNothing);
    for (final name in ['plan', 'posts', 'connections', 'queue', 'shop']) {
      expect(data.calls[name], before[name]! + 1, reason: name);
    }
    expect(find.text('แพ็กเกจ Pro'), findsOneWidget);
    expect(find.text('โพสต์ที่อ่านได้'), findsOneWidget);
    expect(find.text('อัปเดตข้อมูลยังไม่ครบ ลองใหม่ในส่วนที่มีปัญหา'),
        findsNothing);
  });

  testWidgets('losing the connection later keeps what Home already shows',
      (tester) async {
    final data = _HomeData();
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();
    expect(_notice, findsNothing);

    data.failAll(TimeoutException('slow'));
    await tester
        .widget<RefreshIndicator>(
            find.byKey(const ValueKey('home-pull-refresh')))
        .onRefresh();
    await tester.pumpAndSettle();

    expect(_notice, findsOneWidget);
    await _expectNoCardErrors(tester);
    expect(find.text('แพ็กเกจ Pro'), findsOneWidget);
    expect(find.text('โพสต์ที่อ่านได้'), findsOneWidget);
  });

  testWidgets('a server that answers 503 counts as unreachable',
      (tester) async {
    final data = _HomeData()
      ..failAll(const ApiException('down', statusCode: 503));
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();
    expect(_notice, findsOneWidget);
    await _expectNoCardErrors(tester);
  });

  testWidgets('a read that fails alone keeps its own retry', (tester) async {
    final data = _HomeData()
      ..failing['posts'] = const SocketException('offline');
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();
    expect(_notice, findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('home-latest-posts-error')), findsOneWidget);
  });

  testWidgets('refusals (4xx) are answers and keep the cards\' own errors',
      (tester) async {
    final data = _HomeData()
      ..failAll(const ApiException('bad request', statusCode: 400));
    await tester.pumpWidget(_app(data.home()));
    await tester.pumpAndSettle();
    expect(_notice, findsNothing);
    expect(find.byKey(const ValueKey('home-plan-retry')), findsOneWidget);
  });

  testWidgets('the notice reads in English', (tester) async {
    final data = _HomeData()..failAll(const SocketException('offline'));
    await tester.pumpWidget(_app(data.home(), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: _notice,
            matching: find.text('Cannot connect to PostDee. Check your '
                'internet connection and try again.')),
        findsOneWidget);
    expect(find.descendant(of: _notice, matching: find.text('Try again')),
        findsOneWidget);
  });

  test('which errors mean PostDee could not be reached', () {
    expect(homeLoadUnreachable(null), isFalse);
    expect(homeLoadUnreachable(const SocketException('x')), isTrue);
    expect(homeLoadUnreachable(TimeoutException('x')), isTrue);
    expect(homeLoadUnreachable(const HttpException('x')), isTrue);
    expect(
        homeLoadUnreachable(const ApiException('x', statusCode: 502)), isTrue);
    expect(
        homeLoadUnreachable(const ApiException('x', statusCode: 408)), isTrue);
    expect(
        homeLoadUnreachable(const ApiException('x', statusCode: 404)), isFalse);
    expect(homeLoadUnreachable(StateError('storage')), isFalse);
    final health = HomeLoadHealth();
    expect(health.record(HomeLoadSource.plan, const SocketException('x')),
        isFalse);
    expect(
        health.record(HomeLoadSource.latestPosts, const SocketException('x')),
        isTrue);
    expect(health.failedTogether, isTrue);
    expect(health.record(HomeLoadSource.plan, null), isTrue);
    expect(health.failedTogether, isFalse);
  });
}
