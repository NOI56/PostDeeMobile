part of 'web_home_page.dart';

/// Home's channels card in the side column: one row per channel the seller
/// can connect, with its state at the row's end. A usable channel says it is
/// connected; any other channel has an outlined button that opens the
/// Channels page, where connecting happens ("Connect", "Reconnect" for one
/// that must be connected again, "Manage" for one the plan has locked).
///
/// It replaces the "connected x / y" tile, so the seller sees which channel
/// is missing instead of a count.
class _WebHomeChannelsCard extends StatelessWidget {
  const _WebHomeChannelsCard({
    required this.listed,
    required this.results,
    required this.loaded,
    required this.failed,
    required this.animate,
    required this.onRetry,
    required this.onOpenChannels,
  });

  /// The channels the account can connect, in the app's order.
  final List<SocialPlatform> listed;

  /// The API's connection rows by platform API value.
  final Map<String, SocialConnectionResult> results;

  /// The connections have been read at least once.
  final bool loaded;

  /// The last read failed.
  final bool failed;
  final bool animate;
  final VoidCallback onRetry;
  final VoidCallback onOpenChannels;

  static const _rowMinHeight = 52.0;
  static const _logoSize = 28.0;
  static const _actionHeight = 36.0;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final error = PostDeeNotice(
      key: const ValueKey('web-home-channels-error'),
      icon: Icons.cloud_off,
      message: text('ตรวจสอบช่องทางไม่ได้', 'Could not check channels'),
      color: Theme.of(context).colorScheme.error,
      actionLabel: text('ลองใหม่', 'Try again'),
      onAction: onRetry,
    );
    final Widget body;
    if (!loaded && failed) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceLg),
        child: error,
      );
    } else if (!loaded) {
      body = Semantics(
        label: text('กำลังตรวจสอบช่องทาง', 'Checking channels'),
        child: Column(children: [
          for (final platform in listed)
            _row(
              key: ValueKey('web-home-channel-loading-${platform.apiValue}'),
              leading: PostDeeSkeleton(
                  width: _logoSize,
                  height: _logoSize,
                  radius: AppTheme.radiusSm,
                  animate: animate),
              label: PostDeeSkeleton(width: 96, height: 12, animate: animate),
            ),
        ]),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceMd),
              child: error,
            ),
          for (final platform in listed)
            _row(
              key: ValueKey('web-home-channel-${platform.apiValue}'),
              leading: SocialPlatformLogo(
                  platform: platform, size: _logoSize, flat: true),
              label: Text(
                platform.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.uiFont(
                  fontSize: AppTheme.fontButton,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              trailing: _trailing(context, platform, results[platform.apiValue]),
            ),
          const SizedBox(height: AppTheme.spaceXs),
        ],
      );
    }
    return _Card(
      key: const ValueKey('web-home-channels'),
      title: webDestinationTitle(context, WebDestination.channels),
      action: _CardLink(
        key: const ValueKey('web-home-open-channels'),
        label: text('จัดการ', 'Manage'),
        onPressed: onOpenChannels,
      ),
      padBody: false,
      child: body,
    );
  }

  Widget _trailing(BuildContext context, SocialPlatform platform,
      SocialConnectionResult? result) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    if (result != null && result.usable) {
      return PostDeeOneLine(
        child: Text(
          text('เชื่อมต่อแล้ว', 'Connected'),
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontLabel,
            fontWeight: FontWeight.w600,
            color: AppTheme.accentCyanInk,
          ),
        ),
      );
    }
    final label = result == null || !result.connected
        ? text('เชื่อมต่อ', 'Connect')
        : result.needsReconnect
            ? text('เชื่อมต่อใหม่', 'Reconnect')
            // Connected, but the plan has locked it: the Channels page says
            // why and what to do.
            : text('จัดการ', 'Manage');
    return PostDeePressFeedback(
      child: OutlinedButton(
        key: ValueKey('web-home-channel-action-${platform.apiValue}'),
        onPressed: onOpenChannels,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, _actionHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
          textStyle: AppTheme.uiFont(
              fontSize: AppTheme.fontLabel, fontWeight: FontWeight.w600),
        ),
        child: PostDeeOneLine(child: Text(label)),
      ),
    );
  }

  Widget _row({
    required Key key,
    required Widget leading,
    required Widget label,
    Widget? trailing,
  }) {
    return Container(
      key: key,
      constraints: const BoxConstraints(minHeight: _rowMinHeight),
      padding: const EdgeInsetsDirectional.fromSTEB(
          AppTheme.spaceLg, AppTheme.spaceXs, AppTheme.spaceMd, AppTheme.spaceXs),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: Row(children: [
        leading,
        const SizedBox(width: AppTheme.spaceMd),
        Expanded(
          child: Align(alignment: AlignmentDirectional.centerStart, child: label),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppTheme.spaceSm),
          trailing,
        ],
      ]),
    );
  }
}
