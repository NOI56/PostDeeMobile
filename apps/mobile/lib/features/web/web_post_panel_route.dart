import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../posts/post_detail_screen.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';

/// Post details on the wide website as a side panel (competitor study item
/// 10, 2026-12-22): a post opened from Home, Calendar or a notification
/// slides in from the end edge of the content area over a light scrim, the
/// look of All posts' details drawer, instead of a phone page in the 760 px
/// column. The page stays visible behind it.
///
/// The panel is a route on the content navigator, so browser back, a click
/// on the scrim and Escape close it, the sidebar stays usable, and pages the
/// details open (edit caption, the preview, reminders, connect channels,
/// post again) push above it as before. Narrow windows, phones and the phone
/// app keep the pushed page; the shell decides which one opens.
abstract final class WebPostPanel {
  /// The panel's width, as All posts' panel beside its table.
  static const width = 400.0;

  /// Below [roomyMinWidth] of content (a 1280-1366 px window or narrower).
  static const narrowWidth = 360.0;
  static const roomyMinWidth = 1100.0;

  /// Never wider than the content area itself.
  static double widthFor(double contentWidth) => math.min(
      contentWidth, contentWidth >= roomyMinWidth ? width : narrowWidth);

  /// The API client the panel's details use; null reads the real API.
  @visibleForTesting
  static PostDeeApiClient? debugApiClient;

  /// The clock of the panel's details; null reads the real time.
  @visibleForTesting
  static DateTime Function()? debugNow;
}

/// Opens [post]'s details as the side panel on [navigator] (the website's
/// content navigator). Completes with true when the post changed while it
/// was open (posted now, canceled, caption saved), as the pushed page's
/// `true` result does, so the page behind reads its posts again.
/// [onLateChange] is called instead for a change that was still being saved
/// when the panel closed.
Future<bool> openWebPostPanel(
  NavigatorState navigator, {
  required PostSummaryResult post,
  PostAgainHandler? onPostAgain,
  VoidCallback? onLateChange,
}) =>
    pushWebPostPanel(
        navigator,
        WebPostPanelRoute.forPost(navigator,
            post: post, onPostAgain: onPostAgain),
        onLateChange: onLateChange);

/// Pushes [route] on [navigator] and completes with whether the post
/// changed while it was open.
Future<bool> pushWebPostPanel(
    NavigatorState navigator, WebPostPanelRoute route,
    {VoidCallback? onLateChange}) async {
  route._onLateChange = onLateChange;
  final popped = await navigator.push<bool>(route);
  return popped == true || route.changed;
}

/// The side panel's route: a scrim over the content area and the panel at
/// its end edge. Build it with [WebPostPanelRoute.forPost] or, for a post
/// known only by id (a notification), [WebPostPanelRoute.forPostId].
class WebPostPanelRoute extends PopupRoute<bool> {
  WebPostPanelRoute._({
    required WidgetBuilder builder,
    required this.barrierLabel,
    required bool reduceMotion,
  })  : _builder = builder,
        _reduceMotion = reduceMotion,
        super(settings: const RouteSettings(name: routeName));

  /// Post details for [post], read again when the panel opens.
  factory WebPostPanelRoute.forPost(
    NavigatorState navigator, {
    required PostSummaryResult post,
    PostAgainHandler? onPostAgain,
  }) {
    late final WebPostPanelRoute route;
    route = WebPostPanelRoute._(
      barrierLabel: postDeeText(navigator.context, 'ปิด', 'Close'),
      reduceMotion: _reduceMotionOf(navigator.context),
      builder: (context) => PostDetailScreen(
        key: ValueKey(('web-post-panel-detail', post.id)),
        post: post,
        apiClient: WebPostPanel.debugApiClient,
        now: WebPostPanel.debugNow,
        onPostAgain: onPostAgain,
        embedded: true,
        onClose: () => unawaited(Navigator.of(context).maybePop()),
        onChanged: route._markChanged,
      ),
    );
    return route;
  }

  /// Post details for the post [postId], read first (a notification knows
  /// only the id). [loadPost] is a test seam; null reads the API.
  factory WebPostPanelRoute.forPostId(
    NavigatorState navigator, {
    required String postId,
    PostAgainHandler? onPostAgain,
    PostDetailReader? loadPost,
  }) {
    late final WebPostPanelRoute route;
    route = WebPostPanelRoute._(
      barrierLabel: postDeeText(navigator.context, 'ปิด', 'Close'),
      reduceMotion: _reduceMotionOf(navigator.context),
      builder: (context) => _WebPostPanelLoader(
        postId: postId,
        onPostAgain: onPostAgain,
        loadPost: loadPost,
        onClose: () => unawaited(Navigator.of(context).maybePop()),
        onChanged: route._markChanged,
      ),
    );
    return route;
  }

  static const routeName = '/post-details/panel';

  static bool _reduceMotionOf(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  final WidgetBuilder _builder;
  final bool _reduceMotion;
  CurvedAnimation? _curve;

  /// The post changed while the panel was open.
  bool get changed => _changed;
  bool _changed = false;

  VoidCallback? _onLateChange;

  void _markChanged() {
    if (isActive) {
      _changed = true;
    } else {
      _onLateChange?.call();
    }
  }

  @override
  final String barrierLabel;

  @override
  Color get barrierColor => AppTheme.textPrimary.withValues(alpha: 0.12);

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      _reduceMotion ? Duration.zero : PostDeeMotion.sharedArrive;

  @override
  Duration get reverseTransitionDuration =>
      _reduceMotion ? Duration.zero : PostDeeMotion.sharedReturn;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final curve = _curve ??= CurvedAnimation(
        parent: animation,
        curve: PostDeeMotion.enter,
        reverseCurve: PostDeeMotion.exit);
    final still = _reduceMotion || MediaQuery.disableAnimationsOf(context);
    final fromEnd = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return ClipRect(
      child: LayoutBuilder(builder: (context, constraints) {
        Widget panel = SizedBox(
          width: WebPostPanel.widthFor(constraints.maxWidth),
          height: constraints.maxHeight,
          child: DecoratedBox(
            key: const ValueKey('web-post-panel'),
            decoration: BoxDecoration(
              color: AppTheme.glass,
              border:
                  BorderDirectional(start: BorderSide(color: AppTheme.border)),
            ),
            child: Builder(builder: _builder),
          ),
        );
        if (!still) {
          panel = SlideTransition(
            position: curve.drive(Tween<Offset>(
                begin: Offset(fromEnd, 0), end: Offset.zero)),
            child: panel,
          );
        }
        // Only the panel takes pointers; a click beside it reaches the
        // scrim underneath, which closes the route.
        return Align(alignment: AlignmentDirectional.centerEnd, child: panel);
      }),
    );
  }

  @override
  void dispose() {
    _curve?.dispose();
    super.dispose();
  }
}

/// Reads the post a notification named, then shows its details in the
/// panel; the same reads and messages as the phone's `PostDetailLoaderScreen`.
class _WebPostPanelLoader extends StatefulWidget {
  const _WebPostPanelLoader({
    required this.postId,
    required this.onPostAgain,
    required this.loadPost,
    required this.onClose,
    required this.onChanged,
  });

  final String postId;
  final PostAgainHandler? onPostAgain;
  final PostDetailReader? loadPost;
  final VoidCallback onClose;
  final VoidCallback onChanged;

  @override
  State<_WebPostPanelLoader> createState() => _WebPostPanelLoaderState();
}

class _WebPostPanelLoaderState extends State<_WebPostPanelLoader> {
  final _sessions = PostDeeAuthSessionStore.instance;
  late final String? _owner = _sessions.session.stableUserId;
  PostSummaryResult? _post;
  var _loading = true;
  var _loadFailed = false;
  var _ownerInvalidated = false;
  var _generation = 0;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  Future<PostSummaryResult?> _readPost(String id) =>
      widget.loadPost?.call(id) ??
      (WebPostPanel.debugApiClient ?? PostDeeApiClient())
          .getPostById(id, includeMedia: true);

  @override
  void initState() {
    super.initState();
    _sessions.addListener(_ownerChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _generation++;
    _sessions.removeListener(_ownerChanged);
    super.dispose();
  }

  void _ownerChanged() {
    if (_owner == _sessions.session.stableUserId) return;
    _generation++;
    setState(() {
      _ownerInvalidated = true;
      _post = null;
      _loading = false;
    });
  }

  Future<void> _load() async {
    if (_ownerInvalidated) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final post = await _readPost(widget.postId);
      if (!mounted || generation != _generation) return;
      if (post != null && post.id != widget.postId) {
        throw const ApiException('Post id mismatch');
      }
      setState(() => _post = post);
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _post = null;
          _loadFailed = true;
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    if (post != null && !_ownerInvalidated) {
      return PostDetailScreen(
        key: ValueKey(('web-post-panel-detail', post.id)),
        post: post,
        apiClient: WebPostPanel.debugApiClient,
        now: WebPostPanel.debugNow,
        onPostAgain: widget.onPostAgain,
        loadPost: widget.loadPost,
        // Just read with its media.
        refreshOnOpen: false,
        embedded: true,
        onClose: widget.onClose,
        onChanged: widget.onChanged,
      );
    }
    return Material(
      color: AppTheme.glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          Expanded(child: _loading ? _loadingBody() : _problemBody()),
        ],
      ),
    );
  }

  /// The detail panel's header, so the title and close button stay put when
  /// the post arrives.
  Widget _header() => Container(
        height: PostDeeWebMetrics.headerHeight,
        padding: const EdgeInsetsDirectional.only(
            start: AppTheme.spaceLg, end: AppTheme.spaceSm),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.borderSoft)),
        ),
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                _text('รายละเอียดโพสต์', 'Post details'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.uiFont(
                  fontSize: AppTheme.fontBody,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('web-post-panel-close'),
            tooltip: _text('ปิด', 'Close'),
            onPressed: widget.onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ]),
      );

  Widget _loadingBody() {
    const captionStyle = TextStyle(fontSize: AppTheme.fontLabel, height: 1.55);
    return PostDeeSkeletonRegion(
      key: const ValueKey('web-post-panel-loading'),
      label: _text('กำลังโหลดรายละเอียดโพสต์', 'Loading post details'),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const PostDeeSkeleton(
                      width: 104, height: 140, radius: AppTheme.radiusMd),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const PostDeeSkeleton(
                            width: 92, height: 22, radius: AppTheme.pillRadius),
                        const SizedBox(height: AppTheme.spaceSm),
                        PostDeeSkeletonLine(
                            style: AppTheme.captionText, width: 120),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: AppTheme.spaceLg),
                const PostDeeSkeletonLine(style: captionStyle, widthFactor: 1),
                const PostDeeSkeletonLine(
                    style: captionStyle, widthFactor: 0.6),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _problemBody() {
    final retry = !_ownerInvalidated && _owner == _sessions.session.stableUserId
        ? _load
        : null;
    final message = _ownerInvalidated
        ? _text('คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง',
            'You are now signed in with another account. Open this screen again.')
        : _loadFailed
            ? _text('โหลดโพสต์ไม่สำเร็จ กรุณาลองใหม่เมื่อมีอินเทอร์เน็ต',
                'Could not load this post. Please try again when you are online.')
            : _text('ไม่พบโพสต์นี้ในบัญชีที่ใช้งาน อาจถูกยกเลิกหรือถูกนำออก',
                'This post was not found in your account. It may have been canceled or removed.');
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spaceLg),
      child: Column(
        key: const ValueKey('web-post-panel-unavailable'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeBalancedWrap(
              child: Text(message,
                  style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      height: 1.45,
                      color: AppTheme.textSecondary))),
          if (retry != null) ...[
            const SizedBox(height: AppTheme.spaceMd),
            PostDeePressFeedback(
                child: OutlinedButton(
              key: const ValueKey('web-post-panel-retry'),
              onPressed: retry,
              style: OutlinedButton.styleFrom(
                  minimumSize:
                      const Size(0, PostDeeWebMetrics.headerActionSize)),
              child: PostDeeOneLine(child: Text(_text('ลองใหม่', 'Try again'))),
            )),
          ],
        ],
      ),
    );
  }
}
