import 'dart:async';

import 'package:flutter/material.dart';

/// The website's content area: a navigator of its own, so a page pushed
/// from a destination (Post details, Connect channels, the create-post page)
/// opens beside the sidebar instead of covering the window.
///
/// The shell keeps it mounted on wide and narrow windows (with a global
/// key), so pages pushed in one layout survive a window resize into the
/// other. Its first page is [root], rebuilt whenever this widget is.
///
/// Back (the browser's button or Android's) pops this navigator before the
/// app's root navigator. A page's own leave guard (`PopScope`) keeps working:
/// the pop asks it instead of closing the page.
class PostDeeWebContentNavigator extends StatefulWidget {
  const PostDeeWebContentNavigator({super.key, required this.root});

  final WidgetBuilder root;

  @override
  State<PostDeeWebContentNavigator> createState() =>
      PostDeeWebContentNavigatorState();
}

class PostDeeWebContentNavigatorState
    extends State<PostDeeWebContentNavigator> {
  final _navigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'postdee-web-content');
  late final _stack = _RouteStack(onLeft: _handleRouteLeft);

  // A nested navigator gets no hero controller from the app, and Home's
  // latest post grows into Post details with a hero.
  final HeroController _heroes = MaterialApp.createMaterialHeroController();

  _PendingLeave? _pendingLeave;

  NavigatorState? get navigator => _navigatorKey.currentState;

  /// Whether any page sits above the first one.
  bool get hasPushedPages => _stack.routes.length > 1;

  /// Pops every page above [target] (the first page when null).
  ///
  /// Returns true when [target] is on top now. A page that asks before
  /// leaving is asked instead (its own confirm) and false is returned; when
  /// it then closes, [then] runs, unless the seller touched the content area
  /// first (they chose to stay and carried on there).
  bool popUntil(Route<dynamic>? target, {VoidCallback? then}) {
    _pendingLeave = null;
    final navigator = this.navigator;
    if (navigator == null) return true;
    // Bounded by the pages there are now, so a page that refuses to leave
    // can never keep this loop spinning.
    for (var guard = _stack.routes.length; guard > 0; guard--) {
      final routes = _stack.routes;
      if (routes.length <= 1) return target == null || routes.contains(target);
      final top = routes.last;
      if (identical(top, target)) return true;
      if (top.popDisposition == RoutePopDisposition.doNotPop) {
        if (then != null) _pendingLeave = _PendingLeave(top, then);
        unawaited(navigator.maybePop());
        return false;
      }
      navigator.pop();
    }
    return _stack.routes.length <= 1 || identical(_stack.routes.last, target);
  }

  /// Pops every page above the first without asking: the signed-in account
  /// changed and nothing on screen belongs to the new one.
  void closeAllPages() {
    _pendingLeave = null;
    final navigator = this.navigator;
    if (navigator == null || !hasPushedPages) return;
    navigator.popUntil((route) => route.isFirst);
  }

  void _handleRouteLeft(Route<dynamic> route) {
    final pending = _pendingLeave;
    if (pending == null || !identical(pending.route, route)) return;
    _pendingLeave = null;
    // The navigator is still settling this pop; continue once it is done.
    scheduleMicrotask(() {
      if (mounted) pending.then();
    });
  }

  @override
  void dispose() {
    _heroes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => unawaited(navigator?.maybePop()),
      // Every route's modal barrier blocks the semantics of what was painted
      // before it in the same container; its own container keeps that block
      // inside the content area, so screen readers still reach the sidebar.
      child: Semantics(
        container: true,
        child: _ContentRootScope(
          root: widget.root,
          child: Listener(
            // A touch inside the content area means the seller stayed on the
            // page that asked; a later close must not jump to the destination
            // they had picked before.
            onPointerDown: (_) => _pendingLeave = null,
            child: HeroControllerScope(
              controller: _heroes,
              child: Navigator(
                key: _navigatorKey,
                observers: [_stack],
                onGenerateInitialRoutes: (navigator, initialRoute) => [
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: '/'),
                    builder: (_) => const _ContentRootPage(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingLeave {
  const _PendingLeave(this.route, this.then);

  final Route<dynamic> route;
  final VoidCallback then;
}

/// Hands the content navigator's current [root] builder to its first page,
/// and rebuilds that page whenever the navigator widget is rebuilt (a route's
/// page is otherwise built once).
class _ContentRootScope extends InheritedWidget {
  const _ContentRootScope({required this.root, required super.child});

  final WidgetBuilder root;

  @override
  bool updateShouldNotify(_ContentRootScope oldWidget) => true;
}

class _ContentRootPage extends StatelessWidget {
  const _ContentRootPage();

  @override
  Widget build(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ContentRootScope>()!
      .root(context);
}

/// The content navigator's routes, bottom first.
class _RouteStack extends NavigatorObserver {
  _RouteStack({required this.onLeft});

  final void Function(Route<dynamic> route) onLeft;
  final List<Route<dynamic>> routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
    onLeft(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
    onLeft(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (newRoute == null) {
      if (index >= 0) routes.removeAt(index);
    } else if (index >= 0) {
      routes[index] = newRoute;
    } else {
      routes.add(newRoute);
    }
    if (oldRoute != null) onLeft(oldRoute);
  }
}
