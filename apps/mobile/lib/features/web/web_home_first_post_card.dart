part of 'web_home_page.dart';

/// Home's first card for an account with no posts yet, in place of the
/// three numbers (all zero for a new account): the phone Home's "first
/// post" title and button beside the shared clip-and-channels art.
///
/// Like the phone card it has no gray line under the title (owner decision
/// 2026-12-01: the title, the art and the button already say it all).
class _WebHomeFirstPostCard extends StatelessWidget {
  const _WebHomeFirstPostCard({
    required this.isActive,
    required this.onCreate,
  });

  /// Home is the page on screen; the art plays its beat only then.
  final bool isActive;
  final VoidCallback onCreate;

  static const _artHeight = 112.0;

  /// Below this card width the art goes above the text.
  static const _sideBySideMinWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        PostDeeBalancedWrap(
          child: Text(
            postDeeText(context, 'เริ่มโพสต์แรกของคุณ', 'Create your first post'),
            style: AppTheme.sectionTitle,
          ),
        ),
        const SizedBox(height: AppTheme.spaceLg),
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('web-home-first-post-create'),
            onPressed: onCreate,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXl),
            ),
            child: PostDeeOneLine(
              child: Text(postDeeText(context, 'สร้างโพสต์แรก', 'Create first post')),
            ),
          ),
        ),
      ],
    );
    final art = PostDeeClipChannelsArt(
      key: const ValueKey('web-home-first-post-art'),
      height: _artHeight,
      // Plays once when Home is first shown and again each time it comes
      // back on screen (it rests while another page is in front).
      playToken: isActive ? 1 : 0,
      playOnMount: isActive,
      animate: isActive,
    );
    return DecoratedBox(
      key: const ValueKey('web-home-first-post'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceXl),
        child: LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth >= _sideBySideMinWidth) {
            return Row(children: [
              Expanded(child: text),
              const SizedBox(width: AppTheme.spaceXl),
              art,
            ]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              art,
              const SizedBox(height: AppTheme.spaceLg),
              text,
            ],
          );
        }),
      ),
    );
  }
}
