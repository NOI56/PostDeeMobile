import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/app_theme.dart';
import '../profile/profile_avatar.dart';
import '../profile/profile_photo_store.dart';
import '../shared/postdee_line_breaks.dart';
import 'cover_editor_localizations.dart';

/// How much of the cover's height a profile grid tile leaves out at the top
/// and at the bottom each: TikTok and Instagram show a post in their profile
/// grids as a 3:4 tile cut from the middle of the 9:16 cover.
const coverProfileTileTrim = (16 / 9 - 4 / 3) / 2 / (16 / 9);

/// The cover picker's "พรีวิว", laid out like TikTok's own (owner requests
/// 2026-12-11 and 2026-12-12): the member's profile picture and name above
/// a profile grid whose first tile is the chosen cover. The picture is the
/// one set on "แก้ไขโปรไฟล์" and changes with it.
class CoverProfilePreviewScreen extends StatelessWidget {
  const CoverProfilePreviewScreen({
    super.key,
    required this.cover,
    this.name,
    this.photoStore,
  });

  /// The cover in its 9:16 shape, as the picker shows it.
  final Widget cover;

  /// The name under the picture; null uses the signed-in account's display
  /// name, and none is shown without one.
  final String? name;

  /// Null uses [ProfilePhotoStore.instance].
  final ProfilePhotoStore? photoStore;

  @override
  Widget build(BuildContext context) {
    final shownName =
        (name ?? PostDeeAuthSessionStore.instance.session.displayName)
                ?.trim() ??
            '';
    final initial =
        shownName.isEmpty ? null : shownName.characters.first.toUpperCase();
    return Scaffold(
      key: const ValueKey('cover-profile-preview-screen'),
      backgroundColor: AppTheme.glass,
      appBar: AppBar(
        backgroundColor: AppTheme.glass,
        title: const CoverEditorText('พรีวิว'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.only(
            top: AppTheme.spaceXl,
            bottom: AppTheme.spaceXl,
          ),
          children: [
            Center(
              child: ExcludeSemantics(
                child: ProfileAvatar(
                  key: const ValueKey('cover-profile-preview-avatar'),
                  size: 88,
                  store: photoStore,
                  fallback: ProfileInitialCircle(size: 88, initial: initial),
                ),
              ),
            ),
            if (shownName.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spaceMd),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
                child: PostDeeBalancedWrap(
                  child: Text(
                    shownName,
                    key: const ValueKey('cover-profile-preview-name'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppTheme.spaceXl),
            // One row of the grid, edge to edge: the new post first, the
            // other places left empty as on a fresh profile.
            Row(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: Semantics(
                      image: true,
                      label: coverEditorText(
                        context,
                        'หน้าปกในหน้าโปรไฟล์',
                        'Cover on your profile',
                      ),
                      child: ClipRect(
                        key: const ValueKey('cover-profile-preview-tile'),
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child:
                              SizedBox(width: 90, height: 160, child: cover),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const Expanded(child: SizedBox()),
                const SizedBox(width: 2),
                const Expanded(child: SizedBox()),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
