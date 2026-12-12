import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'profile_photo_store.dart';

/// The flat mint circle that stands in for a missing picture: the name's
/// first letter, or a person without a name. Its letter grows with [size].
class ProfileInitialCircle extends StatelessWidget {
  const ProfileInitialCircle({super.key, required this.size, this.initial});

  final double size;
  final String? initial;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppTheme.mint, shape: BoxShape.circle),
        child: initial == null
            ? Icon(Icons.person_rounded,
                size: size / 2, color: AppTheme.accentCyanInk)
            : Text(
                initial!,
                style: TextStyle(
                  fontSize: size * 0.43,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentCyanInk,
                ),
              ),
      );
}

/// The signed-in account's profile picture in a [size] circle, or
/// [fallback] (the initial or person circle each screen already drew) while
/// none is set. Follows [ProfilePhotoStore], so a new picture shows at once
/// everywhere (owner request 2026-12-12).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.size,
    required this.fallback,
    this.store,
  });

  final double size;
  final Widget fallback;
  final ProfilePhotoStore? store;

  @override
  Widget build(BuildContext context) {
    final photos = store ?? ProfilePhotoStore.instance;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ListenableBuilder(
      listenable: photos,
      builder: (context, _) {
        final photo = photos.photo;
        if (photo == null) return fallback;
        return ClipOval(
          key: const ValueKey('profile-avatar-photo'),
          child: Image.memory(
            photo,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: pixels,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => fallback,
          ),
        );
      },
    );
  }
}
