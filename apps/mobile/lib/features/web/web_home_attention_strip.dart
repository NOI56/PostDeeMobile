part of 'web_home_page.dart';

/// Home's "needs attention" strip (competitor study 2026-12-22, after Vista
/// Social's "Needs your attention"; owner-approved mockup 2026-12-22): one
/// warning-tinted box at the top of the main column, one row per problem,
/// each a short sentence and one outlined button straight to its fix. It
/// shows only while something needs the member; there is no "all good" line.
///
/// - Channels to connect again (the rows the channels card marks
///   "Reconnect"), named, because the next post to them would fail. With one
///   channel named, its button opens the Channels page reconnecting that
///   channel at once ([openWebChannelsToConnect]); with several it opens the
///   page, where the member picks one.
/// - Posts that failed in the last 7 days (the failed tile's count). Opens
///   All posts on its Failed tab, as the tile does.
class _WebHomeAttentionStrip extends StatelessWidget {
  const _WebHomeAttentionStrip({
    required this.reconnect,
    required this.failedPosts,
    required this.failedCapped,
    required this.onReconnect,
    required this.onViewFailed,
  });

  final List<SocialPlatform> reconnect;
  final int failedPosts;

  /// The week's read stopped at its page limit: the count is "at least".
  final bool failedCapped;
  final VoidCallback onReconnect;
  final VoidCallback onViewFailed;

  bool get visible => reconnect.isNotEmpty || failedPosts > 0;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final code = postDeeLanguageCode(context);
    // Platform names are never translated.
    final names =
        reconnect.map((platform) => platform.localizedLabel(code)).join(', ');
    final count = failedCapped ? '$failedPosts+' : '$failedPosts';
    final rows = <Widget>[
      if (reconnect.isNotEmpty)
        _WebHomeAttentionRow(
          key: const ValueKey('web-home-attention-reconnect'),
          actionKey: const ValueKey('web-home-attention-reconnect-action'),
          message: text('$names ต้องเชื่อมต่ออีกครั้งก่อนโพสต์ถัดไป',
              '$names must be reconnected before your next post'),
          // "อีกครั้ง", not "ใหม่", which reads as "new" (copy terms).
          actionLabel: text('เชื่อมต่ออีกครั้ง', 'Reconnect'),
          onAction: onReconnect,
        ),
      if (failedPosts > 0)
        _WebHomeAttentionRow(
          key: const ValueKey('web-home-attention-failed'),
          actionKey: const ValueKey('web-home-attention-failed-action'),
          message: failedPosts == 1 && !failedCapped
              ? text('ส่งไม่สำเร็จ 1 โพสต์ใน 7 วันล่าสุด',
                  '1 post failed in the last 7 days')
              : text('ส่งไม่สำเร็จ $count โพสต์ใน 7 วันล่าสุด',
                  '$count posts failed in the last 7 days'),
          actionLabel: text('ดูสาเหตุ', 'See why'),
          onAction: onViewFailed,
        ),
    ];
    return DecoratedBox(
      key: const ValueKey('web-home-attention'),
      decoration: BoxDecoration(
        color: AppTheme.statusWaitingBackground,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(AppTheme.spaceLg,
            AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The icon inside a boxed warning carries its meaning.
            Row(children: [
              Icon(Icons.warning_amber_rounded,
                  size: 20, color: AppTheme.warning),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: PostDeeBalancedWrap(
                    child: Text(
                      text('ต้องจัดการ', 'Needs your attention'),
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontBody,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: AppTheme.spaceXs),
            for (var index = 0; index < rows.length; index++) ...[
              if (index > 0)
                Divider(
                    height: 1,
                    thickness: 1,
                    color: AppTheme.warning.withValues(alpha: 0.25)),
              rows[index],
            ],
          ],
        ),
      ),
    );
  }
}

/// One problem of the strip: its sentence and an outlined button at the
/// row's end, which moves under the sentence when the strip is narrow.
class _WebHomeAttentionRow extends StatelessWidget {
  const _WebHomeAttentionRow({
    super.key,
    required this.actionKey,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final Key actionKey;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  /// Below this width the button goes under the sentence.
  static const _sideBySideMinWidth = 420.0;

  @override
  Widget build(BuildContext context) {
    final sentence = PostDeeBalancedWrap(
      child: Text(
        keepWordsTogether(message),
        style: AppTheme.uiFont(
          fontSize: AppTheme.fontButton,
          color: AppTheme.textPrimary,
        ),
      ),
    );
    final button = PostDeePressFeedback(
      child: OutlinedButton(
        key: actionKey,
        onPressed: onAction,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        ),
        child: PostDeeOneLine(child: Text(actionLabel)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= _sideBySideMinWidth) {
          return Row(children: [
            Expanded(child: sentence),
            const SizedBox(width: AppTheme.spaceMd),
            button,
          ]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sentence,
            const SizedBox(height: AppTheme.spaceSm),
            button,
          ],
        );
      }),
    );
  }
}
