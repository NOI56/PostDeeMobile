import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../notifications/post_result_signal.dart';
import '../platforms/connections_screen.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../reminders/reminder_finish_screen.dart';
import '../reminders/reminder_post_card.dart';
import '../reminders/reminder_status.dart';
import '../shared/post_status.dart';
import '../shared/post_status_pill.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/post_video_thumbnail.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/publishing_availability.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_publishing_motion.dart';
import '../shared/postdee_shared_clip.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_notice_card.dart';
import '../shared/postdee_toast.dart';
import '../shared/tiktok_draft_next_step.dart';
import '../uploader/post_video_immersive_frame.dart'
    show postVideoStillOnScreen;
import '../uploader/post_video_preview_screen.dart';
import '../uploader/publish_post_preview.dart';
import 'post_caption_edit_screen.dart';
import 'post_caption_localizations.dart';
import 'post_again_request.dart';
import 'post_first_comment_section.dart';
import 'post_platform_stats_row.dart';
import 'post_change_window.dart';

export 'post_again_request.dart' show PostAgainHandler, PostAgainRequest;

typedef PostDetailReader = Future<PostSummaryResult?> Function(String postId);

/// Post detail (design screen #12). Shows the caption, channels, and honest
/// status-driven actions: scheduled posts can be published immediately through
/// the dedicated backend command or cancelled; delivered posts retain their
/// per-channel status and platform links.
class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen(
      {super.key,
      required this.post,
      this.apiClient,
      this.loadPost,
      this.onPostAgain,
      this.refreshOnOpen = true,
      this.createVideoThumbnailController,
      this.sharedClipTag,
      this.embedded = false,
      this.onClose,
      this.onChanged,
      this.now,
      this.postResultSignal});

  final PostSummaryResult post;
  final PostDeeApiClient? apiClient;
  final PostDetailReader? loadPost;
  final PostAgainHandler? onPostAgain;
  final bool refreshOnOpen;

  /// Builds the paused player for the preview frame when the post has no
  /// cover. Tests inject a fake; null uses the real network player.
  final PostVideoThumbnailControllerFactory? createVideoThumbnailController;

  /// The tag of the list thumbnail this screen was opened from. With one,
  /// that thumbnail grows into the preview frame and shrinks back on close;
  /// without one (All posts, Calendar) the page opens as usual.
  final Object? sharedClipTag;

  /// Drawn as a side panel inside another page (the website's All posts)
  /// instead of a pushed page: a panel header with [onClose] in place of
  /// the app bar, and the actions in one row. A post now or cancel then
  /// reads the post again and calls [onChanged] instead of closing with a
  /// `true` result, because the panel is not a route of its own.
  final bool embedded;
  final VoidCallback? onClose;

  /// Embedded only: the post changed here (posted now, canceled, caption
  /// saved), so the page around the panel should read its list again.
  final VoidCallback? onChanged;

  /// The clock for the edit and cancel windows; tests pin it.
  final DateTime Function()? now;

  /// Post results that reached the app; null uses the app's shared signal.
  final PostResultSignal? postResultSignal;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen>
    with WidgetsBindingObserver {
  // The API stops a scheduled post with this reason when the owner's paid plan
  // ended before its time; reviewing the channel cannot fix it.
  static const _paidPlanRequiredError = 'PAID_PLAN_REQUIRED';
  static const _socialAccountLockedError = 'SOCIAL_ACCOUNT_LOCKED';
  // The chosen account was connected through the earlier publishing service
  // and has to be connected again; nothing was sent.
  static const _reconnectRequiredError = socialAccountReconnectRequiredCode;

  late final PostDeeApiClient _apiClient =
      widget.apiClient ?? PostDeeApiClient();
  final _sessions = PostDeeAuthSessionStore.instance;
  late final String? _ownerUserId;
  bool _ownerChanged = false;
  bool _isWorking = false;
  bool _confirming = false;
  bool _openingPostAgain = false;
  late PostSummaryResult _post;
  Uri? _previewVideoUrl;
  Uri? _previewCoverUrl;
  Uri? _previewThumbnailUrl;
  Timer? _refreshTimer;
  Timer? _windowTimer;
  Future<bool>? _readOperation;
  int _readGeneration = 0;
  bool _foreground = true;
  bool _routeVisible = true;
  bool _routeLeaving = false;
  bool _hasRouteVisibility = false;
  bool _postUnavailable = false;
  bool _readFailed = false;
  DateTime? _lastChecked;
  String? _copiedLinkPlatform;
  Timer? _linkCopiedTimer;
  StreamSubscription<PostResultEvent>? _postResults;

  String get _languageCode => _postDetailLanguageCode(context);

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  String _text(String thai, String english) =>
      _postDetailText(context, thai, english);

  String? get _readError => _readFailed
      ? _text('อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิม',
          'Could not refresh. Showing previous information.')
      : null;

  String _formatDate(DateTime value) =>
      _formatPostDetailDateTime(value, languageCode: _languageCode);

  // A post that only waits for the member's reminder answer changes when
  // they answer on the reminder screen, which refreshes this one.
  bool get _hasPendingPost =>
      const {'QUEUED', 'PUBLISHING'}.contains(_post.status.toUpperCase()) &&
      !postOnlyWaitsForMember(_post);
  bool get _canReadVisible {
    if (!_ownerStillCurrent || !_foreground) return false;
    // A dialog's future can complete before didChangeDependencies rebuilds the
    // underlying route. Read the navigator's current state for reconciliation.
    // initState uses the initial value before inherited dependencies are legal.
    return _hasRouteVisibility
        ? (ModalRoute.of(context)?.isCurrent ?? true)
        : _routeVisible;
  }

  bool get _ownerStillCurrent =>
      mounted &&
      !_ownerChanged &&
      _sessions.session.stableUserId == _ownerUserId;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
    _previewVideoUrl = _post.videoUrl;
    _previewCoverUrl = _post.coverImageUrl;
    _previewThumbnailUrl = _post.thumbnailUrl;
    _ownerUserId = _sessions.session.stableUserId;
    _sessions.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    // A call's floating window or a chat bubble over the page still leaves
    // it on screen, so the post can be read and its video opened.
    _foreground =
        postVideoStillOnScreen(WidgetsBinding.instance.lifecycleState);
    _postResults = (widget.postResultSignal ?? PostResultSignal.instance)
        .events
        .listen(_onPostResult);
    if (widget.refreshOnOpen) unawaited(_refresh(includeMedia: true));
    _syncWindowTimer();
  }

  /// This post's result reached the app: read it now while the page is on
  /// top. A covered page or a background app reads it on return, as always.
  void _onPostResult(PostResultEvent event) {
    if (event.postId != _post.id ||
        !_ownerStillCurrent ||
        (event.ownerUserId != null && event.ownerUserId != _ownerUserId) ||
        _postUnavailable ||
        _confirming ||
        _isWorking) {
      return;
    }
    if (_canReadVisible) unawaited(_refresh());
  }

  /// Rebuilds when the post's caption or cancel window closes, so the actions
  /// disappear on time. A post without rules (older server) keeps the
  /// earlier screen, which had no such timer.
  void _syncWindowTimer() {
    _windowTimer?.cancel();
    _windowTimer = null;
    final scheduledAt = _post.scheduledAt;
    final rules = _post.changeRules;
    if (!_isScheduled || scheduledAt == null || rules == null || _ownerChanged) {
      return;
    }
    final now = _now;
    final next = [
      postWindowClosesIn(scheduledAt, now, postDetailCaptionLead(rules)),
      postWindowClosesIn(scheduledAt, now, postCancelLead(rules)),
    ].whereType<Duration>().fold<Duration?>(
        null, (soonest, value) => soonest == null || value < soonest ? value : soonest);
    if (next == null) return;
    _windowTimer = Timer(next, () {
      _windowTimer = null;
      if (!_ownerStillCurrent) return;
      setState(() {});
      _syncWindowTimer();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final visible = route?.isCurrent ?? true;
    final returned = _hasRouteVisibility && !_routeVisible && visible;
    _routeVisible = visible;
    // A closing route is no longer current, but its preview is still on
    // screen while the page (and a shared clip) animates away.
    _routeLeaving = route != null && !route.isActive;
    _hasRouteVisibility = true;
    if (returned && _canReadVisible && !_confirming && !_isWorking) {
      unawaited(_refresh());
    }
    _syncRefreshTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasOnScreen = _foreground;
    _foreground = postVideoStillOnScreen(state);
    // Read again only on return: a window coming and going over the page
    // (a call, the notification shade) is no reason to ask the server.
    if (!wasOnScreen && _canReadVisible) unawaited(_refresh());
    _syncRefreshTimer();
  }

  void _syncRefreshTimer() {
    _syncWindowTimer();
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (!_canReadVisible ||
        !_hasPendingPost ||
        _postUnavailable ||
        _isWorking ||
        _confirming ||
        _readOperation != null) {
      return;
    }
    _refreshTimer = Timer(const Duration(seconds: 30), () {
      _refreshTimer = null;
      if (_canReadVisible) unawaited(_refresh());
    });
  }

  Future<bool> _refresh({bool includeMedia = false}) async {
    if (!_canReadVisible) return false;
    final pending = _readOperation;
    if (pending != null) return pending;
    // A fresh read already reconciles this route's return. Do not issue a second
    // read when the inherited route visibility update reaches the next frame.
    _routeVisible = true;
    final generation = _readGeneration;
    final operation = _performRefresh(generation, includeMedia: includeMedia);
    _readOperation = operation;
    _refreshTimer?.cancel();
    try {
      return await operation;
    } finally {
      if (identical(_readOperation, operation)) {
        _readOperation = null;
        if (_ownerStillCurrent) setState(() {});
        _syncRefreshTimer();
      }
    }
  }

  Future<bool> _performRefresh(int generation,
      {required bool includeMedia}) async {
    try {
      final latest = await (widget.loadPost?.call(_post.id) ??
          _apiClient.getPostById(_post.id, includeMedia: includeMedia));
      if (!_ownerStillCurrent || generation != _readGeneration) return false;
      if (latest != null && latest.id != _post.id) {
        throw const ApiException('Post id mismatch');
      }
      setState(() {
        if (latest != null) _post = latest;
        _postUnavailable = latest == null;
        _readFailed = false;
        _lastChecked = DateTime.now();
        if (includeMedia || latest == null) {
          _previewVideoUrl = latest?.videoUrl;
          _previewCoverUrl = latest?.coverImageUrl;
          _previewThumbnailUrl = latest?.thumbnailUrl;
        }
      });
      return true;
    } catch (_) {
      if (_ownerStillCurrent && generation == _readGeneration) {
        setState(() => _readFailed = true);
      }
      return false;
    }
  }

  void _onSessionChanged() {
    if (!_ownerChanged && _sessions.session.stableUserId != _ownerUserId) {
      _readGeneration++;
      _refreshTimer?.cancel();
      setState(() => _ownerChanged = true);
    }
  }

  @override
  void dispose() {
    unawaited(_postResults?.cancel());
    _sessions.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _windowTimer?.cancel();
    _linkCopiedTimer?.cancel();
    _readGeneration++;
    super.dispose();
  }

  bool get _isScheduled =>
      _post.status.toUpperCase() == 'QUEUED' && _post.scheduledAt != null;

  /// Closed from the post's caption lead before the scheduled time (until
  /// the time itself without rules); the server refuses later edits.
  bool get _canEditCaption =>
      _isScheduled &&
      postWindowOpen(_post.scheduledAt!, _now,
          postDetailCaptionLead(_post.changeRules));

  /// Closed from the post's cancel lead before the scheduled time; without a
  /// lead every waiting post can be canceled. The server refuses later
  /// cancels with `POST_CANCEL_WINDOW_CLOSED`.
  bool get _canCancel =>
      _isScheduled &&
      postWindowOpen(
          _post.scheduledAt!, _now, postCancelLead(_post.changeRules));

  Future<void> _editCaption() async {
    if (!_ownerStillCurrent ||
        !_canEditCaption ||
        _postUnavailable ||
        _isWorking) {
      return;
    }
    _readGeneration++;
    _refreshTimer?.cancel();
    setState(() => _isWorking = true);
    final updated = await Navigator.of(context).push<PostSummaryResult>(
        MaterialPageRoute(
            builder: (_) =>
                PostCaptionEditScreen(post: _post, apiClient: _apiClient)));
    if (!mounted || !_ownerStillCurrent) return;
    _readGeneration++;
    setState(() {
      if (updated != null && updated.id == _post.id) _post = updated;
      _isWorking = false;
    });
    if (updated != null) {
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          Text(postCaptionText(context, 'บันทึกแคปชั่นแล้ว')),
          picture: PostDeeNoticeClip(post: _post),
          tone: PostDeeToastTone.success));
      if (widget.embedded) widget.onChanged?.call();
    }
    _syncRefreshTimer();
  }

  bool get _isPublished => _post.status.toUpperCase() == 'PUBLISHED';

  /// The server deleted this post's clip and cover (7 days after it finished).
  bool get _mediaDeleted => _post.mediaDeletedAt != null;

  bool get _hasPublishedChannel =>
      _isPublished ||
      _post.platformResults
          .any((result) => result.status.toUpperCase() == 'PUBLISHED');

  /// Says how long the server keeps the clip of a finished post that may be
  /// sent again. A finished post's `updatedAt` is when it finished.
  String get _retentionHint {
    final finishedAt = _post.updatedAt ?? _post.publishedAt;
    final keptUntil = finishedAt?.add(const Duration(days: 7));
    if (keptUntil == null || !keptUntil.isAfter(DateTime.now())) {
      return _text(
          'PostDee เก็บสำเนาคลิปไว้ 7 วันหลังโพสต์เสร็จ คลิปที่โพสต์แล้วไม่หาย เก็บคลิปต้นฉบับไว้ในเครื่องด้วย',
          'PostDee keeps its copy of this video for 7 days after posting. Your posted videos stay up. Keep the original video on your phone.');
    }
    final date = postDeeDate(keptUntil, languageCode: _languageCode);
    return _text(
        'PostDee เก็บสำเนาคลิปไว้ถึงประมาณ $date (7 วันหลังโพสต์เสร็จ) คลิปที่โพสต์แล้วไม่หาย เก็บคลิปต้นฉบับไว้ในเครื่องด้วย',
        'PostDee keeps its copy of this video until about $date (7 days after posting). Your posted videos stay up. Keep the original video on your phone.');
  }

  /// Why the clip no longer plays here, and where to watch it instead.
  Widget _buildMediaDeletedNotice() {
    final style = TextStyle(
        fontSize: AppTheme.fontCaption,
        height: 1.4,
        color: AppTheme.textSecondary);
    return Container(
      key: const ValueKey('post-detail-media-deleted'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(AppTheme.spaceSm),
      decoration: BoxDecoration(
        color: AppTheme.glassDeep,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeBalancedWrap(child: Text(
              _text('PostDee ลบสำเนาคลิปและหน้าปกของโพสต์นี้แล้ว (เก็บไว้ 7 วันหลังโพสต์เสร็จ)',
                  'Video and cover files were removed from PostDee (kept for 7 days after the post finished).'),
              style: style)),
          const SizedBox(height: 2),
          PostDeeBalancedWrap(child: Text(
              _hasPublishedChannel
                  ? _text('ดูคลิปได้ที่ช่องทางที่โพสต์แล้วด้านล่าง',
                      'Watch it on the posted channels below.')
                  : _text('ดูคลิปต้นฉบับได้จากเครื่องที่ใช้ส่ง',
                      'Watch the original video on the phone you sent it from.'),
              key: const ValueKey('post-detail-media-deleted-where'),
              style: style)),
        ],
      ),
    );
  }

  bool get _isSending =>
      _post.status.toUpperCase() == 'PUBLISHING' && !_hasUnconfirmedOutcome;

  String? get _deliveryLabel =>
      aggregatePostDeliveryOutcomeLabel(_post.platformResults,
          languageCode: _languageCode);

  bool get _hasUnconfirmedOutcome =>
      hasUnconfirmedDeliveryOutcome(_post.platformResults);

  // Same words, icon and colours as Home and All posts.
  PostStatusInfo get _statusInfo =>
      postStatusInfo(_post, languageCode: _languageCode);

  String get _dateLabel {
    final post = _post;
    if (_isPublished && post.publishedAt != null) {
      final deliveryLabel = _deliveryLabel;
      if (deliveryLabel != null) {
        return '$deliveryLabel ${_formatDate(post.publishedAt!)}';
      }
      return '${_text('ส่งสำเร็จ', 'Delivered')} ${_formatDate(post.publishedAt!)}';
    }
    if (post.status.toUpperCase() == 'PARTIAL_PUBLISHED' &&
        post.publishedAt != null) {
      return '${_text('ส่งสำเร็จบางช่องทาง', 'Partly delivered')} ${_formatDate(post.publishedAt!)}';
    }
    if (post.scheduledAt != null) {
      return '${_text('ตั้งเวลา', 'Scheduled')} ${_formatDate(post.scheduledAt!)}';
    }
    return '${_text('สร้างเมื่อ', 'Created')} ${_formatDate(post.createdAt)}';
  }

  List<SocialPlatform> get _platforms =>
      _post.platforms.map(_platformFor).whereType<SocialPlatform>().toList();

  PostPlatformResult? _resultFor(SocialPlatform platform) {
    for (final result in _post.platformResults) {
      if (result.platform == platform.apiValue) return result;
    }
    return null;
  }

  List<SocialPlatform> get _failedPlatforms {
    if (!const {'FAILED', 'PARTIAL_PUBLISHED'}
            .contains(_post.status.toUpperCase()) ||
        _postUnavailable) {
      return const [];
    }
    final failed = _post.status.toUpperCase() == 'FAILED';
    return [
      for (final platform in _platforms)
        if (_resultFor(platform)?.status.toUpperCase() == 'FAILED' ||
            (failed && _resultFor(platform) == null))
          platform,
    ];
  }

  Future<void> _postAgain() async {
    final handler = widget.onPostAgain;
    if (handler == null ||
        _openingPostAgain ||
        _isWorking ||
        !_ownerStillCurrent ||
        _failedPlatforms.isEmpty) {
      return;
    }
    setState(() => _openingPostAgain = true);
    try {
      // Reconcile a real post before creating a new attempt. A previously
      // failed destination may have succeeded since the detail was opened.
      if ((widget.refreshOnOpen || widget.loadPost != null) &&
          !await _refresh()) {
        return;
      }
      if (!_ownerStillCurrent || _failedPlatforms.isEmpty) return;
      if (_failedPlatforms.any((platform) =>
          _resultFor(platform)?.errorMessage?.trim() ==
          publishResultUnconfirmedError)) {
        final proceed = await _confirm(
          title: 'ตรวจช่องทางก่อนส่งใหม่',
          englishTitle: 'Check the channel first',
          body:
              'ยังยืนยันผลการโพสต์เดิมไม่ได้ หากคลิปขึ้นแล้ว การส่งใหม่จะทำให้มีโพสต์ซ้ำ',
          englishBody:
              'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.',
          confirmLabel: 'ส่งใหม่',
          englishConfirmLabel: 'Post again',
        );
        if (proceed != true || !_ownerStillCurrent) return;
      }
      final failed = _failedPlatforms;
      if (failed.isEmpty) return;
      await handler(PostAgainRequest.fromPost(_post, failed));
    } finally {
      if (mounted) setState(() => _openingPostAgain = false);
    }
  }

  Widget _buildPostAgain() => Padding(
        padding: const EdgeInsets.only(top: AppTheme.spaceSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeePressFeedback(child: FilledButton(
              key: const ValueKey('post-detail-post-again'),
              onPressed: _openingPostAgain || _isWorking ? null : _postAgain,
              child: PostDeeBalancedWrap(child: Text(_text('ส่งใหม่เฉพาะช่องทางที่ไม่สำเร็จ',
                  'Post again to failed channels'))),
            )),
            const SizedBox(height: AppTheme.spaceXs),
            // No credit cost here: Business has no monthly post limit, and
            // the composer shows the cost for the other plans before sending.
            PostDeeBalancedWrap(child: Text(
              _text('ใช้แคปชั่นเดิม และเลือกคลิปอีกครั้ง',
                  'Keeps your caption. Choose the video again.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  height: 1.35,
                  color: AppTheme.textSecondary),
            )),
            const SizedBox(height: AppTheme.spaceXs),
            // Post again always takes the clip from the phone, so a deleted
            // server copy does not stop it; the original clip is what counts.
            PostDeeBalancedWrap(child: Text(
              _mediaDeleted
                  ? _text('ส่งใหม่ได้ โดยเลือกคลิปเดิมจากเครื่องอีกครั้ง',
                      'You can post again by choosing the original video from your phone.')
                  : _retentionHint,
              key: ValueKey(_mediaDeleted
                  ? 'post-detail-post-again-media-deleted'
                  : 'post-detail-post-again-retention'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  height: 1.35,
                  color: AppTheme.textSecondary),
            )),
          ],
        ),
      );

  String _platformStatLine(SocialPlatform platform) {
    final result = _resultFor(platform);
    if (result != null) {
      if (result.status.toUpperCase() == 'PUBLISHED' &&
          result.deliveryOutcome == null) {
        return _text('ส่งสำเร็จ', 'Delivered');
      }
      return postPlatformDeliveryLabel(result, languageCode: _languageCode);
    }
    if (_isScheduled) return _text('รอส่งตามเวลา', 'Scheduled');
    if (_isPublished ||
        _post.status.toUpperCase() == 'PUBLISHING' ||
        _post.status.toUpperCase() == 'PARTIAL_PUBLISHED') {
      return postPlatformDeliveryLabel(null, languageCode: _languageCode);
    }
    if (_post.status.toUpperCase() == 'FAILED') {
      return _text('ส่งไม่สำเร็จ', 'Failed');
    }
    return _text('รอส่ง', 'Waiting to send');
  }

  Color _platformStatusColor(SocialPlatform platform) {
    final result = _resultFor(platform);
    if (result?.reminderState case final state?) {
      return switch (state) {
        ReminderState.posted => AppTheme.statusDoneInk,
        ReminderState.due || ReminderState.waiting => AppTheme.statusWaitingInk,
        ReminderState.notPosted => AppTheme.textMuted,
        _ => Theme.of(context).colorScheme.error,
      };
    }
    if (result?.status.toUpperCase() == 'FAILED') {
      return Theme.of(context).colorScheme.error;
    }
    if (result?.status.toUpperCase() == 'PUBLISHING') {
      return AppTheme.statusDoneInk;
    }
    if (result?.status.toUpperCase() != 'PUBLISHED') return AppTheme.textMuted;
    if (result?.deliveryOutcome != null &&
        !isKnownDeliveryOutcome(result?.deliveryOutcome)) {
      return AppTheme.textMuted;
    }
    if (postDeliveryOutcomeLabel(result?.deliveryOutcome) != null) {
      return AppTheme.statusDoneInk;
    }
    return switch (result?.status.toUpperCase()) {
      'PUBLISHED' => AppTheme.statusDoneInk,
      'FAILED' => Theme.of(context).colorScheme.error,
      _ => AppTheme.textMuted,
    };
  }

  String _localizedPlatformError(String message) {
    if (reminderErrorText(message, _languageCode) case final text?) return text;
    final captionLimit = RegExp(
            r'^Captions must not exceed (\d+) characters\. Shorten the caption before posting\.$')
        .firstMatch(message);
    if (captionLimit != null) {
      return _text(
          'แคปชั่นต้องไม่เกิน ${captionLimit.group(1)} ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
          message);
    }
    final localized = switch (message) {
      _paidPlanRequiredError => _text(
          'แพ็กเกจหมดอายุก่อนถึงเวลาที่ตั้งไว้ โพสต์นี้จึงไม่ถูกส่ง ต่ออายุแพ็กเกจแล้วสร้างโพสต์ใหม่',
          'Your paid plan expired before the scheduled time, so this post was not sent. Renew your plan and create a new post.'),
      _socialAccountLockedError => _text(
          'ไม่ได้ส่ง: แพ็กเกจของคุณใช้บัญชีนี้ไม่ได้ อัปเกรด หรือสลับมาใช้บัญชีนี้ในหน้า "เชื่อมต่อช่องทาง" แล้วส่งใหม่',
          'Not sent: your plan does not cover this account. Upgrade, or switch to this account on the Connect channels screen, then post again.'),
      _reconnectRequiredError => _text(
          'ไม่ได้ส่ง: บัญชีนี้หลุดการเชื่อมต่อ กรุณาไปที่หน้า "เชื่อมต่อช่องทาง" เพื่อเชื่อมอีกครั้ง แล้วส่งใหม่',
          'Not sent: this account needs to be connected again. Reconnect it on the Connect channels screen, then post again.'),
      'TikTok did not accept this post. Check the TikTok account and the video before trying again.' =>
        _text('TikTok ไม่รับโพสต์นี้ กรุณาตรวจบัญชี TikTok และคลิปก่อนลองอีกครั้ง',
            message),
      'YouTube did not accept this post. Check the YouTube channel and the video before trying again.' =>
        _text('YouTube ไม่รับโพสต์นี้ กรุณาตรวจช่อง YouTube และคลิปก่อนลองอีกครั้ง',
            message),
      'Instagram did not accept this post. Check the Instagram account and the video before trying again.' =>
        _text(
            'Instagram ไม่รับโพสต์นี้ กรุณาตรวจบัญชี Instagram และคลิปก่อนลองอีกครั้ง',
            message),
      'Facebook did not accept this post. Check the Facebook Page and the video before trying again.' =>
        _text('Facebook ไม่รับโพสต์นี้ กรุณาตรวจเพจ Facebook และคลิปก่อนลองอีกครั้ง',
            message),
      'Threads did not accept this post. Check the Threads account, the topic and the video before trying again.' =>
        _text(
            'Threads ไม่รับโพสต์นี้ กรุณาตรวจบัญชี Threads หัวข้อ และคลิปก่อนลองอีกครั้ง',
            message),
      threadsNotAvailableEnglishMessage =>
        _text(threadsNotAvailableMessage, message),
      'This post could not be prepared for publishing. Check the video and the post settings before trying again.' =>
        _text(
            'เตรียมโพสต์นี้เพื่อส่งไม่สำเร็จ กรุณาตรวจคลิปและการตั้งค่าโพสต์ก่อนลองอีกครั้ง',
            message),
      'The video could not be processed for publishing. Export the video again before trying again.' =>
        _text(
            'PostDee เตรียมคลิปนี้เพื่อโพสต์ไม่ได้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง',
            'PostDee could not prepare this video for posting. Save it again from your editing app, then try again.'),
      'This post was not sent. Post it again.' =>
        _text('โพสต์นี้ไม่ได้ถูกส่ง กรุณาโพสต์อีกครั้ง', message),
      'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.' =>
        _text(
            'YouTube ถึงขีดจำกัดการอัปโหลดแล้ว คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ กรุณาลองใหม่ภายหลัง',
            message),
      'Publishing to this platform failed. Please try again later.' =>
        _text('โพสต์ไปยังช่องทางนี้ไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
            'Could not post to this channel. Please try again later.'),
      'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.' =>
        _text(
            'TikTok ไม่รับไฟล์คลิปนี้ (อัตราเฟรม) บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง',
            'TikTok did not accept this video file (frame rate). Save it again from your editing app, then try again.'),
      'TikTok publishing options changed. Review the account and publishing settings before trying again.' =>
        _text(
            'สิทธิ์หรือตัวเลือกการโพสต์ TikTok เปลี่ยนไป กรุณาเปิดการตั้งค่าช่องทางและทบทวนก่อนลองอีกครั้ง',
            message),
      'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.' =>
        _text(
            'ตรวจสอบสิทธิ์การโพสต์ TikTok ไม่ได้ คลิปนี้จึงยังไม่ถูกส่ง กรุณาทบทวนการตั้งค่าแล้วลองใหม่',
            message),
      'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.' =>
        _text(
            'ตอนนี้ยังโพสต์ตรงไป TikTok ไม่ได้ คลิปนี้จึงยังไม่ถูกส่ง กรุณาส่งเป็นร่างเข้า TikTok แทน',
            message),
      publishResultUnconfirmedError =>
        _text(
            'ยังยืนยันผลการโพสต์ไม่ได้ กรุณาตรวจสอบช่องทางนี้ก่อนลองใหม่ เพื่อป้องกันโพสต์ซ้ำ',
            'The result could not be confirmed. Check the channel before trying again.'),
      'Video cleanup failed. Please try again later.' =>
        _text('เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
            'Could not prepare the video. Please try again later.'),
      'YouTube descriptions cannot contain < or >. Edit the caption before posting.' =>
        _text('คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์',
            message),
      'YouTube descriptions must not exceed 5000 UTF-8 bytes. Shorten the caption before posting.' =>
        _text(
            'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์',
            'The caption is too long for YouTube. Shorten it before posting.'),
      'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.' =>
        _text('แคปชั่น Instagram ยาวได้ไม่เกิน 2,200 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
            'Instagram captions can have up to 2,200 characters. Shorten the caption before posting.'),
      'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.' =>
        _text('แคปชั่น Facebook ยาวได้ไม่เกิน 63,206 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
            'Facebook captions can have up to 63,206 characters. Shorten the caption before posting.'),
      'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.' =>
        _text('แคปชั่น Threads ยาวได้ไม่เกิน 500 ตัวอักษร กรุณาย่อแคปชั่น Threads ก่อนโพสต์',
            'Threads captions can have up to 500 characters. Shorten the Threads caption before posting.'),
      _ => _text('โพสต์ไปยังช่องทางนี้ไม่สำเร็จ กรุณาลองใหม่ภายหลัง', message),
    };
    return ensureNoticeLanguage(
        localized,
        _languageCode,
        'โพสต์ไปยังช่องทางนี้ไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
        'Could not post to this channel. Please try again later.');
  }

  /// Where the member finishes this post's reminder channels; the post is
  /// read again on the way back.
  Future<void> _openReminders() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => ReminderFinishScreen(
            postId: _post.id,
            apiClient: widget.apiClient,
            scheduledAt: _post.scheduledAt)));
    if (mounted) unawaited(_refresh());
  }

  bool _isWebLink(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<void> _openPostLink(String value) async {
    if (!_ownerStillCurrent) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !_isWebLink(value)) return;

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted && _ownerStillCurrent) {
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
            Text(_text(
                'เปิดลิงก์โพสต์ไม่สำเร็จ', 'Could not open the post link.')),
            icon: Icons.link_rounded,
            tone: PostDeeToastTone.error),
      );
    }
  }

  /// Copies a post link, or with [isLink] false the platform's own post
  /// number (kept for support, never printed as text).
  Future<void> _copyPostLink(SocialPlatform platform, String value,
      {bool isLink = true}) async {
    if (!_ownerStillCurrent) return;
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } catch (_) {
      if (mounted && _ownerStillCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
            Text(isLink
                ? _text('คัดลอกลิงก์ไม่สำเร็จ กรุณาลองใหม่',
                    'Could not copy the link. Please try again.')
                : _text('คัดลอกรหัสโพสต์ไม่สำเร็จ กรุณาลองใหม่',
                    'Could not copy the post ID. Please try again.')),
            icon: Icons.link_rounded,
            tone: PostDeeToastTone.error));
      }
      return;
    }
    if (!mounted) return;
    _linkCopiedTimer?.cancel();
    setState(() => _copiedLinkPlatform = platform.apiValue);
    _linkCopiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _copiedLinkPlatform = null);
    });
  }

  Widget _buildPostLinkActions(SocialPlatform platform, String link) {
    final copied = _copiedLinkPlatform == platform.apiValue;
    return Wrap(
      key: ValueKey('post-detail-link-${platform.apiValue}'),
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Semantics(
          key: ValueKey('post-detail-link-semantics-${platform.apiValue}'),
          container: true,
          link: true,
          hint: link,
          child: TextButton(
            key: ValueKey('post-detail-open-link-${platform.apiValue}'),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => _openPostLink(link),
            child: PostDeeBalancedWrap(child: Text(
                _text('เปิดใน ${thaiChannelLabel(platform)}',
                    'Open in ${platform.localizedLabel(postDeeLanguageCode(context))}'))),
          ),
        ),
        IconButton(
          key: ValueKey('post-detail-copy-link-${platform.apiValue}'),
          tooltip: copied
              ? _text('คัดลอกแล้ว', 'Copied')
              : _text('คัดลอกลิงก์', 'Copy link'),
          constraints: const BoxConstraints(
            minWidth: kMinInteractiveDimension,
            minHeight: kMinInteractiveDimension,
          ),
          color: AppTheme.textSecondary,
          onPressed: () => _copyPostLink(platform, link),
          icon: PostDeeCopyIcon(copied: copied, size: 18),
        ),
      ],
    );
  }

  Widget _buildPlatformCard(SocialPlatform platform) {
    final result = _resultFor(platform);
    final statusLabel = _platformStatLine(platform);
    final sending =
        _isSending && result?.status.trim().toUpperCase() == 'PUBLISHING';
    final errorMessage = result?.errorMessage?.trim();
    final externalReference = result?.externalPostId?.trim();
    final hasError = errorMessage != null && errorMessage.isNotEmpty;
    final paidPlanEnded = errorMessage == _paidPlanRequiredError;
    final reconnectRequired = errorMessage == _reconnectRequiredError;
    final canTrustReference = result?.deliveryOutcome == null ||
        isKnownDeliveryOutcome(result?.deliveryOutcome);
    final hasReference = canTrustReference &&
        externalReference != null &&
        externalReference.isNotEmpty;
    final referenceIsLink = externalReference != null &&
        externalReference.isNotEmpty &&
        (result?.deliveryOutcome == null ||
            isPublishedDeliveryOutcome(result?.deliveryOutcome)) &&
        _isWebLink(externalReference);

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocialPlatformLogo(platform: platform, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(child: Text(
                  platform.localizedLabel(postDeeLanguageCode(context)),
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                )),
                // The account name is the member's own data: never translated.
                if (_post.platformAccountNames[platform.apiValue]
                    case final accountName?)
                  PostDeeBalancedWrap(child: Text(
                    accountName,
                    key: ValueKey('post-detail-account-${platform.apiValue}'),
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      color: AppTheme.textSecondary,
                    ),
                  )),
                const SizedBox(height: 2),
                if (sending)
                  PostDeePublishingBadge(
                    label: statusLabel,
                    background: AppTheme.statusDoneBackground,
                    foreground: AppTheme.statusDoneInk,
                    sending: true,
                    fontSize: AppTheme.fontCaption,
                  )
                else
                  PostDeeBalancedWrap(child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight:
                          result == null ? FontWeight.w400 : FontWeight.w600,
                      color: _platformStatusColor(platform),
                    ),
                  )),
                if (hasError) ...[
                  const SizedBox(height: 4),
                  PostDeeBalancedWrap(child: Text(
                    '${_text('สาเหตุ', 'Reason')}: ${_localizedPlatformError(errorMessage)}',
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.35,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )),
                ],
                if (result?.refunded == true) ...[
                  // The post never reached this platform, so its credit
                  // came back.
                  const SizedBox(height: 4),
                  PostDeeBalancedWrap(child: Text(
                    keepWordsTogether(_text('คืนเครดิตโพสต์ของช่องทางนี้แล้ว',
                        'The post credit for this channel was returned.')),
                    key: ValueKey('post-detail-refunded-${platform.apiValue}'),
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.35,
                      color: AppTheme.textMuted,
                    ),
                  )),
                ],
                if (reconnectRequired)
                  // Straight to Connect channels: reviewing cannot fix it.
                  TextButton(
                    key: ValueKey('post-detail-reconnect-${platform.apiValue}'),
                    onPressed: _openConnections,
                    child: PostDeeBalancedWrap(child: Text(
                        _text('เชื่อมต่ออีกครั้ง', 'Reconnect account'))),
                  )
                else if (!paidPlanEnded &&
                    result?.isReminder != true &&
                    (result?.status.toUpperCase() == 'FAILED' ||
                        (result == null &&
                            _post.status.toUpperCase() == 'FAILED')))
                  TextButton(
                    key: ValueKey('post-detail-review-${platform.apiValue}'),
                    onPressed: () => _reviewFailedChannel(platform),
                    child:
                        PostDeeBalancedWrap(child: Text(_text('วิธีตรวจช่องทางนี้', 'How to check this channel'))),
                  ),
                if (result?.stats case final stats?)
                  PostPlatformStatsRow(
                      platform: platform.apiValue, stats: stats),
                if (hasReference && referenceIsLink) ...[
                  const SizedBox(height: 2),
                  _buildPostLinkActions(platform, externalReference),
                ] else if (hasReference) ...[
                  // The platform's own post number means nothing to a
                  // seller, so it is not printed; support can still ask for
                  // it (launch audit 2026-12-08, C9).
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: ValueKey('post-detail-copy-id-${platform.apiValue}'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: AppTheme.textSecondary,
                      ),
                      onPressed: () => _copyPostLink(
                          platform, externalReference,
                          isLink: false),
                      child: PostDeeCopyLabel(
                        copied: _copiedLinkPlatform == platform.apiValue,
                        label: PostDeeBalancedWrap(child: Text(
                            _text('คัดลอกรหัสโพสต์', 'Copy post ID'))),
                        copiedLabel: PostDeeBalancedWrap(
                            child: Text(_text('คัดลอกแล้ว', 'Copied'))),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _publishNow() async {
    if (!_ownerStillCurrent ||
        !_isScheduled ||
        _postUnavailable ||
        _isWorking) {
      return;
    }
    final confirmed = await _confirm(
      title: 'โพสต์ตอนนี้เลยไหม',
      englishTitle: 'Post now?',
      body: 'โพสต์นี้จะถูกส่งไปทุกช่องทางที่เลือกทันที',
      englishBody:
          'This post will be sent to all selected channels immediately.',
      confirmLabel: 'โพสต์เลย',
      englishConfirmLabel: 'Post now',
    );
    if (confirmed != true ||
        !mounted ||
        !_ownerStillCurrent ||
        !_isScheduled ||
        _postUnavailable) {
      return;
    }

    _readGeneration++;
    _refreshTimer?.cancel();
    setState(() => _isWorking = true);
    try {
      await _apiClient.publishPostNow(_post.id);
      if (!mounted || !_ownerStillCurrent) return;
      if (widget.embedded) {
        _changedInPanel();
        return;
      }
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted || !_ownerStillCurrent) return;
      setState(() => _isWorking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
          Text(
            _publishNowErrorMessage(error),
          ),
          picture: PostDeeNoticeClip(post: _post),
          tone: PostDeeToastTone.error,
        ),
      );
    } catch (_) {
      if (!mounted || !_ownerStillCurrent) return;
      setState(() => _isWorking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
            Text(_text('โพสต์ทันทีไม่สำเร็จ ลองใหม่อีกครั้ง',
                'Could not post now. Please try again.')),
            picture: PostDeeNoticeClip(post: _post),
            tone: PostDeeToastTone.error),
      );
    } finally {
      _syncRefreshTimer();
    }
  }

  /// A panel stays on screen after a post now or cancel, so it reads the
  /// post's new state and tells the page around it to read its list again.
  void _changedInPanel() {
    setState(() => _isWorking = false);
    widget.onChanged?.call();
    unawaited(_refresh(includeMedia: true));
  }

  String _publishNowErrorMessage(ApiException error) {
    if (isPublishingUnavailable(error)) {
      return getPublishingUnavailableActionMessage(languageCode: _languageCode);
    }

    return switch (error.code) {
      scheduledPostNotFoundCode => _text(
          'ไม่พบโพสต์ที่ตั้งเวลาไว้ กรุณากลับไปตรวจสอบรายการโพสต์',
          'Scheduled post not found. Return to All posts to check.'),
      publishQueueUnavailableCode => _text(
          'ตอนนี้ยังส่งโพสต์ไม่ได้ชั่วคราว กรุณาลองใหม่ภายหลัง',
          'Posting is temporarily unavailable. Please try again later.'),
      _ => _text('โพสต์ทันทีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not post now. Please try again.'),
    };
  }

  Future<void> _cancelPost() async {
    if (!_ownerStillCurrent ||
        !_canCancel ||
        _postUnavailable ||
        _isWorking) {
      return;
    }
    final confirmed = await _confirm(
      title: 'ยกเลิกโพสต์นี้?',
      englishTitle: 'Cancel this post?',
      body: 'โพสต์นี้จะไม่ถูกส่ง และจะหายจากปฏิทิน',
      englishBody: 'This post will not be sent and will leave your calendar.',
      confirmLabel: 'ยกเลิกโพสต์',
      englishConfirmLabel: 'Cancel post',
      // Same answers as the Calendar's cancel dialog.
      dismissLabel: 'ไม่ยกเลิก',
      englishDismissLabel: 'Keep post',
      destructive: true,
    );
    if (confirmed != true ||
        !mounted ||
        !_ownerStillCurrent ||
        !_isScheduled ||
        _postUnavailable) {
      return;
    }

    _readGeneration++;
    _refreshTimer?.cancel();
    setState(() => _isWorking = true);
    try {
      await _apiClient.cancelPost(_post.id);
      if (!mounted || !_ownerStillCurrent) return;
      if (widget.embedded) {
        _changedInPanel();
        return;
      }
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted || !_ownerStillCurrent) return;
      // The server kept the post because it is about to go out.
      final windowClosed =
          error is ApiException && error.code == postCancelWindowClosedCode;
      // A channel already has the post, so the server kept it.
      final kept =
          error is ApiException && error.code == postAlreadyPublishedCode;
      // Drain an older read before checking the ambiguous mutation's outcome.
      // Neither reconciliation nor the next refresh can requeue or publish.
      await _readOperation;
      if (!mounted || !_ownerStillCurrent) return;
      setState(() => _isWorking = false);
      final checked = await _refresh();
      if (!mounted || !_ownerStillCurrent) return;
      final message = windowClosed && !_postUnavailable
          ? _text(postCancelWindowClosedThai, postCancelWindowClosedEnglish)
          : kept && !_postUnavailable
          ? _text(postAlreadyPublishedMessage,
              postAlreadyPublishedEnglishMessage)
          : !checked
          ? _text(
              'ตรวจไม่ได้ว่ายกเลิกสำเร็จหรือไม่ โพสต์นี้อาจยังถูกส่ง เมื่อมีอินเทอร์เน็ตให้รีเฟรชเพื่อตรวจอีกครั้ง',
              'Could not check if this post was canceled. It may still be sent. Refresh when you are online.')
          : _postUnavailable
              ? _text('ไม่พบโพสต์นี้ในรายการแล้ว อาจถูกยกเลิกหรือถูกนำออก',
                  'This post is no longer listed. It may have been canceled or removed.')
              : _post.status.toUpperCase() == 'PUBLISHING'
                  ? _text(
                      'โพสต์เริ่มส่งแล้ว จึงยกเลิกไม่ได้ กรุณาติดตามผลล่าสุด',
                      'This post has started sending and cannot be canceled. Check its latest status.')
                  : !_isScheduled
                      ? _text('สถานะโพสต์เปลี่ยนแล้ว กำลังแสดงผลล่าสุด',
                          'The post status has changed. Showing the latest information.')
                      : _text(
                          'ยังยกเลิกไม่สำเร็จ โพสต์นี้ยังรอส่งตามเวลาเดิม กรุณาลองยกเลิกอีกครั้ง',
                          'Not canceled. This post is still scheduled and will be sent. Please try again.');
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(Text(message),
            picture: PostDeeNoticeClip(post: _post),
            tone: PostDeeToastTone.error),
      );
    } finally {
      _syncRefreshTimer();
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String englishTitle,
    required String body,
    required String englishBody,
    required String confirmLabel,
    required String englishConfirmLabel,
    String dismissLabel = 'ไม่',
    String englishDismissLabel = 'No',
    bool destructive = false,
  }) async {
    _confirming = true;
    _syncRefreshTimer();
    try {
      return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: PostDeeBalancedWrap(child: Text(_postDetailText(dialogContext, title, englishTitle))),
          content: PostDeeBalancedWrap(child: Text(_postDetailText(dialogContext, body, englishBody))),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: PostDeeBalancedWrap(child: Text(_postDetailText(
                  dialogContext, dismissLabel, englishDismissLabel))),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: destructive
                  ? TextButton.styleFrom(
                      foregroundColor:
                          Theme.of(dialogContext).colorScheme.error,
                    )
                  : null,
              child: PostDeeBalancedWrap(child: Text(_postDetailText(
                  dialogContext, confirmLabel, englishConfirmLabel))),
            ),
          ],
        ),
      );
    } finally {
      _confirming = false;
      _syncRefreshTimer();
    }
  }

  Future<void> _reviewFailedChannel(SocialPlatform platform) async {
    if (!_ownerStillCurrent) return;
    final openConnections = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: PostDeeBalancedWrap(child: Text(_postDetailText(context,
                  'ตรวจ ${thaiChannelLabel(platform)} ก่อนส่งใหม่',
                  'Check ${platform.localizedLabel(postDeeLanguageCode(context))} before posting again'))),
              content: SingleChildScrollView(
                  child: PostDeeBalancedWrap(child: Text(_postDetailText(
                context,
                'ตรวจช่องทางนี้ก่อนส่งใหม่\n\n'
                    '1. เปิดแอปของช่องทางนี้ ดูว่าคลิปขึ้นแล้วหรือยัง\n'
                    '2. ตรวจว่าบัญชียังเชื่อมต่ออยู่ ถ้ามีคำเตือนเรื่องคลิป ให้บันทึกคลิปใหม่จากแอปตัดต่อ\n'
                    '3. ถ้าต้องส่งใหม่ ให้เลือกเฉพาะช่องทางที่ยังไม่สำเร็จ\n\n'
                    'หน้านี้ไม่ส่งคลิป ถ้าเลือกช่องทางที่สำเร็จแล้วอีก จะมีโพสต์ซ้ำ',
                'Check this channel before posting again.\n\n'
                    '1. Open this channel\'s app and see if the video is already there.\n'
                    '2. Check that the account is still connected. If there is a warning about the video, save it again from your editing app.\n'
                    '3. If you post again, choose only the channels that failed.\n\n'
                    'Nothing is sent from this screen. Choosing a channel that already succeeded creates a duplicate.',
              )))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: PostDeeBalancedWrap(child: Text(_postDetailText(context, 'รับทราบ', 'Got it')))),
                TextButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: PostDeeBalancedWrap(child: Text(_postDetailText(
                        context, 'ตรวจการเชื่อมต่อ', 'Check connections')))),
              ],
            ));
    if (!mounted || !_ownerStillCurrent) return;
    if (openConnections == true) await _openConnections();
  }

  Future<void> _openConnections() async {
    if (!_ownerStillCurrent) return;
    await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const ConnectionsScreen()));
  }

  bool _safePreviewUrl(Uri? url) =>
      url != null &&
      (url.scheme == 'https' || url.scheme == 'http') &&
      url.host.isNotEmpty &&
      url.userInfo.isEmpty;

  Future<void> _openPreview() async {
    if (!_ownerStillCurrent || _postUnavailable) return;
    // Re-sign at the user's request rather than playing an expired cached URL.
    final pending = _readOperation;
    if (pending != null) await pending;
    if (!mounted || !_ownerStillCurrent) return;
    final checked = await _refresh(includeMedia: true);
    if (!mounted || !_ownerStillCurrent) return;
    final videoUrl = _previewVideoUrl;
    if (!checked || _postUnavailable || !_safePreviewUrl(videoUrl)) {
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          Text(_text(
              'ตัวอย่างคลิปยังไม่พร้อม กรุณาลองตรวจสถานะอีกครั้ง',
              'The video preview is not ready. Please refresh the status and try again.')),
          picture: PostDeeNoticeClip(post: _post),
          tone: PostDeeToastTone.error));
      return;
    }
    final videoName = _post.caption.isEmpty
        ? _text('คลิปของโพสต์นี้', "This post's video")
        : _post.caption;
    final preview = _postPreviewData();
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PostVideoPreviewScreen.network(
              videoUrl: videoUrl!,
              videoName: videoName,
              postPreview: preview,
            )));
  }

  /// The sent clip plays in the same full-screen look as the composer's
  /// review preview, with the caption and account it was sent with.
  PublishPostPreviewData _postPreviewData() {
    String? youtubeTitle() {
      final settings = _post.platformSettings[SocialPlatform.youtubeShorts.apiValue];
      final title = settings is Map ? settings['title'] : null;
      return title is String && title.trim().isNotEmpty ? title.trim() : null;
    }

    return PublishPostPreviewData(
      caption: _post.caption,
      channels: [
        for (final platform in _platforms)
          PublishPostPreviewChannel(
            platform: platform,
            caption: _post.effectiveCaption(platform.apiValue),
            displayName: _post.platformAccountNames[platform.apiValue] ?? '',
            title: platform == SocialPlatform.youtubeShorts
                ? youtubeTitle()
                : null,
          ),
      ],
    );
  }

  // The preview's picture (not its play button) is the shared clip that
  // grew out of the list thumbnail this screen was opened from.
  Widget _sharedClip({required Widget child, Uri? coverUrl}) {
    final tag = widget.sharedClipTag;
    if (tag == null) return child;
    return PostDeeSharedClip(tag: tag, coverUrl: coverUrl, child: child);
  }

  // The flying clip covers the play button until the page has arrived, so
  // it fades in then rather than popping in.
  Widget _sharedClipOverlay(Widget child) => widget.sharedClipTag == null
      ? child
      : PostDeeSharedClipOverlay(child: child);

  Widget _buildPreview() {
    final canPlay = _safePreviewUrl(_previewVideoUrl);
    final cover = _previewCoverUrl;
    final hasCover = _safePreviewUrl(cover);
    // The small still kept on the server outlives the clip and cover, which
    // the server deletes 7 days after the post finished.
    final thumbnail = _previewThumbnailUrl;
    final hasThumbnail = _safePreviewUrl(thumbnail);
    final mediaDeleted = _post.mediaDeletedAt != null;
    // The post's small still saved on the phone replaces downloading the
    // cover or reading a frame of the clip every time.
    final stillKey = PostThumbnailKeys.forPost(
      videoS3Key: _post.videoS3Key,
      coverImageS3Key: _post.coverImageS3Key,
      frameTimeMs: _post.coverFrameTimeMs,
    );
    final showSavedStill = stillKey != null &&
        PostThumbnailStore.instance.isEnabled &&
        (hasCover || canPlay || hasThumbnail || mediaDeleted);
    // Without its files and a server still, say why there is no clip.
    final deletedMessage = mediaDeleted && !canPlay && !hasThumbnail;
    // A shared clip keeps its frame while the page closes, so the clip that
    // flies back is not an empty tile.
    final frameActive =
        _routeVisible || (widget.sharedClipTag != null && _routeLeaving);
    final content = ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          width: 104,
          constraints: const BoxConstraints(minHeight: 140),
          color: AppTheme.glassDeep,
          child: Stack(alignment: Alignment.center, children: [
            if (showSavedStill)
              Positioned.fill(
                  child: _sharedClip(
                      child: PostVideoThumbnail(
                key: const ValueKey('post-detail-preview-frame'),
                postId: _post.id,
                thumbnailUrl: hasThumbnail ? thumbnail : null,
                coverUrl: hasCover ? cover : null,
                videoUrl: _previewVideoUrl,
                frameTimeMs: _post.coverFrameTimeMs,
                isActive: frameActive,
                createController: widget.createVideoThumbnailController,
                keyPrefix: 'post-detail-preview',
                coverCacheWidth: 312,
                showPlaceholderIcon: false,
                stillKey: stillKey,
              )))
            else if (hasThumbnail)
              // The server still first; it falls back to the cover or clip.
              Positioned.fill(
                  child: _sharedClip(
                      child: PostVideoThumbnail(
                key: const ValueKey('post-detail-preview-frame'),
                postId: _post.id,
                thumbnailUrl: thumbnail,
                coverUrl: hasCover ? cover : null,
                videoUrl: _previewVideoUrl,
                frameTimeMs: _post.coverFrameTimeMs,
                isActive: frameActive,
                createController: widget.createVideoThumbnailController,
                keyPrefix: 'post-detail-preview',
                coverCacheWidth: 312,
                showPlaceholderIcon: false,
              )))
            else if (hasCover)
              Positioned.fill(
                  child: _sharedClip(
                      coverUrl: cover,
                      child: Image.network(cover.toString(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                              Icons.videocam_off_outlined,
                              color: AppTheme.textSecondary))))
            else if (canPlay)
              // No cover: one paused frame of the submitted clip, like Home.
              Positioned.fill(
                  child: _sharedClip(
                      child: PostVideoThumbnail(
                key: const ValueKey('post-detail-preview-frame'),
                postId: _post.id,
                coverUrl: null,
                videoUrl: _previewVideoUrl,
                frameTimeMs: _post.coverFrameTimeMs,
                isActive: frameActive,
                createController: widget.createVideoThumbnailController,
                keyPrefix: 'post-detail-preview',
                showPlaceholderIcon: false,
              ))),
            if (canPlay)
              SizedBox(
                  height: 140,
                  child: Center(
                      // A dark scrim with a white icon stays visible on any
                      // frame in both themes, so it does not follow the theme.
                      child: _sharedClipOverlay(DecoratedBox(
                    key: const ValueKey('post-detail-preview-play'),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(AppTheme.spaceXs),
                      child: Icon(Icons.play_arrow_rounded,
                          size: 28, color: Colors.white),
                    ),
                  ))))
            else if (deletedMessage)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!showSavedStill)
                      Icon(Icons.videocam_off_outlined,
                          color: AppTheme.textSecondary),
                    const SizedBox(height: 6),
                    Container(
                      key: const ValueKey('post-detail-preview-deleted'),
                      color: AppTheme.glassDeep,
                      padding: const EdgeInsets.all(AppTheme.spaceXs),
                      // The full explanation is the notice under this row.
                      child: PostDeeBalancedWrap(child: Text(_text('ลบสำเนาในแอปแล้ว', 'App copy removed'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppTheme.fontMicro,
                              color: AppTheme.textSecondary))),
                    ),
                  ]))
            else if (!(mediaDeleted && hasThumbnail))
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!_safePreviewUrl(cover) && !hasThumbnail)
                      Icon(Icons.videocam_off_outlined,
                          color: AppTheme.textSecondary),
                    const SizedBox(height: 6),
                    Container(
                      color: AppTheme.glassDeep,
                      padding: const EdgeInsets.all(AppTheme.spaceXs),
                      child: PostDeeBalancedWrap(child: Text(
                          _text('ตัวอย่างยังไม่พร้อม', 'Preview unavailable'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppTheme.fontMicro,
                              color: AppTheme.textSecondary))),
                    ),
                  ]))
            else
              // The server still alone: the clip was deleted on schedule.
              const SizedBox(height: 140),
          ]),
        ));
    return canPlay
        ? Semantics(
            button: true,
            label: _text('ดูคลิปของโพสต์นี้', "View this post's video"),
            child: PostDeePressFeedback(child: InkWell(
              key: const ValueKey('post-detail-preview'),
              onTap: _openPreview,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              child: content,
            )))
        : KeyedSubtree(
            key: const ValueKey('post-detail-preview-unavailable'),
            child: content);
  }

  Widget _buildDetailNotice({
    Key? key,
    required IconData icon,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeNotice(
          key: key,
          icon: icon,
          message: message,
          actionLabel: largeText ? null : actionLabel,
          onAction: onAction,
        ),
        if (largeText)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onAction, child: PostDeeBalancedWrap(child: Text(actionLabel))),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_ownerStillCurrent) {
      return _page(
        appBar: AppBar(title: Text(_text('รายละเอียดโพสต์', 'Post details'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: PostDeeBalancedWrap(child: Text(
              _text('คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง',
                  'You are now signed in with another account. Open this screen again.'),
              key: const ValueKey('post-detail-owner-changed'),
              textAlign: TextAlign.center,
            )),
          ),
        ),
      );
    }
    if (_postUnavailable) {
      return _page(
        appBar: AppBar(title: Text(_text('รายละเอียดโพสต์', 'Post details'))),
        body: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
                child: _buildDetailNotice(
              key: const ValueKey('post-detail-post-unavailable'),
              icon: Icons.info_outline,
              message: _text(
                  'ไม่พบโพสต์นี้ในบัญชี อาจถูกยกเลิกหรือถูกนำออกแล้ว',
                  'This post is not available in your account. It may have been canceled or removed.'),
              actionLabel: _text('ตรวจอีกครั้ง', 'Check again'),
              onAction: () => unawaited(_refresh(includeMedia: true)),
            ))),
      );
    }
    final status = _statusInfo;
    final caption = _post.caption.trim();
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final statusBadge = PostStatusPill(
      info: status,
      sending: _isSending,
      wrapLabel: largeText,
    );
    final dateText = Text(
      _dateLabel,
      maxLines: largeText ? null : 1,
      overflow: largeText ? null : TextOverflow.ellipsis,
      style:
          TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted),
    );

    final refreshButton = IconButton(
      key: const ValueKey('post-detail-refresh'),
      tooltip: _text('ตรวจสถานะล่าสุด', 'Refresh status'),
      onPressed: _readOperation != null || _isWorking
          ? null
          : () => unawaited(_refresh(includeMedia: true)),
      icon: const Icon(Icons.refresh),
    );

    return _page(
      appBar: AppBar(
        title: Text(
          _text('รายละเอียดโพสต์', 'Post details'),
          style: const TextStyle(
              fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
        actions: [refreshButton],
      ),
      panelActions: [refreshButton],
      body: DecoratedBox(
        // The panel sits on a white surface beside the table.
        decoration: widget.embedded
            ? BoxDecoration(color: AppTheme.glass)
            : AppTheme.screenBackground,
        child: SafeArea(
          child: PostDeePublishingMotion(
            sending: _isSending,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_readError != null) ...[
                  _buildDetailNotice(
                      message: _readError!,
                      icon: Icons.cloud_off,
                      actionLabel: _text('ลองใหม่', 'Try again'),
                      onAction: () => unawaited(_refresh(includeMedia: true))),
                  const SizedBox(height: 12),
                ],
                if (_lastChecked != null)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PostDeeBalancedWrap(child: Text(
                          '${_text('ตรวจล่าสุด', 'Last checked')} ${_formatDate(_lastChecked!)}',
                          style: TextStyle(
                              fontSize: AppTheme.fontMicro,
                              color: AppTheme.textMuted)))),
                // Preview with status and date beside it; the caption gets
                // the full width below instead of a narrow column. The key
                // keeps the preview (and its paused frame) when a notice or
                // the "last checked" line appears above it.
                Row(
                  key: const ValueKey('post-detail-summary-row'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPreview(),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          statusBadge,
                          const SizedBox(height: 8),
                          dateText,
                          // The panel names the account set, which a page
                          // beside every set's posts needs.
                          if (widget.embedded && _post.accountSet != null) ...[
                            const SizedBox(height: AppTheme.spaceXs),
                            PostDeeBalancedWrap(child: Text(
                              _text('บัญชีที่ ${_post.accountSet}',
                                  'Account ${_post.accountSet}'),
                              key: const ValueKey('post-detail-account-set'),
                              style: TextStyle(
                                  fontSize: AppTheme.fontCaption,
                                  color: AppTheme.textSecondary),
                            )),
                          ],
                          if (_isSending) ...[
                            const SizedBox(height: 12),
                            KeyedSubtree(
                              key: const ValueKey('post-detail-publishing-rail'),
                              child: PostDeePublishingRail(
                                  color: AppTheme.statusDoneInk),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (_mediaDeleted) _buildMediaDeletedNotice(),
                const SizedBox(height: 18),
                PostDeeBalancedWrap(child: Text(
                  _text('แคปชั่น', 'Caption'),
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                  ),
                )),
                const SizedBox(height: 5),
                if (_post.hasPlatformCaptions)
                  for (final platform in _platforms) ...[
                    PostDeeBalancedWrap(child: Text(
                        platform.localizedLabel(postDeeLanguageCode(context)),
                        style: Theme.of(context).textTheme.labelMedium)),
                    PostDeeBalancedWrap(child: Text(_post.effectiveCaption(platform.apiValue),
                        key: ValueKey(
                            'post-detail-caption-${platform.apiValue}'),
                        style: const TextStyle(
                            fontSize: AppTheme.fontLabel, height: 1.55))),
                    const SizedBox(height: AppTheme.spaceSm),
                  ]
                else
                  PostDeeBalancedWrap(child: Text(
                    caption.isEmpty
                        ? _text('(ไม่มีแคปชั่น)', 'No caption')
                        : caption,
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      height: 1.55,
                      color: caption.isEmpty
                          ? AppTheme.textMuted
                          : AppTheme.textPrimary,
                    ),
                  )),
                PostFirstCommentSection(post: _post),
                const SizedBox(height: 18),
                PostDeeBalancedWrap(child: Text(
                  _text('ช่องทางที่โพสต์', 'Posting channels'),
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                )),
                const SizedBox(height: 10),
                ReminderPostCard(post: _post, onOpen: _openReminders),
                for (final platform in _platforms) ...[
                  _buildPlatformCard(platform),
                ],
                if (widget.onPostAgain != null && _failedPlatforms.isNotEmpty)
                  _buildPostAgain(),
                if (hasConfirmedTikTokDraft(_post.platformResults)) ...[
                  const SizedBox(height: 8),
                  TikTokDraftNextStepCard(
                      key: const ValueKey('tiktok-draft-next-step'),
                      languageCode: _languageCode,
                      caption: _post.effectiveCaption('TIKTOK')),
                ],
                if (_platforms.isEmpty)
                  PostDeeBalancedWrap(child: Text(
                    _text('ไม่พบข้อมูลช่องทาง', 'No channel information'),
                    style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        color: AppTheme.textMuted),
                  )),
              ],
            ),
          ),
        ),
      ),
      bottomBar: _buildActionBar(context),
    );
  }

  /// The phone page, or the website's side panel when [PostDetailScreen.embedded].
  Widget _page({
    required PreferredSizeWidget appBar,
    required Widget body,
    List<Widget> panelActions = const [],
    Widget? bottomBar,
  }) {
    if (!widget.embedded) {
      return Scaffold(appBar: appBar, body: body, bottomNavigationBar: bottomBar);
    }
    final onClose = widget.onClose;
    return Material(
      key: const ValueKey('post-detail-panel'),
      color: AppTheme.glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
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
              ...panelActions,
              if (onClose != null)
                IconButton(
                  key: const ValueKey('post-detail-panel-close'),
                  tooltip: _text('ปิด', 'Close'),
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
            ]),
          ),
          Expanded(child: body),
          if (bottomBar != null) bottomBar,
        ],
      ),
    );
  }

  /// The panel's actions in one row, as the website's buttons are: post now
  /// (the one filled button), edit caption, and cancel in red. The rules are
  /// the phone action bar's.
  Widget _buildPanelActions() {
    const buttonSize = Size(0, PostDeeWebMetrics.headerActionSize);
    return DecoratedBox(
      key: const ValueKey('post-detail-panel-actions'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border(top: BorderSide(color: AppTheme.borderSoft)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_canEditCaption && _post.changeRules != null) ...[
              _buildChangeWindowNote(),
              const SizedBox(height: AppTheme.spaceSm),
            ],
            Wrap(
              spacing: AppTheme.spaceSm,
              runSpacing: AppTheme.spaceSm,
              children: [
                PostDeePressFeedback(
                    child: FilledButton(
                  key: const ValueKey('post-detail-publish-now'),
                  onPressed: _isWorking ? null : _publishNow,
                  style: FilledButton.styleFrom(
                    minimumSize: buttonSize,
                    backgroundColor: AppTheme.actionBackground,
                    foregroundColor: Colors.white,
                  ),
                  child: PostDeeBalancedWrap(child: Text(_isWorking
                      ? _text('กำลังส่ง...', 'Sending...')
                      : _text('โพสต์เลย', 'Post now'))),
                )),
                if (_canEditCaption)
                  PostDeePressFeedback(
                      child: OutlinedButton(
                    key: const ValueKey('post-detail-edit-caption'),
                    onPressed: _isWorking ? null : _editCaption,
                    style: OutlinedButton.styleFrom(minimumSize: buttonSize),
                    child: PostDeeBalancedWrap(child: Text(postCaptionText(context, 'แก้ไขแคปชั่น'))),
                  )),
                if (_canCancel)
                  PostDeePressFeedback(
                      child: OutlinedButton(
                    key: const ValueKey('post-detail-cancel'),
                    onPressed: _isWorking ? null : _cancelPost,
                    style: OutlinedButton.styleFrom(
                      minimumSize: buttonSize,
                      foregroundColor: AppTheme.danger,
                      side: BorderSide(
                          color: AppTheme.danger.withValues(alpha: 0.35)),
                    ),
                    child: PostDeeBalancedWrap(child: Text(_text('ยกเลิกโพสต์', 'Cancel post'))),
                  )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Says why the caption (and, closer still, cancel) is no longer offered.
  Widget _buildChangeWindowNote() {
    final message = _canCancel
        ? postCaptionText(context, 'ใกล้เวลาโพสต์แล้ว แก้แคปชั่นไม่ได้')
        : _text(postChangeWindowClosedThai, postChangeWindowClosedEnglish);
    // Text only, no clock icon (owner decision 2026-12-01).
    return PostDeeBalancedWrap(child: Text(
      message,
      key: const ValueKey('post-detail-change-window-closed'),
      style:
          TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted),
    ));
  }

  Widget? _buildActionBar(BuildContext context) {
    if (!_isScheduled) {
      return null;
    }
    if (widget.embedded) return _buildPanelActions();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border(top: BorderSide(color: AppTheme.borderSoft)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_canEditCaption) ...[
                PostDeePressFeedback(child: OutlinedButton(
                    key: const ValueKey('post-detail-edit-caption'),
                    onPressed: _isWorking ? null : _editCaption,
                    child: PostDeeBalancedWrap(child: Text(postCaptionText(context, 'แก้ไขแคปชั่น'))))),
                const SizedBox(height: AppTheme.spaceSm),
              ] else if (_post.changeRules != null) ...[
                // Older servers send no rules; that screen had no note.
                _buildChangeWindowNote(),
                const SizedBox(height: AppTheme.spaceSm),
              ],
              Row(children: [
                if (_canCancel) ...[
                  Semantics(
                    button: true,
                    label: _text('ยกเลิกโพสต์', 'Cancel post'),
                    child: PostDeePressFeedback(child: InkWell(
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      onTap: _isWorking ? null : _cancelPost,
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: AppTheme.glass,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusMd),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Icon(
                          Icons.delete_outline,
                          size: 21,
                          color: AppTheme.danger,
                        ),
                      ),
                    )),
                  ),
                  const SizedBox(width: 10),
                ],
                if (_isScheduled) ...[
                  Expanded(
                    child: _PrimaryActionButton(
                      key: const ValueKey('post-detail-publish-now'),
                      label: _isWorking
                          ? _text('กำลังส่ง...', 'Sending...')
                          : _text('โพสต์เลย', 'Post now'),
                      onPressed: _isWorking ? null : _publishNow,
                    ),
                  ),
                ],
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: PostDeePressFeedback(child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.actionBackground,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.accent.withValues(alpha: 0.55),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
          textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontBody,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: PostDeeBalancedWrap(child: Text(label)),
      )),
    );
  }
}

SocialPlatform? _platformFor(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) {
      return platform;
    }
  }
  return null;
}

String _formatPostDetailDateTime(DateTime value,
        {String languageCode = 'th'}) =>
    postDeeDateTime(value, languageCode: languageCode);

String _postDetailLanguageCode(BuildContext context) =>
    postDeeLanguageCode(context);

String _postDetailText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);
