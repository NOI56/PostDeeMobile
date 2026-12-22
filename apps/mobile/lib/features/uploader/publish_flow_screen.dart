import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/platform/postdee_background_send.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../posts/posts_screen.dart';
import '../reminders/reminder_finish_screen.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_haptics.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sounds.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_toast.dart';
import '../shared/tiktok_draft_next_step.dart';
import 'publish_background_send.dart';
import 'publish_flow_localizations.dart';
import 'publish_flow_reminder_result.dart';
import 'publish_flow_set_result.dart';
import 'publish_submission_localizations.dart';

enum PublishFlowAction { finish }

enum PublishFlowStage {
  preparing,
  checkingAvailability,
  checkingPlan,
  uploadingVideo,
  retryingUpload,
  uploadingCover,
  creatingPost,
  finalizing,
}

@immutable
class PublishFlowProgress {
  const PublishFlowProgress({
    required this.stage,
    required this.fraction,
    this.detail,
    this.followsBytes = false,
    this.partLabel,
  }) : assert(fraction >= 0 && fraction <= 1);

  final PublishFlowStage stage;

  /// The clip set part being sent, already in the interface language
  /// ("ตอน 1/2"); null for a single post.
  final String? partLabel;

  /// Progress through the whole send. It moves by steps, except while the
  /// video is uploaded, when it moves by the bytes sent ([followsBytes]).
  final double fraction;

  /// The stage's own line under its title, such as how far a video's
  /// preparation is ("กำลังเตรียมวิดีโอ... 45%") or how much of the upload
  /// is sent ("อัปโหลดแล้ว 120 MB จาก 300 MB"); null shows none.
  final String? detail;

  /// [fraction] moves with the bytes actually sent (the upload), not with
  /// the steps, and the percent caption says so.
  final bool followsBytes;

  String get title => switch (stage) {
        PublishFlowStage.preparing => 'กำลังเตรียมข้อมูล',
        PublishFlowStage.checkingAvailability => 'กำลังตรวจความพร้อม',
        PublishFlowStage.checkingPlan => 'กำลังตรวจสอบแพ็กเกจ',
        PublishFlowStage.uploadingVideo => 'กำลังอัปโหลดวิดีโอ',
        PublishFlowStage.retryingUpload => 'กำลังเชื่อมต่ออัปโหลดใหม่',
        PublishFlowStage.uploadingCover => 'กำลังอัปโหลดหน้าปก',
        PublishFlowStage.creatingPost => 'กำลังสร้างโพสต์',
        PublishFlowStage.finalizing => 'กำลังยืนยันรายการ',
      };
}

typedef PublishProgressReporter = void Function(PublishFlowProgress progress);
typedef PublishOperation = Future<QueuedPostResult?> Function(
  PublishProgressReporter reportProgress,
);

/// Lets the member stop a publish before PostDee asks the server to create
/// the post.
///
/// The publish operation reads [isRequested] at its safe stopping points and
/// calls [commit] right before the first request that can create a post.
/// After that the server may accept the post at any moment, so the screen no
/// longer offers Cancel. [PublishFlowScreen] starts every attempt (including
/// Try again) with a fresh state.
class PublishCancellation {
  bool _requested = false;
  bool _committed = false;
  VoidCallback? _onChanged;

  /// True once the member confirmed Cancel for the current attempt.
  bool get isRequested => _requested;

  /// True once the current attempt started the request that creates the post.
  bool get isCommitted => _committed;

  /// Marks the point of no return. Returns false, and stays uncommitted, when
  /// the member already cancelled: the caller must then send nothing.
  bool commit() {
    if (_requested) return false;
    if (!_committed) {
      _committed = true;
      _onChanged?.call();
    }
    return true;
  }

  /// A clip set commits once per part (owner request 2026-12-11: Cancel
  /// while a set uploads, to go back and edit). When a part's post request
  /// has finished, the member may again stop the set before the next part's
  /// request. A confirmed Cancel stays as it is.
  void reopen() {
    if (_requested || !_committed) return;
    _committed = false;
    _onChanged?.call();
  }

  bool _request() {
    if (_committed) return false;
    if (!_requested) {
      _requested = true;
      _onChanged?.call();
    }
    return true;
  }

  void _beginAttempt() {
    _requested = false;
    _committed = false;
  }
}

class PublishFlowScreen extends StatefulWidget {
  const PublishFlowScreen({
    super.key,
    required this.platforms,
    required this.isScheduled,
    required this.publish,
    this.cancellation,
    this.onViewPost,
    this.onOpenReminder,
    this.separateSchedule,
    this.readSeparatePosts,
    this.readErrorNote,
    this.readDoneNote,
    this.readSetResult,
    this.describeError,
    this.tiktokCaption,
    this.scheduledAt,
  });

  final List<SocialPlatform> platforms;
  final bool isScheduled;
  final PublishOperation publish;

  /// When a scheduled post goes out, for the done view to name it in the
  /// seller's local time. Null for a post sent now, separate per-channel
  /// times (their rows show each time) or a clip set (its rows do).
  final DateTime? scheduledAt;

  /// The caption sent to TikTok, offered for copying when TikTok confirms a
  /// draft (the draft may arrive without it). Null offers no copy button.
  final String? tiktokCaption;

  /// Shared with [publish] so the member can stop it before the post request
  /// is sent. Null keeps the screen without a Cancel action.
  final PublishCancellation? cancellation;
  final ValueChanged<String>? onViewPost;

  /// Opens where the member posts a reminder post sent now (the result's
  /// "โพสต์ตอนนี้"); null opens [ReminderFinishScreen].
  final ValueChanged<String>? onOpenReminder;

  /// Each channel's own time (null value = post now) when the channels were
  /// sent as separate posts. The done view then lists one row per channel,
  /// each opening its own post, instead of the single view-post button.
  final Map<SocialPlatform, DateTime?>? separateSchedule;

  /// The separate posts the server accepted so far, one channel each. Read
  /// when the done view is built.
  final List<QueuedPostResult> Function()? readSeparatePosts;

  /// App-owned Thai copy shown above the cause when publishing fails, for
  /// example which channels the server already accepted. Read when the error
  /// view is built; null or unset adds nothing.
  final String? Function()? readErrorNote;

  /// App-owned Thai copy shown as a notice on the done view, for example that
  /// an HDR clip's colours could not be converted. Read when the done view is
  /// built; null or unset adds nothing.
  final String? Function()? readDoneNote;

  /// Set when a clip set is sent on this screen: the done view then shows
  /// the set's title, body and one row per part instead of one post's.
  /// Read when the done view is built.
  final PublishFlowSetResult Function()? readSetResult;

  /// Explains a failed attempt in the interface language; null uses the
  /// standard API error wording.
  final String Function(BuildContext context, Object error)? describeError;

  @override
  State<PublishFlowScreen> createState() => _PublishFlowScreenState();
}

class _PublishFlowScreenState extends State<PublishFlowScreen>
    with WidgetsBindingObserver {
  static const _initialProgress = PublishFlowProgress(
    stage: PublishFlowStage.preparing,
    fraction: 0.05,
  );

  QueuedPostResult? _post;
  PublishFlowProgress _progress = _initialProgress;
  Object? _publishError;
  bool _isPublishing = false;
  bool _appIsResumed = true;
  bool _cancelSheetOpen = false;
  int _publishAttempt = 0;
  late final AuthSessionBinding _viewPostSession;

  /// The sending notification that keeps PostDee running while the member
  /// is in another app; null where that is not possible, so the page asks
  /// them to keep it open instead.
  PostDeeBackgroundSendSession? _backgroundSend;

  @override
  void initState() {
    super.initState();
    _viewPostSession = PostDeeAuthSessionStore.instance.captureSession();
    widget.cancellation?._onChanged = _cancellationChanged;
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appIsResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publish();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    // Back in PostDee, this page shows how the send went.
    if (resumed && !_appIsResumed) {
      unawaited(PostDeeBackgroundSend.clearNotice());
    }
    if (mounted && _appIsResumed != resumed) {
      setState(() => _appIsResumed = resumed);
    }
  }

  @override
  void didUpdateWidget(covariant PublishFlowScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.cancellation, widget.cancellation)) {
      _releaseCancellation(oldWidget.cancellation);
      widget.cancellation?._onChanged = _cancellationChanged;
    }
  }

  @override
  void dispose() {
    _endBackgroundSend(null);
    _releaseCancellation(widget.cancellation);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _releaseCancellation(PublishCancellation? cancellation) {
    if (cancellation != null && cancellation._onChanged == _cancellationChanged) {
      cancellation._onChanged = null;
    }
  }

  void _cancellationChanged() {
    if (mounted) setState(() {});
  }

  bool get _cancelRequested => widget.cancellation?.isRequested ?? false;

  /// Removes the sending notification, leaving [notice] when the member is
  /// in another app and should hear how the send went.
  void _endBackgroundSend(BackgroundSendNotice? notice) {
    final session = _backgroundSend;
    if (session == null) return;
    _backgroundSend = null;
    unawaited(session.end(notice: notice));
  }

  _PublishCancelState get _cancelState {
    final cancellation = widget.cancellation;
    if (cancellation == null) return _PublishCancelState.unavailable;
    if (cancellation.isCommitted) return _PublishCancelState.committed;
    if (cancellation.isRequested) return _PublishCancelState.cancelling;
    return _PublishCancelState.available;
  }

  /// Closes the Cancel confirmation when publishing settles underneath it.
  void _closeCancelSheet() {
    if (!_cancelSheetOpen) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      Navigator.of(context).popUntil((candidate) => candidate == route);
    }
  }

  Future<void> _publish() async {
    if (!mounted || _isPublishing) return;

    final attempt = ++_publishAttempt;
    widget.cancellation?._beginAttempt();
    setState(() {
      _isPublishing = true;
      _publishError = null;
      _progress = _initialProgress;
    });

    // Started while the page is on screen: Android refuses it from the
    // background. Without it the send works as before, with the app open.
    if (PostDeeBackgroundSend.isSupported) {
      final session = await PostDeeBackgroundSend.begin(
          publishBackgroundStatus(context, _initialProgress));
      if (!mounted || attempt != _publishAttempt) {
        await session?.end();
        return;
      }
      if (session != null) setState(() => _backgroundSend = session);
    }

    try {
      final post = await widget.publish((progress) {
        if (!mounted || attempt != _publishAttempt) return;
        setState(() => _progress = progress);
        _backgroundSend?.update(publishBackgroundStatus(context, progress));
      });

      if (!mounted || attempt != _publishAttempt) return;
      _closeCancelSheet();

      // No result: the caller already explained why (including a cancel).
      if (post == null) {
        _endBackgroundSend(_appIsResumed || _cancelRequested
            ? null
            : publishBackgroundStoppedNotice(context));
        Navigator.of(context).pop();
        return;
      }

      _endBackgroundSend(_appIsResumed
          ? null
          : publishBackgroundDoneNotice(context,
              isScheduled: widget.isScheduled));
      setState(() {
        _isPublishing = false;
        _post = post;
      });
      // A recovered response can describe a failed or unconfirmed old post.
      final status = post.status.toUpperCase();
      if (const {'QUEUED', 'PUBLISHING', 'PUBLISHED'}.contains(status)) {
        PostDeeHaptics.success(context);
        PostDeeSounds.success();
      } else if (const {'PARTIAL_PUBLISHED', 'FAILED'}.contains(status)) {
        // Some channel failed, so the member has to look.
        PostDeeHaptics.failure(context);
        PostDeeSounds.failure();
      }
    } catch (error) {
      if (!mounted || attempt != _publishAttempt) return;
      _closeCancelSheet();
      // A cancelled attempt never sent the post request, so a late error
      // from its unfinished work has nothing left to retry.
      if (_cancelRequested) {
        _endBackgroundSend(null);
        Navigator.of(context).pop();
        return;
      }
      _endBackgroundSend(
          _appIsResumed ? null : publishBackgroundFailedNotice(context));
      setState(() {
        _isPublishing = false;
        _publishError = error;
      });
      PostDeeHaptics.failure(context);
      PostDeeSounds.failure();
    }
  }

  Future<void> _confirmCancel() async {
    final cancellation = widget.cancellation;
    if (cancellation == null ||
        _cancelSheetOpen ||
        !_isPublishing ||
        _cancelState != _PublishCancelState.available) {
      return;
    }
    final colors = Theme.of(context).colorScheme;
    // A clip set keeps the parts PostDee already received; the rest stop.
    final isSet = widget.readSetResult != null;
    bool? confirmed;
    _cancelSheetOpen = true;
    try {
      confirmed = await showPostDeeStatusSheet(
        context,
        data: PostDeeStatusSheetData(
          icon: Icons.close_rounded,
          iconColor: colors.error,
          iconTint: colors.error.withValues(alpha: 0.12),
          title: localizePublishFlowMessage(
              context,
              isSet
                  ? 'ยกเลิกการส่งชุดคลิปนี้ไหม'
                  : 'ยกเลิกการส่งโพสต์นี้ไหม'),
          body: localizePublishFlowMessage(
              context,
              isSet
                  ? 'ตอนที่ PostDee รับแล้วจะโพสต์ตามเดิม ตอนที่เหลือจะหยุด '
                      'และยังอยู่ในชุดคลิปให้แก้แล้วส่งใหม่ได้'
                  : 'ระบบจะหยุดก่อนสร้างโพสต์ ร่างยังอยู่ในเครื่อง ส่งใหม่ได้ภายหลัง'),
          primaryLabel: localizePublishFlowMessage(context, 'ยกเลิกการส่ง'),
          secondaryLabel: localizePublishFlowMessage(context, 'ส่งโพสต์ต่อ'),
          destructive: true,
        ),
      );
    } finally {
      _cancelSheetOpen = false;
    }
    if (!mounted || confirmed != true || !_isPublishing) return;
    if (!cancellation._request()) {
      // The post request started while the confirmation was open.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(postDeeToast(
            const PublishFlowText(
                'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนเสร็จ'),
            icon: Icons.send_rounded,
            tone: PostDeeToastTone.info));
    }
  }

  String get _publishErrorMessage {
    final describe = widget.describeError;
    if (describe != null) return describe(context, _publishError!);
    return apiErrorMessage(_publishError!,
        languageCode: postDeeLanguageCode(context),
        fallbackMessage: localizePublishFlowMessage(context,
            'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'));
  }

  void _viewPost() {
    final post = _post;
    if (post == null) return;
    _openPost(post.id);
  }

  void _openPost(String postId) {
    if (!mounted) return;
    if (!_viewPostSession.isCurrent) {
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          const PublishFlowText(
              'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดรายการโพสต์อีกครั้ง'),
          icon: Icons.person_rounded,
          tone: PostDeeToastTone.info));
      return;
    }
    final onViewPost = widget.onViewPost;
    if (onViewPost != null) {
      onViewPost(postId);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PostDetailLoaderScreen(postId: postId)));
    }
  }

  void _openReminder(String postId) {
    final onOpenReminder = widget.onOpenReminder;
    if (!mounted || !_viewPostSession.isCurrent) {
      _openPost(postId); // Another account: the post list's own message.
    } else if (onOpenReminder != null) {
      onOpenReminder(postId);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) =>
              ReminderFinishScreen(postId: postId, waitForDue: true)));
    }
  }

  void _handleBlockedPop(bool didPop, Object? _) {
    if (didPop || !_isPublishing) return;
    final message = switch (_cancelState) {
      // Back asks the same question as the Cancel button.
      _PublishCancelState.available => null,
      _PublishCancelState.cancelling => 'กำลังยกเลิกการส่ง กรุณารอสักครู่',
      _PublishCancelState.committed =>
        'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนเสร็จ',
      _PublishCancelState.unavailable =>
        'ยังยกเลิกไม่ได้ระหว่างส่งข้อมูล กรุณารอจนจบขั้นตอน',
    };
    if (message == null) {
      unawaited(_confirmCancel());
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
          postDeeToast(PublishFlowText(message),
              icon: Icons.send_rounded, tone: PostDeeToastTone.info));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isPublishing,
      onPopInvokedWithResult: _handleBlockedPop,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: SafeArea(
            child: _PublishViewTransition(
              animate: _appIsResumed,
              child: _post != null
                  ? _PublishDoneView(
                      key: const ValueKey('publish-flow-done'),
                      platforms: widget.platforms,
                      isScheduled: widget.isScheduled,
                      post: _post!,
                      onViewPost: _viewPost,
                      animate: _appIsResumed,
                      separateSchedule: widget.separateSchedule,
                      separatePosts: widget.separateSchedule == null
                          ? const []
                          : widget.readSeparatePosts?.call() ?? const [],
                      onOpenPost: _openPost,
                      onOpenReminder: _openReminder,
                      note: widget.readDoneNote?.call(),
                      setResult: widget.readSetResult?.call(),
                      tiktokCaption: widget.tiktokCaption,
                      scheduledAt: widget.scheduledAt,
                    )
                  : _publishError != null
                      ? _PublishErrorView(
                          key: const ValueKey('publish-flow-error'),
                          note: widget.readErrorNote?.call(),
                          message: _publishErrorMessage,
                          onRetry: _publish,
                          onBack: () => Navigator.of(context).pop(),
                        )
                      : _PublishingView(
                          key: const ValueKey('publish-flow-posting'),
                          platforms: widget.platforms,
                          progress: _progress,
                          animate: _appIsResumed,
                          cancelState: _cancelState,
                          canLeaveApp: _backgroundSend != null,
                          onCancel: _confirmCancel,
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PublishViewTransition extends StatefulWidget {
  const _PublishViewTransition({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<_PublishViewTransition> createState() => _PublishViewTransitionState();
}

class _PublishViewTransitionState extends State<_PublishViewTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 260), value: 1);

  bool get _motionAllowed =>
      widget.animate &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  void _finishBlockedMotion() {
    if (!_motionAllowed) {
      _controller.stop();
      _controller.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _finishBlockedMotion();
  }

  @override
  void didUpdateWidget(covariant _PublishViewTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!Widget.canUpdate(oldWidget.child, widget.child) && _motionAllowed) {
      _controller.forward(from: 0);
    }
    _finishBlockedMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _controller, child: widget.child);
}

enum _PublishCancelState {
  /// The caller offered no way to stop this publish.
  unavailable,

  /// The post request has not started; Cancel is offered.
  available,

  /// The member cancelled; waiting for the work to reach a safe stop.
  cancelling,

  /// The post request started; the server may already have the post.
  committed,
}

class _PublishingView extends StatefulWidget {
  const _PublishingView({
    super.key,
    required this.platforms,
    required this.progress,
    required this.animate,
    this.cancelState = _PublishCancelState.unavailable,
    this.canLeaveApp = false,
    this.onCancel,
  });

  final List<SocialPlatform> platforms;
  final PublishFlowProgress progress;
  final bool animate;
  final _PublishCancelState cancelState;

  /// The send goes on in another app, so the notice says the member may
  /// leave instead of asking them to keep this page open.
  final bool canLeaveApp;
  final VoidCallback? onCancel;

  @override
  State<_PublishingView> createState() => _PublishingViewState();
}

class _PublishingViewState extends State<_PublishingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _activity = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  bool get _motionAllowed =>
      widget.animate &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  void _syncMotion() {
    if (_motionAllowed) {
      if (!_activity.isAnimating) _activity.repeat();
    } else {
      _activity.stop();
      _activity.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _PublishingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    _activity.dispose();
    super.dispose();
  }

  int get _currentStep => switch (widget.progress.stage) {
        PublishFlowStage.preparing ||
        PublishFlowStage.checkingAvailability ||
        PublishFlowStage.checkingPlan =>
          0,
        PublishFlowStage.uploadingVideo ||
        PublishFlowStage.retryingUpload ||
        PublishFlowStage.uploadingCover =>
          1,
        PublishFlowStage.creatingPost || PublishFlowStage.finalizing => 2,
      };

  Widget _emblem() => ExcludeSemantics(
        child: SizedBox.square(
          dimension: 90,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.border),
                ),
              ),
              Container(
                width: 64,
                height: 64,
                decoration:
                    BoxDecoration(color: AppTheme.mint, shape: BoxShape.circle),
                child: Icon(Icons.file_upload_outlined,
                    size: 30, color: AppTheme.accentCyanInk),
              ),
              Positioned.fill(
                child: RotationTransition(
                  key: const ValueKey('publish-flow-orbit'),
                  turns: _activity,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: AppTheme.accentCyanInk,
                          shape: BoxShape.circle),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _destinations() => LayoutBuilder(
        builder: (context, constraints) => Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final platform in widget.platforms)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.glass,
                    borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                          child:
                              SocialPlatformLogo(platform: platform, size: 16)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: PostDeeBalancedWrap(child: Text(platform.localizedLabel(postDeeLanguageCode(context)),
                            style: TextStyle(
                                fontSize: AppTheme.fontMicro,
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w500))),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _progressRail(int percent) => Semantics(
        label: localizePublishFlowMessage(context, _progressBasis),
        value: '$percent%',
        child: ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            child: Stack(
              children: [
                LinearProgressIndicator(
                  key: const ValueKey('publish-flow-progress'),
                  value: widget.progress.fraction,
                  minHeight: 10,
                  backgroundColor: AppTheme.mint,
                  color: AppTheme.accentCyanInk,
                ),
                if (_motionAllowed)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: widget.progress.fraction,
                        child: ClipRect(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final lightWidth = width * 0.36;
                              return AnimatedBuilder(
                                animation: _activity,
                                child: Container(
                                  key: const ValueKey('publish-flow-sheen'),
                                  width: lightWidth,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [
                                      Colors.white.withValues(alpha: 0),
                                      Colors.white.withValues(alpha: 0.4),
                                      Colors.white.withValues(alpha: 0),
                                    ]),
                                  ),
                                ),
                                builder: (context, child) =>
                                    Transform.translate(
                                  offset: Offset(
                                      -lightWidth +
                                          (width + lightWidth) *
                                              _activity.value,
                                      0),
                                  child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: child),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _steps() {
    const steps = [
      (id: 'prepare', label: 'เตรียมข้อมูล'),
      (id: 'upload', label: 'อัปโหลด'),
      (id: 'queue', label: 'สร้างโพสต์'),
    ];
    final current = _currentStep;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < steps.length; index++)
          Expanded(
            child: Semantics(
              key: ValueKey('publish-flow-step-${steps[index].id}'),
              label: localizePublishFlowMessage(context, steps[index].label),
              value: localizePublishFlowMessage(
                  context,
                  index < current
                      ? 'เสร็จแล้ว'
                      : index == current
                          ? 'กำลังทำ'
                          : 'รอขั้นตอน'),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  children: [
                    Container(
                      width: 25,
                      height: 25,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index == current
                            ? AppTheme.accentCyanInk
                            : AppTheme.mint,
                      ),
                      child: index < current
                          ? PostDeeSpringPop(
                              animate: widget.animate,
                              child: Icon(Icons.check_rounded,
                                  size: 14, color: AppTheme.accentCyanInk),
                            )
                          : Icon(
                              index == current
                                  ? Icons.more_horiz_rounded
                                  : Icons.circle_outlined,
                              size: 14,
                              color: index == current
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : AppTheme.accentCyanInk,
                            ),
                    ),
                    const SizedBox(height: 7),
                    PublishFlowText(steps[index].label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: AppTheme.fontMicro,
                            color: index == current
                                ? AppTheme.textPrimary
                                : AppTheme.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final percent = (widget.progress.fraction * 100).round();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _emblem(),
            const SizedBox(height: 22),
            PublishFlowText(
              widget.progress.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontHeading,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            if (widget.progress.partLabel case final part?) ...[
              const SizedBox(height: 6),
              PostDeeBalancedWrap(child: Text(
                part,
                key: const ValueKey('publish-flow-part'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentCyanInk,
                ),
              )),
            ],
            if (widget.progress.detail case final detail?) ...[
              const SizedBox(height: 6),
              PostDeeBalancedWrap(child: Text(
                localizePublishSubmissionMessage(context, detail),
                key: const ValueKey('publish-flow-stage-detail'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              )),
            ],
            const SizedBox(height: 6),
            PublishFlowText(
              'กำลังดำเนินการสำหรับ ${widget.platforms.length} ช่องทาง',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppTheme.fontLabel, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 16),
            _destinations(),
            const SizedBox(height: 26),
            _progressRail(percent),
            const SizedBox(height: 10),
            PublishFlowText(
              '$percent%',
              key: const ValueKey('publish-flow-progress-label'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 24),
            _steps(),
            const SizedBox(height: 22),
            PublishFlowText(
              _foregroundNotice,
              key: const ValueKey('publish-flow-foreground-notice'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppTheme.fontCaption, height: 1.5, color: AppTheme.textSecondary),
            ),
            if (widget.cancelState == _PublishCancelState.available ||
                widget.cancelState == _PublishCancelState.cancelling) ...[
              const SizedBox(height: 20),
              _cancelButton(),
            ],
          ],
        ),
      ),
    );
  }

  /// What the percent follows right now: the steps, or the upload's bytes.
  String get _progressBasis => widget.progress.followsBytes
      ? publishProgressByBytes
      : publishProgressBySteps;

  String get _foregroundNotice => switch (widget.cancelState) {
        _PublishCancelState.unavailable => widget.canLeaveApp
            ? publishLeaveAppNotice
            : 'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้',
        _PublishCancelState.available => widget.canLeaveApp
            ? publishLeaveAppCancellableNotice
            : publishKeepOpenCancellableNotice,
        _PublishCancelState.cancelling =>
          'กำลังหยุดการส่ง ร่างยังอยู่ในเครื่อง',
        _PublishCancelState.committed => widget.canLeaveApp
            ? publishLeaveAppCommittedNotice
            : 'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ เปิดหน้านี้ไว้จนเสร็จ',
      };

  Widget _cancelButton() {
    final cancelling = widget.cancelState == _PublishCancelState.cancelling;
    return SizedBox(
      width: double.infinity,
      child: PostDeePressFeedback(
        child: OutlinedButton(
          key: const ValueKey('publish-flow-cancel'),
          onPressed: cancelling ? null : widget.onCancel,
          child: cancelling
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppTheme.textMuted),
                    ),
                    const SizedBox(width: 10),
                    const Flexible(child: PublishFlowText('กำลังยกเลิก…')),
                  ],
                )
              : const PublishFlowText('ยกเลิกการส่ง'),
        ),
      ),
    );
  }
}

class _PublishErrorView extends StatelessWidget {
  const _PublishErrorView({
    super.key,
    this.note,
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String? note;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppTheme.statusProblemBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: AppTheme.danger,
              ),
            ),
            const SizedBox(height: 18),
            PublishFlowText(
              'ส่งโพสต์ไม่สำเร็จ',
              textAlign: TextAlign.center,
              style: AppTheme.screenTitle,
            ),
            const SizedBox(height: 8),
            if (note case final note? when note.trim().isNotEmpty) ...[
              PublishFlowText(
                note,
                key: const ValueKey('publish-flow-error-note'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
            ],
            PublishFlowText(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                height: 1.5,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('publish-flow-retry'),
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.actionBackground,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                ),
                child: const PublishFlowText('ลองใหม่'),
              )),
            ),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(
                  minWidth: double.infinity, minHeight: 48),
              child: TextButton(
                key: const ValueKey('publish-flow-back-after-error'),
                onPressed: onBack,
                child: const PublishFlowText('กลับไปตรวจสอบ'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PublishDoneView extends StatelessWidget {
  const _PublishDoneView({
    super.key,
    required this.platforms,
    required this.isScheduled,
    required this.post,
    required this.onViewPost,
    required this.animate,
    this.separateSchedule,
    this.separatePosts = const [],
    required this.onOpenPost,
    required this.onOpenReminder,
    this.note,
    this.setResult,
    this.tiktokCaption,
    this.scheduledAt,
  });

  final List<SocialPlatform> platforms;
  final bool isScheduled;
  final QueuedPostResult post;
  final String? tiktokCaption;

  /// When the scheduled post goes out; see [PublishFlowScreen.scheduledAt].
  final DateTime? scheduledAt;

  /// A clip set's own title, body and part rows; null for one post.
  final PublishFlowSetResult? setResult;

  /// App-owned Thai copy for a notice under the result; blank shows none.
  final String? note;
  final VoidCallback onViewPost;
  final bool animate;
  final Map<SocialPlatform, DateTime?>? separateSchedule;
  final List<QueuedPostResult> separatePosts;
  final ValueChanged<String> onOpenPost;
  final ValueChanged<String> onOpenReminder;

  /// Every post this screen reports: the one post, or each separate
  /// per-channel post once.
  List<QueuedPostResult> get _allPosts {
    final set = setResult;
    if (separateSchedule == null && set == null) return [post];
    final seen = <String>{};
    return [
      for (final candidate in [...separatePosts, ...?set?.posts, post])
        if (seen.add(candidate.id)) candidate,
    ];
  }

  List<PostPlatformResult> get _allResults =>
      [for (final candidate in _allPosts) ...candidate.platformResults];

  /// Every post goes only to reminder channels and still waits: PostDee
  /// reminds the member instead of posting (publish_flow_reminder_result.dart).
  bool get _reminderOnly =>
      setResult == null && publishResultIsReminderOnly(_allPosts);

  bool get _failed => post.status.toUpperCase() == 'FAILED';

  String? get _deliveryLabel =>
      aggregatePostDeliveryOutcomeLabel(post.platformResults);

  bool get _hasUnconfirmedOutcome =>
      hasUnconfirmedDeliveryOutcome(post.platformResults);

  bool get _hasPartialResults {
    final statuses = post.platformResults
        .map((result) => result.status.trim().toUpperCase())
        .toSet();
    return post.status.toUpperCase() == 'PARTIAL_PUBLISHED' ||
        (statuses.contains('PUBLISHED') && statuses.contains('FAILED'));
  }

  String get _title =>
      _deliveryLabel ??
      switch (post.status.toUpperCase()) {
        'PUBLISHING' => 'กำลังส่ง',
        'PUBLISHED' => 'ส่งสำเร็จ',
        'PARTIAL_PUBLISHED' => 'ส่งสำเร็จบางช่องทาง',
        'FAILED' => 'ส่งไม่สำเร็จ',
        _ => isScheduled ? 'ตั้งเวลาโพสต์แล้ว' : 'PostDee รับโพสต์แล้ว',
      };

  String get _body {
    final platformCount = platforms.length;
    final deliveryLabel = _deliveryLabel;
    final isAllProviderDrafts = post.platformResults.isNotEmpty &&
        post.platformResults.every(
          (result) => isProviderDraftOutcome(result.deliveryOutcome),
        );
    final message = _hasPartialResults
        ? 'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ'
        : _hasUnconfirmedOutcome
            ? '$platformCount ช่องทางตอบกลับแล้ว แต่ยังบอกไม่ได้ว่าโพสต์ขึ้นแบบไหน ดูรายละเอียดโพสต์'
            : deliveryLabel != null
                ? isAllProviderDrafts
                    ? 'ส่งเป็นร่างในแอปของ $platformCount ช่องทางแล้ว ใช้เครดิตโพสต์แล้ว'
                    // The title already names the delivery (owner decision
                    // 2026-12-01: say it once), so the body adds the count.
                    : 'ส่งครบ $platformCount ช่องทาง'
                : switch (post.status.toUpperCase()) {
                    'PUBLISHING' =>
                      'ระบบกำลังส่ง $platformCount ช่องทาง กรุณาตรวจผลอีกครั้งในหน้ารายการโพสต์',
                    'PUBLISHED' => 'ส่งครบ $platformCount ช่องทาง',
                    'PARTIAL_PUBLISHED' =>
                      'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ',
                    'FAILED' =>
                      'รายการนี้ส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้',
                    _ => isScheduled
                        ? 'PostDee รับโพสต์ตั้งเวลาสำหรับ $platformCount ช่องทางแล้ว'
                        : 'PostDee รับโพสต์สำหรับ $platformCount ช่องทางแล้ว กำลังส่ง',
                  };
    return post.idempotentReplay ? '$publishReplayPrefix$message' : message;
  }

  /// The done view's title, for one post and for a clip set alike.
  TextStyle get _titleStyle => AppTheme.screenTitle;

  /// Only some channels went out: the result gets the warning look instead
  /// of the success check (launch audit C11).
  bool get _someChannelsMissed => setResult == null && _hasPartialResults;

  /// "จะโพสต์ 12 พ.ย. 2026 · 17:44" in the seller's local time, for one
  /// scheduled post that is still waiting to go out.
  String? _scheduledLine(BuildContext context) {
    final at = scheduledAt;
    // Same rule as the title: only while no channel has a result yet.
    const sentStatuses = {
      'PUBLISHING',
      'PUBLISHED',
      'PARTIAL_PUBLISHED',
      'FAILED',
    };
    if (at == null ||
        !isScheduled ||
        setResult != null ||
        separateSchedule != null ||
        _deliveryLabel != null ||
        sentStatuses.contains(post.status.toUpperCase())) {
      return null;
    }
    final when = postDeeDateTime(at.toLocal(),
        languageCode: postDeeLanguageCode(context));
    return publishFlowText(context, 'จะโพสต์ $when', 'Will post on $when');
  }

  String? _outcomeFor(SocialPlatform platform) {
    for (final result in post.platformResults) {
      if (result.platform == platform.apiValue) {
        return postDeliveryOutcomeLabel(result.deliveryOutcome);
      }
    }
    return null;
  }

  String _platformLabel(BuildContext context, SocialPlatform platform) {
    final outcome = _outcomeFor(platform);
    final label = platform.localizedLabel(postDeeLanguageCode(context));
    return outcome == null ? label : '$label · $outcome';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_someChannelsMissed && !_failed)
              Container(
                key: const ValueKey('publish-flow-partial-mark'),
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppTheme.statusWaitingBackground,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 54,
                  color: AppTheme.warning,
                ),
              )
            else if (_failed || _hasUnconfirmedOutcome)
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: _failed
                      ? Theme.of(context).colorScheme.errorContainer
                      : const Color(0xFFEEF2EF),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _failed
                      ? Icons.error_outline_rounded
                      : Icons.help_outline_rounded,
                  size: 54,
                  color: _failed
                      ? Theme.of(context).colorScheme.onErrorContainer
                      : AppTheme.textMuted,
                ),
              )
            else
              // Only says the server took the post; the title and body
              // below say whether it is live.
              PostDeeSuccessMark(
                key: const ValueKey('publish-flow-success-mark'),
                checkKey: const ValueKey('publish-flow-success-check'),
                animate: animate,
              ),
            const SizedBox(height: 16),
            if (setResult case final set?) ...[
              // A set's texts arrive in the interface language already.
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(set.title),
                key: const ValueKey('publish-flow-set-title'),
                textAlign: TextAlign.center,
                style: _titleStyle,
              )),
              const SizedBox(height: 8),
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(set.body),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  height: 1.5,
                  color: AppTheme.textMuted,
                ),
              )),
            ] else if (_reminderOnly)
              PublishReminderHeadline(
                scheduled: isScheduled,
                channels: platforms.length,
                scheduledAt: separateSchedule == null ? scheduledAt : null,
                titleStyle: _titleStyle,
              )
            else ...[
              PublishFlowText(
                _title,
                textAlign: TextAlign.center,
                style: _titleStyle,
              ),
              const SizedBox(height: 8),
              PublishFlowText(
                _body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  height: 1.5,
                  color: AppTheme.textMuted,
                ),
              ),
              if (_scheduledLine(context) case final line?) ...[
                const SizedBox(height: 4),
                PostDeeBalancedWrap(child: Text(
                  line,
                  key: const ValueKey('publish-flow-scheduled-at'),
                  textAlign: TextAlign.center,
                  style: AppTheme.bodyStrong,
                )),
              ],
              PublishReminderMixedNote(posts: _allPosts),
            ],
            const SizedBox(height: 16),
            if (note case final note? when note.trim().isNotEmpty) ...[
              PostDeeNotice(
                key: const ValueKey('publish-flow-done-note'),
                icon: Icons.palette_outlined,
                color: AppTheme.warning,
                message: keepWordsTogether(
                    localizePublishFlowMessage(context, note)),
              ),
              const SizedBox(height: 16),
            ],
            if (setResult case final set?)
              PublishFlowSetDoneRows(parts: set.parts, onOpenPost: onOpenPost)
            else if (separateSchedule case final schedule?)
              _SeparateDoneRows(
                platforms: platforms,
                schedule: schedule,
                posts: [...separatePosts, post],
                onOpenPost: onOpenPost,
              )
            else
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final platform in platforms)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.glass,
                          borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SocialPlatformLogo(platform: platform, size: 18),
                            const SizedBox(width: 6),
                            Flexible(
                              child: PublishFlowText(
                                _platformLabel(context, platform),
                                style: TextStyle(
                                  fontSize: AppTheme.fontCaption,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (hasConfirmedTikTokDraft(_allResults)) ...[
              const SizedBox(height: 18),
              TikTokDraftNextStepCard(
                  key: const ValueKey('tiktok-draft-next-step'),
                  languageCode: postDeeLanguageCode(context),
                  // A clip set's parts have their own captions; each part's
                  // post page offers its own.
                  caption: setResult == null ? tiktokCaption : null),
            ],
            const SizedBox(height: 30),
            // A reminder post sent now can be posted straight away.
            if (_reminderOnly && !isScheduled && separateSchedule == null)
              PublishReminderNowActions(
                onPostNow: () => onOpenReminder(post.id),
                onFinish: () =>
                    Navigator.of(context).pop(PublishFlowAction.finish),
              )
            else ...[
            if (separateSchedule == null && setResult == null) ...[
              SizedBox(
                width: double.infinity,
                child: PostDeePressFeedback(child: OutlinedButton(
                  key: const ValueKey('publish-flow-view-post'),
                  onPressed: onViewPost,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const PublishFlowText('ดูโพสต์นี้'),
                )),
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              height: 54,
              child: PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('publish-flow-finish'),
                onPressed: () =>
                    Navigator.of(context).pop(PublishFlowAction.finish),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.actionBackground,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                  textStyle: AppTheme.uiFont(
                    fontSize: AppTheme.fontHeading,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const PublishFlowText('เสร็จสิ้น'),
              )),
            ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One row per channel with its own time, for channels sent as separate
/// posts. A row opens its channel's post once the server accepted it.
class _SeparateDoneRows extends StatelessWidget {
  const _SeparateDoneRows({
    required this.platforms,
    required this.schedule,
    required this.posts,
    required this.onOpenPost,
  });

  final List<SocialPlatform> platforms;
  final Map<SocialPlatform, DateTime?> schedule;
  final List<QueuedPostResult> posts;
  final ValueChanged<String> onOpenPost;

  QueuedPostResult? _postFor(SocialPlatform platform) {
    for (final candidate in posts) {
      if (candidate.platforms.contains(platform.apiValue)) return candidate;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = postDeeLanguageCode(context);
    return PostDeeCard(
      key: const ValueKey('publish-flow-separate-rows'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < platforms.length; index++) ...[
            if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
            _row(context, platforms[index], languageCode),
          ],
        ],
      ),
    );
  }

  Widget _row(
      BuildContext context, SocialPlatform platform, String languageCode) {
    final post = _postFor(platform);
    final scheduledAt = schedule[platform];
    final time = scheduledAt == null
        ? localizePublishFlowMessage(context, 'โพสต์เลย')
        : postDeeDateTime(scheduledAt, languageCode: languageCode);
    String? outcome;
    for (final result
        in post?.platformResults ?? const <PostPlatformResult>[]) {
      if (result.platform == platform.apiValue) {
        outcome = postDeliveryOutcomeLabel(result.deliveryOutcome,
            languageCode: languageCode);
      }
    }
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
        child: Row(
          children: [
            ExcludeSemantics(
                child: SocialPlatformLogo(platform: platform, size: 24)),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    platform.localizedLabel(postDeeLanguageCode(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.labelText.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  PostDeeBalancedWrap(child: Text(
                    outcome == null ? time : '$time · $outcome',
                    key: ValueKey(
                        'publish-flow-separate-row-${platform.apiValue}-time'),
                    style: AppTheme.captionText
                        .copyWith(color: AppTheme.textSecondary),
                  )),
                ],
              ),
            ),
            if (post != null) ...[
              const SizedBox(width: AppTheme.spaceSm),
              Icon(Icons.chevron_right, size: 20, color: AppTheme.textMuted),
            ],
          ],
        ),
      ),
    );
    final key = ValueKey('publish-flow-separate-row-${platform.apiValue}');
    if (post == null) {
      return KeyedSubtree(key: key, child: MergeSemantics(child: content));
    }
    return Semantics(
      key: key,
      button: true,
      hint: localizePublishFlowMessage(context, 'ดูโพสต์นี้'),
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: () => onOpenPost(post.id),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: content,
        ),
      ),
    );
  }
}
