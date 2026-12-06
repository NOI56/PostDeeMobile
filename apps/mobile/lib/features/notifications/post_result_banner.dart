import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'firebase_push_messaging_gateway.dart';

/// How long a post-result banner stays before it slides away by itself.
const postResultBannerVisibleFor = Duration(seconds: 6);

/// The look of a post-result banner, from the push's `outcome`.
enum PostResultBannerTone {
  /// Every channel received the post.
  success,

  /// Some channels received it and some did not.
  partial,

  /// No channel received it.
  failed,

  /// An outcome this build does not know; reads as a plain notice.
  info,
}

/// The banner look for a `publish_result` push's data `outcome`.
PostResultBannerTone postResultBannerToneFor(String? outcome) =>
    switch (outcome?.trim().toUpperCase()) {
      'PUBLISHED' => PostResultBannerTone.success,
      'PARTIAL_PUBLISHED' => PostResultBannerTone.partial,
      'FAILED' => PostResultBannerTone.failed,
      _ => PostResultBannerTone.info,
    };

/// Shows a post result that arrives while the app is open as a card that
/// drops down from the top of the screen (owner request 2026-12-06), the
/// way the phone shows it when the app is closed. It is tinted like the
/// bottom toasts (red failed, amber partly sent, green sent), carries the
/// push's own title and text, opens the post on a tap, goes away on a swipe
/// up, and leaves by itself after [postResultBannerVisibleFor]. One banner
/// at a time: a newer result replaces the one on screen.
class PostResultBannerPresenter {
  OverlayEntry? _entry;

  /// Whether a banner is on screen now.
  bool get isShowing => _entry != null;

  /// Shows [message] on [overlay] (the app's root overlay, so the banner
  /// stays above pages opened after it). A tap calls [onOpenPost] with the
  /// message's post id, when it has one.
  void showMessage(
    OverlayState overlay,
    PushNotificationMessage message, {
    required void Function(String postId) onOpenPost,
  }) {
    final title = message.title.trim();
    final body = message.body.trim();
    if (title.isEmpty && body.isEmpty) return;
    final postId = message.postId?.trim();
    hide();
    late final OverlayEntry entry;
    void closed() {
      if (!identical(_entry, entry)) return;
      _entry = null;
      entry
        ..remove()
        ..dispose();
    }

    entry = OverlayEntry(
      builder: (_) => _PostResultBannerHost(
        title: title,
        body: body,
        tone: postResultBannerToneFor(message.outcome),
        onOpen: postId == null || postId.isEmpty
            ? null
            : () => onOpenPost(postId),
        onClosed: closed,
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// Removes the banner at once, such as when the signed-in account changes.
  void hide() {
    final entry = _entry;
    _entry = null;
    entry
      ?..remove()
      ..dispose();
  }

  void dispose() => hide();
}

class _PostResultBannerHost extends StatefulWidget {
  const _PostResultBannerHost({
    required this.title,
    required this.body,
    required this.tone,
    required this.onOpen,
    required this.onClosed,
  });

  final String title;
  final String body;
  final PostResultBannerTone tone;
  final VoidCallback? onOpen;
  final VoidCallback onClosed;

  @override
  State<_PostResultBannerHost> createState() => _PostResultBannerHostState();
}

class _PostResultBannerHostState extends State<_PostResultBannerHost>
    with SingleTickerProviderStateMixin {
  static const _enter = Duration(milliseconds: 280);
  static const _exit = Duration(milliseconds: 180);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _enter,
    reverseDuration: _exit,
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _controller, curve: PostDeeMotion.enter,
          reverseCurve: PostDeeMotion.exit);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -1),
    end: Offset.zero,
  ).animate(_fade);
  Timer? _timer;
  bool _closing = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With animations off the banner appears and leaves without moving.
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _controller
      ..duration = still ? Duration.zero : _enter
      ..reverseDuration = still ? Duration.zero : _exit;
    if (_started) return;
    _started = true;
    _controller.forward();
    _timer = Timer(postResultBannerVisibleFor, _close);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    _controller.reverse().whenCompleteOrCancel(() {
      if (mounted) widget.onClosed();
    });
  }

  void _open() {
    if (_closing) return;
    widget.onOpen?.call();
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final (icon, ink, background, border) = switch (widget.tone) {
      PostResultBannerTone.success => (
          Icons.check_circle_rounded,
          AppTheme.statusDoneInk,
          AppTheme.toastSuccessBackground,
          AppTheme.toastSuccessBorder,
        ),
      PostResultBannerTone.partial => (
          Icons.info_rounded,
          AppTheme.warning,
          AppTheme.toastWarningBackground,
          AppTheme.toastWarningBorder,
        ),
      PostResultBannerTone.failed => (
          Icons.error_rounded,
          AppTheme.danger,
          AppTheme.toastErrorBackground,
          AppTheme.toastErrorBorder,
        ),
      PostResultBannerTone.info => (
          Icons.info_rounded,
          AppTheme.statusNeutralInk,
          AppTheme.toastInfoBackground,
          AppTheme.toastInfoBorder,
        ),
    };
    final card = Material(
      color: background,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              14, 13, AppTheme.spaceLg, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                key: ValueKey('post-result-banner-icon-${widget.tone.name}'),
                size: 22,
                color: ink,
              ),
              const SizedBox(width: AppTheme.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.title.isNotEmpty)
                      PostDeeBalancedWrap(child: Text(
                        widget.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiFont(
                          fontSize: AppTheme.fontButton,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ).copyWith(height: 1.35),
                      )),
                    if (widget.title.isNotEmpty && widget.body.isNotEmpty)
                      const SizedBox(height: 2),
                    if (widget.body.isNotEmpty)
                      PostDeeBalancedWrap(child: Text(
                        widget.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.toastText(AppTheme.textSecondary),
                      )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceMd, AppTheme.spaceSm, AppTheme.spaceMd, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _fade,
                child: Dismissible(
                  key: const ValueKey('post-result-banner-dismiss'),
                  direction: DismissDirection.up,
                  resizeDuration: null,
                  onDismissed: (_) {
                    _closing = true;
                    _timer?.cancel();
                    widget.onClosed();
                  },
                  child: Semantics(
                    key: const ValueKey('post-result-banner'),
                    container: true,
                    liveRegion: true,
                    button: widget.onOpen != null,
                    child: card,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
