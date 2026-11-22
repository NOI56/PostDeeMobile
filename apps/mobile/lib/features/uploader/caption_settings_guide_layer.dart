import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Shown over the create-post screen the first time an account reaches the
/// caption step (owner decision 2026-11-22). It dims the screen, takes every
/// tap, and puts one copy of the AI caption settings button over the real
/// one, so the seller's way on is to open the settings and see what can be
/// set there. Back still leaves the step; the guide then comes back on the
/// next visit until the button has been tapped once.
///
/// Fails open: while the real button is not on screen, nothing is drawn and
/// nothing is blocked.
class CaptionSettingsGuideLayer extends StatefulWidget {
  const CaptionSettingsGuideLayer({
    super.key,
    required this.link,
    required this.targetKey,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onOpenSettings,
  });

  /// Linked to a [CompositedTransformTarget] around the real button, so the
  /// copy follows it through the step's entrance and any scroll.
  final LayerLink link;

  /// The real button's subtree, used to bring it into view and to place the
  /// explanation above or below it.
  final GlobalKey targetKey;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback onOpenSettings;

  @override
  State<CaptionSettingsGuideLayer> createState() =>
      _CaptionSettingsGuideLayerState();
}

/// The scrim of the app's floating confirmation sheets.
const _scrim = Color(0x800A120E);
const _gap = AppTheme.spaceSm;
const _edge = AppTheme.spaceMd;

class _CaptionSettingsGuideLayerState extends State<CaptionSettingsGuideLayer> {
  final _contentKey = GlobalKey();
  bool _ready = false;
  bool _revealed = false;
  bool _bubbleAbove = false;
  double _bubbleMaxHeight = double.infinity;

  @override
  void initState() {
    super.initState();
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant CaptionSettingsGuideLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleCheck();
  }

  void _scheduleCheck() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _check())
      ..scheduleFrame();
  }

  void _check() {
    if (!mounted) return;
    final target = widget.targetKey.currentContext;
    final targetBox = target?.findRenderObject();
    final layerBox = context.findRenderObject();
    if (target == null ||
        targetBox is! RenderBox ||
        !targetBox.attached ||
        !targetBox.hasSize ||
        layerBox is! RenderBox ||
        !layerBox.hasSize) {
      if (_ready) setState(() => _ready = false);
      return;
    }
    if (!_revealed) {
      // The barrier stops scrolling, so bring the button fully into view
      // first and measure again once the list has moved.
      _revealed = true;
      Scrollable.ensureVisible(target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      Scrollable.ensureVisible(target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      _scheduleCheck();
      return;
    }
    final topLeft = targetBox.localToGlobal(Offset.zero, ancestor: layerBox);
    final spaceAbove = topLeft.dy - _gap - _edge;
    final spaceBelow = layerBox.size.height -
        (topLeft.dy + targetBox.size.height) -
        _gap -
        _edge;
    final content = _contentKey.currentContext?.findRenderObject();
    // The content sits in a scroll view, so its size is its natural height.
    final natural = content is RenderBox && content.hasSize
        ? content.size.height + 2
        : 0.0;
    final above = natural > spaceBelow && spaceAbove > spaceBelow;
    final maxHeight = math.max(0.0, above ? spaceAbove : spaceBelow);
    if (!_ready ||
        above != _bubbleAbove ||
        (maxHeight - _bubbleMaxHeight).abs() > 0.5) {
      setState(() {
        _ready = true;
        _bubbleAbove = above;
        _bubbleMaxHeight = maxHeight;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Laid out from the first frame so it can be measured, but drawn and
    // tappable only once the real button is known to be on screen.
    return SizedBox.expand(
      child: Offstage(
        offstage: !_ready,
        child: BlockSemantics(
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(builder: (context, constraints) {
              final bubbleWidth = math.min(
                  340.0, math.max(0.0, constraints.maxWidth - 40));
              return Stack(children: [
                const Positioned.fill(
                  child: ModalBarrier(
                    key: ValueKey('caption-settings-guide-barrier'),
                    dismissible: false,
                    color: _scrim,
                  ),
                ),
                CompositedTransformFollower(
                  link: widget.link,
                  showWhenUnlinked: false,
                  targetAnchor: _bubbleAbove
                      ? Alignment.topRight
                      : Alignment.bottomRight,
                  followerAnchor: _bubbleAbove
                      ? Alignment.bottomRight
                      : Alignment.topRight,
                  offset: Offset(0, _bubbleAbove ? -_gap : _gap),
                  child: SizedBox(
                    width: bubbleWidth,
                    child: _bubble(context),
                  ),
                ),
                CompositedTransformFollower(
                  link: widget.link,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.center,
                  followerAnchor: Alignment.center,
                  child: PostDeePressFeedback(
                    child: IconButton(
                      key: const ValueKey('caption-settings-guide-button'),
                      tooltip: widget.buttonLabel,
                      onPressed: _ready ? widget.onOpenSettings : null,
                      icon: const Icon(Icons.settings_outlined),
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(52),
                        backgroundColor: AppTheme.glass,
                        foregroundColor: AppTheme.accentCyanInk,
                        side: const BorderSide(
                            color: AppTheme.selectedOutline, width: 2),
                      ),
                    ),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _bubble(BuildContext context) => Semantics(
        key: const ValueKey('caption-settings-guide-bubble'),
        container: true,
        liveRegion: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: _bubbleMaxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: SingleChildScrollView(
              primary: false,
              child: Padding(
                key: _contentKey,
                padding: const EdgeInsets.all(AppTheme.spaceLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(keepWordsTogether(widget.title),
                        key: const ValueKey('caption-settings-guide-title'),
                        style: AppTheme.bodyStrong),
                    const SizedBox(height: AppTheme.spaceXs),
                    Text(keepWordsTogether(widget.message),
                        key: const ValueKey('caption-settings-guide-message'),
                        style: AppTheme.bodyText
                            .copyWith(color: AppTheme.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
