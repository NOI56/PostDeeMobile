part of 'web_home_page.dart';

/// Home's first card for an account with no posts yet, in place of the
/// three numbers (all zero for a new account): the phone Home's "first
/// post" title and button beside the shared clip-and-channels art.
///
/// Like the phone card it has no gray line under the title (owner decision
/// 2026-12-01: the title, the art and the button already say it all).
///
/// An account with no channel connected yet (competitor study 2026-12-22,
/// owner-approved mockup) sees the two real steps as numbered rows instead
/// of the single button: 1 connect the first channel, with the card's one
/// filled button, then 2 create the first post, outlined. Once a channel is
/// connected the card is the title, the art and the filled create button
/// again. A free plan that must verify its phone in the mobile app before
/// posting hears it here once, in one short amber line under the create
/// step, before it meets the composer's disabled post button.
class _WebHomeFirstPostCard extends StatelessWidget {
  const _WebHomeFirstPostCard({
    required this.isActive,
    required this.onCreate,
    this.onConnect,
    this.phoneVerificationNeeded = false,
  });

  /// Home is the page on screen; the art plays its beat only then.
  final bool isActive;
  final VoidCallback onCreate;

  /// Opens the Channels page; set while no channel is connected.
  final VoidCallback? onConnect;

  /// The plan cannot post until the phone is verified in the mobile app.
  final bool phoneVerificationNeeded;

  static const _artHeight = 112.0;

  /// Below this card width the art goes above the text.
  static const _sideBySideMinWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    final steps = onConnect != null;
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
        if (steps)
          ..._steps(context)
        else ...[
          _createButton(context, filled: true),
          if (phoneVerificationNeeded) ...[
            const SizedBox(height: AppTheme.spaceSm),
            _phoneLine(context),
          ],
        ],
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

  static const _buttonHeight = 44.0;
  static const _stepNumberSize = 24.0;

  /// Before any channel: 1 connect (the card's filled button), 2 create.
  List<Widget> _steps(BuildContext context) {
    return [
      _step(
        key: const ValueKey('web-home-first-post-step-connect'),
        number: 1,
        label: postDeeText(
            context, 'เชื่อมช่องทางแรก', 'Connect your first channel'),
        action: PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('web-home-first-post-connect'),
            onPressed: onConnect,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, _buttonHeight),
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
            ),
            child: PostDeeOneLine(
                child: Text(postDeeText(context, 'เชื่อมต่อ', 'Connect'))),
          ),
        ),
      ),
      const SizedBox(height: AppTheme.spaceSm),
      _step(
        key: const ValueKey('web-home-first-post-step-create'),
        number: 2,
        label: postDeeText(context, 'สร้างโพสต์แรก', 'Create first post'),
        action: _createButton(context, filled: false),
        note: phoneVerificationNeeded ? _phoneLine(context) : null,
      ),
    ];
  }

  /// One numbered step: its number in a hairline circle, its name, its
  /// button at the end, and an optional note under the name.
  Widget _step({
    required Key key,
    required int number,
    required String label,
    required Widget action,
    Widget? note,
  }) {
    final note0 = note;
    return Row(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            width: _stepNumberSize,
            height: _stepNumberSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border),
            ),
            child: Text(
              '$number',
              style: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppTheme.spaceMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _buttonHeight),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PostDeeBalancedWrap(
                    child: Text(
                      label,
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontBody,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              if (note0 != null) note0,
            ],
          ),
        ),
        const SizedBox(width: AppTheme.spaceMd),
        action,
      ],
    );
  }

  Widget _createButton(BuildContext context, {required bool filled}) {
    final label = filled
        ? postDeeText(context, 'สร้างโพสต์แรก', 'Create first post')
        : postDeeText(context, 'สร้างโพสต์', 'Create post');
    const key = ValueKey('web-home-first-post-create');
    final child = PostDeeOneLine(child: Text(label));
    if (!filled) {
      return PostDeePressFeedback(
        child: OutlinedButton(
          key: key,
          onPressed: onCreate,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, _buttonHeight),
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
          ),
          child: child,
        ),
      );
    }
    return PostDeePressFeedback(
      child: FilledButton(
        key: key,
        onPressed: onCreate,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, _buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXl),
        ),
        child: child,
      ),
    );
  }

  /// The free plan's phone check, said once, in amber.
  Widget _phoneLine(BuildContext context) => PostDeeBalancedWrap(
        key: const ValueKey('web-home-first-post-phone'),
        child: Text(
          keepWordsTogether(postDeeText(
              context,
              'แพ็กเกจฟรีต้องยืนยันเบอร์โทรในแอปมือถือก่อนโพสต์แรก',
              'The free plan must verify a phone number in the mobile app before the first post')),
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontLabel,
            color: AppTheme.warning,
          ),
        ),
      );
}
