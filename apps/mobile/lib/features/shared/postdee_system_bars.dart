import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';

/// Gives a full-screen page that has no AppBar and no bottom navigation its
/// own system bar colours. Without it such a page keeps Android's defaults on
/// a cold start: a grey scrim behind the status bar and a black navigation bar.
class PostDeeSystemBars extends StatelessWidget {
  const PostDeeSystemBars({
    super.key,
    required this.child,
    this.navigationBarColor,
    this.lightBackground,
  });

  final Widget child;

  /// Colour behind the system navigation bar. Defaults to the bottom colour of
  /// the page gradient, so the bar continues the page.
  final Color? navigationBarColor;

  /// Whether the page behind the bars is light (dark icons). Defaults to the
  /// app's display mode.
  final bool? lightBackground;

  static SystemUiOverlayStyle styleFor({
    required Color navigationBarColor,
    required bool lightBackground,
  }) =>
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            lightBackground ? Brightness.dark : Brightness.light,
        statusBarBrightness:
            lightBackground ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: navigationBarColor,
        systemNavigationBarDividerColor: navigationBarColor,
        systemNavigationBarIconBrightness:
            lightBackground ? Brightness.dark : Brightness.light,
        systemNavigationBarContrastEnforced: false,
      );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: styleFor(
        navigationBarColor:
            navigationBarColor ?? AppTheme.screenGradient.colors.last,
        lightBackground: lightBackground ?? AppTheme.isLightMode,
      ),
      child: child,
    );
  }
}
