import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice_card.dart';
import '../shared/postdee_spring_motion.dart';
import 'firebase_push_messaging_gateway.dart';
import 'post_result_channels.dart';

/// How long a post-result banner stays before it slides away by itself.
const postResultBannerVisibleFor = Duration(seconds: 6);

/// How long a banner waits for its post (the clip's picture and how each
/// channel went) before it drops down with the push's own text instead.
const postResultBannerLoadWait = Duration(milliseconds: 900);

/// Reads the post a banner is about; null when it is gone.
typedef PostResultLoader = Future<PostSummaryResult?> Function(String postId);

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
/// way the phone shows it when the app is closed. Since 2026-12-22 (owner's
/// pick, "แบบ 3 การ์ดคลิป") it is the clip card: the clip's picture, how many
/// channels received it, its caption, and each channel's logo with a check
/// or a cross. A tap opens the post, a swipe up puts it away, and it leaves
/// by itself after [postResultBannerVisibleFor]. One banner at a time: a
/// newer result replaces the one on screen.
///
/// The push carries only the post's id and its own title and text, so the
/// post is read first ([postResultBannerLoadWait]). The push's text stays
/// when the post cannot be read in time, and whenever it says something the
/// card's picture cannot: finish a draft in TikTok, or check a channel whose
/// result is not known ([postResultSummaryFor]).
class PostResultBannerPresenter {
  OverlayEntry? _entry;
  Timer? _loadWait;

  // Goes up with every banner shown or put away, so a post read for an
  // earlier one is dropped.
  int _generation = 0;

  /// Whether a banner is on screen now.
  bool get isShowing => _entry != null;

  /// Shows [message] on [overlay] (the app's root overlay, so the banner
  /// stays above pages opened after it). A tap calls [onOpenPost] with the
  /// message's post id, when it has one. [loadPost] reads that post for the
  /// clip's picture and the channels.
  void showMessage(
    OverlayState overlay,
    PushNotificationMessage message, {
    required void Function(String postId) onOpenPost,
    PostResultLoader? loadPost,
  }) {
    if (message.title.trim().isEmpty && message.body.trim().isEmpty) return;
    hide();
    final postId = message.postId?.trim() ?? '';
    if (postId.isEmpty || loadPost == null) {
      _insert(overlay, message, onOpenPost: onOpenPost);
      return;
    }
    final generation = _generation;
    final loading = _read(loadPost, postId);
    var shown = false;
    void show(PostSummaryResult? post) {
      if (shown || generation != _generation || !overlay.mounted) return;
      shown = true;
      _loadWait?.cancel();
      _loadWait = null;
      _insert(overlay, message,
          onOpenPost: onOpenPost,
          post: post,
          latePost: post == null ? loading : null);
    }

    _loadWait = Timer(postResultBannerLoadWait, () => show(null));
    unawaited(loading.then(show));
  }

  static Future<PostSummaryResult?> _read(
      PostResultLoader loadPost, String postId) async {
    try {
      return await loadPost(postId);
    } catch (_) {
      // The push's own text is enough to say what happened.
      return null;
    }
  }

  void _insert(
    OverlayState overlay,
    PushNotificationMessage message, {
    required void Function(String postId) onOpenPost,
    PostSummaryResult? post,
    Future<PostSummaryResult?>? latePost,
  }) {
    final postId = message.postId?.trim() ?? '';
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
        message: message,
        post: post,
        latePost: latePost,
        onOpen: postId.isEmpty ? null : () => onOpenPost(postId),
        onClosed: closed,
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// Removes the banner at once, such as when the signed-in account changes.
  void hide() {
    _generation++;
    _loadWait?.cancel();
    _loadWait = null;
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
    required this.message,
    required this.post,
    required this.latePost,
    required this.onOpen,
    required this.onClosed,
  });

  final PushNotificationMessage message;
  final PostSummaryResult? post;

  /// The post when it was not read in time: the card fills in once it is.
  final Future<PostSummaryResult?>? latePost;
  final VoidCallback? onOpen;
  final VoidCallback onClosed;

  @override
  State<_PostResultBannerHost> createState() => _PostResultBannerHostState();
}

class _PostResultBannerHostState extends State<_PostResultBannerHost>
    with SingleTickerProviderStateMixin {
  static const _exit = Duration(milliseconds: 180);

  /// 0 is above the screen and 1 is in place.
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this);
  Timer? _timer;
  bool _closing = false;
  bool _started = false;
  late PostSummaryResult? _post = widget.post;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.latePost?.then((post) {
      if (!mounted || _closing || post == null) return;
      setState(() => _post = post);
    }));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With animations off the banner appears and leaves without moving.
    if (_started) {
      if (_still && !_closing) _controller.value = 1;
      return;
    }
    _started = true;
    if (_still) {
      _controller.value = 1;
    } else {
      _controller.animateWith(SpringSimulation(PostDeeSprings.drop, 0, 1, 0));
    }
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
    if (_still) {
      widget.onClosed();
      return;
    }
    _controller
        .animateTo(0, duration: _exit, curve: PostDeeMotion.exit)
        .whenCompleteOrCancel(() {
      if (mounted) widget.onClosed();
    });
  }

  void _open() {
    if (_closing) return;
    widget.onOpen?.call();
    _close();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceMd, AppTheme.spaceSm, AppTheme.spaceMd, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => FractionalTranslation(
                  translation: Offset(0, (_controller.value - 1) * 1.2),
                  child: Opacity(
                    opacity: (_controller.value * 2).clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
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
                    child: PostDeeNoticeCard(
                      onTap: _open,
                      child: AnimatedSize(
                        duration:
                            _still ? Duration.zero : PostDeeMotion.stateChange,
                        curve: PostDeeMotion.enter,
                        alignment: Alignment.topCenter,
                        child: _PostResultCard(
                            message: widget.message, post: _post),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The banner's content: the clip, what happened, and each channel.
class _PostResultCard extends StatelessWidget {
  const _PostResultCard({required this.message, required this.post});

  final PushNotificationMessage message;
  final PostSummaryResult? post;

  static const _clipWidth = 52.0;
  static const _clipHeight = 70.0;

  /// The marks pop once the card has landed, one channel after another.
  static const _firstMark = Duration(milliseconds: 320);
  static const _markStep = Duration(milliseconds: 80);

  @override
  Widget build(BuildContext context) {
    final tone = postResultBannerToneFor(message.outcome);
    final languageCode = postDeeLanguageCode(context);
    final summary =
        postResultSummaryFor(message, post, languageCode: languageCode);
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeNoticeMarked(
            // Each channel has its own mark, so the clip only needs one
            // while the channels are not known.
            mark: summary.channels.isNotEmpty
                ? null
                : switch (tone) {
                    PostResultBannerTone.success => PostDeeNoticeMark.success,
                    PostResultBannerTone.partial => PostDeeNoticeMark.partial,
                    PostResultBannerTone.failed => PostDeeNoticeMark.failure,
                    PostResultBannerTone.info => null,
                  },
            badgeKey: ValueKey('post-result-banner-icon-${tone.name}'),
            delay: _firstMark,
            child: PostDeeNoticeClip(
                post: post, width: _clipWidth, height: _clipHeight),
          ),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _clipHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (summary.title.isNotEmpty)
                    PostDeeBalancedWrap(child: Text(
                      summary.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyStrong.copyWith(
                          fontWeight: FontWeight.w700, height: 1.35),
                    )),
                  if (summary.title.isNotEmpty && summary.detail.isNotEmpty)
                    const SizedBox(height: 2),
                  if (summary.detail.isNotEmpty)
                    PostDeeBalancedWrap(child: Text(
                      summary.detail,
                      key: const ValueKey('post-result-banner-detail'),
                      maxLines: summary.detailIsCaption ? 1 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.labelText.copyWith(height: 1.35),
                    )),
                  if (summary.channels.isNotEmpty) ...[
                    const SizedBox(height: AppTheme.spaceSm),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppTheme.spaceMd,
                        runSpacing: AppTheme.spaceXs,
                        children: [
                          _channels(summary.channels, languageCode),
                          if (summary.actionLabel case final label?)
                            Text(
                              label,
                              style: AppTheme.labelText.copyWith(
                                  color: AppTheme.accentCyanInk,
                                  fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _channels(List<PostResultChannel> channels, String languageCode) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, channel) in channels.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Semantics(
              key: ValueKey(
                  'post-result-banner-channel-${channel.platform.apiValue}'),
              label: postResultChannelLabel(channel, languageCode),
              excludeSemantics: true,
              child: PostDeeNoticeMarked(
                mark: switch (channel.state) {
                  PostResultChannelState.sent => PostDeeNoticeMark.success,
                  PostResultChannelState.failed => PostDeeNoticeMark.failure,
                  PostResultChannelState.unknown => null,
                },
                badgeKey: ValueKey('post-result-banner-channel-'
                    '${channel.platform.apiValue}-${channel.state.name}'),
                badgeSize: 13,
                delay: _firstMark + _markStep * index,
                child: channel.state == PostResultChannelState.failed
                    ? _FadedLogo(platform: channel.platform)
                    : SocialPlatformLogo(platform: channel.platform, size: 22),
              ),
            ),
          ],
        ],
      );
}

/// The logo of a channel that did not receive the post: gray and quiet. On the
/// dark card its grays are lifted into the lighter half, where a black logo
/// still shows and the picture inside a bright one does not wash out.
class _FadedLogo extends StatelessWidget {
  const _FadedLogo({required this.platform});

  final SocialPlatform platform;

  @override
  Widget build(BuildContext context) {
    final gain = AppTheme.isLightMode ? 1.0 : .55;
    final lift = AppTheme.isLightMode ? 0.0 : 90.0;
    final (r, g, b) = (0.2126 * gain, 0.7152 * gain, 0.0722 * gain);
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(<double>[
        r, g, b, 0, lift, //
        r, g, b, 0, lift, //
        r, g, b, 0, lift, //
        0, 0, 0, AppTheme.isLightMode ? .45 : .8, 0,
      ]),
      child: SocialPlatformLogo(platform: platform, size: 22),
    );
  }
}
