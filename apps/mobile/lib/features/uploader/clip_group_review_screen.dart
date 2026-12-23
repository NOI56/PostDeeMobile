import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:flutter/scheduler.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/calendar_days.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_time_picker.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../posts/posts_screen.dart';
import '../reminders/reminder_status.dart' show postCreditsCharged;
import 'clip_group_draft.dart';
import 'clip_group_caption_chrome.dart';
import 'clip_group_display_order.dart';
import 'clip_group_localizations.dart';
import 'clip_group_retime.dart';
import 'clip_group_review_parts.dart';
import 'clip_group_send_art.dart';
import 'clip_group_submission.dart';
import 'clip_split_localizations.dart';
import 'platform_publish_preflight.dart';
import 'platform_publish_settings.dart';
import 'post_video_preview_screen.dart';
import 'publish_draft.dart';
import 'publish_background_send.dart';
import 'publish_post_preview.dart';
import 'publish_review_screen.dart';
import 'publish_schedule_panel.dart';
import 'review_localizations.dart';
import 'video_picker_service.dart';

export 'clip_group_retime.dart' show ClipGroupPartSendCheck;

part 'clip_group_review_retime.dart';

enum ClipGroupEditSection { caption, cover, channels }

typedef ClipGroupSharedCaptionEditorBuilder = Widget Function(
    BuildContext context,
    TextEditingController sharedCaption,
    ValueChanged<bool> onBusyChanged,
    bool enabled,
    VoidCallback onContextChanged);

typedef ClipGroupDatePicker = Future<DateTime?> Function(
    BuildContext context, DateTime initial, DateTime first, DateTime last);
typedef ClipGroupTimePicker = Future<TimeOfDay?> Function(
    BuildContext context, TimeOfDay initial, DateTime? date);

/// Lets the normal uploader own the toolbar and sticky actions while the
/// review keeps its existing per-clip scheduling and submission safeguards.
class ClipGroupReviewController extends ChangeNotifier {
  _ClipGroupReviewScreenState? _state;
  bool _disposed = false;
  bool get busy => _state?._actionBusy == true || _state?._navigating == true;
  bool get isComplete => _state?._group.isComplete == true;
  bool get hasUnsavedChanges => _state?._dirty == true;
  int get freshUnits => _state?._freshUnits ?? 0;

  /// The confirm button's words, like a single post's: how many parts are
  /// sent or scheduled. Null before the review is shown.
  String? get confirmLabel => _state?._confirmLabel;
  bool get canSubmit =>
      _state != null &&
      !busy &&
      !_state!._checking &&
      _state!._pending.isNotEmpty &&
      _state!._confirmationError() == null;
  Future<bool> save() async => _state == null ? false : _state!._save();
  Future<void> submit() async {
    if (canSubmit) await _state!._submit();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _state = null;
    super.dispose();
  }
}

/// Reviews prepared local files together. Persistence, existing per-clip consent
/// and the actual posting pipeline remain caller-owned.
class ClipGroupReviewScreen extends StatefulWidget {
  const ClipGroupReviewScreen({
    super.key,
    required this.initialGroup,
    required this.draftsById,
    required this.ownerSession,
    required this.onSaveGroup,
    required this.onSaveCaption,
    required this.onEditClip,
    required this.onReloadGroup,
    required this.onSubmit,
    required this.loadSubscription,
    required this.loadPostQuota,
    this.now = DateTime.now,
    this.pickDate,
    this.pickTime,
    this.previewClip,
    this.connectionDisplayNames = const {},
    this.tiktokDraftCaptionIncluded = true,
    this.reminderPlatforms = const {},
    this.automaticFirstCommentPlatforms = const {},
    this.sharedCaptionEditorBuilder,
    this.initialStage = 0,
    this.onOpenPost,
    this.onEditPlatforms,
    this.embeddedInWizard = false,
    this.controller,
    this.showsSendProgress = true,
    this.onOpenPlans,
    this.onCheckPartNotSent,
  });
  final ClipGroupDraft initialGroup;
  final Map<String, PublishDraft> draftsById;
  final AuthSessionBinding ownerSession;
  final Future<ClipGroupDraft> Function(ClipGroupDraft) onSaveGroup;
  final Future<PublishDraft> Function(PublishDraft, String) onSaveCaption;
  final Future<PublishDraft?> Function(PublishDraft, ClipGroupEditSection)
      onEditClip;
  final Future<ClipGroupDraft> Function() onReloadGroup;
  final Future<ClipGroupSubmissionResult> Function(
      ClipGroupDraft, void Function(ClipGroupSubmissionProgress)) onSubmit;
  final Future<SubscriptionStatusResult> Function() loadSubscription;
  final Future<SubscriptionStatusResult> Function() loadPostQuota;
  final DateTime Function() now;
  final ClipGroupDatePicker? pickDate;
  final ClipGroupTimePicker? pickTime;
  final Future<void> Function(PublishDraft)? previewClip;
  final Map<SocialPlatform, String> connectionDisplayNames;

  /// See [PublishReviewSummary.tiktokDraftCaptionIncluded].
  final bool tiktokDraftCaptionIncluded;

  /// See [PublishReviewChannelList.reminderPlatforms].
  final Set<SocialPlatform> reminderPlatforms;

  /// See [PublishReviewChannelList.automaticFirstCommentPlatforms].
  final Set<SocialPlatform> automaticFirstCommentPlatforms;
  final ClipGroupSharedCaptionEditorBuilder? sharedCaptionEditorBuilder;
  final int initialStage;
  final ValueChanged<String>? onOpenPost;
  final VoidCallback? onEditPlatforms;
  final bool embeddedInWizard;
  final ClipGroupReviewController? controller;

  /// False when [onSubmit] shows the send on its own screen (the app's send
  /// page, owner decision 2026-12-02): this review then never turns into a
  /// progress or results view and stays as it was, with only a notice when
  /// some parts were not received.
  final bool showsSendProgress;

  /// Opens the plans page. When given, "scheduling needs a plan" and "not
  /// enough post credits for the remaining clips" get a "ดูแพ็กเกจ" button
  /// (launch audit B9, B10); without it they stay plain text.
  final Future<void> Function()? onOpenPlans;

  /// Asks PostDee whether a part whose upload was kept but whose time passed
  /// was ever sent (2026-12-15). Only [ClipGroupPartSendCheck.notSent] opens
  /// that part's date and time; a throw opens nothing. Null: no offer.
  final Future<ClipGroupPartSendCheck> Function(ClipGroupItem)?
      onCheckPartNotSent;
  @override
  State<ClipGroupReviewScreen> createState() => _ClipGroupReviewScreenState();
}

class _ClipGroupReviewScreenState extends State<ClipGroupReviewScreen> {
  late ClipGroupDraft _group;
  late final Map<String, PublishDraft> _drafts;
  late final TextEditingController _sharedCaption;
  final _scroll = ScrollController();
  final _partsExpansion = ExpansibleController();
  final _dates = <String, DateTime>{};
  final _times = <String, TimeOfDay>{};
  SubscriptionStatusResult? _subscription;
  SubscriptionStatusResult? _quota;
  int _stage = 0;
  bool _busy = false;
  bool _sharedCaptionBusy = false;
  bool _captionRefreshScheduled = false;
  int _sharedBusyReport = 0;
  bool _navigating = false;
  bool _dirty = false;
  bool _checking = false;
  bool _quotaFailed = false;
  bool _result = false;
  bool _ownerChanged = false;
  bool _showingParts = false;
  String? _error;
  String? _message;
  ClipGroupSubmissionProgress? _progress;

  /// Clips the running send reported as accepted; [_group] only learns them
  /// when the send returns.
  final _acceptedThisRun = <String>{};

  /// The whole set became accepted through a send that finished while this
  /// screen was open, so its result rows land with the success mark.
  bool _justCompleted = false;

  /// Result rows whose success mark already played, so a row rebuilt after
  /// scrolling away shows the settled mark.
  final _successMarksPlayed = <String>{};
  bool _controllerNotificationPending = false;

  /// Rebuilds an open part sheet, which lives in its own route, whenever this
  /// state changes.
  final _sheetRefresh = ValueNotifier<int>(0);
  String? _openPartId;
  bool _settingSetTime = false;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheetRefresh.value++;
    if (_controllerNotificationPending) return;
    _controllerNotificationPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controllerNotificationPending = false;
      if (mounted) widget.controller?._changed();
    });
  }

  String _text(String th, String en) => clipGroupText(context, th, en);

  // The two notices a plan fixes; with [ClipGroupReviewScreen.onOpenPlans]
  // each gets a "ดูแพ็กเกจ" button (launch audit B9, B10).
  String get _scheduleNeedsPlanText => _text(
      'แพ็กเกจนี้ยังตั้งเวลาไม่ได้ เลือกส่งทันทีหรือดูแพ็กเกจ',
      'Scheduling is not available on this plan. Send now or see plans.');
  String get _creditsShortText => _text('เครดิตโพสต์ไม่พอสำหรับคลิปที่เหลือ',
      'Not enough post credits for the remaining clips.');

  bool _offersPlans(String message) =>
      widget.onOpenPlans != null &&
      (message == _scheduleNeedsPlanText || message == _creditsShortText);

  Widget _plansButton() => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('clip-group-see-plans'),
          onPressed: _actionBusy || _navigating ? null : _openPlans,
          child: PostDeeBalancedWrap(child: Text(_text('ดูแพ็กเกจ', 'See plans'))),
        ),
      );

  /// Opens the plans, then reads the credits again; a schedule notice goes
  /// once the plan can schedule.
  Future<void> _openPlans() async {
    final open = widget.onOpenPlans;
    if (open == null || !_owned) return;
    await open();
    if (!mounted || !_owned) return;
    await _loadQuota();
    if (mounted && _quota?.canSchedule == true &&
        _error == _scheduleNeedsPlanText) {
      setState(() => _error = null);
    }
  }

  bool get _actionBusy => _busy || _sharedCaptionBusy;

  /// The parts as the review lists them: whole clips first, then each
  /// channel's parts together (clip_group_display_order.dart). Sending
  /// keeps the set's own order.
  List<ClipGroupItem> get _listedItems {
    if (!identical(_listedFor, _group)) {
      _listedFor = _group;
      _listed = clipGroupDisplayOrder(_group, _group.items);
    }
    return _listed;
  }

  ClipGroupDraft? _listedFor;
  List<ClipGroupItem> _listed = const [];

  /// [ClipGroupDraft.activeItems] in [_listedItems] order.
  List<ClipGroupItem> get _listedActiveItems => [
        for (final item in _listedItems)
          if (_group.platformsFor(item).isNotEmpty) item
      ];
  List<ClipGroupItem> get _pending =>
      _group.activeItems.where((item) => !item.isAccepted).toList();
  bool get _owned =>
      widget.ownerSession.isCurrent &&
      !_ownerChanged &&
      widget.ownerSession.userId == _group.ownerUserId;
  bool _hasReceipt(ClipGroupItem item) =>
      !item.isAccepted && _drafts[item.draftId]?.uploadedMedia != null;
  bool get _hasUnresolved => _pending.any(_hasReceipt);
  bool _editable(ClipGroupItem item) =>
      _owned &&
      !_actionBusy &&
      !_navigating &&
      !item.isAccepted &&
      _drafts[item.draftId] != null &&
      !_hasReceipt(item);

  /// Parts whose kept upload PostDee said it never posted (2026-12-15,
  /// clip_group_review_retime.dart). Only their date and time open, and only
  /// while their saved time has passed, so saving a new time closes them.
  final _retimeUnlocked = <String>{};

  /// Parts PostDee said it already has; "Send the rest" keeps them.
  final _retimeReceived = <String>{};

  /// Post credits the parts PostDee does not have yet use on this plan.
  int get _freshUnits => postCreditsCharged(_quota?.plan, [
        for (final item in _pending)
          if (!_hasReceipt(item)) ..._group.effectivePlatformApiValues(item),
      ]);
  int get _captionCount => _group.items
      .where((item) =>
          item.isAccepted ||
          _platforms(item).every((platform) =>
              _drafts[item.draftId]
                  ?.platformSettings
                  .effectiveCaption(platform, _caption(item))
                  .trim()
                  .isNotEmpty ==
              true))
      .length;
  bool get _missing => _pending.any((item) => _drafts[item.draftId] == null);

  String get _confirmLabel => _hasUnresolved
      ? _text('ส่งส่วนที่เหลือ', 'Send the rest')
      : _group.deliveryMode == ClipGroupDeliveryMode.scheduled
          ? _text('ยืนยันตั้งเวลา ${_pending.length} ตอน',
              'Confirm and schedule ${_pending.length} parts')
          : _text('ยืนยันส่ง ${_pending.length} ตอน',
              'Confirm and send ${_pending.length} parts');

  String? get _earlyReadinessNotice {
    if (_freshUnits == 0 || _result) return null;
    final quota = _quota;
    if (_quotaFailed) {
      return _text(
          'ยังตรวจเครดิตโพสต์ไม่ได้ เก็บร่างและตรวจคลิปต่อได้ จะตรวจอีกครั้งก่อนส่ง',
          'Your post credits could not be checked yet. You can prepare and save drafts; the credits are checked again before sending.');
    }
    if (quota == null) return null;
    if (quota.requiresPhoneVerification) {
      return _text(
          'ยืนยันเบอร์โทรก่อนส่งจริง เก็บร่างและตรวจคลิปต่อได้โดยยังไม่ใช้เครดิตโพสต์',
          'Verify your phone before sending. You can prepare and save drafts without using post credits.');
    }
    if (_welcomeStop(quota) case final stop?) return stop;
    if (!_hasEnough(quota)) {
      return _text(
          'เครดิตโพสต์ยังไม่พอ ยังเก็บร่างและตรวจคลิปต่อได้ฟรี',
          'Not enough post credits yet. You can still prepare and save drafts for free.');
    }
    if (!quota.canSchedule) {
      return _text(
          'แพ็กเกจนี้ยังตั้งเวลาไม่ได้ เลือกส่งทันทีหรือเก็บร่างไว้ก่อนได้',
          'Scheduling is not available on this plan. You can send now or save drafts.');
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _group = widget.initialGroup;
    widget.controller?._state = this;
    _stage = widget.initialStage.clamp(0, 2);
    _result = _group.isComplete;
    _drafts = Map.of(widget.draftsById);
    _sharedCaption = TextEditingController(text: _group.sharedCaption);
    _sharedCaption.addListener(_sharedCaptionChanged);
    _ownerChanged = !widget.ownerSession.isCurrent;
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    _syncDates();
    unawaited(_loadQuota());
    if (widget.embeddedInWizard &&
        _group.deliveryMode == ClipGroupDeliveryMode.scheduled) {
      unawaited(_loadSchedulePolicy());
    }
  }

  void _sharedCaptionChanged() {
    _dirty = true;
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_captionRefreshScheduled) return;
      _captionRefreshScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _captionRefreshScheduled = false;
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _sharedBusyChanged(bool value) {
    final report = ++_sharedBusyReport;
    if (_sharedCaptionBusy == value) return;
    void apply() {
      if (mounted &&
          report == _sharedBusyReport &&
          _sharedCaptionBusy != value) {
        setState(() => _sharedCaptionBusy = value);
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  void _sharedContextChanged() {
    if (_owned) _dirty = true;
  }

  void _syncDates() {
    for (final item in _group.items) {
      final at = item.scheduledAt?.toLocal();
      if (at != null) {
        _dates[item.draftId] = DateTime(at.year, at.month, at.day);
        _times[item.draftId] = TimeOfDay(hour: at.hour, minute: at.minute);
      }
    }
  }

  void _sessionChanged() {
    if (!mounted || widget.ownerSession.isCurrent) return;
    setState(() => _ownerChanged = true);
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    _sharedCaption.dispose();
    _scroll.dispose();
    _partsExpansion.dispose();
    _sheetRefresh.dispose();
    super.dispose();
  }

  Future<void> _loadQuota() async {
    if (!_owned || _checking) return;
    setState(() {
      _checking = true;
      _quotaFailed = false;
    });
    try {
      final value = await widget.loadPostQuota();
      if (!mounted || !_owned) return;
      final available = _available(value);
      if (value.userId != _group.ownerUserId ||
          (!value.unlimitedPosts && available == null)) {
        throw const FormatException('Quota unavailable');
      }
      setState(() => _quota = value);
    } catch (_) {
      if (mounted && _owned) {
        setState(() {
          _quota = null;
          _quotaFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// Why Basic's one-time welcome credits cannot pay (used up, expired, or
  /// the number already had them), in the interface language; null while
  /// they can, for paid plans and for older servers.
  String? _welcomeStop(SubscriptionStatusResult value) {
    final stop = freeWelcomePostBlockedMessage(value);
    return stop == null
        ? null
        : localizeApiErrorMessage(stop, postDeeLanguageCode(context));
  }

  /// Business has no monthly post limit: never short of post units.
  bool _hasEnough(SubscriptionStatusResult value) =>
      value.unlimitedPosts || (_available(value) ?? 0) >= _freshUnits;

  int? _available(SubscriptionStatusResult value) {
    final direct = value.availablePostUnits;
    if (direct != null) return direct >= 0 ? direct : null;
    final left = value.remainingPostsThisMonth;
    if (left == null || left < 0 || value.addonPostUnits < 0) return null;
    return left + (value.isPaid ? value.addonPostUnits : 0);
  }

  ClipGroupDraft _proposal() => _withUsableRetimes(_group.copyWith(
        sharedCaption: _sharedCaption.text,
        updatedAt: widget.now().toUtc().isBefore(_group.createdAt)
            ? _group.createdAt
            : widget.now().toUtc(),
      ));
  void _checkReturnedGroup(ClipGroupDraft group) {
    if (!_owned ||
        group.id != _group.id ||
        group.ownerUserId != _group.ownerUserId) {
      throw const AuthSessionChangedException();
    }
  }

  void _syncDrafts() {
    _drafts
      ..clear()
      ..addAll(Map.fromEntries(widget.draftsById.entries
          .where((entry) => entry.value.ownerUserId == _group.ownerUserId)));
  }

  Future<void> _refreshAfterFailure() async {
    if (!mounted || !_owned) return;
    try {
      final current = await widget.onReloadGroup();
      if (!mounted || !_owned) return;
      _checkReturnedGroup(current);
      setState(() {
        _group = current;
        _syncDrafts();
        _pruneRetime();
      });
    } catch (_) {
      // Keep the local input if the saved state cannot be read yet.
    }
  }

  Future<bool> _save({bool feedback = false}) async {
    if (!_owned || _actionBusy) return false;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final saved = await widget.onSaveGroup(_proposal());
      if (!mounted || !_owned) return false;
      _checkReturnedGroup(saved);
      setState(() {
        _group = saved;
        _syncDrafts();
        _pruneRetime();
        _showSavedRetimes();
        if (_sharedCaption.text != saved.sharedCaption) {
          _sharedCaption.text = saved.sharedCaption;
        }
        _dirty = false;
        if (feedback) {
          _message = _text('เก็บทั้งชุดเป็นฉบับร่างแล้ว ยังไม่ใช้เครดิตโพสต์',
              'The entire set is saved as a draft. No post credits used.');
        }
      });
      return true;
    } catch (error) {
      await _refreshAfterFailure();
      if (mounted && _owned) {
        setState(() {
          _dirty = true;
          _error = clipGroupErrorText(context, error,
              unknown: _text('บันทึกชุดคลิปไม่สำเร็จ กรุณาลองอีกครั้ง',
                  'Could not save this set. Please try again.'));
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editCaption(ClipGroupItem item) async {
    if (!_editable(item) || !await _save()) return;
    if (!mounted || !_owned) return;
    final draft = _drafts[item.draftId]!;
    final next = await showDialog<String>(
        context: context,
        builder: (context) => _ClipGroupCaptionDialog(
            initialCaption: _caption(item), ownerSession: widget.ownerSession));
    if (next == null || !mounted || !_owned) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.onSaveCaption(draft, next);
      final group = await widget.onReloadGroup();
      if (!mounted || !_owned) return;
      _checkReturnedGroup(group);
      if (updated.id != draft.id || updated.ownerUserId != _group.ownerUserId) {
        throw const AuthSessionChangedException();
      }
      setState(() {
        _syncDrafts();
        _drafts[draft.id] = updated;
        _group = group;
        if (_sharedCaption.text != group.sharedCaption) {
          _sharedCaption.text = group.sharedCaption;
        }
        _dirty = false;
      });
    } catch (_) {
      await _refreshAfterFailure();
      if (mounted && _owned) {
        setState(() => _error = _text('บันทึกแคปชั่นไม่สำเร็จ กรุณาลองใหม่',
            'Could not save the caption. Please try again.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(ClipGroupItem item, ClipGroupEditSection section) async {
    if (!_editable(item) || !await _save()) return;
    if (!mounted || !_owned) return;
    final draft = _drafts[item.draftId]!;
    setState(() => _busy = true);
    try {
      final updated = await widget.onEditClip(draft, section);
      final group = await widget.onReloadGroup();
      if (!mounted || !_owned) return;
      _checkReturnedGroup(group);
      if (updated != null &&
          (updated.id != draft.id ||
              updated.ownerUserId != _group.ownerUserId)) {
        throw const AuthSessionChangedException();
      }
      setState(() {
        _syncDrafts();
        if (updated != null) _drafts[draft.id] = updated;
        _group = group;
        if (_sharedCaption.text != group.sharedCaption) {
          _sharedCaption.text = group.sharedCaption;
        }
        _dirty = false;
      });
    } catch (error) {
      await _refreshAfterFailure();
      if (mounted && _owned) {
        setState(() => _error = clipGroupErrorText(context, error,
            unknown: _text('เปิดแก้ไขคลิปไม่สำเร็จ กรุณาลองใหม่',
                'Could not edit this clip. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useSharedCaption(ClipGroupItem item) async {
    if (!_editable(item) || item.usesSharedCaption) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: PostDeeBalancedWrap(child: Text(
                  _text('กลับไปใช้แคปชั่นหลัก?', 'Use the shared caption?'))),
              content: PostDeeBalancedWrap(child: Text(_text(
                  'แคปชั่นเฉพาะคลิปนี้จะถูกแทนที่ด้วยแคปชั่นหลัก',
                  'This clip’s custom caption will be replaced by the shared caption.'))),
              actions: [
                TextButton(
                    key: const ValueKey('clip-group-inherit-cancel'),
                    onPressed: () => Navigator.pop(context, false),
                    child: PostDeeBalancedWrap(child: Text(_text('ยกเลิก', 'Cancel')))),
                PostDeePressFeedback(child: FilledButton(
                    key: const ValueKey('clip-group-inherit-confirm'),
                    onPressed: () => Navigator.pop(context, true),
                    child: PostDeeBalancedWrap(child: Text(_text('ใช้แคปชั่นหลัก', 'Use shared caption'))))),
              ],
            ));
    if (confirmed != true || !mounted || !_editable(item)) return;
    setState(() {
      _group = _group.copyWith(items: [
        for (final member in _group.items)
          member.draftId == item.draftId
              ? member.copyWith(usesSharedCaption: true)
              : member,
      ]);
      _dirty = true;
    });
    await _save();
  }

  Future<void> _preview(ClipGroupItem item) async {
    final draft = _drafts[item.draftId];
    if (draft == null || !_owned || _actionBusy) return;
    setState(() => _busy = true);
    try {
      if (widget.previewClip != null) {
        await widget.previewClip!(draft);
      } else {
        final preview = _postPreviewData(item, draft);
        await Navigator.push<void>(
            context,
            MaterialPageRoute(
                builder: (_) => PostVideoPreviewScreen(
                    videoFile: File(draft.videoPath),
                    videoName: draft.videoName,
                    postPreview: preview,
                    ownerSession: widget.ownerSession)));
      }
    } catch (_) {
      if (mounted && _owned) {
        setState(() => _error = _text('เปิดตัวอย่างคลิปไม่ได้ กรุณาลองใหม่',
            'Could not open the preview. Please try again.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _loadSchedulePolicy() async {
    if (!_owned || _actionBusy) return false;
    setState(() => _busy = true);
    try {
      final subscription = await widget.loadSubscription();
      if (!mounted || !_owned) return false;
      if (subscription.userId != _group.ownerUserId ||
          !subscription.canSchedule ||
          subscription.scheduleAheadLimit == null) {
        setState(() => _error = _scheduleNeedsPlanText);
        return false;
      }
      setState(() {
        _subscription = subscription;
        _error = null;
      });
      return true;
    } catch (_) {
      if (mounted && _owned) {
        setState(() => _error = _text(
            'ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา',
            'Could not verify your plan. Try again before scheduling.'));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setItemSchedule(String id) {
    final date = _dates[id];
    final time = _times[id];
    final at = date == null || time == null
        ? null
        : DateTime(date.year, date.month, date.day, time.hour, time.minute)
            .toUtc();
    _group = _group.copyWith(items: [
      for (final item in _group.items)
        if (item.draftId == id) item.copyWith(scheduledAt: at) else item
    ]);
    _dirty = true;
  }

  Future<void> _changeDeliveryMode(ClipGroupDeliveryMode mode) async {
    if (_actionBusy || _navigating || !_owned || _hasUnresolved) return;
    if (mode == ClipGroupDeliveryMode.scheduled &&
        !await _loadSchedulePolicy()) {
      return;
    }
    if (!mounted || !_owned || _hasUnresolved) return;
    setState(() {
      _group = _group.copyWith(deliveryMode: mode);
      _dirty = true;
    });
  }

  Future<void> _quickDate(ClipGroupItem item, int daysFromToday) async {
    if (!_scheduleEditable(item) ||
        _group.deliveryMode != ClipGroupDeliveryMode.scheduled ||
        !await _loadSchedulePolicy() ||
        !mounted ||
        !_owned ||
        !_scheduleEditable(item)) {
      return;
    }
    final now = widget.now().toLocal();
    final date = addCalendarDays(now, daysFromToday);
    var time = _times[item.draftId] ?? const TimeOfDay(hour: 9, minute: 0);
    var at = _timeForPickedDay(date, time);
    time = TimeOfDay.fromDateTime(at);
    if (!at.isAfter(now)) {
      final next = now.add(const Duration(minutes: 5));
      if (next.year != date.year ||
          next.month != date.month ||
          next.day != date.day) {
        setState(() => _error = _text(
            'วันนี้ไม่มีเวลาเหลือสำหรับตั้งโพสต์ เลือกโพสต์เลยหรือวันใหม่',
            'There is no time left to schedule a post today. Choose Post now or another day.'));
        return;
      }
      time = TimeOfDay.fromDateTime(next);
      at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }
    if (!_subscription!.allowsScheduleAt(at.toUtc(), now: widget.now())) {
      setState(() => _error = _subscription!.scheduleLimitMessage(
          languageCode: postDeeLanguageCode(context)));
      return;
    }
    setState(() {
      _dates[item.draftId] = date;
      _times[item.draftId] = time;
      _setItemSchedule(item.draftId);
      _error = null;
    });
  }

  Future<void> _quickTime(ClipGroupItem item, TimeOfDay time) async {
    if (!_scheduleEditable(item) ||
        _dates[item.draftId] == null ||
        _group.deliveryMode != ClipGroupDeliveryMode.scheduled ||
        !await _loadSchedulePolicy() ||
        !mounted ||
        !_owned ||
        !_scheduleEditable(item)) {
      return;
    }
    final date = _dates[item.draftId]!;
    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute)
        .toUtc();
    // A time already gone today is not a plan limit.
    if (!at.isAfter(widget.now())) {
      setState(() => _error =
          localizeReviewMessage(context, 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต'));
      return;
    }
    if (!_subscription!.allowsScheduleAt(at, now: widget.now())) {
      setState(() => _error = _subscription!.scheduleLimitMessage(
          languageCode: postDeeLanguageCode(context)));
      return;
    }
    setState(() {
      _times[item.draftId] = time;
      _setItemSchedule(item.draftId);
      _error = null;
    });
  }

  Future<void> _pickDate(ClipGroupItem item) async {
    if (!_scheduleEditable(item) ||
        !await _loadSchedulePolicy() ||
        !mounted ||
        !_owned) {
      return;
    }
    final now = widget.now().toLocal();
    final first = DateTime(now.year, now.month, now.day);
    final last =
        addCalendarDays(first, _subscription!.scheduleAheadLimit!.inDays);
    final selected = _dates[item.draftId] ?? addCalendarDays(first, 1);
    final initial = selected.isBefore(first)
        ? first
        : selected.isAfter(last)
            ? last
            : selected;
    final picked = widget.pickDate == null
        ? await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: first,
            lastDate: last)
        : await widget.pickDate!(context, initial, first, last);
    if (picked == null || !mounted || !_owned) return;
    setState(() {
      _dates[item.draftId] = picked;
      if (_times[item.draftId] case final time?) {
        _times[item.draftId] =
            TimeOfDay.fromDateTime(_timeForPickedDay(picked, time));
      }
      _setItemSchedule(item.draftId);
      _error = null;
    });
  }

  /// [time] on [day], or the latest allowed time when [day] is the plan's
  /// last day and [time] lies past the limit there.
  DateTime _timeForPickedDay(DateTime day, TimeOfDay time) =>
      postScheduleTimeForPickedDay(
          day: day,
          hour: time.hour,
          minute: time.minute,
          now: widget.now(),
          limit: _subscription?.scheduleAheadLimit);

  Future<void> _pickTime(ClipGroupItem item) async {
    if (!_scheduleEditable(item) ||
        _dates[item.draftId] == null ||
        !await _loadSchedulePolicy() ||
        !mounted ||
        !_owned) {
      return;
    }
    final initial = _times[item.draftId] ?? const TimeOfDay(hour: 9, minute: 0);
    final picked = widget.pickTime == null
        ? await showPostDeeTimePicker(
            context: context,
            initialTime: initial,
            date: _dates[item.draftId],
            languageCode: postDeeLanguageCode(context))
        : await widget.pickTime!(context, initial, _dates[item.draftId]);
    if (picked == null || !mounted || !_owned) return;
    setState(() {
      _times[item.draftId] = picked;
      _setItemSchedule(item.draftId);
      _error = null;
    });
  }

  String? _scheduleError() {
    if (_group.deliveryMode != ClipGroupDeliveryMode.scheduled) return null;
    if (!_pending.any(_timeChecked)) return null;
    if (_subscription == null) {
      return _text('ยังโหลดข้อมูลแพ็กเกจไม่ได้ กรุณาลองอีกครั้งก่อนยืนยันตั้งเวลา',
          'Your plan has not loaded yet. Try again before confirming the schedule.');
    }
    for (final item in _pending.where(_timeChecked)) {
      final at = item.scheduledAt;
      if (at == null) {
        return _text('เลือกวันและเวลาของทุกคลิปให้ครบ',
            'Choose a date and time for every clip.');
      }
      // A passed time is not a plan limit (2026-12-15).
      if (!at.isAfter(widget.now())) {
        return _text('เวลาโพสต์ของบางคลิปผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งอีกครั้ง',
            'The posting time of some clips has passed. Choose a new time, then send again.');
      }
      if (!_subscription!.allowsScheduleAt(at, now: widget.now())) {
        return _subscription!.scheduleLimitMessage(
            languageCode: postDeeLanguageCode(context));
      }
    }
    return null;
  }

  Future<void> _next() async {
    if (!_owned || _actionBusy || _navigating) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _navigating = true);
    try {
      if (_stage == 1 &&
          _group.deliveryMode == ClipGroupDeliveryMode.scheduled &&
          _pending.any(_timeChecked)) {
        if (!await _loadSchedulePolicy()) return;
        final problem = _scheduleError();
        if (problem != null) {
          setState(() => _error = problem);
          return;
        }
      }
      if (!await _save() || !mounted || !_owned) return;
      if (_stage == 1) await _loadQuota();
      if (!mounted || !_owned) return;
      setState(() {
        _stage++;
        _error = null;
        _message = null;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  String _caption(ClipGroupItem item) =>
      item.usesSharedCaption && !item.isAccepted && !_hasReceipt(item)
          ? _sharedCaption.text
          : _drafts[item.draftId]?.caption ?? '';

  /// A part plays in the same full-screen look as the composer's review
  /// preview: its caption, the first channel's account and its cover.
  PublishPostPreviewData _postPreviewData(
      ClipGroupItem item, PublishDraft draft) {
    final caption = _caption(item);
    final platforms = _platforms(item);
    final settings =
        _sentSettings(item, draft).resolvedForCaption(caption);
    final cover = draft.cover?.toEditorResult();
    return PublishPostPreviewData(
      caption: caption,
      channels: [
        for (final platform in platforms)
          PublishPostPreviewChannel(
            platform: platform,
            caption: settings.effectiveCaption(platform, caption),
            displayName: widget.connectionDisplayNames[platform] ?? '',
            title: platform == SocialPlatform.youtubeShorts
                ? settings.youtubeTitle
                : null,
          ),
      ],
      coverImagePath: cover?.localImagePath,
      coverImageBytes: cover?.imageBytes,
    );
  }
  List<SocialPlatform> _platforms(ClipGroupItem item) => SocialPlatform.values
      .where((platform) =>
          _group.effectivePlatformApiValues(item).contains(platform.apiValue))
      .toList();

  /// [draft]'s settings as [item] goes out. The send adds nothing since
  /// 2026-12-11 (clip_group_part_numbers.dart): a part's EP and opening
  /// line are already in its own text, so the review shows what posts.
  PlatformPublishSettings _sentSettings(
          ClipGroupItem item, PublishDraft draft) =>
      draft.platformSettings;
  String? _captionProblem() {
    for (final item in _pending.where((item) => !_hasReceipt(item))) {
      final caption = _caption(item);
      final draft = _drafts[item.draftId];
      if (draft == null) continue;
      if (_platforms(item).any((platform) => draft.platformSettings
          .effectiveCaption(platform, caption)
          .trim()
          .isEmpty)) {
        return _text('เพิ่มแคปชั่นให้ทุกคลิปก่อนยืนยัน',
            'Add a caption to every clip before confirming.');
      }
      final issue = validatePlatformPublishPreflight(
          selectedPlatforms: _platforms(item).toSet(),
          caption: caption,
          platformCaptions: draft.platformSettings.usePlatformCaptions
              ? draft.platformSettings.platformCaptions
              : const {});
      if (issue != null) return localizeReviewMessage(context, issue.message);
    }
    return null;
  }

  String? _confirmationError() {
    if (!_owned) {
      return _text('บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
          'You switched PostDee accounts. Please reopen this set.');
    }
    if (_missing) {
      return _text('ไม่พบบางคลิปในชุดนี้ กรุณาตรวจฉบับร่างก่อนส่ง',
          'Some clips of this set are missing. Check Drafts before sending.');
    }
    final caption = _captionProblem();
    if (caption != null) return caption;
    final schedule = _scheduleError();
    if (schedule != null) return schedule;
    if (_freshUnits > 0) {
      if (_quota == null) {
        return _text('ตรวจเครดิตโพสต์ไม่สำเร็จ กรุณาลองใหม่ก่อนส่ง',
            'Could not check your post credits. Please try again before sending.');
      }
      if (_quota!.requiresPhoneVerification) {
        return _text('ยืนยันเบอร์โทรก่อนใช้เครดิตโพสต์ฟรี',
            'Verify your phone before using free post credits.');
      }
      if (_welcomeStop(_quota!) case final stop?) return stop;
      if (!_hasEnough(_quota!)) return _creditsShortText;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_navigating || !_owned || _actionBusy) return;
    setState(() => _navigating = true);
    try {
      await _runSubmission();
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  String _failureMessage(String summary, Object? error) {
    if (error == null) return summary;
    final reason = clipGroupErrorText(context, error);
    return reason == summary ? summary : '$summary\n$reason';
  }

  Future<void> _runSubmission() async {
    if (_actionBusy ||
        !_owned ||
        _pending.isEmpty ||
        _confirmationError() != null) {
      return;
    }
    if (!await _save() || !mounted || !_owned) return;
    await _loadQuota();
    if (!mounted || !_owned) return;
    final issue = _confirmationError();
    if (issue != null) {
      setState(() => _error = issue);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
      _acceptedThisRun.clear();
      _justCompleted = false;
    });
    try {
      final result = await widget.onSubmit(_group, (progress) {
        if (mounted && _owned) {
          setState(() {
            _progress = progress;
            final id = progress.itemDraftId;
            if (progress.stage == ClipGroupSubmissionStage.accepted &&
                id != null) {
              _acceptedThisRun.add(id);
            }
          });
        }
      });
      if (!mounted || !_owned) return;
      _checkReturnedGroup(result.group);
      setState(() {
        _group = result.group;
        _syncDrafts();
        _pruneRetime();
        _result = widget.showsSendProgress;
        _justCompleted = result.remaining == 0 && result.group.isComplete;
        // The member's own Cancel on the send page is not a failure: the
        // parts not yet sent wait here to be edited (owner, 2026-12-11).
        final cancelled = result.cancelled && result.remaining > 0;
        _error = result.remaining > 0 && !cancelled
            ? clipGroupIncompleteText(context, result.completed, result.error)
            : null;
        _message = cancelled
            ? _text(
                'ยกเลิกการส่งแล้ว ตอนที่ยังไม่ส่งยังอยู่ในชุดคลิป แก้แล้วส่งใหม่ได้',
                'Sending cancelled. Parts not yet sent stay in this set, so '
                    'you can edit them and send again.')
            : null;
      });
    } catch (error) {
      if (mounted && _owned) {
        await _refreshAfterFailure();
        if (mounted && _owned) {
          setState(() {
            _result = widget.showsSendProgress;
            _error = _failureMessage(
                _text('ส่งชุดคลิปไม่ครบ กรุณาตรวจผลก่อนลองใหม่',
                    'The set did not finish. Check the results before retrying.'),
                error);
          });
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _back() async {
    if (_actionBusy || _navigating) return;
    if (_stage > widget.initialStage && !_result) {
      setState(() => _stage--);
      if (_scroll.hasClients) _scroll.jumpTo(0);
      return;
    }
    if (_dirty && _owned && !await _save()) return;
    if (mounted) Navigator.pop(context, _group);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embeddedInWizard) return _embeddedReview();
    final titles = [
      _text('เขียนแคปชั่นทั้งชุด', 'Write captions for this set'),
      _text('เลือกเวลาส่งแต่ละคลิป', 'Schedule each clip'),
      _text('ตรวจและยืนยันทั้งชุด', 'Confirm the entire set')
    ];
    final confirmation = _stage == 2 ? _confirmationError() : null;
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_back());
        },
        child: Scaffold(
          key: const ValueKey('clip-group-review'),
          appBar: !_result
              ? null
              : AppBar(
                  title: Text(_result
                      ? _text('ผลการส่งทั้งชุด', 'Results for this set')
                      : titles[_stage]),
                  leading: BackButton(
                      onPressed: _actionBusy || _navigating ? null : _back)),
          body: SafeArea(
              bottom: false,
              child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                        children: [
                          if (!_result && widget.initialStage == 0)
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxHeight: constraints.maxHeight * .35),
                              child: SingleChildScrollView(
                                child: ClipGroupCaptionHeader(
                                  key: ValueKey(_stage == 0
                                      ? 'clip-group-caption-page'
                                      : 'clip-group-review-page'),
                                  stage: _stage,
                                  onBack:
                                      _actionBusy || _navigating ? null : _back,
                                  onSave: _actionBusy || _navigating || !_owned
                                      ? null
                                      : () => _save(feedback: true),
                                ),
                              ),
                            ),
                          Expanded(
                              key: const ValueKey('clip-group-page-body'),
                              child: ListView(
                                  key: const ValueKey('clip-group-scroll'),
                                  controller: _scroll,
                                  padding: AppTheme.screenPadding,
                                  children: [
                                    if (_stage == 0 && !_result)
                                      ClipGroupSplitSummary(
                                        key: const ValueKey(
                                            'clip-group-split-summary'),
                                        group: _group,
                                        onShowParts: !_owned ||
                                                _actionBusy ||
                                                _navigating ||
                                                _showingParts
                                            ? null
                                            : _showParts,
                                      )
                                    else ...[
                                      if (!_result)
                                        PostDeeBalancedWrap(child: Text(titles[_stage],
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge)),
                                      PostDeeBalancedWrap(child: Text(_group.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium)),
                                      const SizedBox(height: AppTheme.spaceXs),
                                      PostDeeBalancedWrap(child: Text(
                                          _text(
                                              '${_group.items.length} คลิปอยู่ในชุดเดียว',
                                              '${_group.items.length} clips in one set'),
                                          style: TextStyle(
                                              color: AppTheme.textSecondary))),
                                      const SizedBox(height: AppTheme.spaceLg),
                                    ],
                                    if (!_owned)
                                      _notice(_text(
                                          'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
                                          'You switched PostDee accounts. Please reopen this set.')),
                                    if (_earlyReadinessNotice
                                        case final message?) ...[
                                      PostDeeNotice(
                                        key: const ValueKey(
                                            'clip-group-readiness-notice'),
                                        message: message,
                                        icon: Icons.info_outline,
                                      ),
                                      const SizedBox(height: AppTheme.spaceMd),
                                    ],
                                    _KeepSharedCaptionEditorAlive(
                                      key: const ValueKey(
                                          'clip-group-source-editor'),
                                      child: Offstage(
                                        offstage: _stage != 0 || _result,
                                        child: ExcludeFocus(
                                          excluding: _stage != 0 || _result,
                                          child: TickerMode(
                                            enabled: _stage == 0 && !_result,
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                  top: AppTheme.spaceLg),
                                              child: _sharedEditor(),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_result)
                                      ..._resultWidgets()
                                    else if (_stage == 0) ...[
                                      const SizedBox(height: AppTheme.spaceLg),
                                      ExpansionTile(
                                        key: const ValueKey(
                                            'clip-group-manage-parts'),
                                        controller: _partsExpansion,
                                        title: PostDeeBalancedWrap(child: Text(_text('จัดการแต่ละคลิป',
                                            'Manage individual clips'))),
                                        subtitle: PostDeeBalancedWrap(child: Text(_text(
                                            'แก้แคปชั่น หน้าปก และตั้งค่าช่องทาง',
                                            'Edit captions, covers and channel settings'))),
                                        children: [_clipsCard()],
                                      ),
                                    ] else if (_stage == 1) ...[
                                      PostDeeBalancedWrap(child: Text(
                                          _text('ตรวจแต่ละคลิป',
                                              'Review each clip'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium)),
                                      const SizedBox(height: AppTheme.spaceMd),
                                      _clipsCard(),
                                      const SizedBox(height: AppTheme.spaceLg),
                                      _deliveryChoices(),
                                      const SizedBox(height: AppTheme.spaceLg),
                                      for (final item in _listedItems) ...[
                                        _scheduleCard(item),
                                        const SizedBox(height: AppTheme.spaceMd)
                                      ],
                                      PostDeeBalancedWrap(child: Text(
                                          _text(
                                              'เวลาตามนาฬิกาของเครื่องนี้',
                                              'Times follow this phone’s clock'),
                                          style: TextStyle(
                                              color: AppTheme.textSecondary))),
                                    ] else ...[
                                      for (final item in _listedItems) ...[
                                        _confirmCard(item),
                                        const SizedBox(height: AppTheme.spaceMd)
                                      ],
                                      PostDeeBalancedWrap(child: Text(_text(
                                          'ยืนยันแคปชั่นของทุกคลิปที่แสดง ก่อนส่งแต่ละคลิป PostDee จะตรวจบัญชีและสิทธิ์ของช่องทางอีกครั้ง',
                                          'This confirms the captions shown for every clip. Before each clip is sent, PostDee checks the channel account and its permissions again.'))),
                                      if (confirmation != null) ...[
                                        const SizedBox(
                                            height: AppTheme.spaceMd),
                                        _notice(confirmation),
                                        if (_offersPlans(confirmation))
                                          _plansButton(),
                                      ],
                                    ],
                                    if (_error != null) ...[
                                      const SizedBox(height: AppTheme.spaceMd),
                                      _notice(_error!),
                                      // Once per page when both say it.
                                      if (_offersPlans(_error!) &&
                                          _error != confirmation)
                                        _plansButton(),
                                    ],
                                    if (_message != null) ...[
                                      const SizedBox(height: AppTheme.spaceMd),
                                      PostDeeBalancedWrap(child: Text(_message!,
                                          style: TextStyle(
                                              color: AppTheme.successInk)))
                                    ],
                                  ])),
                        ],
                      ))),
          bottomNavigationBar: _footer(confirmation),
        ));
  }

  Future<void> _showParts() async {
    if (!_owned || _actionBusy || _navigating || _showingParts) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _showingParts = true);
    bool? manage;
    try {
      manage = await showPostDeeSheet<bool>(
        context: context,
        builder: (sheetContext) => ListenableBuilder(
          listenable: PostDeeAuthSessionStore.instance,
          builder: (context, _) => SizedBox(
            height: MediaQuery.sizeOf(context).height * .65,
            child: Column(
              key: const ValueKey('clip-group-parts-sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PostDeeSheetHeader(
                  titleMaxLines: null,
                  subtitleMaxLines: null,
                  title: _text('ตอนที่แบ่งไว้', 'Your split parts'),
                  subtitle: _owned ? _group.title : null,
                  closeKey: const ValueKey('clip-group-parts-close'),
                  closeLabel: _text('ปิด', 'Close'),
                  onClose: () => Navigator.pop(sheetContext),
                ),
                Expanded(
                    child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceXl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_owned)
                    Expanded(
                        child: Center(
                            child: PostDeeBalancedWrap(child: Text(_text(
                                'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
                                'You switched PostDee accounts. Please reopen this set.')))))
                  else ...[
                    Expanded(
                        child: ListView.separated(
                      key: const ValueKey('clip-group-parts-scroll'),
                      itemCount: _group.items.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: AppTheme.borderSoft),
                      itemBuilder: (context, index) {
                        final item = _listedItems[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppTheme.spaceMd),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                PostDeeBalancedWrap(child: Text(_label(item),
                                    style:
                                        Theme.of(context).textTheme.titleSmall)),
                                PostDeeBalancedWrap(child: Text(
                                    '${formatClipSplitTime(item.sourceStartSeconds)}–${formatClipSplitTime(item.sourceEndSeconds)}')),
                                PostDeeBalancedWrap(child: Text(_platforms(item)
                                    .map((platform) => platform.localizedLabel(postDeeLanguageCode(context)))
                                    .join(' · '))),
                                PostDeeBalancedWrap(child: Text(
                                    item.usesSharedCaption
                                        ? _text('ใช้แคปชั่นหลัก',
                                            'Uses the shared caption')
                                        : _text('แคปชั่นเฉพาะคลิป',
                                            'Custom caption'),
                                    style: TextStyle(
                                        color: AppTheme.textSecondary))),
                              ]),
                        );
                      },
                    )),
                    PostDeePressFeedback(child: FilledButton(
                      key: const ValueKey('clip-group-parts-manage'),
                      onPressed: _actionBusy || _navigating
                          ? null
                          : () => Navigator.pop(sheetContext, true),
                      child: PostDeeBalancedWrap(child: Text(
                          _text('จัดการแต่ละคลิป', 'Manage individual clips'))),
                    )),
                  ],
                ],
              ),
            )),
              ],
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _showingParts = false);
    }
    if (!mounted || !_owned || _actionBusy || _navigating || manage != true) {
      return;
    }
    _partsExpansion.expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _owned && _scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic);
      }
    });
  }

  Widget _sharedEditor() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PostDeeBalancedWrap(child: Text(_text('เขียนแคปชั่น', 'Write a caption'),
            style: Theme.of(context).textTheme.titleLarge)),
        const SizedBox(height: AppTheme.spaceSm),
        PostDeeBalancedWrap(child: Text(
            _text('ใช้กับคลิปที่ไม่มีแคปชั่นเฉพาะคลิป',
                'Applies to clips without a custom caption.'),
            style: TextStyle(color: AppTheme.textSecondary))),
        const SizedBox(height: AppTheme.spaceMd),
        if (widget.sharedCaptionEditorBuilder != null)
          widget.sharedCaptionEditorBuilder!(
              context,
              _sharedCaption,
              _sharedBusyChanged,
              _owned && !_busy && !_hasUnresolved,
              _sharedContextChanged)
        else
          TextField(
              key: const ValueKey('clip-group-shared-caption'),
              controller: _sharedCaption,
              minLines: 3,
              maxLines: 8,
              enabled: _owned && !_busy && !_hasUnresolved,
              decoration: InputDecoration(
                  labelText: _text('แคปชั่นหลัก', 'Shared caption'))),
        if (_hasUnresolved) ...[
          const SizedBox(height: AppTheme.spaceSm),
          PostDeeBalancedWrap(child: Text(_text(
              'มีคลิปที่เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนเปลี่ยนแคปชั่นหลัก',
              'Some clips were already being sent. Check your post list before changing the shared caption.'))),
        ],
      ]);

  Widget _clipsCard() => PostDeeCard(
      key: const ValueKey('clip-group-clips'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (index, item) in _listedItems.indexed) ...[
          if (index > 0) const Divider(height: AppTheme.spaceXl),
          _clipRow(item),
        ],
        if (_group.items.any((item) =>
            !item.isAccepted &&
            _drafts[item.draftId]?.captionNeedsReview == true)) ...[
          const SizedBox(height: AppTheme.spaceSm),
          PostDeeBalancedWrap(child: Text(
              _text(
                  'ตรวจแคปชั่นหลักและแคปชั่นเฉพาะคลิปก่อนยืนยันทั้งชุด',
                  'Review the shared and custom captions before confirming the set.'),
              style: TextStyle(color: AppTheme.textSecondary))),
        ],
      ]));

  String _label(ClipGroupItem item) =>
      clipGroupPartLabel(context, _group, item);
  Widget _clipRow(ClipGroupItem item) {
    final draft = _drafts[item.draftId];
    final editable = _editable(item);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: PostDeeBalancedWrap(child: Text(
                '${_label(item)} · ${_platforms(item).map((p) => p.localizedLabel(postDeeLanguageCode(context))).join(' · ')}',
                style: Theme.of(context).textTheme.titleSmall))),
        PopupMenuButton<ClipGroupEditSection>(
            key: ValueKey('clip-group-edit-${item.draftId}'),
            enabled: editable,
            onSelected: (section) => _edit(item, section),
            itemBuilder: (_) => [
                  PopupMenuItem(
                      value: ClipGroupEditSection.cover,
                      child: Text(_text('หน้าปก', 'Cover'))),
                  PopupMenuItem(
                      value: ClipGroupEditSection.channels,
                      child: Text(_text('ตั้งค่าช่องทาง', 'Channel settings'))),
                ])
      ]),
      PostDeeBalancedWrap(child: Text(
          '${formatClipSplitTime(item.sourceStartSeconds)}–${formatClipSplitTime(item.sourceEndSeconds)}',
          style: TextStyle(color: AppTheme.textSecondary))),
      const SizedBox(height: AppTheme.spaceSm),
      if (item.isAccepted)
        PostDeeBalancedWrap(child: Text(clipGroupReceiptStatusText(context, item)))
      else if (draft == null)
        _notice(_text('ไม่พบคลิปในเครื่อง', 'Local clip unavailable'))
      else if (_hasReceipt(item))
        _notice(_text('เคยเริ่มส่งแล้ว จะเช็กก่อนว่าส่งไปหรือยัง เพื่อไม่ส่งซ้ำ',
            'Sending started before. We check first so it is not sent twice.'))
      else
        PostDeeBalancedWrap(child: Text(
            item.usesSharedCaption
                ? _text('ใช้แคปชั่นหลัก', 'Uses the shared caption')
                : _text('แคปชั่นเฉพาะคลิป · ${_caption(item)}',
                    'Custom caption · ${_caption(item)}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis)),
      Wrap(spacing: AppTheme.spaceSm, children: [
        TextButton(
            onPressed: draft != null && _owned && !_actionBusy
                ? () => _preview(item)
                : null,
            child: PostDeeBalancedWrap(child: Text(_text('ดูคลิป', 'Preview')))),
        TextButton(
            key: ValueKey('clip-group-caption-${item.draftId}'),
            onPressed: editable ? () => _editCaption(item) : null,
            child: PostDeeBalancedWrap(child: Text(_text('แก้ข้อความ', 'Edit text')))),
        TextButton(
            key: ValueKey('clip-group-ai-${item.draftId}'),
            onPressed: editable
                ? () => _edit(item, ClipGroupEditSection.caption)
                : null,
            child: PostDeeBalancedWrap(child: Text(_text('แคปชั่น / AI', 'Caption / AI')))),
        if (!item.usesSharedCaption &&
            !item.isAccepted &&
            !_hasReceipt(item) &&
            draft != null)
          TextButton(
              key: ValueKey('clip-group-inherit-${item.draftId}'),
              onPressed: editable ? () => _useSharedCaption(item) : null,
              child: PostDeeBalancedWrap(child: Text(_text('กลับไปใช้แคปชั่นหลัก', 'Use shared caption')))),
      ]),
    ]);
  }

  Widget _embeddedReview() => Column(
          key: const ValueKey('clip-group-embedded-review'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) PostDeeNotice(message: _error!),
            // The credits notice below has its own button.
            if (_error case final error?
                when _offersPlans(error) && error != _confirmationError())
              _plansButton(),
            if (_message != null) PostDeeNotice(message: _message!),
            if (_progress != null && _busy && widget.showsSendProgress)
              _submissionProgress(_progress!),
            if (_result)
              ..._resultWidgets()
            else ...[
              if (_pending.isNotEmpty) ...[
                _timingCard(),
                const SizedBox(height: 20),
              ],
              ClipGroupReviewPartRows(
                rows: [
                  for (final item in _listedActiveItems)
                    _rowData(item, showPlatforms: !_sameChannelsForAll)
                ],
                onOpen: _owned && !_actionBusy && !_navigating
                    ? _openPartById
                    : null,
                onPreview: _owned && !_actionBusy && !_navigating
                    ? _previewPartById
                    : null,
              ),
              if (_channelList() case final channels?) ...[
                const SizedBox(height: 18),
                channels,
              ],
              const SizedBox(height: AppTheme.spaceLg),
              if (_earlyReadinessNotice case final message?)
                PostDeeNotice(message: message),
              if (_confirmationError() case final message?) ...[
                PostDeeNotice(message: message),
                if (_offersPlans(message)) _plansButton(),
              ],
              if (_checking)
                PostDeeBalancedWrap(child: Text(_text('กำลังตรวจเครดิตโพสต์...', 'Checking post credits...'))),
              if (_quotaFailed)
                TextButton(
                    onPressed: _actionBusy ? null : _loadQuota,
                    child:
                        PostDeeBalancedWrap(child: Text(_text('ตรวจอีกครั้ง', 'Check again')))),
            ],
          ]);

  /// Parts the whole-set helper may fill: not accepted, not already started
  /// and still on this device, in row order.
  List<ClipGroupItem> get _setTimeTargets => _listedActiveItems
      .where((item) =>
          !item.isAccepted &&
          _drafts[item.draftId] != null &&
          !_hasReceipt(item))
      .toList();

  /// The set's one timing card: send all now or schedule each part, plus the
  /// whole-set helper while scheduling. Each part keeps its own time.
  Widget _timingCard() {
    final controlsEnabled = _owned && !_actionBusy && !_navigating;
    final canFill = _setTimeTargets.length >= 2;
    return PostDeeCard(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: PublishSchedulePanel(
          key: const ValueKey('clip-group-schedule-panel'),
          now: widget.now,
          scheduled: _group.deliveryMode == ClipGroupDeliveryMode.scheduled,
          selectedDate: null,
          selectedTime: null,
          schedulePlan: _subscription?.plan,
          scheduleMaxAheadDays: _subscription?.maxScheduleAheadDays,
          scheduleAvailable: _quota?.canSchedule,
          enabled: controlsEnabled,
          modeEnabled: controlsEnabled && !_hasUnresolved,
          keyPrefix: 'clip-group',
          nowKey: const ValueKey('clip-group-mode-immediate'),
          laterKey: const ValueKey('clip-group-mode-scheduled'),
          onPostNow: () => _changeDeliveryMode(ClipGroupDeliveryMode.immediate),
          onSchedule: () =>
              _changeDeliveryMode(ClipGroupDeliveryMode.scheduled),
          // Days and times belong to each part (its sheet) or the helper.
          onQuickDaySelected: (_) {},
          onTimeSelected: (_) {},
          onPickCustomDate: () {},
          onPickCustomTime: () {},
          scheduledBody: canFill
              ? ClipGroupSetTimeRow(
                  onTap: controlsEnabled &&
                          _openPartId == null &&
                          !_settingSetTime
                      ? _openSetTime
                      : null)
              : const SizedBox.shrink(),
        ));
  }

  /// Whether every part goes to the same channels, so the channel list under
  /// the parts names them all and the parts need no logos of their own.
  bool get _sameChannelsForAll {
    final items = _group.activeItems;
    if (items.isEmpty) return true;
    final first = _platforms(items.first);
    return items.every((item) {
      final platforms = _platforms(item);
      return platforms.length == first.length &&
          platforms.every(first.contains);
    });
  }

  /// The single post's "โพสต์ไปยัง N ช่องทาง" list for the parts still to
  /// send: every channel any of them goes to, each described by the first
  /// such part. Null when no part is left to send from this phone.
  Widget? _channelList() {
    final items = [
      for (final item in _pending)
        if (_drafts[item.draftId] != null) item
    ];
    if (items.isEmpty) return null;
    final settings = <SocialPlatform, PlatformPublishSettings>{};
    for (final item in items) {
      final draft = _drafts[item.draftId]!;
      for (final platform in _platforms(item)) {
        settings[platform] ??=
            draft.platformSettings.resolvedForCaption(_caption(item));
      }
    }
    final platforms = SocialPlatform.values.where(settings.containsKey).toList();
    final first = items.first;
    final editPlatforms = widget.onEditPlatforms;
    return PublishReviewChannelList(
      key: const ValueKey('clip-group-channel-list'),
      platforms: platforms,
      platformSettings: _drafts[first.draftId]!
          .platformSettings
          .resolvedForCaption(_caption(first)),
      platformSettingsByPlatform: settings,
      connectionDisplayNames: widget.connectionDisplayNames,
      tiktokDraftCaptionIncluded: widget.tiktokDraftCaptionIncluded,
      reminderPlatforms: widget.reminderPlatforms,
      automaticFirstCommentPlatforms: widget.automaticFirstCommentPlatforms,
      // Each part keeps its own time, shown on the part.
      scheduledAt: null,
      showYouTubeTitle: false,
      onEditPlatforms:
          _owned && !_actionBusy && !_navigating && editPlatforms != null
              ? editPlatforms
              : null,
    );
  }

  void _previewPartById(String id) {
    final item = _group.items.where((item) => item.draftId == id).firstOrNull;
    if (item != null) unawaited(_preview(item));
  }

  ClipGroupPartRowData _rowData(ClipGroupItem item,
      {bool showPlatforms = true}) {
    final draft = _drafts[item.draftId];
    final languageCode = postDeeLanguageCode(context);
    final current = widget.now();
    final scheduled = _group.deliveryMode == ClipGroupDeliveryMode.scheduled;
    String time;
    String? problem;
    if (item.isAccepted) {
      final at = item.acceptedScheduledAt;
      time = at == null
          ? localizeReviewMessage(context, 'โพสต์เลย')
          : postDeeDateTime(at, languageCode: languageCode, now: current);
    } else if (!scheduled) {
      time = localizeReviewMessage(context, 'โพสต์เลย');
    } else if (item.scheduledAt case final at?) {
      time = postDeeDateTime(at, languageCode: languageCode, now: current);
      // A part that already started sending keeps its time as it is, unless
      // PostDee said it was not sent and its time passed (2026-12-15).
      if (draft != null && _timeChecked(item)) {
        if (!at.isAfter(current)) {
          problem = reviewText(context, 'เวลาผ่านไปแล้ว', 'Time has passed');
        } else if (_subscription != null &&
            !_subscription!.allowsScheduleAt(at, now: current)) {
          problem =
              _text('เกินช่วงที่ตั้งเวลาได้', 'Beyond the scheduling limit');
        }
      } else if (widget.onCheckPartNotSent != null &&
          _timePassedWithUpload(item) &&
          !_retimeReceived.contains(item.draftId)) {
        problem = reviewText(context, 'เวลาผ่านไปแล้ว', 'Time has passed');
      }
    } else {
      time = _text('ยังไม่ได้เลือกเวลา', 'No time chosen yet');
    }
    final (note, tone) = item.isAccepted
        ? (
            _text('PostDee รับแล้ว ไม่ต้องส่งอีก',
                'Received by PostDee. No need to send again.'),
            ClipGroupPartNoteTone.accepted
          )
        : draft == null
            ? (
                _text('ไม่พบคลิปในเครื่อง', 'Local clip unavailable'),
                ClipGroupPartNoteTone.problem
              )
            : _hasReceipt(item)
                ? (
                    _text('จะเช็กก่อนว่าส่งไปหรือยัง เพื่อไม่ส่งซ้ำ',
                        'We check first so it is not sent twice.'),
                    ClipGroupPartNoteTone.quiet
                  )
                : (null, ClipGroupPartNoteTone.quiet);
    final platforms = _platforms(item);
    final caption = draft == null ? null : _caption(item);
    final settings = draft == null ? null : _sentSettings(item, draft);
    final texts = caption == null || settings == null
        ? const <SocialPlatform, String>{}
        : {
            for (final platform in platforms)
              platform: settings.effectiveCaption(platform, caption)
          };
    // One line when every channel gets the same text; a numbered part of a
    // shared caption differs per channel only when its numbers do.
    final perChannel = draft?.platformSettings.usePlatformCaptions == true ||
        texts.values.toSet().length > 1;
    return ClipGroupPartRowData(
      id: item.draftId,
      label: _label(item),
      platforms: platforms,
      time: time,
      coverPath: draft?.cover?.imagePath,
      timeProblem: problem,
      note: note,
      noteTone: tone,
      caption: !perChannel && texts.isNotEmpty ? texts.values.first : caption,
      platformCaptions: perChannel ? texts : const {},
      youtubeTitle: caption != null &&
              settings != null &&
              platforms.contains(SocialPlatform.youtubeShorts)
          ? publishReviewYouTubeTitleLine(
              context, settings.resolvedForCaption(caption).youtubeTitle)
          : null,
      range:
          '${formatClipSplitTime(item.sourceStartSeconds)}–${formatClipSplitTime(item.sourceEndSeconds)}',
      videoPath: draft?.videoPath ?? '',
      aspectLabel: draft?.videoWidth == null || draft?.videoHeight == null
          ? null
          : videoAspectLabel(
              width: draft!.videoWidth!, height: draft.videoHeight!),
      showPlatforms: showPlatforms,
    );
  }

  void _openPartById(String id) {
    final item = _group.items.where((item) => item.draftId == id).firstOrNull;
    if (item != null) unawaited(_openPart(item));
  }

  /// One part's details: its schedule controls and what will be posted. The
  /// sheet edits this screen's state directly, the same way the earlier
  /// per-part cards did, so a quick tap still checks the plan window.
  Future<void> _openPart(ClipGroupItem item) async {
    if (!_owned ||
        _actionBusy ||
        _navigating ||
        _openPartId != null ||
        _settingSetTime) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _openPartId = item.draftId);
    try {
      await showPostDeeSheet<void>(
        context: context,
        clipBehavior: Clip.antiAlias,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        builder: (sheetContext) => ListenableBuilder(
          listenable: Listenable.merge(
              [_sheetRefresh, PostDeeAuthSessionStore.instance]),
          builder: (_, __) => mounted
              ? _partSheet(sheetContext, item.draftId)
              : const SizedBox.shrink(),
        ),
      );
    } finally {
      if (mounted) setState(() => _openPartId = null);
    }
  }

  Widget _partSheet(BuildContext sheetContext, String id) {
    final item = _group.items.where((item) => item.draftId == id).firstOrNull;
    if (item == null) return const SizedBox.shrink();
    final error = Theme.of(sheetContext).colorScheme.error;
    return ConstrainedBox(
      key: const ValueKey('clip-group-part-sheet'),
      constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .92),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _label(item),
              subtitle:
                  '${formatClipSplitTime(item.sourceStartSeconds)}–${formatClipSplitTime(item.sourceEndSeconds)}',
              titleMaxLines: null,
              closeKey: const ValueKey('clip-group-part-sheet-close'),
              closeLabel: _text('ปิด', 'Close'),
              onClose: () => Navigator.pop(sheetContext),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, AppTheme.spaceMd),
                child: _owned
                    ? _partDetails(item, sheetContext)
                    : PostDeeBalancedWrap(child: Text(_text(
                        'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
                        'You switched PostDee accounts. Please reopen this set.'))),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The page's notice sits behind the sheet, so a schedule
                  // problem from this sheet shows here too.
                  if (_error case final message?) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline, size: 18, color: error),
                        const SizedBox(width: AppTheme.spaceSm),
                        Expanded(
                          child: PostDeeBalancedWrap(child: Text(
                            message,
                            key: const ValueKey('clip-group-part-sheet-error'),
                            style: AppTheme.labelText.copyWith(
                                color: error, fontWeight: FontWeight.w600),
                          )),
                        ),
                      ],
                    ),
                    if (_offersPlans(message)) _plansButton(),
                    const SizedBox(height: AppTheme.spaceSm),
                  ],
                  PostDeePressFeedback(
                    child: FilledButton(
                      key: const ValueKey('clip-group-part-sheet-done'),
                      onPressed: () => Navigator.pop(sheetContext),
                      child: PostDeeBalancedWrap(child: Text(_text('เสร็จ', 'Done'),
                          textAlign: TextAlign.center)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partDetails(ClipGroupItem item, BuildContext sheetContext) {
    final draft = _drafts[item.draftId];
    final platforms = _platforms(item);
    final scheduled = _group.deliveryMode == ClipGroupDeliveryMode.scheduled;
    final at = item.isAccepted
        ? item.acceptedScheduledAt
        : scheduled
            ? item.scheduledAt
            : null;
    final editPlatforms = widget.onEditPlatforms;
    return Column(
        key: ValueKey('clip-group-review-item-${item.draftId}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!item.isAccepted) ...[
            if (_retimeNote(item) case final note?) ...[
              note,
              const SizedBox(height: AppTheme.spaceMd),
            ],
            if (scheduled)
              PublishSchedulePanel(
                  key: ValueKey('clip-group-schedule-panel-${item.draftId}'),
                  now: widget.now,
                  scheduled: true,
                  selectedDate: _dates[item.draftId],
                  selectedTime: _times[item.draftId],
                  schedulePlan: _subscription?.plan,
                  scheduleMaxAheadDays: _subscription?.maxScheduleAheadDays,
                  scheduleAvailable: _quota?.canSchedule,
                  enabled: _scheduleEditable(item),
                  modeEnabled: false,
                  showModeControls: false,
                  keyPrefix: 'clip-group-${item.draftId}',
                  customDateKey: ValueKey('clip-group-date-${item.draftId}'),
                  customTimeKey: ValueKey('clip-group-time-${item.draftId}'),
                  onPostNow: () {},
                  onSchedule: () {},
                  onQuickDaySelected: (days) => _quickDate(item, days),
                  onTimeSelected: (time) => _quickTime(item, time),
                  onPickCustomDate: () => _pickDate(item),
                  onPickCustomTime: () => _pickTime(item))
            else
              PostDeeNotice(
                  key: ValueKey('clip-group-send-now-${item.draftId}'),
                  subtle: true,
                  icon: Icons.flash_on_outlined,
                  message: _text(
                      'ส่งทันทีหลังยืนยัน', 'Sends as soon as you confirm')),
            const SizedBox(height: AppTheme.spaceLg),
            Divider(height: 1, color: AppTheme.borderSoft),
            const SizedBox(height: AppTheme.spaceLg),
          ],
          if (draft != null) ...[
            PublishReviewSummary(
                key: ValueKey('clip-group-publish-summary-${item.draftId}'),
                videoName: draft.videoName,
                caption: _caption(item),
                platforms: platforms,
                scheduledAt: at,
                platformSettings: draft.platformSettings,
                connectionDisplayNames: widget.connectionDisplayNames,
                tiktokDraftCaptionIncluded: widget.tiktokDraftCaptionIncluded,
                reminderPlatforms: widget.reminderPlatforms,
                automaticFirstCommentPlatforms:
                    widget.automaticFirstCommentPlatforms,
                coverResult: draft.cover?.toEditorResult(),
                videoAspectLabel: draft.videoWidth == null ||
                        draft.videoHeight == null
                    ? null
                    : videoAspectLabel(
                        width: draft.videoWidth!, height: draft.videoHeight!),
                showSchedule: item.isAccepted,
                previewButtonKey:
                    ValueKey('clip-group-preview-${item.draftId}'),
                // Channels are edited on the wizard's channels step, under
                // this sheet, so the sheet closes first.
                onEditPlatforms: _owned && !_actionBusy && editPlatforms != null
                    ? () {
                        Navigator.pop(sheetContext);
                        editPlatforms();
                      }
                    : null,
                onPreview:
                    _owned && !_actionBusy ? () => _preview(item) : null),
            Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    key: ValueKey('clip-group-cover-${item.draftId}'),
                    onPressed: _editable(item)
                        ? () => _edit(item, ClipGroupEditSection.cover)
                        : null,
                    child: PostDeeBalancedWrap(child: Text(_text('หน้าปก', 'Cover'))))),
            if (item.isAccepted)
              PostDeeBalancedWrap(child: Text(_text('PostDee รับแล้ว ไม่ต้องส่งอีก',
                  'Received by PostDee. No need to send again.'))),
            if (_hasReceipt(item))
              PostDeeBalancedWrap(child: Text(_text('จะเช็กก่อนว่าส่งไปหรือยัง เพื่อไม่ส่งซ้ำ',
                  'We check first so it is not sent twice.'))),
          ] else
            _confirmCard(item),
        ]);
  }

  /// Fills every part the helper may change, in row order, from one start
  /// time and spacing. The seller can still change any part afterwards.
  Future<void> _openSetTime() async {
    if (!_owned ||
        _actionBusy ||
        _navigating ||
        _openPartId != null ||
        _settingSetTime ||
        _group.deliveryMode != ClipGroupDeliveryMode.scheduled) {
      return;
    }
    if (!await _loadSchedulePolicy() || !mounted || !_owned) return;
    final targets = _setTimeTargets;
    if (targets.length < 2) return;
    setState(() => _settingSetTime = true);
    List<DateTime>? times;
    try {
      times = await showClipGroupScheduleFillSheet(
        context: context,
        partLabels: [for (final item in targets) _label(item)],
        firstScheduledAt: targets.first.scheduledAt,
        now: widget.now,
        schedulePlan: _subscription?.plan,
        scheduleMaxAheadDays: _subscription?.maxScheduleAheadDays,
        scheduleAvailable: _quota?.canSchedule,
        pickDate: widget.pickDate,
        pickTime: widget.pickTime,
      );
    } finally {
      if (mounted) setState(() => _settingSetTime = false);
    }
    if (times == null || !mounted || !_owned || _actionBusy || _navigating) {
      return;
    }
    final current = _setTimeTargets;
    var unchanged = current.length == times.length;
    for (var index = 0; unchanged && index < current.length; index++) {
      unchanged = current[index].draftId == targets[index].draftId;
    }
    if (!unchanged) return;
    // Time kept moving while the sheet was open.
    final now = widget.now();
    final plan = _subscription?.plan;
    final maxAheadDays = _subscription?.maxScheduleAheadDays;
    if (times.any((at) => !at.isAfter(now))) {
      setState(() => _error =
          localizeReviewMessage(context, 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต'));
      return;
    }
    if (times.any((at) => !isPostScheduleWithinLimit(
        scheduledAt: at, now: now, plan: plan, maxAheadDays: maxAheadDays))) {
      setState(() => _error = postScheduleLimitMessage(plan,
          maxAheadDays: maxAheadDays,
          languageCode: postDeeLanguageCode(context)));
      return;
    }
    final chosen = times;
    setState(() {
      for (var index = 0; index < current.length; index++) {
        final id = current[index].draftId;
        final local = chosen[index].toLocal();
        _dates[id] = DateTime(local.year, local.month, local.day);
        _times[id] = TimeOfDay(hour: local.hour, minute: local.minute);
        _setItemSchedule(id);
      }
      _error = null;
    });
  }

  Widget _deliveryChoices() => RadioGroup<ClipGroupDeliveryMode>(
      groupValue: _group.deliveryMode,
      onChanged: (mode) async {
        if (mode == null || _actionBusy || !_owned || _hasUnresolved) return;
        if (mode == ClipGroupDeliveryMode.scheduled &&
            !await _loadSchedulePolicy()) {
          return;
        }
        if (!mounted || !_owned) return;
        setState(() => _group = _group.copyWith(deliveryMode: mode));
        _dirty = true;
      },
      child: PostDeeCard(
          child: Column(children: [
        RadioListTile<ClipGroupDeliveryMode>(
            key: const ValueKey('clip-group-mode-scheduled'),
            enabled: !_hasUnresolved && _owned && !_actionBusy,
            value: ClipGroupDeliveryMode.scheduled,
            title: PostDeeBalancedWrap(child: Text(
                _text('ตั้งเวลาแยกแต่ละคลิป', 'Schedule each clip separately')))),
        RadioListTile<ClipGroupDeliveryMode>(
            key: const ValueKey('clip-group-mode-immediate'),
            enabled: !_hasUnresolved && _owned && !_actionBusy,
            value: ClipGroupDeliveryMode.immediate,
            title: PostDeeBalancedWrap(child: Text(_text('โพสต์ทั้งหมดเลย', 'Post all now')))),
      ])));
  Widget _scheduleCard(ClipGroupItem item) {
    final date = _dates[item.draftId];
    final time = _times[item.draftId];
    return PostDeeCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PostDeeBalancedWrap(child: Text(
          '${_label(item)} · ${_platforms(item).map((p) => p.localizedLabel(postDeeLanguageCode(context))).join(' · ')}',
          style: Theme.of(context).textTheme.titleSmall)),
      const SizedBox(height: AppTheme.spaceSm),
      if (item.isAccepted)
        PostDeeBalancedWrap(child: Text(_acceptedTime(item)))
      else if (_group.deliveryMode == ClipGroupDeliveryMode.immediate)
        PostDeeBalancedWrap(child: Text(_text('ส่งทันทีหลังยืนยัน', 'Sends as soon as you confirm')))
      else if (_retimeNote(item) case final note?) ...[
        note,
        const SizedBox(height: AppTheme.spaceSm),
      ],
      Wrap(spacing: AppTheme.spaceSm, runSpacing: AppTheme.spaceSm, children: [
        PostDeePressFeedback(child: OutlinedButton(
            key: ValueKey('clip-group-date-${item.draftId}'),
            onPressed: _scheduleEditable(item) &&
                    _group.deliveryMode == ClipGroupDeliveryMode.scheduled
                ? () => _pickDate(item)
                : null,
            child: PostDeeBalancedWrap(child: Text(date == null
                ? _text('เลือกวันส่ง', 'Choose date')
                : clipGroupDate(context, date))))),
        PostDeePressFeedback(child: OutlinedButton(
            key: ValueKey('clip-group-time-${item.draftId}'),
            onPressed: _scheduleEditable(item) &&
                    date != null &&
                    _group.deliveryMode == ClipGroupDeliveryMode.scheduled
                ? () => _pickTime(item)
                : null,
            child: PostDeeBalancedWrap(child: Text(time == null
                ? _text('เลือกเวลาส่ง', 'Choose time')
                : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}')))),
      ]),
    ]));
  }

  String _acceptedTime(ClipGroupItem item) => item.acceptedScheduledAt == null
      ? _text('PostDee รับแล้ว · ส่งทันที', 'Received by PostDee · Sending now')
      : clipGroupDateTime(context, item.acceptedScheduledAt!);
  Widget _confirmCard(ClipGroupItem item) {
    final draft = _drafts[item.draftId];
    final at = _group.deliveryMode == ClipGroupDeliveryMode.scheduled
        ? item.scheduledAt
        : null;
    return PostDeeCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PostDeeBalancedWrap(child: Text(_label(item), style: Theme.of(context).textTheme.titleSmall)),
      if (widget.embeddedInWizard) ...[
        Wrap(spacing: AppTheme.spaceSm, children: [
          TextButton(
              key: ValueKey('clip-group-preview-${item.draftId}'),
              onPressed: draft != null && _owned && !_actionBusy
                  ? () => _preview(item)
                  : null,
              child: PostDeeBalancedWrap(child: Text(_text('ดูคลิป', 'Preview')))),
          TextButton(
              key: ValueKey('clip-group-cover-${item.draftId}'),
              onPressed: _editable(item)
                  ? () => _edit(item, ClipGroupEditSection.cover)
                  : null,
              child: PostDeeBalancedWrap(child: Text(_text('หน้าปก', 'Cover')))),
        ]),
      ],
      PostDeeBalancedWrap(child: Text(item.isAccepted
          ? _acceptedTime(item)
          : at == null
              ? _text('โพสต์เลย', 'Post now')
              : clipGroupDateTime(context, at))),
      const SizedBox(height: AppTheme.spaceSm),
      for (final platform in _platforms(item)) ...[
        PostDeeBalancedWrap(child: Text(platform.localizedLabel(postDeeLanguageCode(context)), style: Theme.of(context).textTheme.titleSmall)),
        PostDeeBalancedWrap(child: Text(
            widget.connectionDisplayNames[platform]?.trim().isNotEmpty == true
                ? widget.connectionDisplayNames[platform]!
                : _text('ยังอ่านชื่อบัญชีไม่ได้',
                    "Couldn't read the account name yet"),
            style: TextStyle(color: AppTheme.textSecondary))),
        if (draft != null) ...[
          PostDeeBalancedWrap(child: Text(_sentSettings(item, draft)
              .effectiveCaption(platform, _caption(item)))),
          PostDeeBalancedWrap(child: Text(localizeReviewMessage(
              context,
              publishReviewOutcomeFor(platform,
                      settings: draft.platformSettings
                          .resolvedForCaption(_caption(item)),
                      scheduledAt: at) ??
                  ''))),
        ],
        const SizedBox(height: AppTheme.spaceSm),
      ],
      if (item.isAccepted)
        PostDeeBalancedWrap(child: Text(_text(
            'PostDee รับแล้ว ไม่ต้องส่งอีก', 'Received by PostDee. No need to send again.'))),
      if (_hasReceipt(item))
        PostDeeBalancedWrap(child: Text(_text('จะเช็กก่อนว่าส่งไปหรือยัง เพื่อไม่ส่งซ้ำ',
            'We check first so it is not sent twice.'))),
    ]));
  }

  List<Widget> _resultWidgets() => [
        PostDeeBalancedWrap(child: Text(
            _group.isComplete
                ? _text('PostDee รับครบทั้งชุดแล้ว',
                    'PostDee has the whole set')
                : _text('ผลของแต่ละตอน', 'Results for each part'),
            key: const ValueKey('clip-group-result'),
            style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: AppTheme.spaceMd),
        PostDeeBalancedWrap(child: Text(
            _text(
                'PostDee รับคลิปเหล่านี้แล้ว แต่ยังไม่ได้ยืนยันว่าขึ้นครบทุกช่องทาง ดูสถานะล่าสุดในรายละเอียดโพสต์',
                'PostDee has these clips. That does not mean they are live on every channel yet. Open post details for the latest status.'),
            style: TextStyle(color: AppTheme.textSecondary))),
        const SizedBox(height: AppTheme.spaceMd),
        for (final item in _listedActiveItems) ...[
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: item.isAccepted && _justCompleted && _group.isComplete
                  ? _ArrivedSuccessMark(
                      id: item.draftId, played: _successMarksPlayed)
                  : Icon(item.isAccepted
                      ? Icons.check_circle_outline
                      : Icons.pending_outlined),
              title: PostDeeBalancedWrap(child: Text(
                  '${_label(item)} · ${_platforms(item).map((p) => p.localizedLabel(postDeeLanguageCode(context))).join(' · ')}')),
              subtitle: item.isAccepted
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          PostDeeBalancedWrap(child: Text(clipGroupReceiptStatusText(context, item))),
                          if (item.acceptedScheduledAt != null)
                            PostDeeBalancedWrap(child: Text(_acceptedTime(item))),
                          if (_group
                              .effectivePlatformApiValues(item)
                              .contains('TIKTOK'))
                            PostDeeBalancedWrap(child: Text(_text(
                                'หากส่งเป็นร่างใน TikTok ให้ดูวิธีเผยแพร่ต่อในรายละเอียดโพสต์',
                                'If sent as a TikTok draft, open post details to continue publishing.'))),
                          TextButton(
                            key: ValueKey(
                                'clip-group-view-post-${item.draftId}'),
                            onPressed: !_owned || _actionBusy
                                ? null
                                : () => _openAcceptedPost(item),
                            child: PostDeeBalancedWrap(child: Text(_text('ดูสถานะและขั้นตอนต่อไป',
                                'View status and next steps'))),
                          ),
                        ])
                  : PostDeeBalancedWrap(child: Text(_text('PostDee ยังไม่ได้รับ ดูรายการโพสต์ก่อนลองใหม่',
                      'Not received by PostDee yet. Check your post list before trying again.')))),
        ],
      ];

  void _openAcceptedPost(ClipGroupItem item) {
    final id = item.acceptedPostId;
    if (!_owned || _actionBusy || id == null || id.trim().isEmpty) return;
    final open = widget.onOpenPost;
    if (open != null) {
      open(id);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PostDetailLoaderScreen(postId: id)));
    }
  }

  Widget _submissionProgress(ClipGroupSubmissionProgress progress) {
    final item = _group.items
        .where((item) => item.draftId == progress.itemDraftId)
        .firstOrNull;
    final activity = clipGroupActivityText(context, progress);
    final fraction = progress.fraction;
    final value = fraction != null && fraction.isFinite
        ? fraction.clamp(0.0, 1.0).toDouble()
        : null;
    final clips = _group.activeItems;
    final accepted = {
      for (final clip in clips)
        if (clip.isAccepted || _acceptedThisRun.contains(clip.draftId))
          clip.draftId,
    };
    final working = progress.stage != ClipGroupSubmissionStage.accepted &&
        progress.stage != ClipGroupSubmissionStage.done &&
        progress.stage != ClipGroupSubmissionStage.stopped;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipGroupSendArt(
        clipIds: [for (final clip in clips) clip.draftId],
        acceptedIds: accepted,
        activeId: working ? progress.itemDraftId : null,
        fraction: value,
      ),
      const SizedBox(height: AppTheme.spaceSm),
      // With a measured value the active tile is the one moving indicator,
      // so the value is read out here instead of from the bar.
      Semantics(
        container: true,
        value: value == null ? null : '${(value * 100).round()}%',
        child: PostDeeBalancedWrap(child: Text(item == null ? activity : '$activity · ${_label(item)}',
            key: const ValueKey('clip-group-progress-label'))),
      ),
      const SizedBox(height: AppTheme.spaceXs),
      // The bar keeps its slot either way so the footer never changes height.
      SizedBox(
        height: _progressBarHeight,
        child: value == null
            ? const LinearProgressIndicator(
                key: ValueKey('clip-group-stage-progress'),
                minHeight: _progressBarHeight)
            : null,
      ),
      const SizedBox(height: AppTheme.spaceXs),
      PostDeeBalancedWrap(child: Text(_text('PostDee รับแล้ว ${progress.completed}/${progress.total}',
          'Received by PostDee: ${progress.completed}/${progress.total}'))),
      PostDeeBalancedWrap(child: Text(clipGroupSendNotice(context),
          style: TextStyle(color: AppTheme.textSecondary))),
      const SizedBox(height: AppTheme.spaceSm),
    ]);
  }

  Widget _footer(String? confirmation) => DecoratedBox(
      decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border(top: BorderSide(color: AppTheme.borderSoft))),
      child: SafeArea(
          top: false,
          child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_progress != null &&
                        _busy &&
                        widget.showsSendProgress)
                      _submissionProgress(_progress!),
                    if (_stage == 0 && !_result)
                      PostDeeBalancedWrap(child: Text(
                          _text(
                              'เขียนแคปชั่นแล้ว $_captionCount / ${_group.items.length} คลิป',
                              '$_captionCount / ${_group.items.length} clips have captions'),
                          style: TextStyle(color: AppTheme.textSecondary))),
                    if (_pending.isNotEmpty && _quota?.unlimitedPosts != true)
                      PostDeeBalancedWrap(child: Text(
                          _text('ครั้งนี้ใช้ $_freshUnits เครดิตโพสต์',
                              'This send uses $_freshUnits post ${_freshUnits == 1 ? 'credit' : 'credits'}'),
                          style: Theme.of(context).textTheme.titleMedium)),
                    if (_hasUnresolved && _quota?.unlimitedPosts != true)
                      PostDeeBalancedWrap(child: Text(
                          _text(
                              'คลิปที่ PostDee รับแล้วไม่ใช้เครดิตโพสต์ซ้ำ คลิปที่ยังไม่ได้รับอาจใช้เครดิตโพสต์เมื่อส่งอีกครั้ง',
                              'Clips PostDee already has use no more post credits. Clips it has not received may use post credits when you send again.'),
                          style: TextStyle(color: AppTheme.textSecondary))),
                    if (_checking && _pending.isNotEmpty)
                      PostDeeBalancedWrap(child: Text(_text('กำลังตรวจเครดิตโพสต์...', 'Checking post credits...')))
                    else if (_quota != null && _pending.isNotEmpty)
                      PostDeeBalancedWrap(child: Text(
                          _quota!.unlimitedPosts
                              ? _text('โพสต์ไม่จำกัด', 'Unlimited posts')
                              : _text('คงเหลือ ${_available(_quota!)} เครดิตโพสต์',
                                  _available(_quota!) == 1
                                      ? '1 post credit left'
                                      : '${_available(_quota!)} post credits left'),
                          style: TextStyle(color: AppTheme.textSecondary)))
                    else if (_quotaFailed && _pending.isNotEmpty)
                      TextButton(
                          onPressed: _actionBusy ? null : _loadQuota,
                          child: PostDeeBalancedWrap(child: Text(
                              _text('ตรวจอีกครั้ง', 'Check again')))),
                    const SizedBox(height: AppTheme.spaceSm),
                    if (_result)
                      PostDeePressFeedback(child: FilledButton(
                          key: const ValueKey('clip-group-result-next'),
                          onPressed: _actionBusy || !_owned
                              ? null
                              : _pending.isEmpty
                                  ? _back
                                  : () {
                                      setState(() => _result = false);
                                    },
                          child: PostDeeBalancedWrap(child: Text(_pending.isEmpty
                              ? _text(
                                  'กลับไปเลือกคลิป', 'Back to video selection')
                              : _text('ตรวจคลิปที่เหลือ',
                                  'Review the remaining clips')))))
                    else if (_stage < 2)
                      PostDeePressFeedback(child: FilledButton(
                          key: const ValueKey('clip-group-next'),
                          onPressed: _actionBusy || _navigating || !_owned
                              ? null
                              : _next,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: AppTheme.spaceSm),
                              child: PostDeeBalancedWrap(child: Text(
                                  _stage == 0
                                      ? _text('ถัดไป: เลือกเวลาส่ง',
                                          'Next: Choose posting times')
                                      : _text('ถัดไป: ตรวจและยืนยัน',
                                          'Next: Review and confirm'),
                                  textAlign: TextAlign.center)))))
                    else
                      PostDeePressFeedback(child: FilledButton(
                          key: const ValueKey('clip-group-confirm'),
                          onPressed: _actionBusy ||
                                  _navigating ||
                                  _checking ||
                                  confirmation != null ||
                                  _pending.isEmpty
                              ? null
                              : _submit,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: AppTheme.spaceSm),
                              child: PostDeeBalancedWrap(child: Text(_confirmLabel,
                                  textAlign: TextAlign.center))))),
                    if (!_result)
                      TextButton(
                          key: const ValueKey('clip-group-save'),
                          onPressed: _actionBusy || _navigating || !_owned
                              ? null
                              : () => _save(feedback: true),
                          child: PostDeeBalancedWrap(child: Text(
                              _text('เก็บร่างทั้งชุด',
                                  'Save the set as a draft'),
                              textAlign: TextAlign.center))),
                  ]))));
  Widget _notice(String message) => PostDeeBalancedWrap(child: Text(message,
      style: TextStyle(color: Theme.of(context).colorScheme.error)));
}

/// Height of the set's progress bar slot (Material's default bar height).
const _progressBarHeight = 4.0;

/// A result row's mark for a set that just became fully accepted: the
/// success mark plays the first time row [id] is built and is settled on any
/// later build of a new row (after scrolling away), so it plays once.
class _ArrivedSuccessMark extends StatefulWidget {
  const _ArrivedSuccessMark({required this.id, required this.played});
  final String id;
  final Set<String> played;
  @override
  State<_ArrivedSuccessMark> createState() => _ArrivedSuccessMarkState();
}

class _ArrivedSuccessMarkState extends State<_ArrivedSuccessMark> {
  late final bool _animate = widget.played.add(widget.id);
  @override
  Widget build(BuildContext context) => PostDeeSuccessMark(
        key: ValueKey('clip-group-result-mark-${widget.id}'),
        // The size of the static icon it replaces, so the row keeps its
        // layout.
        size: 24,
        animate: _animate,
      );
}

class _KeepSharedCaptionEditorAlive extends StatefulWidget {
  const _KeepSharedCaptionEditorAlive({super.key, required this.child});
  final Widget child;
  @override
  State<_KeepSharedCaptionEditorAlive> createState() =>
      _KeepSharedCaptionEditorAliveState();
}

class _KeepSharedCaptionEditorAliveState
    extends State<_KeepSharedCaptionEditorAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _ClipGroupCaptionDialog extends StatefulWidget {
  const _ClipGroupCaptionDialog(
      {required this.initialCaption, required this.ownerSession});
  final String initialCaption;
  final AuthSessionBinding ownerSession;
  @override
  State<_ClipGroupCaptionDialog> createState() =>
      _ClipGroupCaptionDialogState();
}

class _ClipGroupCaptionDialogState extends State<_ClipGroupCaptionDialog> {
  late final _controller = TextEditingController(text: widget.initialCaption);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PostDeeAuthSessionStore.instance,
        builder: (context, _) => AlertDialog(
          scrollable: true,
          title: PostDeeBalancedWrap(child: Text(clipGroupText(
              context, 'แคปชั่นเฉพาะคลิปนี้', 'Caption for this clip'))),
          content: widget.ownerSession.isCurrent
              ? TextField(
                  key: const ValueKey('clip-group-caption-input'),
                  controller: _controller,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                      labelText: clipGroupText(context, 'แคปชั่น', 'Caption')))
              : PostDeeBalancedWrap(child: Text(clipGroupText(
                  context,
                  'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
                  'You switched PostDee accounts. Please reopen this set.'))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: PostDeeBalancedWrap(child: Text(clipGroupText(context, 'ยกเลิก', 'Cancel')))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('clip-group-caption-apply'),
                onPressed: widget.ownerSession.isCurrent
                    ? () => Navigator.pop(context, _controller.text)
                    : null,
                child: PostDeeBalancedWrap(child: Text(clipGroupText(
                    context, 'ใช้แคปชั่นนี้', 'Use this caption')))))
          ],
        ),
      );
}
