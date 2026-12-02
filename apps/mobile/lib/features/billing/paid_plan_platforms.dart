import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';

/// The channels this build posts to (API values), in display order.
/// Shopee Video and Lazada Video are future targets, not channels yet.
const _postableChannels = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
];

/// The Starter plan line naming the channels a paid plan adds beyond the
/// free plan, or null when the server does not limit the free plan (then
/// every plan reaches every channel and there is nothing to add).
///
/// The server sends `freePlanPlatforms` only while paid plans post through
/// PostProxy, which is also the only time Threads is offered; this build
/// asks for Threads (`X-PostDee-Platforms`), so it is listed then too.
/// [label] turns an API platform value into its channel name.
String? paidPlanExtraPlatformsList(SubscriptionStatusResult? subscription,
    String Function(String apiValue) label) {
  final free = subscription?.freePlanPlatforms;
  if (free == null || free.isEmpty) return null;
  final extra = [
    for (final platform in _postableChannels)
      if (!free.contains(platform.apiValue)) label(platform.apiValue),
  ];
  return extra.isEmpty ? null : extra.join(', ');
}
