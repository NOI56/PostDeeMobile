import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../notifications/post_result_signal.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_toast.dart';
import 'reminder_clip_downloader.dart';
import 'reminder_share_channel.dart';
import 'reminder_status.dart';

/// Where a member finishes a reminder post (reminder channels, 2026-12-16).
///
/// Opened from the `post_reminder` push, a post's reminder card and the
/// Home card. For each reminder channel it shows the caption and, on an
/// Android phone, one button that downloads the clip, copies the caption
/// and hands the clip to the Instagram or Facebook app
/// ([ReminderShareChannel.handOff]); the next step then depends on how the
/// clip got there. The member comes back and says "posted" or "didn't
/// post". The website and the iPhone app show the caption and ask the
/// member to finish on an Android phone.
class ReminderFinishScreen extends StatefulWidget {
  const ReminderFinishScreen({
    super.key,
    required this.postId,
    this.apiClient,
    this.shareChannel,
    this.downloader,
    this.scheduledAt,
  });

  final String postId;
  final PostDeeApiClient? apiClient;
  final ReminderShareChannel? shareChannel;
  final ReminderClipDownloader? downloader;

  /// When a reminder still waiting goes out, when the caller knows it.
  final DateTime? scheduledAt;

  @override
  State<ReminderFinishScreen> createState() => _ReminderFinishScreenState();
}

/// One channel's work on this screen.
class _ChannelWork {
  bool downloading = false;
  double? progress;
  bool downloadFailed = false;
  File? clip;
  ReminderHandOff? handOff;
  bool answering = false;
}

class _ReminderFinishScreenState extends State<ReminderFinishScreen> {
  final _sessions = PostDeeAuthSessionStore.instance;
  late final PostDeeApiClient _api = widget.apiClient ?? PostDeeApiClient();
  late final ReminderShareChannel _share =
      widget.shareChannel ?? ReminderShareChannel();
  late final ReminderClipDownloader _downloader =
      widget.downloader ?? HttpReminderClipDownloader();
  late final String? _owner = _sessions.session.stableUserId;

  PostReminders? _reminders;
  bool _loading = true;
  bool _loadFailed = false;
  bool _ownerChanged = false;
  int _generation = 0;
  final _work = <String, _ChannelWork>{};
  String? _copiedPlatform;
  Timer? _copiedTimer;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  bool get _current =>
      mounted && !_ownerChanged && _owner == _sessions.session.stableUserId;

  _ChannelWork _workFor(String platform) =>
      _work.putIfAbsent(platform, _ChannelWork.new);

  @override
  void initState() {
    super.initState();
    _sessions.addListener(_handleSessionChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _sessions.removeListener(_handleSessionChanged);
    _copiedTimer?.cancel();
    super.dispose();
  }

  void _handleSessionChanged() {
    if (_owner == _sessions.session.stableUserId || _ownerChanged) return;
    _generation++;
    setState(() {
      _ownerChanged = true;
      _reminders = null;
      _loading = false;
    });
  }

  Future<void> _load({bool quiet = false}) async {
    if (_ownerChanged) return;
    final generation = ++_generation;
    if (!quiet) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final reminders = await _api.loadPostReminders(widget.postId);
      if (!_current || generation != _generation) return;
      setState(() {
        _reminders = reminders;
        _loadFailed = false;
      });
      for (final reminder in reminders.reminders) {
        if (reminder.state.isFinal) unawaited(_forgetClip(reminder.platform));
      }
    } catch (_) {
      if (!_current || generation != _generation) return;
      // A quiet refresh keeps what is on screen.
      if (!quiet || _reminders == null) setState(() => _loadFailed = true);
    } finally {
      if (_current && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  /// The clip of a finished channel is not needed again.
  Future<void> _forgetClip(String platform) async {
    final work = _work[platform];
    final clip = work?.clip;
    if (work == null || clip == null) return;
    work.clip = null;
    await _downloader.delete(clip);
  }

  Future<void> _copyCaption(PostReminder reminder) async {
    try {
      await Clipboard.setData(ClipboardData(text: reminder.caption));
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copiedPlatform = reminder.platform);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedPlatform = null);
    });
  }

  ReminderTarget _targetOf(PostReminder reminder) =>
      reminder.platform == 'FACEBOOK_REELS'
          ? ReminderTarget.facebook
          : ReminderTarget.instagram;

  /// Downloads the clip when needed, then hands it and the caption over.
  Future<void> _handOff(PostReminder reminder) async {
    final work = _workFor(reminder.platform);
    if (work.downloading || work.answering) return;
    var clip = work.clip;
    if (clip != null && !await clip.exists()) clip = null;
    if (clip == null) {
      final url = reminder.videoDownloadUrl;
      if (url == null) {
        // PostDee no longer keeps the clip: the caption still goes.
        await _copyCaption(reminder);
        return;
      }
      setState(() {
        work.downloading = true;
        work.progress = null;
        work.downloadFailed = false;
      });
      try {
        clip = await _downloader.download(url,
            fileName: _clipFileName(reminder), onProgress: (progress) {
          if (_current) setState(() => work.progress = progress);
        });
      } on ReminderClipDownloadException catch (error) {
        if (!_current) return;
        setState(() {
          work.downloading = false;
          work.downloadFailed = true;
        });
        // An expired link: read the reminders again for a fresh one.
        if (error.expired) unawaited(_load(quiet: true));
        return;
      }
      if (!_current) {
        await _downloader.delete(clip);
        return;
      }
      setState(() {
        work.downloading = false;
        work.clip = clip;
      });
    }
    final handOff = await _share.handOff(
        clip: clip, caption: reminder.caption, target: _targetOf(reminder));
    if (!_current) return;
    setState(() => work.handOff = handOff);
  }

  String _clipFileName(PostReminder reminder) {
    final id = widget.postId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final short = id.length > 12 ? id.substring(0, 12) : id;
    final platform = reminder.platform == 'FACEBOOK_REELS' ? 'fb' : 'ig';
    return 'postdee_${platform}_$short.mp4';
  }

  Future<bool> _confirmNotPosted(PostReminder reminder) async {
    final app = reminderAppName(reminder.platform);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        String text(String thai, String english) =>
            postDeeText(dialogContext, thai, english);
        return AlertDialog(
          scrollable: true,
          title: PostDeeBalancedWrap(
              child: Text(text('ยืนยันว่ายังไม่ได้โพสต์?',
                  "Confirm you didn't post?"))),
          content: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(text(
                  'PostDee จะบันทึกว่าโพสต์นี้ไม่ได้ขึ้น $app เปลี่ยนคำตอบภายหลังไม่ได้ และเครดิตที่ใช้ไปไม่คืน',
                  "PostDee will record that this post didn't go up on $app. You can't change this later, and the credit used does not come back.")))),
          actions: [
            TextButton(
                key: const ValueKey('reminder-not-posted-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: PostDeeBalancedWrap(
                    child: Text(text('กลับไป', 'Back')))),
            PostDeePressFeedback(
                child: FilledButton(
                    key: const ValueKey('reminder-not-posted-confirm'),
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: PostDeeBalancedWrap(
                        child: Text(text('ยืนยัน ยังไม่ได้โพสต์',
                            "Yes, I didn't post"))))),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _answer(PostReminder reminder, ReminderResult result) async {
    final work = _workFor(reminder.platform);
    if (work.answering || work.downloading) return;
    if (result == ReminderResult.notPosted &&
        !await _confirmNotPosted(reminder)) {
      return;
    }
    if (!_current) return;
    setState(() => work.answering = true);
    try {
      final answer = await _api.sendReminderResult(
          widget.postId, reminder.platform, result);
      if (!_current || !mounted) return;
      _replace(reminder, answer.reminder,
          fallback: result == ReminderResult.posted
              ? ReminderState.posted
              : ReminderState.notPosted);
      // Home, All posts and Calendar read the post's status again.
      PostResultSignal.instance.notify(widget.postId, ownerUserId: _owner);
      unawaited(_forgetClip(reminder.platform));
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          Text(result == ReminderResult.posted
              ? _text('บันทึกแล้ว ว่าคุณโพสต์แล้ว', 'Saved: you posted it.')
              : _text('บันทึกแล้ว ว่ายังไม่ได้โพสต์',
                  "Saved: you didn't post it.")),
          tone: PostDeeToastTone.success));
    } catch (error) {
      if (!_current || !mounted) return;
      if (error is ApiException &&
          (error.code == reminderAlreadyFinishedCode ||
              error.code == reminderNotDueCode)) {
        unawaited(_load(quiet: true));
      }
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          Text(apiErrorMessage(error,
              languageCode: postDeeLanguageCode(context),
              fallbackMessage: _text('บันทึกไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
                  'Could not save. Please try again.'))),
          tone: PostDeeToastTone.error));
    } finally {
      if (_current) setState(() => work.answering = false);
    }
  }

  /// Puts the answer's row in place of [old], keeping what the answer
  /// leaves out.
  void _replace(PostReminder old, PostReminder? fresh,
      {required ReminderState fallback}) {
    final reminders = _reminders;
    if (reminders == null) return;
    final updated = PostReminder(
      platform: old.platform,
      caption: fresh != null && fresh.caption.isNotEmpty
          ? fresh.caption
          : old.caption,
      state: fresh?.state ?? fallback,
      displayName: fresh?.displayName ?? old.displayName,
      accountKind: fresh?.accountKind ?? old.accountKind,
      notifiedAt: fresh?.notifiedAt ?? old.notifiedAt,
      confirmedAt: fresh?.confirmedAt ?? DateTime.now().toUtc(),
    );
    setState(() {
      _reminders = PostReminders(
        postId: reminders.postId,
        postStatus: reminders.postStatus,
        reminders: [
          for (final reminder in reminders.reminders)
            reminder.platform == old.platform ? updated : reminder,
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final reminders = _reminders;
    final appBar = AppBar(
        title: Text(_text('โพสต์ตามการแจ้งเตือน', 'Post your reminder'),
            style: const TextStyle(
                fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700)));
    Widget body;
    if (_ownerChanged) {
      body = _message(_text(
          'คุณเข้าสู่ระบบด้วยบัญชีอื่นแล้ว กรุณาเปิดหน้านี้อีกครั้ง',
          'You are now signed in with another account. Open this screen again.'));
    } else if (reminders == null && _loading) {
      body = PostDeeSkeletonRegion(
        key: const ValueKey('reminder-finish-loading'),
        label: _text('กำลังโหลด', 'Loading'),
        child: ListView(padding: const EdgeInsets.all(AppTheme.spaceLg), children: [
          for (var i = 0; i < 2; i++) ...[
            PostDeeSkeletonLine(style: AppTheme.bodyStrong, widthFactor: .5),
            const SizedBox(height: AppTheme.spaceSm),
            const PostDeeSkeleton(height: 120),
            const SizedBox(height: AppTheme.spaceLg),
          ],
        ]),
      );
    } else if (reminders == null) {
      body = _message(
          _text('โหลดโพสต์ไม่สำเร็จ กรุณาลองใหม่เมื่อมีอินเทอร์เน็ต',
              'Could not load this post. Please try again when you are online.'),
          retry: _loadFailed ? _load : null);
    } else {
      body = RefreshIndicator(
        onRefresh: () => _load(quiet: true),
        child: ListView(
          key: const ValueKey('reminder-finish-list'),
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceMd,
              AppTheme.spaceLg, AppTheme.spaceXl),
          children: [
            PostDeeBalancedWrap(
                child: Text(
                    keepWordsTogether(_text(
                        'PostDee โพสต์ช่องทางเหล่านี้ให้อัตโนมัติไม่ได้ ส่งคลิปกับแคปชั่นไปที่แอป โพสต์เอง แล้วกลับมาบอกผลที่นี่',
                        "PostDee can't post to these channels automatically. Send the clip and caption to the app, post it yourself, then come back and tell PostDee.")),
                    style: AppTheme.labelText)),
            if (!_share.isSupported) ...[
              const SizedBox(height: AppTheme.spaceMd),
              PostDeeNotice(
                key: const ValueKey('reminder-finish-android-only'),
                subtle: true,
                icon: Icons.phone_android,
                color: AppTheme.statusNeutralInk,
                message: _text(
                    'เปิดแอป PostDee บนมือถือ Android เพื่อโพสต์ คลิปกับแคปชั่นรออยู่ที่นั่น',
                    'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.'),
              ),
            ],
            if (reminders.reminders.isEmpty) ...[
              const SizedBox(height: AppTheme.spaceLg),
              PostDeeBalancedWrap(
                  child: Text(
                      _text('โพสต์นี้ไม่มีช่องทางแจ้งเตือน',
                          'This post has no reminder channels.'),
                      style: AppTheme.labelText)),
            ],
            for (final reminder in reminders.reminders) ...[
              const SizedBox(height: AppTheme.spaceLg),
              _card(reminder),
            ],
          ],
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      body: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: SafeArea(child: body)),
    );
  }

  Widget _message(String message, {Future<void> Function()? retry}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLg),
          child: PostDeeNotice(
            key: const ValueKey('reminder-finish-unavailable'),
            icon: Icons.info_outline,
            message: message,
            actionLabel: retry == null ? null : _text('ลองใหม่', 'Try again'),
            onAction: retry == null ? null : () => unawaited(retry()),
          ),
        ),
      );

  SocialPlatform _platformOf(PostReminder reminder) =>
      reminder.platform == 'FACEBOOK_REELS'
          ? SocialPlatform.facebookReels
          : SocialPlatform.instagramReels;

  String _dateTime(DateTime value) =>
      postDeeDateTime(value, languageCode: postDeeLanguageCode(context));

  Widget _card(PostReminder reminder) {
    final languageCode = postDeeLanguageCode(context);
    final kind = reminderKindLabel(languageCode, reminder.accountKind,
        platform: reminder.platform);
    final name = reminder.displayName;
    return PostDeeCard(
      key: ValueKey('reminder-finish-card-${reminder.platform}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            ExcludeSemantics(
                child: SocialPlatformLogo(
                    platform: _platformOf(reminder), size: 32)),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(
                    child: Text(name ?? kind, style: AppTheme.bodyStrong)),
                if (name != null)
                  PostDeeBalancedWrap(
                      child: Text(kind, style: AppTheme.captionText)),
              ],
            )),
            const SizedBox(width: AppTheme.spaceSm),
            _statePill(reminder.state),
          ]),
          const SizedBox(height: AppTheme.spaceMd),
          _captionBox(reminder),
          ..._stateSection(reminder),
        ],
      ),
    );
  }

  Widget _statePill(ReminderState state) {
    final (background, foreground) = switch (state) {
      ReminderState.posted => (AppTheme.statusDoneBackground, AppTheme.statusDoneInk),
      ReminderState.due ||
      ReminderState.waiting =>
        (AppTheme.statusWaitingBackground, AppTheme.statusWaitingInk),
      ReminderState.expired ||
      ReminderState.notSent =>
        (AppTheme.statusProblemBackground, AppTheme.statusProblemInk),
      ReminderState.notPosted =>
        (AppTheme.statusNeutralBackground, AppTheme.statusNeutralInk),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.pillRadius)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          reminderStateText(state, postDeeLanguageCode(context)),
          key: ValueKey('reminder-finish-state-${state.apiValue}'),
          style: TextStyle(
              fontSize: AppTheme.fontMicro,
              fontWeight: FontWeight.w700,
              color: foreground),
        ),
      ),
    );
  }

  Widget _captionBox(PostReminder reminder) {
    final copied = _copiedPlatform == reminder.platform;
    final empty = reminder.caption.trim().isEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glassDeep,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceXs, AppTheme.spaceXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppTheme.spaceSm),
              child: empty
                  ? Text(_text('ไม่มีแคปชั่น', 'No caption'),
                      style: AppTheme.captionText)
                  : Text(reminder.caption,
                      key: ValueKey('reminder-finish-caption-${reminder.platform}'),
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyText),
            ),
            if (!empty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: PostDeePressFeedback(
                  child: TextButton.icon(
                    key: ValueKey('reminder-finish-copy-${reminder.platform}'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => unawaited(_copyCaption(reminder)),
                    icon: PostDeeCopyIcon(copied: copied),
                    label: PostDeeCopyLabel(
                      copied: copied,
                      label: Text(_text('คัดลอกแคปชั่น', 'Copy caption')),
                      copiedLabel: Text(_text('คัดลอกแล้ว', 'Copied')),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _stateSection(PostReminder reminder) {
    Widget line(String text, {Key? key, Color? color}) => Padding(
          padding: const EdgeInsets.only(top: AppTheme.spaceMd),
          child: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(text),
                  key: key,
                  style: color == null
                      ? AppTheme.labelText
                      : AppTheme.labelText.copyWith(color: color))),
        );
    final languageCode = postDeeLanguageCode(context);
    switch (reminder.state) {
      case ReminderState.waiting:
        final at = widget.scheduledAt;
        return [
          line(
              key: const ValueKey('reminder-finish-waiting'),
              at == null
                  ? _text('PostDee จะเตือนเมื่อถึงเวลาโพสต์',
                      'PostDee will remind you when it is time to post.')
                  : _text('PostDee จะเตือนเวลา ${_dateTime(at)}',
                      'PostDee will remind you at ${_dateTime(at)}.')),
        ];
      case ReminderState.due:
        return _dueSection(reminder, line);
      case ReminderState.posted:
        final at = reminder.confirmedAt;
        return [
          line(
              key: const ValueKey('reminder-finish-posted'),
              at == null
                  ? _text('คุณโพสต์แล้ว', 'You posted it.')
                  : _text('คุณโพสต์แล้ว เมื่อ ${_dateTime(at)}',
                      'You posted it on ${_dateTime(at)}.'),
              color: AppTheme.statusDoneInk),
        ];
      case ReminderState.notPosted:
        return [
          line(reminderErrorText(reminderNotPostedError, languageCode)!,
              key: const ValueKey('reminder-finish-not-posted')),
        ];
      case ReminderState.expired:
        return [
          line(reminderErrorText(reminderExpiredError, languageCode)!,
              key: const ValueKey('reminder-finish-expired')),
        ];
      case ReminderState.notSent:
        return [
          line(reminderErrorText(reminderNotSentError, languageCode)!,
              key: const ValueKey('reminder-finish-not-sent')),
        ];
    }
  }

  List<Widget> _dueSection(PostReminder reminder,
      Widget Function(String text, {Key? key, Color? color}) line) {
    final work = _workFor(reminder.platform);
    final app = reminderAppName(reminder.platform);
    final expiresAt = reminder.expiresAt;
    final handOff = work.handOff;
    final busy = work.downloading || work.answering;
    final noClip = reminder.videoDownloadUrl == null && work.clip == null;
    final progress = work.progress;
    return [
      if (expiresAt != null)
        line(_text('ตอบได้ถึง ${_dateTime(expiresAt)}',
            'Answer by ${_dateTime(expiresAt)}.')),
      if (_share.isSupported) ...[
        if (noClip)
          line(
              key: ValueKey('reminder-finish-no-clip-${reminder.platform}'),
              _text(
                  'PostDee ไม่ได้เก็บคลิปนี้แล้ว คัดลอกแคปชั่นแล้วโพสต์จากคลิปในเครื่องของคุณ',
                  'PostDee no longer keeps this clip. Copy the caption and post the clip from your phone.')),
        const SizedBox(height: AppTheme.spaceMd),
        if (work.downloading) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            child: LinearProgressIndicator(
                key: ValueKey('reminder-finish-progress-${reminder.platform}'),
                value: progress,
                minHeight: 6),
          ),
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(
              child: Text(
                  progress == null
                      ? _text('กำลังเตรียมคลิป...', 'Preparing clip...')
                      : _text('กำลังเตรียมคลิป ${(progress * 100).round()}%',
                          'Preparing clip ${(progress * 100).round()}%'),
                  style: AppTheme.captionText)),
        ] else if (!noClip)
          PostDeePressFeedback(
            child: FilledButton(
              key: ValueKey('reminder-finish-hand-off-${reminder.platform}'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: busy ? null : () => unawaited(_handOff(reminder)),
              child: PostDeeBalancedWrap(
                  child: Text(keepWordsTogether(work.downloadFailed
                      ? _text('ลองอีกครั้ง', 'Try again')
                      : handOff == null
                          ? _text('คัดลอกแคปชั่นแล้วเปิด $app',
                              'Copy caption and open $app')
                          : _text('เปิด $app อีกครั้ง', 'Open $app again')))),
            ),
          ),
        if (work.downloadFailed)
          line(
              key: ValueKey('reminder-finish-download-failed-${reminder.platform}'),
              _text('โหลดคลิปไม่สำเร็จ ตรวจอินเทอร์เน็ตแล้วลองอีกครั้ง',
                  'Could not get the clip. Check your internet and try again.'),
              color: AppTheme.statusProblemInk),
        if (handOff != null && !work.downloading)
          line(_nextStep(handOff, app),
              key: ValueKey(
                  'reminder-finish-next-${handOff.path.name}-${reminder.platform}'),
              color: handOff.path == ReminderHandOffPath.failed
                  ? AppTheme.statusProblemInk
                  : null),
      ],
      const SizedBox(height: AppTheme.spaceLg),
      PostDeeBalancedWrap(
          child: Text(
              keepWordsTogether(
                  _text('โพสต์ใน $app แล้วหรือยัง?', 'Did you post it on $app?')),
              style: AppTheme.bodyStrong)),
      const SizedBox(height: AppTheme.spaceSm),
      Wrap(
        spacing: AppTheme.spaceSm,
        runSpacing: AppTheme.spaceSm,
        children: [
          PostDeePressFeedback(
            child: FilledButton.tonal(
              key: ValueKey('reminder-finish-posted-${reminder.platform}'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: busy
                  ? null
                  : () => unawaited(_answer(reminder, ReminderResult.posted)),
              child: work.answering
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : PostDeeBalancedWrap(
                      child: Text(_text('โพสต์แล้ว', 'I posted it'))),
            ),
          ),
          PostDeePressFeedback(
            child: OutlinedButton(
              key: ValueKey('reminder-finish-not-posted-${reminder.platform}'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: busy
                  ? null
                  : () =>
                      unawaited(_answer(reminder, ReminderResult.notPosted)),
              child: PostDeeBalancedWrap(
                  child: Text(_text('ยังไม่ได้โพสต์', "I didn't post"))),
            ),
          ),
        ],
      ),
    ];
  }

  /// What to do after the clip went to [app], by how it got there.
  String _nextStep(ReminderHandOff handOff, String app) {
    final paste = handOff.captionCopied
        ? _text('แคปชั่นคัดลอกไว้แล้ว วางในช่องแคปชั่นแล้วโพสต์',
            'The caption is copied. Paste it in the caption box, then post.')
        : _text('คัดลอกแคปชั่นด้านบน วางในช่องแคปชั่นแล้วโพสต์',
            'Copy the caption above, paste it in the caption box, then post.');
    final back = _text('เสร็จแล้วกลับมากด "โพสต์แล้ว"',
        'Then come back and tap "I posted it".');
    return switch (handOff.path) {
      ReminderHandOffPath.sharedToApp =>
        '${_text('คลิปอยู่ใน $app แล้ว', 'The clip is in $app.')} $paste $back',
      ReminderHandOffPath.savedAndOpenedApp =>
        '${_text('บันทึกคลิปลงคลังรูปแล้ว ใน $app เลือกคลิปล่าสุดจากคลังรูป',
            'The clip is saved to your gallery. In $app, pick the newest clip from your gallery.')} $paste $back',
      ReminderHandOffPath.systemChooser =>
        '${_text('เลือก $app จากรายการแอป', 'Choose $app from the list of apps.')} $paste $back',
      ReminderHandOffPath.failed => _text(
          'ส่งคลิปไปที่แอปไม่สำเร็จ ลองอีกครั้ง หรือคัดลอกแคปชั่นแล้วโพสต์เอง',
          "Couldn't send the clip to an app. Try again, or copy the caption and post it yourself."),
      ReminderHandOffPath.unsupported => _text(
          'เปิดแอป PostDee บนมือถือ Android เพื่อโพสต์ คลิปกับแคปชั่นรออยู่ที่นั่น',
          'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.'),
    };
  }
}
