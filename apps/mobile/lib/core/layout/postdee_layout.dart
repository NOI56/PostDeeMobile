import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Layout decisions that only apply to the web build.
///
/// Android and iOS never take a web branch, at any size: every helper here
/// first asks [isWeb], which is `kIsWeb` outside widget tests.
abstract final class PostDeeLayout {
  /// Width from which the web build swaps the bottom nav for a sidebar.
  static const wideWebMinWidth = 900.0;

  /// Content column of the wide web shell and of pushed pages on the web.
  static const webContentMaxWidth = 760.0;

  /// Column of the sign-in, age and onboarding screens on the web.
  static const webPreShellMaxWidth = 480.0;

  /// Content width of the website's create-post page, which puts its form
  /// and its preview side by side.
  static const webComposerMaxWidth = 1080.0;

  /// Route name of the website's create-post page. The web page frame gives
  /// this one route [webComposerMaxWidth] instead of [webContentMaxWidth].
  static const webComposerRouteName = '/create-post/web';

  /// The website creates posts with its own page (`WebComposerScreen`),
  /// because the phone's composer needs video tools a browser does not have.
  /// False sends every way into the composer to the "use the mobile app"
  /// notice again.
  static const webCanCreatePosts = true;

  /// Lets a widget test take the web branches on the test VM (or force the
  /// mobile ones). Reset it to null in a tear-down.
  @visibleForTesting
  static bool? debugIsWebOverride;

  static bool get isWeb => debugIsWebOverride ?? kIsWeb;

  /// Whether the composer may open in this build.
  static bool get canCreatePosts => !isWeb || webCanCreatePosts;

  /// Plans are sold through the phone stores only. The website shows what
  /// each plan includes and sends buying to the app; a plan bought there
  /// applies to the same account on the website.
  static bool get canBuyPlans => !isWeb;

  /// Web with room for the sidebar layout. Never true on a phone or tablet.
  static bool isWideWeb(double availableWidth) =>
      isWeb && availableWidth >= wideWebMinWidth;

  /// [theme] with every page route after the first framed in a centred
  /// [webContentMaxWidth] column, on the web only. On the web
  /// `defaultTargetPlatform` follows the visitor's operating system, so the
  /// builder is installed for every platform.
  static ThemeData withWebPageFrames(
    ThemeData theme, {
    required BoxDecoration Function() background,
  }) {
    if (!isWeb) return theme;
    final builder = PostDeeWebPageTransitionsBuilder(background: background);
    return theme.copyWith(
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        for (final platform in TargetPlatform.values) platform: builder,
      }),
    );
  }
}

/// Centres [child] in a column at most [maxWidth] wide and tells it that
/// the screen is that wide, because screens size themselves from
/// `MediaQuery.sizeOf` rather than from their constraints.
///
/// The widget tree is the same at every width, so a window resized across
/// [maxWidth] keeps the child's state.
class PostDeeWebFrame extends StatelessWidget {
  const PostDeeWebFrame({
    super.key,
    required this.maxWidth,
    required this.child,
    this.decoration,
  });

  final double maxWidth;
  final Widget child;

  /// Painted across the full width behind the column, so the area beside it
  /// shows the page background instead of whatever lies underneath.
  final BoxDecoration? decoration;

  @override
  Widget build(BuildContext context) {
    final framed = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(constraints.maxWidth, maxWidth)
            : maxWidth;
        final media = MediaQuery.of(context);
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
            child: MediaQuery(
              data: media.copyWith(size: Size(width, media.size.height)),
              child: child,
            ),
          ),
        );
      },
    );
    final background = decoration;
    if (background == null) return framed;
    return DecoratedBox(decoration: background, child: framed);
  }
}

/// A normal page transition whose page, unless it is the first route, sits
/// in a [PostDeeWebFrame] ([PostDeeLayout.webContentMaxWidth] wide, or
/// [PostDeeLayout.webComposerMaxWidth] for the route named
/// [PostDeeLayout.webComposerRouteName]). Used on the web only (see
/// [PostDeeLayout.withWebPageFrames]) so pushed screens stop stretching
/// across a desktop window without editing each route.
class PostDeeWebPageTransitionsBuilder extends PageTransitionsBuilder {
  const PostDeeWebPageTransitionsBuilder({
    required this.background,
    this.transition = const ZoomPageTransitionsBuilder(),
  });

  /// Read on every build so a theme switch repaints the page background.
  final BoxDecoration Function() background;
  final PageTransitionsBuilder transition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // The first route is the shell, which lays itself out for wide screens.
    final page = route.isFirst
        ? child
        : PostDeeWebFrame(
            maxWidth:
                route.settings.name == PostDeeLayout.webComposerRouteName
                    ? PostDeeLayout.webComposerMaxWidth
                    : PostDeeLayout.webContentMaxWidth,
            decoration: background(),
            child: child,
          );
    return transition.buildTransitions<T>(
        route, context, animation, secondaryAnimation, page);
  }
}

/// Placed by the shell around its tabs on the web to say whether a floating
/// bottom nav covers their lower edge. `AppTheme.navClearance` reads it; on
/// Android and iOS it is absent and the nav is always there.
class PostDeeNavClearanceScope extends InheritedWidget {
  const PostDeeNavClearanceScope({
    super.key,
    required this.hasFloatingNav,
    required super.child,
  });

  final bool hasFloatingNav;

  /// True unless an enclosing scope says there is no floating nav.
  static bool hasFloatingNavOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PostDeeNavClearanceScope>()
          ?.hasFloatingNav ??
      true;

  @override
  bool updateShouldNotify(PostDeeNavClearanceScope oldWidget) =>
      hasFloatingNav != oldWidget.hasFloatingNav;
}
