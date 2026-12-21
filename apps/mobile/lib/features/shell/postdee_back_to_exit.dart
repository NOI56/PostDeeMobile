import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../shared/postdee_toast.dart';

/// Android Back on the main screen (tester feedback 2026-11-30): one stray
/// press must not close PostDee.
///
/// On another tab Back goes to Home ([onGoHome]); a tab that steps back
/// through its own pages first (the Store link tab) passes null and keeps
/// handling Back itself. On Home the first press shows a short reminder, and
/// only a second press within [exitWindow] leaves the app the normal way.
/// Routes pushed above the main screen (Create post, a post's details,
/// sheets) still close first, because Back reaches this guard only when the
/// main screen is the top route.
///
/// Switched off ([enabled] false) Back behaves exactly as before; the shell
/// switches it off on the website and on iPhone, which has no Back button.
class PostDeeBackToExitGuard extends StatefulWidget {
  const PostDeeBackToExitGuard({
    super.key,
    required this.enabled,
    required this.onHomeTab,
    required this.onGoHome,
    required this.child,
  });

  /// How long after the reminder a second Back still leaves the app.
  static const exitWindow = Duration(seconds: 2);

  final bool enabled;
  final bool onHomeTab;
  final VoidCallback? onGoHome;
  final Widget child;

  @override
  State<PostDeeBackToExitGuard> createState() => _PostDeeBackToExitGuardState();
}

class _PostDeeBackToExitGuardState extends State<PostDeeBackToExitGuard> {
  Timer? _exitWindow;

  bool get _exitArmed => _exitWindow?.isActive ?? false;

  @override
  void didUpdateWidget(covariant PostDeeBackToExitGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Leaving Home, or switching the guard off, forgets the first press.
    if (!widget.onHomeTab || !widget.enabled) _disarm();
  }

  @override
  void dispose() {
    _exitWindow?.cancel();
    super.dispose();
  }

  void _disarm() {
    _exitWindow?.cancel();
    _exitWindow = null;
  }

  void _onBack(bool didPop, Object? _) {
    if (didPop || !widget.enabled || !mounted) return;
    if (!widget.onHomeTab) {
      widget.onGoHome?.call();
      return;
    }
    setState(() {
      _exitWindow = Timer(PostDeeBackToExitGuard.exitWindow, () {
        if (mounted) setState(_disarm);
      });
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
        Text(postDeeText(context, 'กดย้อนกลับอีกครั้งเพื่อออกจากแอป',
            'Press back again to exit')),
        key: const ValueKey('back-to-exit-hint'),
        icon: Icons.arrow_back_rounded,
        tone: PostDeeToastTone.info,
        duration: PostDeeBackToExitGuard.exitWindow,
      ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      // While the reminder is up, the main screen lets Back through, so the
      // system closes the app as it always did.
      canPop: !widget.enabled || (widget.onHomeTab && _exitArmed),
      onPopInvokedWithResult: _onBack,
      child: widget.child,
    );
  }
}
