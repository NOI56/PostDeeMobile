import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'channel_localizations.dart';

/// The channels step's status card: the connected count, a check in
/// progress, a failed check (its tap tries again), or nothing connected yet.
/// Any other tap opens Connect channels.
///
/// With nothing connected and nothing to connect again, the card asks the
/// seller to connect (owner's pick 2026-12-21, option C: "แถบเดิมกลายเป็นปุ่ม
/// ชัด"): a plain card with a green outline and a "Connect" button, because a
/// new seller read the old tinted strip as a warning rather than a place to
/// start. The first-time bubble under it is `uploader_connect_first_guide`.
class UploaderChannelStatusCard extends StatelessWidget {
  const UploaderChannelStatusCard({
    super.key,
    required this.isLoading,
    required this.errorMessage,
    required this.blocked,
    required this.hasConnected,
    required this.statusTitle,
    required this.onOpenConnections,
    required this.onRetry,
    this.connectAgainLine,
    this.accountSetEmptyMessage,
    this.draftChannelsMessage,
  });

  final bool isLoading;

  /// Why the channels could not be checked; the card then offers a retry.
  final String? errorMessage;

  /// Next was refused because the check failed: the card is the error.
  final bool blocked;
  final bool hasConnected;

  /// The bold line once the channels are known, as Thai source text.
  final String statusTitle;

  /// Localized line naming accounts to connect again, or null.
  final String? connectAgainLine;

  /// Localized line for a chosen account set with nothing connected.
  final String? accountSetEmptyMessage;

  /// Localized line naming the draft's channels while they cannot be listed.
  final String? draftChannelsMessage;
  final VoidCallback onOpenConnections;
  final VoidCallback onRetry;

  /// Nothing to connect again, nothing failed: the card's job is to get the
  /// seller to their first channel.
  bool get asksToConnect =>
      !isLoading &&
      errorMessage == null &&
      !hasConnected &&
      connectAgainLine == null;

  /// The second line in Thai source or already localized text (ChannelText
  /// leaves text it does not know unchanged); null when the bold line says
  /// it all (connected with nothing to flag, owner decision 2026-12-01).
  String? get _detail {
    final hasError = errorMessage != null;
    if (draftChannelsMessage == null &&
        !isLoading &&
        !hasError &&
        hasConnected &&
        connectAgainLine == null) {
      return null;
    }
    return draftChannelsMessage ??
        (isLoading
            ? 'กรุณารอสักครู่'
            : hasError
                ? 'ยังตรวจบัญชีที่เชื่อมไว้ไม่ได้ กรุณาลองใหม่ก่อนโพสต์'
                : connectAgainLine ??
                    accountSetEmptyMessage ??
                    'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์');
  }

  @override
  Widget build(BuildContext context) =>
      asksToConnect ? _connectPrompt(context) : _status(context);

  TextStyle get _promptTitleStyle => AppTheme.labelText
      .copyWith(fontWeight: FontWeight.w700, color: AppTheme.textPrimary);

  TextStyle get _promptDetailStyle =>
      AppTheme.captionText.copyWith(color: AppTheme.textSecondary);

  /// Whether the Connect button goes under the text instead of beside it: a
  /// narrow card, large text, or a button that would leave the text less
  /// room than its longest word (the same rule Connect channels' rows use).
  bool _promptStacks(BuildContext context, double maxWidth, String detail,
      String connectLabel) {
    final scaler = MediaQuery.textScalerOf(context);
    if (maxWidth < 280 || scaler.scale(13.5) > 18) return true;
    final base = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    double measure(String text, TextStyle? style, {bool longestWord = false}) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: base.merge(style)),
          textDirection: direction,
          textScaler: scaler)
        ..layout();
      final width = longestWord ? painter.minIntrinsicWidth : painter.width;
      painter.dispose();
      return width;
    }

    final longestWord = math.max(
        measure(localizeChannelMessage(context, statusTitle), _promptTitleStyle,
            longestWord: true),
        measure(localizeChannelMessage(context, detail), _promptDetailStyle,
            longestWord: true));
    // The theme's filled button: 24 on each side, at least 64 wide.
    final button = math.max(64.0,
        measure(connectLabel, Theme.of(context).textTheme.labelLarge) + 48);
    final textRoom = maxWidth - 13 - 2 * AppTheme.spaceSm - 3 - button;
    return textRoom < math.max(longestWord, maxWidth * 0.4);
  }

  Widget _connectPrompt(BuildContext context) {
    final detail = _detail!;
    final connectLabel = channelText(context, 'เชื่อมต่อ', 'Connect');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PostDeeBalancedWrap(
          child: ChannelText(statusTitle, style: _promptTitleStyle),
        ),
        const SizedBox(height: 2),
        PostDeeBalancedWrap(
          child: ChannelText(detail, style: _promptDetailStyle),
        ),
      ],
    );
    final button = PostDeePressFeedback(
      child: FilledButton(
        key: const ValueKey('uploader-channel-status-connect'),
        onPressed: onOpenConnections,
        child: PostDeeOneLine(child: Text(connectLabel)),
      ),
    );
    return Semantics(
      key: const ValueKey('uploader-channel-status'),
      button: true,
      excludeSemantics: true,
      label: localizeChannelMessage(context, statusTitle),
      hint: localizeChannelMessage(context, detail),
      onTap: onOpenConnections,
      child: PostDeePressFeedback(
        child: GestureDetector(
          onTap: onOpenConnections,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(
                13, AppTheme.spaceSm, AppTheme.spaceSm, AppTheme.spaceSm),
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(color: AppTheme.selectedOutline, width: 1.5),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => _promptStacks(
                      context, constraints.maxWidth + 13 + AppTheme.spaceSm + 3,
                      detail, connectLabel)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        text,
                        const SizedBox(height: AppTheme.spaceSm),
                        Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: button),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: text),
                        const SizedBox(width: AppTheme.spaceSm),
                        button,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _status(BuildContext context) {
    final hasError = errorMessage != null;
    final errorColor = Theme.of(context).colorScheme.error;
    final statusColor = blocked
        ? errorColor
        : hasConnected
            ? AppTheme.accentCyanInk
            : AppTheme.warning;
    final detail = _detail;
    return Semantics(
      key: const ValueKey('uploader-channel-status'),
      button: true,
      liveRegion: blocked,
      label: localizeChannelMessage(
          context,
          isLoading
              ? 'กำลังตรวจสอบช่องทาง'
              : hasError
                  ? 'ตรวจสอบช่องทางไม่ได้ ลองใหม่'
                  : statusTitle),
      child: PostDeePressFeedback(
        child: GestureDetector(
          onTap: hasError ? onRetry : onOpenConnections,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ChannelText(
                        isLoading
                            ? 'กำลังตรวจสอบช่องทาง...'
                            : errorMessage ?? statusTitle,
                        style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 1),
                        ChannelText(
                          detail,
                          style: TextStyle(
                            fontSize: AppTheme.fontMicro,
                            color: hasConnected && connectAgainLine == null
                                ? AppTheme.textSecondary
                                : AppTheme.warning,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: statusColor,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
