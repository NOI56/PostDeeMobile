import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

// Brand colors follow the design handoff: TikTok near-black, YouTube red,
// Instagram pink, Facebook blue, Threads black.
enum SocialPlatform {
  tiktok(
    label: 'TikTok',
    shortLabel: 'TikTok',
    apiValue: 'TIKTOK',
    color: Color(0xFF111111),
  ),
  youtubeShorts(
    label: 'YouTube Shorts',
    shortLabel: 'Shorts',
    apiValue: 'YOUTUBE_SHORTS',
    color: Color(0xFFFF0000),
  ),
  instagramReels(
    label: 'Instagram Reels',
    shortLabel: 'Reels',
    apiValue: 'INSTAGRAM_REELS',
    color: Color(0xFFE1306C),
  ),
  // The reminder kinds (2026-12-17) sit right after their brand: enum order
  // is display order. PostDee cannot post to them; it reminds the member to
  // post by hand (social_platform_kinds.dart). Their labels here are the
  // English fallback; screens show `localizedLabel`.
  instagramPersonal(
    label: 'Instagram personal account',
    shortLabel: 'Instagram',
    apiValue: 'INSTAGRAM_PERSONAL',
    color: Color(0xFFE1306C),
  ),
  facebookReels(
    // Facebook Reels publishing supports Pages. Keep the enum/API value for
    // stored-post compatibility.
    label: 'Facebook Reels',
    shortLabel: 'Facebook',
    apiValue: 'FACEBOOK_REELS',
    color: Color(0xFF1877F2),
  ),
  facebookProfile(
    label: 'Facebook profile',
    shortLabel: 'Facebook',
    apiValue: 'FACEBOOK_PROFILE',
    color: Color(0xFF1877F2),
  ),
  facebookGroup(
    label: 'Facebook group',
    shortLabel: 'Facebook',
    apiValue: 'FACEBOOK_GROUP',
    color: Color(0xFF1877F2),
  ),
  threads(
    // Fifth destination (2026-12-01), paid plans, posted only through the
    // server's PostProxy publisher. The API lists it only for an app that
    // sends `X-PostDee-Platforms: THREADS`.
    label: 'Threads',
    shortLabel: 'Threads',
    apiValue: 'THREADS',
    color: Color(0xFF000000),
  ),
  shopeeVideo(
    label: 'Shopee Video',
    shortLabel: 'Shopee',
    apiValue: 'SHOPEE_VIDEO',
    color: Color(0xFFEE4D2D),
  ),
  lazadaVideo(
    label: 'Lazada Video',
    shortLabel: 'Lazada',
    apiValue: 'LAZADA_VIDEO',
    color: Color(0xFF0F146D),
  );

  const SocialPlatform({
    required this.label,
    required this.shortLabel,
    required this.apiValue,
    required this.color,
  });

  final String label;
  final String shortLabel;
  final String apiValue;
  final Color color;

  /// Brand color adjusted for the active theme. TikTok's near-black is
  /// invisible on dark surfaces, so it flips to a light gray there (same rule
  /// as the design prototype's brand() helper).
  Color get displayColor {
    if ((this == SocialPlatform.tiktok || this == SocialPlatform.threads) &&
        !AppTheme.isLightMode) {
      return const Color(0xFFE2E4E7);
    }
    return color;
  }
}
