import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// TikTok's "who can view" question, which opens when TikTok is chosen on
/// an account that lets the seller pick the audience (owner decision
/// 2026-12-17, the free plan).
final tikTokAudienceQuestion =
    find.byKey(const ValueKey('tiktok-inline-audience'));

/// The toast that says a chosen channel was set up.
final channelReadyToast =
    find.byKey(const ValueKey('uploader-channel-ready-toast'));

/// Closes TikTok's audience question without an answer, when it is open,
/// so a test can go on to TikTok's full settings sheet as before.
Future<void> closeTikTokAudienceQuestion(WidgetTester tester) async {
  final close = find.byKey(const ValueKey('tiktok-quick-audience-close'));
  if (close.evaluate().isEmpty) return;
  await tester.ensureVisible(close);
  await tester.pumpAndSettle();
  await tester.tap(close);
  await tester.pumpAndSettle();
}

/// Answers TikTok's audience question with [apiValue] (for example
/// `SELF_ONLY`).
Future<void> answerTikTokAudienceQuestion(
    WidgetTester tester, String apiValue) async {
  final answer = find.byKey(ValueKey('tiktok-quick-audience-$apiValue'));
  expect(answer, findsOneWidget);
  await tester.ensureVisible(answer);
  await tester.pumpAndSettle();
  await tester.tap(answer);
  await tester.pumpAndSettle();
}

/// Lets the "set up" toast leave by itself, so it covers nothing a test
/// taps next.
Future<void> waitForChannelReadyToast(WidgetTester tester) async {
  if (channelReadyToast.evaluate().isEmpty) return;
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}
