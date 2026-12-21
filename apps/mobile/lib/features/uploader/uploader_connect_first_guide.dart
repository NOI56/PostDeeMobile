import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'channel_localizations.dart';

/// The "start here" bubble under the channels step's status card while an
/// account has nothing connected yet (owner's pick 2026-12-21, option C:
/// "ป้ายแนะนำครั้งแรก"). It points up at the card's Connect button, says in
/// one breath what that button leads to (choose an app, sign in, allow),
/// and goes away for good with "Got it" ([onDismiss]); the screen decides
/// when it shows (`uploader_connect_guide.dart`).
///
/// It is not a coach mark: nothing dims and the screen stays usable.
class UploaderConnectFirstGuide extends StatelessWidget {
  const UploaderConnectFirstGuide({super.key, required this.onDismiss});

  final VoidCallback onDismiss;

  /// How far in from the card's end edge the pointer sits, so it points at
  /// the Connect button rather than the middle of the card.
  static const pointerInset = 44.0;

  @override
  Widget build(BuildContext context) {
    // Each language's sentence names the button by that language's label.
    final body = channelText(
        context,
        'แตะ “เชื่อมต่อ” แล้วเลือกแอป เช่น TikTok หรือ YouTube จากนั้นเข้าสู่ระบบและกดอนุญาต ทำครั้งเดียวจบ',
        'Tap “Connect” and choose an app, such as TikTok or YouTube. Then sign in and allow PostDee. You only do this once.');
    return Semantics(
      key: const ValueKey('uploader-connect-first-guide'),
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: pointerInset),
              child: CustomPaint(
                size: const Size(18, 9),
                painter: _PointerPainter(AppTheme.actionBackground),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.actionBackground,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(AppTheme.spaceMd,
                  AppTheme.spaceMd, AppTheme.spaceXs, AppTheme.spaceXs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.only(end: AppTheme.spaceSm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PostDeeBalancedWrap(
                          child: Text(
                            keepWordsTogether(channelText(
                                context, 'เริ่มตรงนี้ก่อน', 'Start here')),
                            style: AppTheme.bodyStrong
                                .copyWith(color: Colors.white),
                          ),
                        ),
                        const SizedBox(height: AppTheme.spaceXs),
                        PostDeeBalancedWrap(
                          child: Text(
                            keepWordsTogether(body),
                            key: const ValueKey(
                                'uploader-connect-first-guide-body'),
                            style: AppTheme.labelText
                                .copyWith(color: Colors.white, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      key: const ValueKey(
                          'uploader-connect-first-guide-dismiss'),
                      onPressed: onDismiss,
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.white),
                      child: PostDeeOneLine(
                        child: Text(
                            channelText(context, 'เข้าใจแล้ว', 'Got it')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The bubble's upward point toward the Connect button.
class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PointerPainter oldDelegate) => oldDelegate.color != color;
}
