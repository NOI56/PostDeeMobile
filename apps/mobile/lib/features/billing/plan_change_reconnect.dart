import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../platforms/connections_screen.dart';

/// Reads the member's connected channels after a purchase.
typedef PlanChangeConnectionsLoader = Future<List<SocialConnectionResult>>
    Function();

/// Opens Connect channels with the plan-change explanation, from the plans
/// screen's [BuildContext].
typedef PlanChangeReconnectOpener = Future<void> Function(BuildContext context);

/// Whether a purchase may have moved the member to another posting service:
/// the server sends `freePlanPlatforms` only while the free plan posts
/// through its own service (2026-12-01+). Without it, on [before] and
/// [after] alike, nothing after a purchase changes.
bool planChangeMayNeedReconnect(
        SubscriptionStatusResult? before, SubscriptionStatusResult? after) =>
    before?.freePlanPlatforms != null || after?.freePlanPlatforms != null;

/// Whether any channel must be connected again because the plan changed
/// (`reconnectReason: plan_changed`). A failed read answers false: the
/// purchase itself succeeded, and Connect channels shows the same state the
/// next time it opens.
Future<bool> planChangeNeedsReconnect(PlanChangeConnectionsLoader load) async {
  try {
    return socialConnectionsNeedPlanChangeReconnect(await load());
  } catch (_) {
    return false;
  }
}

/// Opens Connect channels with its explanation card over the plans screen
/// and completes when the member leaves it. The plans screen then closes
/// too, so whatever opened it reads the channels again only after they were
/// connected.
Future<void> openPlanChangeReconnect(BuildContext context) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => const ConnectionsScreen(showPlanChangeIntro: true)));

/// The Basic plan line that names the platforms the free plan posts to, or
/// null when the server does not limit them. [label] turns an API platform
/// value into its channel name.
String? freePlanPlatformsList(SubscriptionStatusResult? subscription,
    String Function(String apiValue) label) {
  final platforms = subscription?.freePlanPlatforms;
  if (platforms == null || platforms.isEmpty) return null;
  return platforms.map(label).join(', ');
}
