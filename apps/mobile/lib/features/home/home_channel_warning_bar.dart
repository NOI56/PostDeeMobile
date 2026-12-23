import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/connections_screen.dart' show connectablePlatforms;
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Why Home asks the member to look at Connect channels. Shown only while
/// post stats replace the always-visible connections card (2026-12-01).
enum HomeChannelWarningKind { reconnect, cleanup, nothingConnected }

class HomeChannelWarning {
  const HomeChannelWarning(this.kind, {this.platforms = const []});

  final HomeChannelWarningKind kind;

  /// The channels to connect again ([HomeChannelWarningKind.reconnect]).
  final List<SocialPlatform> platforms;
}

/// The one warning Home shows for [connections], or null when every channel
/// is fine. A channel that must be connected again comes first (it names the
/// channels), then a standing cleanup warning, then no usable channel at all.
/// A reminder channel counts: the member can make a post for it.
HomeChannelWarning? homeChannelWarningFor(
    List<SocialConnectionResult> connections) {
  final reconnect = {
    for (final connection in connections)
      if (connection.needsReconnect) connection.platform,
  };
  if (reconnect.isNotEmpty) {
    return HomeChannelWarning(HomeChannelWarningKind.reconnect,
        platforms: connectablePlatforms
            .where((platform) => reconnect.contains(platform.apiValue))
            .toList());
  }
  if (connections is SocialConnectionList &&
      connections.cleanupWarnings.isNotEmpty) {
    return const HomeChannelWarning(HomeChannelWarningKind.cleanup);
  }
  final usable = connections.any((connection) =>
      connection.usable &&
      (connection.isReminder ||
          connectablePlatforms
              .any((platform) => platform.apiValue == connection.platform)));
  return usable
      ? null
      : const HomeChannelWarning(HomeChannelWarningKind.nothingConnected);
}

/// A small bar above the stats card that leads to Connect channels. With
/// [onRetry] it says the channels could not be checked instead.
class HomeChannelWarningBar extends StatelessWidget {
  const HomeChannelWarningBar({
    super.key,
    this.warning,
    this.onOpenConnections,
    this.onRetry,
    this.primaryAction = false,
  }) : assert(warning != null || onRetry != null);

  final HomeChannelWarning? warning;
  final VoidCallback? onOpenConnections;
  final VoidCallback? onRetry;

  /// The member has no usable channel yet, so connecting one is the first
  /// step on Home: its button is filled instead of a text button.
  final bool primaryAction;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final warning = this.warning;
    final retry = onRetry;
    final problem = retry == null &&
        warning != null &&
        warning.kind != HomeChannelWarningKind.nothingConnected;
    final String message;
    final IconData icon;
    if (retry != null || warning == null) {
      message = text('ตรวจสอบช่องทางไม่ได้', 'Could not check channels');
      icon = Icons.sync_problem_rounded;
    } else {
      switch (warning.kind) {
        case HomeChannelWarningKind.reconnect:
          // Platform names are never translated.
          final names =
              warning.platforms.map((platform) => platform.label).join(', ');
          message = text('ต้องเชื่อมต่อ $names ใหม่',
              'Reconnect $names to keep posting');
          icon = Icons.link_off_rounded;
        case HomeChannelWarningKind.cleanup:
          message = text('บางช่องทางจะถูกตัดการเชื่อมต่อเร็ว ๆ นี้',
              'Some channels will be disconnected soon');
          icon = Icons.warning_amber_rounded;
        case HomeChannelWarningKind.nothingConnected:
          message =
              text('ยังไม่ได้เชื่อมช่องทาง', 'No channel connected yet');
          icon = Icons.link_rounded;
      }
    }
    final ink = problem ? AppTheme.warning : AppTheme.accentCyanInk;
    final action = retry != null
        ? TextButton(
            key: const ValueKey('home-channel-warning-retry'),
            onPressed: retry,
            child: PostDeeBalancedWrap(child: Text(text('ลองใหม่', 'Try again'))))
        : _openButton(PostDeeBalancedWrap(child: Text(switch (warning!.kind) {
            HomeChannelWarningKind.reconnect =>
              text('เชื่อมต่อใหม่', 'Reconnect'),
            HomeChannelWarningKind.cleanup => text('จัดการ', 'Manage'),
            // "เชื่อมต่อ" overflows a narrow row with large text.
            HomeChannelWarningKind.nothingConnected =>
              text('เชื่อม', 'Connect'),
          })));
    return Container(
      key: ValueKey(retry != null
          ? 'home-channel-warning-error'
          : 'home-channel-warning-${warning!.kind.name}'),
      padding: const EdgeInsetsDirectional.fromSTEB(
          AppTheme.spaceMd, AppTheme.spaceXs, AppTheme.spaceXs, AppTheme.spaceXs),
      decoration: BoxDecoration(
        color: problem ? AppTheme.statusWaitingBackground : AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
            color: problem
                ? AppTheme.warning.withValues(alpha: 0.35)
                : AppTheme.border),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final line = Row(children: [
          Icon(icon, size: 20, color: ink),
          const SizedBox(width: AppTheme.spaceSm),
          Expanded(
            child: PostDeeBalancedWrap(child: Text(keepWordsTogether(message),
                style: AppTheme.labelText.copyWith(
                    fontWeight: FontWeight.w600, color: AppTheme.textPrimary))),
          ),
        ]);
        // Large text or a narrow phone: the button moves under the message
        // instead of squeezing it.
        final stack = constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        if (stack) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
                padding: const EdgeInsets.only(top: AppTheme.spaceSm),
                child: line),
            Align(alignment: AlignmentDirectional.centerEnd, child: action),
          ]);
        }
        return Row(children: [
          Expanded(child: line),
          const SizedBox(width: AppTheme.spaceXs),
          action,
        ]);
      }),
    );
  }

  Widget _openButton(Widget label) => primaryAction
      ? PostDeePressFeedback(
          enabled: onOpenConnections != null,
          child: FilledButton(
              key: const ValueKey('home-channel-warning-open'),
              onPressed: onOpenConnections,
              child: label))
      : TextButton(
          key: const ValueKey('home-channel-warning-open'),
          onPressed: onOpenConnections,
          child: label);
}
