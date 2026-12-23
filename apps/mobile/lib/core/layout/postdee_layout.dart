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

  /// Column of a phone screen on the website: pushed pages, and a phone
  /// screen a destination page still embeds.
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

  /// Whether this is the iPhone app. In a browser the theme's platform is
  /// the visitor's device, so an iPhone or iPad reports iOS there too, and
  /// the website must not offer what only the app can do (Sign in with
  /// Apple) or name Apple's store for a plan that was paid elsewhere.
  static bool isIphoneApp(BuildContext context) =>
      !isWeb && Theme.of(context).platform == TargetPlatform.iOS;

  /// Web with room for the sidebar layout. Never true on a phone or tablet.
  static bool isWideWeb(double availableWidth) =>
      isWeb && availableWidth >= wideWebMinWidth;

  /// The browser window's width, whatever column [context] sits in. Pages in
  /// the wide shell see a narrowed `MediaQuery`, so a decision about the
  /// whole window (a sheet that becomes a dialog) reads the view instead.
  /// Read it when acting, not while building: it does not rebuild [context]
  /// when the window is resized.
  static double windowWidthOf(BuildContext context) {
    final view = View.maybeOf(context);
    if (view == null) return MediaQuery.sizeOf(context).width;
    return view.physicalSize.width / view.devicePixelRatio;
  }

  /// Whether the browser window is wide enough for the sidebar layout.
  /// Never true on a phone or tablet.
  static bool isWideWebWindow(BuildContext context) =>
      isWeb && isWideWeb(windowWidthOf(context));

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

/// Sizes of the website's own frame (sidebar, page header, sign-in panel),
/// from the approved desktop mockup of 2026-11-29. Screens shared with the
/// phone keep `AppTheme`; these values exist only where the browser layout
/// needs a size the phone scale does not have.
abstract final class PostDeeWebMetrics {
  static const sidebarWidth = 248.0;
  static const sidebarWordmarkHeight = 32.0;
  static const sidebarCreateHeight = 44.0;
  static const sidebarRowHeight = 40.0;
  static const sidebarIconSize = 19.0;
  static const avatarSize = 32.0;

  static const headerHeight = 64.0;
  static const headerActionSize = 40.0;
  static const pageTitleSize = 22.0;
  static const pageSidePadding = 32.0;
  static const pageTopPadding = 24.0;
  static const pageMaxWidth = 1320.0;
  static const tabHeight = 44.0;
  static const tabUnderline = 2.0;

  /// Bottom sheets open as centred dialogs this wide at most.
  static const sheetDialogMaxWidth = 560.0;

  /// Floating confirmation cards open as centred dialogs this wide at most.
  static const confirmDialogMaxWidth = 480.0;

  static const signInFormMaxWidth = 400.0;
  static const signInHeadlineSize = 36.0;
  static const signInLogoSize = 44.0;
  static const signInPanelPadding = 48.0;

  /// The sign-in page's notes (requirement, helper and terms lines): the
  /// phone's 12 px caption is too small at desk distance.
  static const signInNoteSize = 14.0;

  /// The channel logos above the narrow website's sign-in card.
  static const signInNarrowLogoSize = 36.0;
}

/// A page the website draws across the whole content area (its own header
/// and body). [PostDeeWebPageTransitionsBuilder] leaves it unframed, where a
/// plain [MaterialPageRoute] gets the phone-width column.
class PostDeeWebPageRoute<T> extends MaterialPageRoute<T> {
  PostDeeWebPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });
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
    this.alignment = Alignment.topCenter,
  });

  final double maxWidth;
  final Widget child;

  /// Painted across the full width behind the column, so the area beside it
  /// shows the page background instead of whatever lies underneath.
  final BoxDecoration? decoration;

  /// Where the column sits when the space is wider than [maxWidth].
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final framed = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(constraints.maxWidth, maxWidth)
            : maxWidth;
        final media = MediaQuery.of(context);
        return Align(
          alignment: alignment,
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

/// A normal page transition whose page, unless it is the first route of its
/// navigator, sits in a [PostDeeWebFrame] ([PostDeeLayout.webContentMaxWidth]
/// wide, or [PostDeeLayout.webComposerMaxWidth] for the route named
/// [PostDeeLayout.webComposerRouteName]). Used on the web only (see
/// [PostDeeLayout.withWebPageFrames]) so pushed screens stop stretching
/// across a desktop window without editing each route.
///
/// The frame measures the space it gets, so the same builder serves the root
/// navigator (the whole window) and the wide shell's content navigator (the
/// area beside the sidebar). The first route of either lays itself out, and a
/// [PostDeeWebPageRoute] draws its own full-width page; neither is framed, so
/// nothing is framed twice.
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
    // The first route is the shell (or the content area's destinations),
    // which lays itself out for wide screens.
    final page = route.isFirst || route is PostDeeWebPageRoute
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
