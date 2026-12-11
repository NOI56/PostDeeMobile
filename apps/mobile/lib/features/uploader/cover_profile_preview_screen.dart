import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'cover_editor_localizations.dart';

/// How much of the cover's height a profile grid tile leaves out at the top
/// and at the bottom each: TikTok and Instagram show a post in their profile
/// grids as a 3:4 tile cut from the middle of the 9:16 cover.
const coverProfileTileTrim = (16 / 9 - 4 / 3) / 2 / (16 / 9);

/// The cover picker's "พรีวิว" (owner request 2026-12-11, like TikTok's):
/// the chosen frame as a tile of a profile grid. The profile around it is
/// plain shapes; only the cover is real.
class CoverProfilePreviewScreen extends StatelessWidget {
  const CoverProfilePreviewScreen({super.key, required this.cover});

  /// The cover in its 9:16 shape, as the picker shows it.
  final Widget cover;

  @override
  Widget build(BuildContext context) {
    final placeholder = AppTheme.borderSoft;
    return Scaffold(
      key: const ValueKey('cover-profile-preview-screen'),
      appBar: AppBar(title: const CoverEditorText('พรีวิว')),
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLg,
              AppTheme.spaceXl,
              AppTheme.spaceLg,
              AppTheme.spaceXl,
            ),
            children: [
              ExcludeSemantics(
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: placeholder,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceMd),
                    Container(
                      width: 104,
                      height: 12,
                      decoration: BoxDecoration(
                        color: placeholder,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.spaceXl),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 3 / 4,
                children: [
                  Semantics(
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
                        child: SizedBox(width: 90, height: 160, child: cover),
                      ),
                    ),
                  ),
                  for (var index = 0; index < 5; index++)
                    ExcludeSemantics(child: ColoredBox(color: placeholder)),
                ],
              ),
              const SizedBox(height: AppTheme.spaceLg),
              CoverEditorText(
                'ในหน้าโปรไฟล์ TikTok และ Instagram ช่องปกจะตัดบนกับล่างออกนิดหน่อย',
                key: const ValueKey('cover-profile-preview-note'),
                textAlign: TextAlign.center,
                style: AppTheme.captionText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
