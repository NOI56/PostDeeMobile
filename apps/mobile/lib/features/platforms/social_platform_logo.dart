import 'package:flutter/material.dart';

import '../shared/postdee_line_breaks.dart';
import 'social_platform.dart';

class SocialPlatformLogo extends StatelessWidget {
  const SocialPlatformLogo({
    super.key,
    required this.platform,
    this.size = 32,
    this.flat = false,
  });

  final SocialPlatform platform;
  final double size;

  /// Kept for existing callers. Every logo is flat now (owner decision
  /// 2026-12-01: no drop shadow), so this no longer changes the drawing.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.2),
      child: Image.asset(
        _assetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        // Fall back to a colored monogram when the platform logo asset is
        // not bundled yet (e.g. newly added platforms), so the UI never
        // crashes on a missing asset.
        errorBuilder: (context, _, __) => _LogoFallback(
          platform: platform,
          size: size,
        ),
      ),
    );
    return Semantics(
      label: '${platform.label} logo',
      image: true,
      child: ExcludeSemantics(child: logo),
    );
  }

  String get _assetPath {
    switch (platform) {
      case SocialPlatform.tiktok:
        return 'assets/images/platforms/tiktok.png';
      case SocialPlatform.youtubeShorts:
        return 'assets/images/platforms/youtube_shorts.png';
      // A reminder kind shows its brand's logo.
      case SocialPlatform.instagramReels:
      case SocialPlatform.instagramPersonal:
        return 'assets/images/platforms/instagram_reels.png';
      case SocialPlatform.facebookReels:
      case SocialPlatform.facebookProfile:
      case SocialPlatform.facebookGroup:
        return 'assets/images/platforms/facebook_reels.png';
      case SocialPlatform.threads:
        // The full-tile Threads mark the Store link already bundles; like
        // TikTok's it fills its tile.
        return 'assets/images/platforms/threads.png';
      case SocialPlatform.shopeeVideo:
        return 'assets/images/platforms/shopee_video.png';
      case SocialPlatform.lazadaVideo:
        return 'assets/images/platforms/lazada_video.png';
    }
  }
}

class _LogoFallback extends StatelessWidget {
  const _LogoFallback({required this.platform, required this.size});

  final SocialPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: platform.color),
        child: Center(
          child: PostDeeBalancedWrap(child: Text(
            platform.label.substring(0, 1),
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.5,
            ),
          )),
        ),
      ),
    );
  }
}
