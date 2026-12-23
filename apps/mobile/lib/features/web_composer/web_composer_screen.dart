import 'dart:async';
import 'dart:math';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../platforms/account_set_picker.dart';
import '../platforms/social_account_choice_sheet.dart'
    show socialAccountSetDefaultLabel, socialAccountSetLabel;
import '../platforms/connections_screen.dart'
    show ConnectionsScreen, connectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../reminders/reminder_status.dart' show postCreditsCharged;
import '../shared/calendar_days.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_haptics.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_time_picker.dart';
import '../shared/postdee_time_zone_note.dart';
import '../uploader/caption_credit_shortage.dart'
    show
        captionBusinessMonthlyCreditsUsedUpEnglishMessage,
        captionBusinessMonthlyCreditsUsedUpMessage;
import '../uploader/caption_fallback_notice.dart';
import '../uploader/caption_localizations.dart' show localizeCaptionMessage;
import '../uploader/caption_quota_strip.dart';
import '../uploader/channel_localizations.dart';
import '../uploader/channel_presets.dart';
import '../uploader/instagram_hashtag_limit.dart';
import '../uploader/platform_caption_fields.dart'
    show CaptionOptionsPreviewSheet;
import '../uploader/platform_publish_preflight.dart';
import '../uploader/platform_publish_settings.dart';
import '../uploader/post_quota_strip.dart';
import '../uploader/publish_schedule_panel.dart';
import '../uploader/first_comment_targets.dart';
import '../uploader/reminder_post_texts_card.dart';
import '../uploader/threads_topic.dart' show threadsCaptionMaxLength;
import '../uploader/tiktok_publishing_settings_sheet.dart';
import '../uploader/uploader_localizations.dart'
    show accountSetUnavailableText, localizeUploaderMessage;
import '../uploader/uploader_screen.dart'
    show aiCaptionStandardTimeLimit, aiCaptionWholeClipMaxBytes;
import 'web_composer_channel_sets.dart';
import 'web_composer_drop_target.dart';
import 'web_composer_file_drop.dart';
import 'web_composer_form_memory.dart';
import 'web_composer_gateway.dart';
import 'web_composer_header.dart';
import 'web_composer_open_send.dart';
import 'web_composer_parts.dart';
import 'web_composer_submit_parts.dart';
import 'web_composer_text.dart';
import 'web_composer_reminder_split.dart';
import 'web_platform_settings_sheet.dart';
import 'web_video_file.dart';

part 'web_composer_form_and_sets.dart';

/// Opens Connect channels from the page; it returns when that page closes.
typedef WebComposerConnectionsOpener = Future<void> Function(
    BuildContext context);

enum _SubmitPhase { idle, preparing, uploading, sending }

/// What the server accepted, shown in place of the form.
class _WebComposerOutcome {
  const _WebComposerOutcome({
    required this.platforms,
    this.scheduledAt,
  });

  final List<SocialPlatform> platforms;
  final DateTime? scheduledAt;
}

/// The website's create-post page: one video file from the computer, the
/// connected channels, a shared caption (typed or written by AI) and post now
/// or a schedule, on one page.
///
/// It is its own page because the phone's composer needs FFmpeg, files on
/// disk, a draft store and native channels that a browser does not have. It
/// reuses the app's public pieces (channel settings sheets, the schedule
/// panel, the credit strips) and the same API requests, and keeps no draft:
/// leaving with a chosen video or a typed caption asks first. Only the
/// caption and the chosen channels are kept on this device while they are
/// written, so a tab closed by accident brings them back
/// ([WebComposerFormMemory]), and the names of a send without an answer, so
/// it is not made twice ([WebComposerOpenSend]).
///
/// It pops `true` once a post was accepted, so the shell refreshes Home and
/// Calendar.
class WebComposerScreen extends StatefulWidget {
  const WebComposerScreen({
    super.key,
    required this.gateway,
    this.pickVideoFile = pickWebVideoFile,
    this.probeVideo = probeWebVideo,
    this.listenForFileDrops = listenForWebComposerFileDrops,
    this.openConnections,
    this.onOpenCalendar,
    this.initialScheduleDate,
    this.initialAccountSet,
    this.initialAccountSetRequired = false,
    this.initialCaption,
    this.initialPlatformApiValues = const {},
    this.initialPlatformSettings,
    this.formStore = const SharedPreferencesWebComposerFormStore(),
    this.now = DateTime.now,
  });

  final WebComposerGateway gateway;
  final WebVideoFilePicker pickVideoFile;
  final WebVideoProber probeVideo;

  /// Video files dragged onto the page go through the same checks as a
  /// picked file (competitor study 2026-12-22).
  final WebComposerFileDropListener listenForFileDrops;

  /// Defaults to pushing [ConnectionsScreen].
  final WebComposerConnectionsOpener? openConnections;

  /// Called right before the page closes from "ดูในปฏิทิน".
  final VoidCallback? onOpenCalendar;

  /// A day Calendar asked for; the time is chosen on the page.
  final DateTime? initialScheduleDate;
  final int? initialAccountSet;

  /// "Post again": [initialAccountSet] is the earlier post's set. The page
  /// posts only there; while it cannot post, the page asks the member to
  /// choose an account instead of using the primary set (review 2026-12-10).
  final bool initialAccountSetRequired;

  /// "Post again" prefill: the caption, channels and their settings.
  final String? initialCaption;
  final Set<String> initialPlatformApiValues;
  final PlatformPublishSettings? initialPlatformSettings;

  /// Where the unfinished caption and channels are kept on this device.
  final WebComposerFormStore formStore;
  final DateTime Function() now;

  @override
  State<WebComposerScreen> createState() => _WebComposerScreenState();
}

class _WebComposerScreenState extends State<WebComposerScreen> {
  final _caption = TextEditingController();
  late String _captionSeen = widget.initialCaption ?? '';

  // Sends without an answer, the last one first, kept on this device with the
  // form. Trying one again goes under the same name, so a response lost on
  // the way back can never create a second post or charge twice.
  List<WebComposerOpenSend> _openSends = const [];
  // The question what became of them, on its way.
  Future<_OpenSendsAnswer>? _asking;
  // Those that did arrive, by name, each with the channels it did not reach.
  // Said above the caption.
  Map<String, Set<SocialPlatform>> _arrivedSends = const {};

  XFile? _file;
  int? _fileSize;
  String? _contentType;
  WebVideoProbe? _probe;
  bool _probing = false;
  String? _videoError;
  int _videoGeneration = 0;
  // A file from the computer is being dragged over the page.
  bool _fileDragging = false;

  // A finished upload of [_uploadedFile], reused by a retry.
  UploadResult? _uploaded;
  XFile? _uploadedFile;

  List<SocialConnectionResult>? _connections;
  bool _loadingConnections = true;
  bool _connectionsFailed = false;
  int _connectionsGeneration = 0;
  bool _initialPlatformsApplied = false;
  int? _chosenAccountSet;
  // The set "post again" must post to, until the member chooses one.
  int? _requiredAccountSet;

  final Set<SocialPlatform> _selected = {};
  late PlatformPublishSettings _settings;
  final Set<SocialPlatform> _settingsSaved = {};
  TikTokPublishingOptionsResult? _tikTokOptions;
  String? _tikTokSavedBinding;
  bool _settingsOpen = false;

  SubscriptionStatusResult? _subscription;
  CaptionQuotaResult? _captionQuota;

  bool _generatingCaption = false;
  int _captionGeneration = 0;
  String? _aiNote;
  String? _aiError;
  // The last AI caption paid for on this video; it opens again for free.
  ({String caption, String youtubeTitle})? _aiResult;

  bool _scheduled = false;
  DateTime? _scheduleDate;
  TimeOfDay? _scheduleTime;
  String? _scheduleError;
  // The time this page brought back. While it still shows, it goes with the
  // rest of what came back.
  DateTime? _broughtBackTime;

  _SubmitPhase _phase = _SubmitPhase.idle;
  // The channels and account of the Post under way. A channel list read
  // meanwhile changes the form, never what was pressed.
  ({List<SocialPlatform> platforms, int? accountSet})? _pressed;
  double? _uploadFraction;
  bool _cancelRequested = false;
  int _submitGeneration = 0;
  String? _submitError;
  String? _submitNote;
  bool _submitErrorOffersCalendar = false;

  _WebComposerOutcome? _result;
  bool _postedSomething = false;

  // The account's saved channel sets, applied here and edited on the phone.
  List<ChannelPresetResult> _channelPresets = const [];
  String? _channelSetNotice;
  Set<SocialPlatform> _channelSetNoticeSelection = const {};

  // The caption and channels kept on this device for a tab closed by
  // accident. [_pendingRestore] holds channels brought back before the
  // channel list arrived; [_restoredWithChannels] is non-null while the
  // "brought back" line shows. [_formerClipBytes] is the clip this form had
  // while none is chosen: at the earlier visit, or before a file that could
  // not be read.
  late final WebComposerFormMemory _formMemory;
  WebComposerSavedForm? _pendingRestore;
  bool? _restoredWithChannels;
  int? _formerClipBytes;
  // The page closes, which takes a moment: nothing is kept or told any more.
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _settings = _initialSettings(widget.initialPlatformSettings);
    _caption.text = widget.initialCaption ?? '';
    _caption.addListener(_captionChanged);
    _chosenAccountSet = widget.initialAccountSet;
    if (widget.initialAccountSetRequired) {
      _requiredAccountSet = widget.initialAccountSet;
    }
    _scheduleDate = _requestedDay();
    _formMemory = WebComposerFormMemory.forCurrentSession(widget.formStore);
    // "Post again" opens with its own content; a fresh page brings back
    // what an earlier visit left unfinished.
    unawaited(_restoreForm(
        bringBack: widget.initialCaption == null &&
            widget.initialPlatformApiValues.isEmpty &&
            !widget.initialAccountSetRequired));
    unawaited(_loadConnections());
    unawaited(_loadSubscription());
    unawaited(_loadChannelPresets());
  }

  @override
  void dispose() {
    _videoGeneration++;
    _submitGeneration++;
    _captionGeneration++;
    _cancelRequested = true;
    _caption.removeListener(_captionChanged);
    _caption.dispose();
    unawaited(_probe?.controller?.dispose());
    super.dispose();
  }

  /// The phone's defaults, public as every post is (owner decision
  /// 2026-12-15): YouTube public and Facebook publishing on the Page. TikTok
  /// goes out directly once its sheet finds Direct Post open. TikTok's
  /// consents are never carried over; the TikTok sheet asks for them again.
  static PlatformPublishSettings _initialSettings(
      PlatformPublishSettings? initial) {
    final base = (initial ?? const PlatformPublishSettings())
        .withPublicPosting(tikTokDirectPost: false);
    return base.copyWith(
      usePlatformCaptions: false,
      tiktokCreatorInfoRevision: null,
      tiktokVideoDurationSeconds: null,
      tiktokMusicUsageConfirmed: false,
      tiktokBrandedContentPolicyConfirmed: false,
    );
  }

  static String _newRequestId() {
    final random = Random.secure();
    final suffix =
        List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
    return 'web-${DateTime.now().toUtc().microsecondsSinceEpoch}-$suffix';
  }

  String _t(String thai, String english) =>
      webComposerText(context, thai, english);

  /// `setState` for the part file's extension.
  void _update(VoidCallback change) => setState(change);

  void _captionChanged() {
    // The field also reports a click into it or a moved cursor.
    if (!mounted || _caption.text == _captionSeen) return;
    _captionSeen = _caption.text;
    setState(() {
      // A changed caption answers an earlier caption error.
      if (_submitError != null && _phase == _SubmitPhase.idle) {
        _submitError = null;
        _submitErrorOffersCalendar = false;
      }
      // Nothing brought back is left to clear once the caption is empty.
      if (_caption.text.trim().isEmpty) _restoredWithChannels = null;
    });
    _rememberForm();
  }

  DateTime _today() {
    final now = widget.now().toLocal();
    return DateTime(now.year, now.month, now.day);
  }

  /// The day the page was opened for, unless it has passed.
  DateTime? _requestedDay() {
    final requested = widget.initialScheduleDate?.toLocal();
    if (requested == null) return null;
    final day = DateTime(requested.year, requested.month, requested.day);
    return day.isBefore(_today()) ? null : day;
  }

  bool get _busy =>
      _phase != _SubmitPhase.idle || _generatingCaption || _result != null;

  List<SocialPlatform> get _chosenPlatforms =>
      _pressed?.platforms ??
      [
        for (final platform in composerChannelOrder)
          if (_selected.contains(platform)) platform,
      ];

  bool get _dirty =>
      _result == null &&
      (_file != null ||
          _caption.text.trim().isNotEmpty ||
          _settings.firstComment.trim().isNotEmpty ||
          _settings.reminderNote.trim().isNotEmpty);

  // ---------------------------------------------------------------- loading

  Future<void> _loadConnections() async {
    final generation = ++_connectionsGeneration;
    if (mounted) {
      setState(() {
        _loadingConnections = true;
        _connectionsFailed = false;
      });
    }
    try {
      final connections = await widget.gateway.loadConnections();
      if (!mounted || generation != _connectionsGeneration) return;
      setState(() {
        _connections = connections;
        _loadingConnections = false;
        _applyConnections();
      });
    } catch (_) {
      if (!mounted || generation != _connectionsGeneration) return;
      setState(() {
        _loadingConnections = false;
        _connectionsFailed = true;
      });
    }
  }

  Future<void> _loadSubscription() async {
    try {
      final subscription = await widget.gateway.loadSubscription();
      if (!mounted) return;
      setState(() => _subscription = subscription);
      if (subscription.canUseAiCaptions) unawaited(_loadCaptionQuota());
    } catch (_) {
      // The credit line stays hidden; the server still checks every post.
    }
  }

  Future<void> _loadCaptionQuota() async {
    try {
      final quota = await widget.gateway.loadCaptionQuota();
      if (mounted) setState(() => _captionQuota = quota);
    } catch (_) {
      // Only the AI credit line is missing; the AI button still works.
    }
  }

  // ----------------------------------------------------------- account sets

  SocialConnectionList? get _sets => socialAccountSetsOf(_connections);

  /// The set this post goes to. "Post again" goes only to its earlier set
  /// ([_requiredAccountSet]), and to none while that set cannot post;
  /// otherwise the chosen active set, else the primary set. Null while
  /// account sets are off.
  SocialAccountSet? get _postSet {
    final sets = _sets;
    if (sets == null) return null;
    final required = _requiredAccountSet;
    if (required != null) {
      for (final set in sets.activeSets) {
        if (set.setNumber == required) return set;
      }
      return null;
    }
    final chosen = _chosenAccountSet;
    if (chosen != null) {
      for (final set in sets.activeSets) {
        if (set.setNumber == chosen) return set;
      }
    }
    return sets.primarySet;
  }

  bool get _postsToNonPrimarySet {
    final set = _postSet;
    return set != null && set.setNumber != _sets?.primarySet?.setNumber;
  }

  /// The earlier set of "post again" while it cannot post (removed, beyond
  /// the plan, or locked): nothing is sent until the member chooses an
  /// account. Null while account sets are off.
  int? get _unavailableRequiredAccountSet =>
      _sets != null && _postSet == null ? _requiredAccountSet : null;

  /// The post's `accountSet`; null while account sets are off. A required
  /// set that cannot post is still sent, so the server refuses it instead of
  /// using the primary set.
  int? get _accountSetForRequest =>
      _sets == null ? null : _postSet?.setNumber ?? _requiredAccountSet;

  List<SocialConnectionResult> get _postConnections =>
      _unavailableRequiredAccountSet != null
          ? const []
          : _postSet?.connections ?? _connections ?? const [];

  SocialConnectionResult? _connectionFor(SocialPlatform platform) {
    for (final connection in _postConnections) {
      if (connection.platform == platform.apiValue && connection.connected) {
        return connection;
      }
    }
    return null;
  }

  /// The channel rows, in display order: every automatic platform, and each
  /// reminder kind the account set has added, right after its brand
  /// (2026-12-17).
  List<SocialPlatform> get _channelPlatforms => [
        for (final platform in composerChannelOrder)
          if (!platform.isReminder || _connectionFor(platform) != null)
            platform,
      ];

  /// Whether the member's plan does not include [platform] (`planLocked`,
  /// 2026-12-01+). The lock is the member's plan, so the primary list
  /// counts too. False whenever the server does not say so.
  bool _planLocked(SocialPlatform platform) => [
        ...?_connections,
        ..._postConnections,
      ].any((connection) =>
          connection.platform == platform.apiValue && connection.planLocked);

  Future<void> _openPlans() async {
    if (_busy) return;
    await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const PaywallScreen()));
    if (mounted) await _loadConnections();
  }

  String _accountName(SocialConnectionResult connection) {
    final name = connection.displayName?.trim() ?? '';
    return name.isNotEmpty ? name : connection.externalAccountId?.trim() ?? '';
  }

  /// Call inside setState after the connections or the account set changed.
  void _applyConnections() {
    final sets = _sets;
    final set = _postSet;
    _chosenAccountSet =
        set != null && set.setNumber != sets?.primarySet?.setNumber
            ? set.setNumber
            : null;
    // "Post again" picks its channels once its account can post, so they are
    // offered again on the account the member chooses instead.
    if (!_initialPlatformsApplied && _unavailableRequiredAccountSet == null) {
      _initialPlatformsApplied = true;
      for (final platform in composerChannelOrder) {
        if (widget.initialPlatformApiValues.contains(platform.apiValue)) {
          _selected.add(platform);
        }
      }
    }
    final pending = _pendingRestore;
    if (pending != null && _unavailableRequiredAccountSet == null) {
      _pendingRestore = null;
      _restoreChannels(pending);
    }
    _selected.removeWhere((platform) =>
        _connectionFor(platform)?.usable != true ||
        _durationProblem(platform) != null);
  }

  Future<void> _chooseAccountSet() async {
    final sets = _sets;
    final current = _postSet;
    // A "post again" set that cannot post opens the sheet with no account
    // selected, so the member picks one on purpose.
    if (sets == null ||
        (current == null && _unavailableRequiredAccountSet == null) ||
        _busy) {
      return;
    }
    bool canChoose(SocialAccountSet set) =>
        set.hasAccounts || set.setNumber == current?.setNumber;
    final choice = await showAccountSetPickerSheet(
      context: context,
      sets: sets.activeSets,
      selectedSetNumber: current?.setNumber,
      keyPrefix: 'web-composer-account-set-option',
      canChoose: canChoose,
      subtitle: sets.activeSets.every(canChoose)
          ? null
          : _t('เลือกได้เฉพาะบัญชีที่เชื่อมช่องทางแล้ว',
              'Only accounts with a connected channel can be chosen.'),
    );
    final number = choice?.setNumber;
    if (number == null || !mounted || number == current?.setNumber) return;
    setState(() {
      // The member's own choice replaces the earlier post's set.
      _requiredAccountSet = null;
      _chosenAccountSet = number == sets.primarySet?.setNumber ? null : number;
      _applyConnections();
      _tikTokSavedBinding = null;
      _submitError = null;
    });
    _rememberForm();
  }

  Future<void> _openConnections() async {
    if (_busy) return;
    final open = widget.openConnections ??
        (context) => Navigator.of(context).push<void>(MaterialPageRoute<void>(
              builder: (_) => const ConnectionsScreen(),
            ));
    await open(context);
    if (mounted) await _loadConnections();
  }

  // ------------------------------------------------------------------ video

  Future<void> _pickVideo() async {
    if (_busy) return;
    final XFile? file;
    try {
      file = await widget.pickVideoFile();
    } catch (_) {
      if (mounted) {
        setState(() => _videoError = _t('เลือกวิดีโอไม่ได้ ลองใหม่อีกครั้ง',
            'Could not choose the video. Please try again.'));
      }
      return;
    }
    if (file == null || !mounted) return;
    await _useVideoFile(file);
  }

  /// Files dropped on the page: one video, checked like a picked one.
  void _useDroppedFiles(List<XFile> files) {
    if (_busy || files.isEmpty) return;
    if (files.length > 1) {
      setState(() => _videoError =
          _t('วางได้ทีละ 1 วิดีโอ', 'Drop one video at a time.'));
      return;
    }
    unawaited(_useVideoFile(files.single));
  }

  /// A video from the file chooser or a drop: the size and type checks, then
  /// reading its length and frame.
  Future<void> _useVideoFile(XFile file) async {
    final contentType = webVideoContentType(file);
    if (contentType == null) {
      setState(() => _videoError = _t(
          'ใช้ได้เฉพาะไฟล์ MP4 หรือ MOV เลือกไฟล์ใหม่',
          'Only MP4 or MOV files can be posted. Choose another file.'));
      return;
    }
    final size = await file.length();
    if (!mounted) return;
    if (size > webVideoMaxBytes) {
      setState(() => _videoError = _t(
          'ไฟล์ใหญ่เกิน 500 MB เลือกไฟล์ที่เล็กกว่านี้',
          'This file is larger than 500 MB. Choose a smaller file.'));
      return;
    }
    if (size <= 0) {
      setState(() => _videoError = _t('ไฟล์นี้ไม่มีข้อมูลวิดีโอ เลือกไฟล์ใหม่',
          'This file has no video in it. Choose another file.'));
      return;
    }
    final generation = ++_videoGeneration;
    final previous = _probe?.controller;
    setState(() {
      _file = file;
      _fileSize = size;
      _contentType = contentType;
      _probe = null;
      _probing = true;
      _videoError = null;
      _uploaded = null;
      _uploadedFile = null;
      _aiNote = null;
      _aiError = null;
      // An AI caption describes the earlier video.
      _aiResult = null;
      _submitError = null;
      _submitNote = null;
      // TikTok's confirmations were given for the earlier video.
      _tikTokSavedBinding = null;
    });
    unawaited(previous?.dispose());
    try {
      final probe = await widget.probeVideo(file);
      if (!mounted || generation != _videoGeneration) {
        unawaited(probe.controller?.dispose());
        return;
      }
      setState(() {
        _probe = probe;
        _formerClipBytes = size;
        _probing = false;
        _selected.removeWhere((platform) => _durationProblem(platform) != null);
      });
    } catch (_) {
      if (!mounted || generation != _videoGeneration) return;
      setState(() {
        _probing = false;
        _file = null;
        _fileSize = null;
        _contentType = null;
        _videoError = _t('เบราว์เซอร์อ่านวิดีโอนี้ไม่ได้ ลองไฟล์ MP4 อื่น',
            'The browser could not read this video. Try another MP4 file.');
      });
    }
    // Another clip makes the form another post, also for the next visit.
    if (_openSends.isNotEmpty) _rememberForm();
  }

  /// Why [platform] cannot take this clip, as app copy, or null. Only the
  /// length is checked: a browser cannot read the codec or frame rate.
  String? _durationProblem(SocialPlatform platform) {
    final probe = _probe;
    if (probe == null) return null;
    final direct = platform == SocialPlatform.tiktok &&
        _settings.tiktokPublishMode == TikTokPublishMode.directPost;
    return validatePlatformVideoDuration(
      platform: platform,
      durationSeconds: probe.durationSeconds,
      tikTokMaxDurationSeconds:
          direct ? _tikTokOptions?.creatorInfo.maxVideoPostDurationSec : null,
    )?.message;
  }

  /// The problem in one line; a clip that is too long (not too short) also
  /// says where it can be trimmed, because the website cannot cut video.
  String _durationProblemText(SocialPlatform platform, String problem) {
    final minimum = platformVideoDurationRule(platform)?.minimumSeconds;
    final seconds = _probe?.durationSeconds ?? 0;
    final tooShort = minimum != null && seconds < minimum;
    final reason = localizeUploaderMessage(context, problem);
    return tooShort
        ? reason
        : '$reason ${_t('ตัดคลิปได้ในแอปมือถือ', 'You can trim it in the mobile app.')}';
  }

  // --------------------------------------------------------------- channels

  /// Binds TikTok's saved choices to the account they were made for and the
  /// video they were confirmed for.
  String? get _tikTokBinding {
    final connection = _connectionFor(SocialPlatform.tiktok);
    if (connection == null) return null;
    return '${_postSet?.setNumber}|${connection.connectionId}|'
        '${connection.connectionRevision}|$_videoGeneration';
  }

  bool get _tikTokReady =>
      _tikTokSavedBinding != null &&
      _tikTokSavedBinding == _tikTokBinding &&
      _settings.canSubmit(SocialPlatform.tiktok) &&
      (_settings.tiktokPublishMode == TikTokPublishMode.inboxDraft ||
          _tikTokOptions != null);

  bool get _youtubeReady => _settings
      .resolvedForCaption(_caption.text)
      .canSubmit(SocialPlatform.youtubeShorts);

  void _toggle(SocialPlatform platform, bool on) {
    setState(() {
      if (on) {
        _selected.add(platform);
      } else {
        _selected.remove(platform);
      }
      _submitError = null;
      _submitErrorOffersCalendar = false;
    });
    _rememberForm();
  }

  Future<void> _openSettings(SocialPlatform platform) async {
    final connection = _connectionFor(platform);
    if (_settingsOpen || _busy || connection == null) return;
    _settingsOpen = true;
    try {
      if (platform == SocialPlatform.tiktok) {
        await _openTikTokSettings(connection);
        return;
      }
      final next = await showPostDeeSheet<PlatformPublishSettings>(
        context: context,
        builder: (_) => WebPlatformSettingsSheet(
          platform: platform,
          initialSettings: _settings,
          caption: _caption.text,
          connection: connection,
        ),
      );
      if (next == null || !mounted) return;
      setState(() {
        _settings = next;
        _settingsSaved.add(platform);
        _submitError = null;
      });
    } finally {
      _settingsOpen = false;
    }
  }

  Future<void> _openTikTokSettings(SocialConnectionResult connection) async {
    final binding = _tikTokBinding;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    bool isCurrent() =>
        mounted && session.isCurrent && binding == _tikTokBinding;
    final connectionId = _postsToNonPrimarySet ? connection.connectionId : null;
    var refreshConnections = false;
    final selection = await showPostDeeSheet<TikTokSettingsSelection>(
      context: context,
      builder: (_) => TikTokPublishingSettingsSheet(
        initialSettings: _settings,
        connectionDisplayName: _accountName(connection),
        // Fails closed: only an explicit `directPostEnabled: true` offers it.
        directPostAvailable: connection.directPostEnabled,
        directPostPublicOnly: connection.directPostPublicOnly,
        inboxDraftCaptionIncluded: connection.inboxDraftCaptionIncluded,
        loadOptions: () =>
            widget.gateway.loadTikTokOptions(connectionId: connectionId),
        recentOptions: _tikTokSavedBinding == binding ? _tikTokOptions : null,
        isCurrent: isCurrent,
        onDirectPostUnavailable: () => refreshConnections = true,
      ),
    );
    // Refreshed after the sheet closes so its choices stay put while open.
    if (refreshConnections && mounted) unawaited(_loadConnections());
    if (selection == null || !isCurrent()) return;
    setState(() {
      _settings = selection.settings;
      _tikTokOptions = selection.options;
      _tikTokSavedBinding = binding;
      _submitError = null;
      // The account's own Direct Post limit may be shorter than this clip.
      _selected.removeWhere((platform) => _durationProblem(platform) != null);
    });
  }

  // ---------------------------------------------------------------- caption

  Future<void> _generateCaption() async {
    if (_busy) return;
    final file = _file;
    final size = _fileSize;
    if (file == null || size == null || _probing) {
      setState(() {
        _aiError = null;
        _aiNote = _t('เลือกวิดีโอก่อน แล้วให้ AI ช่วยเขียนแคปชั่น',
            'Choose a video first, then let AI write the caption.');
      });
      return;
    }
    // The server takes a whole clip only as an MP4 small enough to send
    // inline; the phone extracts audio for bigger clips, a browser cannot.
    if (_contentType != 'video/mp4' || size > aiCaptionWholeClipMaxBytes) {
      setState(() {
        _aiError = null;
        _aiNote = _t(
            'แคปชั่น AI บนเว็บใช้ได้กับไฟล์ MP4 ไม่เกิน 13.5 MB ตอนนี้ คลิปที่ใหญ่กว่านี้ใช้แอปมือถือได้',
            'AI captions on the website work for MP4 clips up to 13.5 MB for now. Use the mobile app for bigger clips.');
      });
      return;
    }
    if (_subscription?.canUseAiCaptions == false) {
      final welcome = _subscription?.basicFreeWelcome;
      setState(() {
        _aiNote = null;
        _aiError = welcome == null
            ? _aiPlanText()
            : _welcomeText(freeWelcomeBlockedMessage(welcome.status) ??
                freeWelcomeUsedUpMessage);
      });
      return;
    }
    final generation = ++_captionGeneration;
    final startedAt = DateTime.now();
    final textAtStart = _caption.text;
    final appLanguage = postDeeLanguageCode(context);
    bool stillCurrent() =>
        mounted && generation == _captionGeneration && identical(file, _file);
    setState(() {
      _generatingCaption = true;
      _aiError = null;
      _aiNote = _t('กำลังส่งคลิปให้ AI', 'Sending the clip to AI');
    });
    try {
      // The caption copy must be an `.mp4` named as one; the server deletes
      // it after use.
      final name =
          file.name.toLowerCase().endsWith('.mp4') ? file.name : 'clip.mp4';
      final frame = _probe?.size;
      final upload = await widget.gateway.uploadVideo(
        request: CreateUploadRequest(
          fileName: name,
          contentType: 'video/mp4',
          sizeBytes: size,
          purpose: 'ai-caption-video',
          width: frame?.width.round(),
          height: frame?.height.round(),
        ),
        source: XFileUploadSource(file),
        isCancelled: () => !stillCurrent(),
      );
      if (!mounted || !stillCurrent()) return;
      setState(() =>
          _aiNote = _t('AI กำลังเขียนแคปชั่น', 'AI is writing the caption'));
      // Standard answers within its time limit counted from the tap;
      // closing the request at the limit lets the server refund it.
      final remaining =
          aiCaptionStandardTimeLimit - DateTime.now().difference(startedAt);
      if (remaining <= Duration.zero) {
        throw const ApiException('', code: apiRequestTimeoutCode);
      }
      // No `platforms`: the page has one shared caption, and naming channels
      // asks the AI for a separate caption per channel that it never showed.
      final result = await widget.gateway.generateCaption(
        GenerateRealClipCaptionRequest(
          videoS3Key: upload.videoS3Key,
          deleteAfterUse: true,
          appLanguage: appLanguage,
          expectedCredits: captionCreditsPerGeneration(captionTierStandard),
          pricingModel: captionPricingPerGeneration,
          captionTier: captionTierStandard,
          clientTimeout: remaining,
          clientRequestId: _randomHex(32),
        ),
      );
      if (!mounted || !stillCurrent()) return;
      // The AI could not write: the server's template is a placeholder, not
      // a caption, so it never reaches the caption box or the saved answer.
      // The caption stays as it was and a notice says so, as on the phone.
      if (result.isFallback) {
        final notice =
            localizeCaptionMessage(context, captionFallbackNotice(result));
        setState(() {
          _generatingCaption = false;
          _aiNote = null;
          _aiError = notice;
        });
        unawaited(_loadCaptionQuota());
        return;
      }
      // The answer is paid for, so it stays reachable for this video
      // whatever the seller did meanwhile (review 2026-12-10).
      final answer = (
        caption: _formatCaption(result.caption, result.hashtags),
        youtubeTitle: result.youtubeTitle?.trim() ?? '',
      );
      final unchanged = _caption.text == textAtStart;
      // It fills an empty caption at once; the seller's own words are
      // replaced only when they choose it, as on the phone.
      final fill = unchanged && textAtStart.trim().isEmpty;
      // Set outside setState: the caption listener rebuilds by itself.
      if (fill) _caption.text = answer.caption;
      setState(() {
        _generatingCaption = false;
        _aiResult = answer;
        if (fill) {
          _settings = _settings.copyWith(youtubeAiTitle: answer.youtubeTitle);
          _aiNote = null;
        } else if (unchanged) {
          _aiNote = null;
        } else {
          _aiNote = _t(
              'คุณแก้ข้อความระหว่างที่ AI ทำงาน จึงเก็บข้อความที่คุณเขียนไว้',
              'You edited the text while AI was working, so your text was kept.');
        }
      });
      unawaited(_loadCaptionQuota());
      if (!fill && unchanged) unawaited(_openAiResult());
    } on UploadCancelledException {
      // The video changed or the page closed; nothing was asked of the AI.
    } catch (error) {
      if (!mounted || !stillCurrent()) return;
      final message = _captionErrorText(error);
      setState(() {
        _aiNote = null;
        _aiError = message;
      });
    } finally {
      if (mounted && generation == _captionGeneration) {
        setState(() => _generatingCaption = false);
      }
    }
  }

  /// Shows the AI caption this page already paid for, in the phone's own
  /// "choose a caption" sheet; choosing it replaces the caption. Costs no
  /// credit. Before, typing while AI worked threw the paid answer away
  /// (review 2026-12-10).
  Future<void> _openAiResult() async {
    final answer = _aiResult;
    if (answer == null || _busy || !mounted) return;
    final chosen = await showPostDeeSheet<String>(
      context: context,
      builder: (_) => CaptionOptionsPreviewSheet(captions: [answer.caption]),
    );
    if (chosen == null ||
        !mounted ||
        _busy ||
        !identical(_aiResult, answer)) {
      return;
    }
    // Set outside setState: the caption listener rebuilds by itself.
    _caption.text = chosen;
    setState(() {
      _settings = _settings.copyWith(youtubeAiTitle: answer.youtubeTitle);
      _aiNote = null;
    });
  }

  /// A Thai welcome-credit message from `api_error_message.dart` in the
  /// interface language.
  String _welcomeText(String thai) =>
      localizeApiErrorMessage(thai, postDeeLanguageCode(context));

  String _aiPlanText() => _t('แคปชั่น AI ใช้ได้ในแพ็กเกจ Starter ขึ้นไป',
      'AI captions are available on Starter and higher plans.');

  String _captionErrorText(Object error) {
    if (error is ApiException) {
      switch (error.code) {
        case 'PAID_PLAN_REQUIRED':
        case 'PRO_REQUIRED':
          final welcome = freeWelcomeBlockedMessage(error.freeWelcomeStatus);
          return welcome == null ? _aiPlanText() : _welcomeText(welcome);
        case 'AI_CAPTION_QUOTA_REACHED':
          if (_captionQuota?.usesFreeWelcome == true) {
            return _welcomeText(freeWelcomeUsedUpMessage);
          }
          // Business is the top plan: nothing to upgrade to.
          if (_captionQuota?.plan == 'BUSINESS' ||
              _subscription?.isBusiness == true) {
            return _t(captionBusinessMonthlyCreditsUsedUpMessage,
                captionBusinessMonthlyCreditsUsedUpEnglishMessage);
          }
          return _t(
              'ใช้เครดิต AI ของเดือนนี้ครบแล้ว รอรอบเดือนถัดไป หรืออัปเกรดแพ็กเกจในแอปมือถือ',
              'You have used this month’s AI credits. Wait for next month or upgrade your plan in the mobile app.');
        case 'CAPTION_GENERATION_TIMEOUT':
        case apiRequestTimeoutCode:
        case 'AI_MEDIA_BUSY':
          return _t(
              'AI ยังไม่ว่างตอนนี้ ครั้งนี้ไม่เสียเครดิต ข้อความเดิมยังอยู่ กรุณาลองใหม่',
              'AI is busy right now. No credits were used this time. Your text is unchanged. Please try again.');
        case 'UPLOAD_AI_CAPTION_VIDEO_INVALID':
          return _t(
              'แคปชั่น AI บนเว็บใช้ได้กับไฟล์ MP4 ไม่เกิน 13.5 MB ตอนนี้ คลิปที่ใหญ่กว่านี้ใช้แอปมือถือได้',
              'AI captions on the website work for MP4 clips up to 13.5 MB for now. Use the mobile app for bigger clips.');
      }
      if (error.statusCode == 402) return _aiPlanText();
    }
    return apiErrorMessage(error,
        languageCode: postDeeLanguageCode(context),
        fallbackMessage: _t('AI ช่วยเขียนแคปชั่นไม่สำเร็จ ลองใหม่อีกครั้ง',
            'AI could not write the caption. Please try again.'));
  }

  /// The AI caption with its hashtags on their own line, without repeating a
  /// tag the caption already has (the phone formats it the same way).
  static String _formatCaption(String value, List<String> tags) {
    final caption = value.trim();
    final seen = RegExp(r'#[\p{L}\p{M}\p{N}_]+', unicode: true)
        .allMatches(caption)
        .map((match) => match.group(0)!.toLowerCase())
        .toSet();
    final hashtags = <String>[];
    for (final raw in tags) {
      final body = raw
          .trim()
          .replaceFirst(RegExp(r'^#+'), '')
          .replaceAll(RegExp(r'\s+'), '');
      if (body.isEmpty) continue;
      final tag = '#$body';
      if (seen.add(tag.toLowerCase())) hashtags.add(tag);
    }
    return [
      caption,
      if (hashtags.isNotEmpty) hashtags.join(' '),
    ].where((part) => part.isNotEmpty).join('\n\n');
  }

  static String _randomHex(int length) {
    final random = Random.secure();
    return List.generate(length, (_) => random.nextInt(16).toRadixString(16))
        .join();
  }

  /// The first caption limit a selected channel is over, as app copy.
  String? _captionLimitText() {
    final caption = _caption.text.trim();
    if (_selected.contains(SocialPlatform.tiktok) && caption.length > 2200) {
      return _t('แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร',
          'The TikTok caption must be no longer than 2,200 characters.');
    }
    final problem = validatePlatformPublishPreflight(
        selectedPlatforms: _selected, caption: caption);
    return switch (problem?.code) {
      null => null,
      'YOUTUBE_DESCRIPTION_TOO_LONG' => _t(
          'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์',
          'The caption is too long for YouTube. Shorten it before posting.'),
      'YOUTUBE_DESCRIPTION_INVALID' => _t(
          'คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์',
          'YouTube descriptions cannot contain < or >. Edit the caption before posting.'),
      'INSTAGRAM_CAPTION_TOO_LONG' => _t(
          'แคปชั่น Instagram ต้องไม่เกิน 2,200 ตัวอักษร',
          'The Instagram caption must be no longer than 2,200 characters.'),
      'FACEBOOK_CAPTION_TOO_LONG' => _t(
          'แคปชั่น Facebook ต้องไม่เกิน 63,206 ตัวอักษร',
          'The Facebook caption must be no longer than 63,206 characters.'),
      'THREADS_CAPTION_TOO_LONG' => _t(
          'แคปชั่น Threads ต้องไม่เกิน 500 ตัวอักษร',
          'The Threads caption must be no longer than 500 characters.'),
      _ => localizeUploaderMessage(context, problem!.message),
    };
  }

  /// The tightest character limit of the selected channels, for the counter.
  int? get _captionCharacterLimit {
    if (_selected.contains(SocialPlatform.threads)) {
      return threadsCaptionMaxLength;
    }
    // A reminder kind has its brand's limit.
    final brands = _selected.map((platform) => platform.brand).toSet();
    if (brands.contains(SocialPlatform.tiktok) ||
        brands.contains(SocialPlatform.instagramReels)) {
      return 2200;
    }
    if (brands.contains(SocialPlatform.facebookReels)) return 63206;
    return null;
  }

  // --------------------------------------------------------------- schedule

  DateTime? get _scheduledAt {
    final date = _scheduleDate;
    final time = _scheduleTime;
    if (!_scheduled || date == null || time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  /// Scheduling needs a paid plan; null means it may go ahead.
  Future<String?> _schedulePlanProblem() async {
    var subscription = _subscription;
    if (subscription == null) {
      try {
        subscription = await widget.gateway.loadSubscription();
        if (!mounted) return null;
        setState(() => _subscription = subscription);
      } catch (_) {
        if (!mounted) return null;
        return getScheduleSubscriptionUnavailableMessage(
            languageCode: postDeeLanguageCode(context));
      }
    }
    if (!mounted) return null;
    if (!subscription.canSchedule || subscription.scheduleAheadLimit == null) {
      return getSchedulePaidPlanMessage(
          languageCode: postDeeLanguageCode(context));
    }
    return null;
  }

  /// The member's own change of the time, kept for the next visit too.
  void _changeSchedule(VoidCallback change) {
    setState(change);
    _rememberForm();
  }

  Future<void> _startSchedule() async {
    if (_busy) return;
    final problem = await _schedulePlanProblem();
    if (!mounted) return;
    if (problem != null) {
      setState(() => _scheduleError = problem);
      return;
    }
    _changeSchedule(() {
      _scheduleError = null;
      _scheduled = true;
      final day = _scheduleDate ?? addCalendarDays(_today(), 1);
      _scheduleDate = day;
      _scheduleTime ??= _suggestedTime(day);
    });
  }

  /// 18:30, or a few minutes from now when that time has passed today.
  TimeOfDay _suggestedTime(DateTime day) {
    const evening = TimeOfDay(hour: 18, minute: 30);
    final now = widget.now().toLocal();
    final candidate = DateTime(day.year, day.month, day.day, 18, 30);
    if (candidate.isAfter(now)) return evening;
    final next = now.add(const Duration(minutes: 5));
    if (next.day != day.day) return const TimeOfDay(hour: 23, minute: 59);
    return TimeOfDay(hour: next.hour, minute: next.minute);
  }

  void _setScheduleDay(int daysFromToday) {
    if (_busy) return;
    _changeSchedule(() {
      _scheduleDate = addCalendarDays(_today(), daysFromToday);
      _scheduleTime ??= _suggestedTime(_scheduleDate!);
    });
  }

  void _setScheduleTime(TimeOfDay time) {
    if (_busy) return;
    _changeSchedule(() {
      _scheduleDate ??= addCalendarDays(_today(), 1);
      _scheduleTime = time;
    });
  }

  Future<void> _pickScheduleTime() async {
    if (_busy) return;
    final picked = await showPostDeeTimePicker(
      context: context,
      languageCode: postDeeLanguageCode(context),
      initialTime: _scheduleTime ?? const TimeOfDay(hour: 18, minute: 30),
      date: _scheduleDate ?? addCalendarDays(_today(), 1),
    );
    if (picked != null && mounted) _setScheduleTime(picked);
  }

  Future<void> _pickScheduleDate() async {
    if (_busy) return;
    final limit = _subscription?.scheduleAheadLimit;
    if (limit == null) {
      await _startSchedule();
      return;
    }
    final today = _today();
    final last = addCalendarDays(today, limit.inDays);
    final selected = _scheduleDate ?? addCalendarDays(today, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: selected.isBefore(today)
          ? today
          : selected.isAfter(last)
              ? last
              : selected,
      firstDate: today,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    _changeSchedule(() {
      _scheduleDate = DateTime(picked.year, picked.month, picked.day);
      _scheduleTime ??= _suggestedTime(_scheduleDate!);
    });
  }

  String? _scheduleProblem() {
    if (!_scheduled) return null;
    final at = _scheduledAt;
    if (at == null) {
      return _t('เลือกวันและเวลาโพสต์', 'Choose the posting date and time.');
    }
    final now = widget.now();
    if (!at.isAfter(now)) {
      return _t('เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต',
          'The posting time must be in the future.');
    }
    final subscription = _subscription;
    if (subscription != null && !subscription.allowsScheduleAt(at, now: now)) {
      return subscription.scheduleLimitMessage(
          languageCode: postDeeLanguageCode(context));
    }
    return null;
  }

  // ----------------------------------------------------------------- submit

  /// What still stops posting, as one line of app copy, or null when ready.
  String? _blockingProblem() => _blockingProblems().firstOrNull;

  /// Everything that still stops posting, as app copy, in the order the
  /// page asks for it; empty when ready.
  List<String> _blockingProblems() {
    final problems = <String>[];
    if (_file == null) {
      problems.add(_t('เลือกวิดีโอก่อนโพสต์', 'Choose a video before posting.'));
    } else if (_probing) {
      problems.add(_t('กำลังอ่านวิดีโอ...', 'Reading the video...'));
    }
    if (_unavailableRequiredAccountSet != null) {
      problems.add(localizeUploaderMessage(context, accountSetInvalidMessage));
    } else if (_selected.isEmpty) {
      problems.add(
          _t('เลือกอย่างน้อย 1 ช่องทาง', 'Choose at least one channel.'));
    }
    for (final platform in composerChannelOrder.where(_selected.contains)) {
      final problem = _durationProblem(platform);
      if (problem != null) {
        problems.add(_durationProblemText(platform, problem));
      }
    }
    if (_selected.contains(SocialPlatform.tiktok) && !_tikTokReady) {
      problems.add(
          _t('ตั้งค่า TikTok ก่อนโพสต์', 'Set up TikTok before posting.'));
    }
    final caption = _caption.text.trim();
    final youtubeOnlyWithTitle = _selected.length == 1 &&
        _selected.contains(SocialPlatform.youtubeShorts) &&
        _settings.youtubeTitle.trim().isNotEmpty;
    if (caption.isEmpty && !youtubeOnlyWithTitle) {
      problems.add(
          _t('เพิ่มแคปชั่นก่อนโพสต์', 'Add a caption before posting.'));
    }
    if (_captionLimitText() case final limit?) problems.add(limit);
    if (_firstCommentTooLongText() case final comment?) problems.add(comment);
    if (_selected.contains(SocialPlatform.youtubeShorts) && !_youtubeReady) {
      problems.add(_t('ตั้งค่า YouTube Shorts ก่อนโพสต์',
          'Set up YouTube Shorts before posting.'));
    }
    if (_scheduleProblem() case final schedule?) problems.add(schedule);
    final subscription = _subscription;
    if (subscription != null) {
      final welcomeStop = freeWelcomePostBlockedMessage(subscription);
      final available = subscription.availablePostUnits;
      final count = _creditsUsed;
      if (subscription.requiresPhoneVerification) {
        problems.add(_phoneText());
      } else if (welcomeStop != null) {
        problems.add(_welcomeText(welcomeStop));
      } else if (!subscription.unlimitedPosts &&
          available != null &&
          available < count) {
        problems.add(_t(
            'เครดิตโพสต์ไม่พอ โพสต์นี้ใช้ $count เครดิต เหลือ $available เครดิต',
            'Not enough post credits: this post needs $count, you have $available.'));
      }
    }
    return problems;
  }

  /// Post credits this post uses; reminder channels are free on some plans.
  int get _creditsUsed => postCreditsCharged(_subscription?.plan,
      _selected.map((platform) => platform.apiValue));

  String _phoneText() => _t(
      'ยืนยันเบอร์โทรในแอปมือถือก่อน แล้วโพสต์ด้วยแพ็กเกจฟรีได้',
      'Verify your phone number in the mobile app first to post on the free plan.');

  /// Reads the plan and post credits again right before a post is sent: the
  /// count on the page may be old (an earlier post here or on the phone used
  /// credits), and a whole clip would otherwise upload before the server
  /// says the credits ran out (review 2026-12-10). False when the page moved
  /// on, or when the fresh answer stops this post; its reason is then shown.
  /// A failed read lets the post go ahead, as before: the server checks
  /// every post.
  Future<bool> _creditsStillAllowPost(bool Function() current) async {
    try {
      final subscription = await widget.gateway.loadSubscription();
      if (!current()) return false;
      setState(() => _subscription = subscription);
    } catch (_) {
      return current();
    }
    final problem = _blockingProblem();
    if (problem == null) return true;
    setState(() {
      _phase = _SubmitPhase.idle;
      _submitError = problem;
    });
    return false;
  }

  Future<void> _submit() async {
    if (_busy || _blockingProblem() != null) return;
    final file = _file!;
    final probe = _probe!;
    final contentType = _contentType!;
    final fileSize = _fileSize!;
    final generation = ++_submitGeneration;
    bool current() => mounted && generation == _submitGeneration;
    final platforms = _chosenPlatforms;
    final accountSet = _accountSetForRequest;
    final scheduledAt = _scheduledAt;
    _pressed = (platforms: platforms, accountSet: accountSet);
    // What leaves now, and the send of the same clip it goes on with.
    WebComposerOpenSend? sending;
    WebComposerOpenSend? before;
    final accepted = <WebComposerPostGroup>[];
    setState(() {
      _phase = _SubmitPhase.preparing;
      _submitError = null;
      _submitErrorOffersCalendar = false;
      _submitNote = null;
      _cancelRequested = false;
      _uploadFraction = null;
      _arrivedSends = const {};
    });
    try {
      final answer = await _askAboutOpenSends();
      if (!current()) return;
      if (answer.arrived || answer.unsure) {
        final told = answer.arrived
            ? _arrivedText()
            : _t(
                'ยังตรวจไม่ได้ว่าคลิปนี้ส่งไปแล้วหรือยัง ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง',
                'Could not check whether this clip was already sent. Check your internet connection and try again.');
        setState(() {
          _phase = _SubmitPhase.idle;
          _submitError = told;
          _submitErrorOffersCalendar = answer.arrived;
        });
        return;
      }
      // The same clip for the same channels keeps its name, which the server
      // takes only once. Any other post gets a name of its own.
      before = _openSends.where(_wouldRepeat).firstOrNull;
      if (!await _creditsStillAllowPost(current)) return;
      var settings = _settings.resolvedForCaption(_caption.text);
      if (platforms.contains(SocialPlatform.tiktok) &&
          settings.tiktokPublishMode == TikTokPublishMode.directPost) {
        // Direct Post sends the clip's length and the account details the
        // member confirmed; both are checked against the latest details.
        settings = settings.copyWith(
            tiktokVideoDurationSeconds: probe.durationSeconds);
        final connection = _connectionFor(SocialPlatform.tiktok)!;
        final options = await widget.gateway.loadTikTokOptions(
            connectionId:
                _postsToNonPrimarySet ? connection.connectionId : null);
        if (!current()) return;
        if (options.creatorInfoRevision != settings.tiktokCreatorInfoRevision ||
            settings.validateTikTokCreatorInfo(options.creatorInfo,
                    validateDuration: true) !=
                null) {
          setState(() {
            _tikTokSavedBinding = null;
            _tikTokOptions = options;
            _phase = _SubmitPhase.idle;
            _submitError =
                localizeChannelMessage(context, tikTokOptionsChangedMessage);
          });
          return;
        }
      }

      var upload = identical(_uploadedFile, file) ? _uploaded : null;
      if (upload == null) {
        setState(() {
          _phase = _SubmitPhase.uploading;
          _uploadFraction = 0;
        });
        upload = await widget.gateway.uploadVideo(
          request: CreateUploadRequest(
            fileName: file.name,
            contentType: contentType,
            sizeBytes: fileSize,
            width: probe.size?.width.round(),
            height: probe.size?.height.round(),
          ),
          source: XFileUploadSource(file),
          isCancelled: () => _cancelRequested || !current(),
          onProgress: (sent, total) {
            if (!current() || total <= 0) return;
            setState(() => _uploadFraction = (sent / total).clamp(0.0, 1.0));
          },
        );
        if (!current()) return;
        _uploaded = upload;
        _uploadedFile = file;
      }

      setState(() => _phase = _SubmitPhase.sending);
      // The automatic channels that take the first comment, as their
      // connections say now and these settings allow; every request of this
      // send carries the same.
      final sent = settings.copyWith(
          firstCommentAutomaticPlatforms:
              _automaticFirstCommentPlatformsOf(platforms, settings));
      final requestId = before?.requestId ?? _newRequestId();
      final acceptedParts = before?.acceptedParts ?? 0;
      final groups = _postsNamed(requestId, acceptedParts);
      // From here on the answer can get lost, so what is sent stays known.
      final send = sending = WebComposerOpenSend(
          requestId: requestId,
          caption: _caption.text,
          clipBytes: fileSize,
          accountSet: accountSet,
          posts: groups,
          acceptedParts: acceptedParts,
          scheduledAt: scheduledAt);
      _openSends = [
        send,
        for (final other in _openSends)
          if (!identical(other, before)) other,
      ];
      _rememberForm();
      for (final group in groups) {
        await widget.gateway.createPost(CreatePostRequest(
          clientRequestId: group.requestId,
          caption: _caption.text.trim(),
          videoS3Key: upload.videoS3Key,
          platforms: [for (final platform in group.platforms) platform.apiValue],
          platformSettings:
              sent.toApiJson(selectedPlatforms: group.platforms.toSet()),
          scheduledAt: scheduledAt,
          accountSet: accountSet,
          sendGroupId: groups.length > 1 || acceptedParts > 0 ? requestId : null,
        ));
        if (!mounted || !current()) return;
        accepted.add(group);
      }
      if (!mounted) return;
      PostDeeHaptics.success(context);
      unawaited(_probe?.controller?.pause());
      // Sent: nothing is left to bring back but what PostDee has not told.
      _replaceOpenSend(send, null);
      _formMemory.save(
          caption: '', platforms: const [], openSends: _openSends);
      setState(() {
        _phase = _SubmitPhase.idle;
        _postedSomething = true;
        _restoredWithChannels = null;
        _result =
            _WebComposerOutcome(platforms: platforms, scheduledAt: scheduledAt);
      });
      // This post used credits: "สร้างโพสต์ใหม่" must not offer the next
      // clip on the old count.
      unawaited(_loadSubscription());
    } on UploadCancelledException {
      if (!mounted) return;
      setState(() {
        _phase = _SubmitPhase.idle;
        _uploadFraction = null;
        _submitNote = _t('หยุดอัปโหลดแล้ว กดโพสต์เพื่อเริ่มใหม่',
            'Upload stopped. Press Post to start again.');
      });
    } catch (error) {
      if (!mounted || !current()) return;
      final message = _submitErrorText(error);
      final send = sending;
      final code = error is ApiException ? error.code : null;
      final failed = code == idempotentPostFailedCode;
      // A name "used already" is an answer too: PostDee has that post, and
      // perhaps the one after it.
      final refused =
          send != null && (failed || code == idempotencyKeyReusedCode);
      if (refused) {
        accepted.addAll(
            await _postsSentBefore(accepted, send: send, before: before));
        if (!mounted || !current()) return;
      }
      String? told;
      if (send != null && accepted.isNotEmpty) {
        // Leaves only the rest ticked, for this try and for the form the page
        // keeps.
        _takeOff(send, accepted, failed: failed);
        told = failed
            ? _t('โพสต์ครั้งก่อนส่งถึง PostDee แล้ว แต่โพสต์ไม่สำเร็จ ดูเหตุผลในปฏิทิน',
                'Your last post reached PostDee, but posting failed. See why in Calendar.')
            : refused
                ? _arrivedText()
                : '${_halfSentText()}\n$message';
      }
      setState(() {
        _phase = _SubmitPhase.idle;
        _uploadFraction = null;
        _submitError = told ?? message;
        if (told != null) _submitErrorOffersCalendar = true;
        // The half that was accepted just now is said there in full.
        if (!refused) _arrivedSends = const {};
      });
    } finally {
      _pressed = null;
    }
  }

  String _halfSentText() => _t(
      'ส่งไปช่องทางอัตโนมัติแล้ว แต่ช่องทางที่ให้แจ้งเตือนยังไม่สำเร็จ กดปุ่มเดิมอีกครั้งเพื่อส่งเฉพาะส่วนที่เหลือ',
      'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.');

  String _alreadySentText() => _t(
      'โพสต์นี้เคยส่งไปแล้ว ตรวจในปฏิทินก่อนสร้างโพสต์ใหม่',
      'This post was already sent. Check Calendar before creating a new post.');

  /// The server's answer as app copy. Also forgets what the answer made
  /// stale, so the retry starts from the right place; the caller rebuilds.
  String _submitErrorText(Object error) {
    final language = postDeeLanguageCode(context);
    if (error is ApiException) {
      switch (error.code) {
        case 'PHONE_VERIFICATION_REQUIRED':
          return _phoneText();
        case tikTokDirectPostDisabledCode:
          _tikTokSavedBinding = null;
          unawaited(_loadConnections());
          return _t(
              'ตอนนี้โพสต์ตรงไป TikTok ไม่ได้ เปิดตั้งค่า TikTok อีกครั้ง',
              'Direct posting to TikTok is not available right now. Open the TikTok settings again.');
        case 'TIKTOK_PUBLISHING_OPTIONS_CHANGED':
          _tikTokSavedBinding = null;
          return localizeChannelMessage(context, tikTokOptionsChangedMessage);
        case idempotencyKeyReusedCode:
        case idempotentPostFailedCode:
          _submitErrorOffersCalendar = true;
          return _alreadySentText();
        case uploadMediaExpiredCode:
          // The stored video is gone; the retry uploads it again.
          _uploaded = null;
          _uploadedFile = null;
        case socialAccountLockedCode:
        case socialAccountReconnectRequiredCode:
        case accountSetInvalidCode:
        case platformTargetUnavailableCode:
        case planPlatformNotIncludedCode:
        case firstCommentNotAvailableCode:
          // Nothing was sent; match the channel list to the server again.
          unawaited(_loadConnections());
      }
      final schedule = postScheduleApiErrorMessage(error,
          plan: _subscription?.plan, languageCode: language);
      if (schedule != null) return schedule;
    }
    return apiErrorMessage(error,
        languageCode: language,
        business: _subscription?.isBusiness == true,
        fallbackMessage: _t('ส่งโพสต์ไม่สำเร็จ ลองอีกครั้ง',
            'Could not send the post. Please try again.'));
  }

  void _cancelUpload() {
    if (_phase != _SubmitPhase.uploading) return;
    setState(() => _cancelRequested = true);
  }

  /// "สร้างโพสต์ใหม่": an empty form. Channels and their answers stay; TikTok
  /// asks for its confirmations again.
  void _startNewPost() {
    final previous = _probe?.controller;
    _caption.text = '';
    setState(() {
      _videoGeneration++;
      _file = null;
      _fileSize = null;
      _contentType = null;
      _probe = null;
      _probing = false;
      _videoError = null;
      _uploaded = null;
      _uploadedFile = null;
      _settings = _settings.copyWith(
          youtubeTitle: '',
          youtubeAiTitle: '',
          firstComment: '',
          reminderNote: '');
      _tikTokSavedBinding = null;
      _scheduled = false;
      _scheduleTime = null;
      _scheduleError = null;
      _aiNote = null;
      _aiError = null;
      _aiResult = null;
      _submitError = null;
      _submitNote = null;
      _submitErrorOffersCalendar = false;
      _uploadFraction = null;
      _result = null;
      _pendingRestore = null;
      _formerClipBytes = null;
      _restoredWithChannels = null;
      _channelSetNotice = null;
    });
    unawaited(previous?.dispose());
  }

  void _openCalendar() {
    widget.onOpenCalendar?.call();
    Navigator.of(context).pop(_postedSomething);
  }

  // ------------------------------------------------------------------ leave

  Future<void> _requestClose() async {
    if (_phase == _SubmitPhase.sending) return;
    if (_dirty || _phase == _SubmitPhase.uploading) {
      final stay = await showPostDeeStatusSheet(
        context,
        data: PostDeeStatusSheetData(
          icon: Icons.edit_note_rounded,
          iconColor: AppTheme.accentCyanInk,
          iconTint: AppTheme.mint,
          title: _t('ออกจากหน้านี้ไหม', 'Leave this page?'),
          body: keepWordsTogether(_t(
              'วิดีโอและแคปชั่นที่ใส่ไว้จะหายไป เว็บไซต์ไม่เก็บฉบับร่าง',
              'The video and caption you added will be lost. The website does not keep drafts.')),
          primaryLabel: _t('ทำต่อ', 'Keep editing'),
          secondaryLabel: _t('ออก', 'Leave'),
        ),
      );
      if (stay != false || !mounted) return;
      // Leaving stops an upload on its way, and the member chose not to
      // keep what they wrote. A send without an answer stays known, so the
      // next visit can say what became of it.
      _cancelRequested = true;
      _submitGeneration++;
      _pendingRestore = null;
      _formMemory.save(
          caption: '', platforms: const [], openSends: _openSends);
    }
    if (!mounted) return;
    Navigator.of(context).pop(_postedSomething);
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final pageHeader = WebComposerHeader.usesPageHeader(context);
    final header = WebComposerHeader(
      pageHeader: pageHeader,
      onClose: _phase == _SubmitPhase.sending
          ? null
          : () => unawaited(_requestClose()),
    );
    final content = result != null
        ? _successView(context, result)
        : LayoutBuilder(
            builder: (context, constraints) =>
                PostDeeLayout.isWideWeb(constraints.maxWidth)
                    ? _wideLayout(context, pageHeader: pageHeader)
                    : _narrowLayout(context, pageHeader: pageHeader));
    return PopScope(
      // Every other way out goes through [_requestClose], which asks before
      // dropping the form and pops `true` after a post was accepted.
      canPop: !_dirty && _phase == _SubmitPhase.idle && !_postedSomething,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _left = true;
        } else {
          unawaited(_requestClose());
        }
      },
      child: WebComposerDropTarget(
        listen: widget.listenForFileDrops,
        enabled: !_busy,
        onDraggingChanged: (dragging) =>
            setState(() => _fileDragging = dragging),
        onDrop: _useDroppedFiles,
        child: Scaffold(
          key: const ValueKey('web-composer-screen'),
          backgroundColor: Colors.transparent,
          body: SafeArea(
            // The web page frame already gives this route 1080 px; the limit
            // here keeps the page readable wherever else it is shown. Beside
            // the sidebar the header spans the page and the form starts at
            // its left edge, as on every website page.
            child: pageHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) => Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: min(constraints.maxWidth,
                                  PostDeeLayout.webComposerMaxWidth),
                              height: constraints.maxHeight,
                              child: content,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: PostDeeLayout.webComposerMaxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [header, Expanded(child: content)],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// Under the website page header the form lines up with its title (32 px
  /// from the side, 24 px below it); elsewhere it keeps its phone margins.
  Widget _wideLayout(BuildContext context, {required bool pageHeader}) {
    final side =
        pageHeader ? PostDeeWebMetrics.pageSidePadding : AppTheme.spaceXl;
    final top = pageHeader ? PostDeeWebMetrics.pageTopPadding : AppTheme.spaceMd;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: SingleChildScrollView(
            key: const ValueKey('web-composer-left-column'),
            padding: EdgeInsets.fromLTRB(
                side, top, AppTheme.spaceMd, AppTheme.spaceXl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _videoSection(context),
                _channelsSection(context),
                _captionSection(context),
                _reminderTextsSection(context),
                _timeSection(context),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            key: const ValueKey('web-composer-right-column'),
            padding: EdgeInsets.fromLTRB(
                AppTheme.spaceMd, top, side, AppTheme.spaceXl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _previewSection(context),
                _actionPanel(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _narrowLayout(BuildContext context, {required bool pageHeader}) {
    final side =
        pageHeader ? PostDeeWebMetrics.pageSidePadding : AppTheme.spaceLg;
    final top = pageHeader ? PostDeeWebMetrics.pageTopPadding : AppTheme.spaceMd;
    return SingleChildScrollView(
      key: const ValueKey('web-composer-single-column'),
      padding: EdgeInsets.fromLTRB(side, top, side, AppTheme.spaceXl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _videoSection(context),
          _previewSection(context, maxHeight: 420),
          _channelsSection(context),
          _captionSection(context),
          _reminderTextsSection(context),
          _timeSection(context),
          _actionPanel(context),
        ],
      ),
    );
  }

  Widget _videoSection(BuildContext context) {
    final file = _file;
    final probe = _probe;
    return WebComposerSection(
      title: _t('วิดีโอ', 'Video'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (file == null)
            WebVideoPickArea(
                onPick: _busy ? null : _pickVideo, dropActive: _fileDragging)
          else
            WebPickedVideoCard(
              name: file.name,
              reading: _probing,
              details: _probing || probe == null
                  ? _t('กำลังอ่านวิดีโอ...', 'Reading the video...')
                  : '${formatWebVideoSize(_fileSize ?? 0)} · '
                      '${formatWebVideoDuration(probe.duration)}',
              onChange: _busy ? null : _pickVideo,
              dropActive: _fileDragging,
            ),
          if (_videoError case final error?) ...[
            const SizedBox(height: AppTheme.spaceSm),
            Semantics(
              liveRegion: true,
              child: PostDeeNotice(
                key: const ValueKey('web-composer-video-error'),
                message: keepWordsTogether(error),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _previewSection(BuildContext context, {double maxHeight = 520}) =>
      WebComposerSection(
        title: _t('ตัวอย่าง', 'Preview'),
        child: WebComposerPreview(
          controller: _probe?.controller,
          hasVideo: _probe != null,
          maxHeight: maxHeight,
        ),
      );

  Widget _channelsSection(BuildContext context) {
    final sets = _sets;
    final postSet = _postSet;
    final Widget body;
    if (_loadingConnections && _connections == null) {
      body = PostDeeSkeletonRegion(
        label: _t('กำลังโหลดช่องทาง', 'Loading channels'),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLg),
          child: Column(children: [
            for (var i = 0; i < connectablePlatforms.length; i++) ...[
              if (i > 0) const SizedBox(height: AppTheme.spaceLg),
              const Row(children: [
                PostDeeSkeleton(
                    width: 32, height: 32, radius: AppTheme.radiusSm),
                SizedBox(width: AppTheme.spaceMd),
                Expanded(child: PostDeeSkeleton(height: 14)),
              ]),
            ],
          ]),
        ),
      );
    } else if (_connectionsFailed && _connections == null) {
      body = Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: PostDeeNotice(
          key: const ValueKey('web-composer-connections-error'),
          message: _t('โหลดช่องทางไม่สำเร็จ', 'Could not load your channels.'),
          actionLabel: _t('ลองใหม่', 'Try again'),
          onAction: () => unawaited(_loadConnections()),
        ),
      );
    } else {
      final unavailable = _unavailableRequiredAccountSet;
      final rows = <Widget>[
        if (unavailable != null)
          // The earlier post's account cannot post: no channel rows until
          // the member chooses where this post goes.
          Padding(
            padding: const EdgeInsets.all(AppTheme.spaceMd),
            child: PostDeeNotice(
              key: const ValueKey('web-composer-account-set-unavailable'),
              message: accountSetUnavailableText(
                  context,
                  switch (sets?.setNumbered(unavailable)) {
                    final set? => socialAccountSetLabel(context, set),
                    null => socialAccountSetDefaultLabel(context, unavailable),
                  },
                  canChoose: true),
              icon: Icons.link_off_outlined,
              actionLabel: _t('เลือกบัญชี', 'Choose account'),
              onAction: _busy ? null : () => unawaited(_chooseAccountSet()),
            ),
          )
        else ...[
          if (sets != null && sets.activeSets.length > 1 && postSet != null)
            AccountSetSelectorTile(
              key: const ValueKey('web-composer-account-set'),
              set: postSet,
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              onTap: _busy ? null : () => unawaited(_chooseAccountSet()),
            ),
          // Shown only when the account has saved sets.
          if (_channelPresets.isNotEmpty)
            WebComposerChannelSetsRow(
              presets: _channelPresets,
              enabled: !_busy,
              matchingPresetId: _matchingChannelSetId,
              notice: _visibleChannelSetNotice,
              onApply: _applyChannelSet,
            ),
          for (final platform in _channelPlatforms) _channelRow(platform),
        ],
      ];
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: AppTheme.borderSoft),
            rows[i],
          ],
        ],
      );
    }
    return WebComposerSection(
      title: _t('ช่องทาง', 'Channels'),
      child: PostDeeCard(padding: EdgeInsets.zero, child: body),
    );
  }

  Widget _channelRow(SocialPlatform platform) {
    final connection = _connectionFor(platform);
    final logo = SocialPlatformLogo(platform: platform, size: 32);
    final title = Text(platform.localizedLabel(postDeeLanguageCode(context)),
        style: AppTheme.bodyStrong);
    if (_planLocked(platform)) {
      return ListTile(
        key: ValueKey('web-composer-channel-${platform.apiValue}'),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        leading: Opacity(opacity: 0.55, child: logo),
        title: title,
        subtitle: PostDeeBalancedWrap(child: Text(
            _t('ใช้ได้เมื่อสมัครแพ็กเกจ', 'Available with a paid plan'),
            key: ValueKey('web-composer-plan-locked-${platform.apiValue}'),
            style: AppTheme.captionText)),
        trailing: PostDeePressFeedback(
          child: OutlinedButton.icon(
            key: ValueKey('web-composer-plans-${platform.apiValue}'),
            onPressed: _busy ? null : () => unawaited(_openPlans()),
            icon: const Icon(Icons.lock_outline_rounded, size: 16),
            label: PostDeeOneLine(child: Text(_t('ดูแพ็กเกจ', 'See plans'))),
          ),
        ),
      );
    }
    if (connection == null || connection.needsReconnect) {
      final reconnect = connection?.needsReconnect ?? false;
      return ListTile(
        key: ValueKey('web-composer-channel-${platform.apiValue}'),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        leading: logo,
        title: title,
        subtitle: PostDeeBalancedWrap(child: Text(
            reconnect
                ? _t('ต้องเชื่อมบัญชีใหม่ก่อนโพสต์',
                    'Reconnect this account before posting.')
                : _t('ยังไม่ได้เชื่อมต่อ', 'Not connected'),
            style: AppTheme.captionText)),
        trailing: PostDeePressFeedback(
          child: OutlinedButton(
            key: ValueKey('web-composer-connect-${platform.apiValue}'),
            onPressed: _busy ? null : () => unawaited(_openConnections()),
            child: PostDeeOneLine(
                child: Text(reconnect
                    ? _t('เชื่อมใหม่', 'Reconnect')
                    : _t('เชื่อมต่อ', 'Connect'))),
          ),
        ),
      );
    }
    final problem = _durationProblem(platform);
    final selected = _selected.contains(platform);
    final account = _accountName(connection);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: ValueKey('web-composer-channel-${platform.apiValue}'),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
          secondary: logo,
          title: title,
          subtitle: problem != null
              ? PostDeeBalancedWrap(child: Text(keepWordsTogether(_durationProblemText(platform, problem)),
                  key: ValueKey(
                      'web-composer-channel-reason-${platform.apiValue}'),
                  style: AppTheme.captionText.copyWith(color: AppTheme.warning)))
              : PostDeeBalancedWrap(child: Text(account, style: AppTheme.captionText)),
          value: selected && problem == null,
          onChanged: problem != null || _busy
              ? null
              : (value) => _toggle(platform, value),
        ),
        if (selected && problem == null) _settingsLine(platform),
      ],
    );
  }

  Widget _settingsLine(SocialPlatform platform) {
    if (platform.isReminder) {
      return WebComposerReminderLine(platform: platform);
    }
    final (ready, status) = switch (platform) {
      SocialPlatform.tiktok => _tikTokReady
          ? (
              true,
              _settings.tiktokPublishMode == TikTokPublishMode.directPost
                  ? _t('ตั้งค่าแล้ว · โพสต์ตรง', 'Ready · Direct post')
                  : _t('ตั้งค่าแล้ว · ส่งเป็นร่าง', 'Ready · Send as draft'),
            )
          : (false, _t('ต้องตั้งค่าก่อนโพสต์', 'Needs setup before posting')),
      SocialPlatform.youtubeShorts =>
        _youtubeReady && _settingsSaved.contains(platform)
            ? (true, _t('ตั้งค่าแล้ว', 'Ready'))
            : _youtubeReady
                ? (true, _t('ใช้ค่าที่ตั้งไว้', 'Using saved settings'))
                : (
                    false,
                    _t('ต้องตั้งค่าก่อนโพสต์', 'Needs setup before posting')
                  ),
      _ => _settingsSaved.contains(platform)
          ? (true, _t('ตั้งค่าแล้ว', 'Ready'))
          : (true, _t('ใช้ค่าเริ่มต้น', 'Using default settings')),
    };
    // Text only, no status icon; the amber text marks a channel that still
    // needs setup.
    final statusLine = Row(children: [
      Expanded(
        child: PostDeeBalancedWrap(child: Text(status,
            key: ValueKey('web-composer-settings-status-${platform.apiValue}'),
            style: ready
                ? AppTheme.captionText
                : AppTheme.captionText.copyWith(color: AppTheme.warning))),
      ),
    ]);
    final button = TextButton(
      key: ValueKey('web-composer-settings-${platform.apiValue}'),
      onPressed: _busy ? null : () => unawaited(_openSettings(platform)),
      child: PostDeeBalancedWrap(child: Text(ready ? _t('แก้ไข', 'Edit') : _t('ตั้งค่า', 'Set up'))),
    );
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return Padding(
      // Lined up under the channel name, past the logo.
      padding: const EdgeInsetsDirectional.fromSTEB(
          AppTheme.spaceLg + 32 + AppTheme.spaceLg,
          0,
          AppTheme.spaceSm,
          AppTheme.spaceSm),
      child: LayoutBuilder(
        // Large text or a narrow window puts the button under the status,
        // so the status keeps its width.
        builder: (context, constraints) =>
            largeText || constraints.maxWidth < 280
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      statusLine,
                      Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: button),
                    ],
                  )
                : Row(children: [Expanded(child: statusLine), button]),
      ),
    );
  }

  Widget _captionSection(BuildContext context) {
    final limit = _captionCharacterLimit;
    final length = _caption.text.trim().length;
    final quota = _captionQuota;
    final limitError = _captionLimitText();
    return WebComposerSection(
      title: _t('แคปชั่น', 'Caption'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeCard(
            padding: const EdgeInsets.all(AppTheme.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_arrivedSends.isNotEmpty) ...[
                  WebComposerReachedLine(
                      notSentTo: {
                        for (final missing in _arrivedSends.values) ...missing,
                      },
                      onOpenCalendar: _busy ? null : _openCalendar),
                  const SizedBox(height: AppTheme.spaceXs),
                ],
                if (_restoredWithChannels case final withChannels?) ...[
                  WebComposerRestoredLine(
                    withChannels: withChannels,
                    onClear: _busy ? null : _clearRestoredForm,
                  ),
                  const SizedBox(height: AppTheme.spaceXs),
                ],
                TextField(
                  key: const ValueKey('web-composer-caption'),
                  controller: _caption,
                  // Editable while AI works: the answer then keeps the
                  // seller's text instead of replacing it.
                  readOnly: _phase != _SubmitPhase.idle || _result != null,
                  minLines: 5,
                  maxLines: 14,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: _t('เขียนแคปชั่นสำหรับโพสต์นี้',
                        'Write a caption for this post'),
                    counterText: limit == null ? null : '$length / $limit',
                  ),
                ),
                const SizedBox(height: AppTheme.spaceMd),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PostDeePressFeedback(
                    child: OutlinedButton.icon(
                      key: const ValueKey('web-composer-ai-caption'),
                      onPressed:
                          _busy ? null : () => unawaited(_generateCaption()),
                      icon: _generatingCaption
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.edit_note_rounded, size: 20),
                      // The AI reads the chosen clip itself (its file goes
                      // up as `ai-caption-video`), so the label says so.
                      label: PostDeeBalancedWrap(child: Text(_t('ให้ AI เขียนจากคลิป', 'Write with AI from the clip'))),
                    ),
                  ),
                ),
                if (_aiNote case final note?) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  Semantics(
                    liveRegion: true,
                    child: PostDeeNotice(
                      key: const ValueKey('web-composer-ai-note'),
                      subtle: true,
                      icon: Icons.info_outline_rounded,
                      message: keepWordsTogether(note),
                    ),
                  ),
                ],
                if (_aiResult != null && !_generatingCaption) ...[
                  const SizedBox(height: AppTheme.spaceXs),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const ValueKey('web-composer-ai-reopen-result'),
                      onPressed:
                          _busy ? null : () => unawaited(_openAiResult()),
                      child: PostDeeBalancedWrap(
                          child: Text(_t(
                              'ดูผล AI ที่สร้างไว้ · ไม่ใช้เครดิตเพิ่ม',
                              'View saved AI results · No extra credits'))),
                    ),
                  ),
                ],
                if (_aiError case final error?) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  Semantics(
                    liveRegion: true,
                    child: PostDeeNotice(
                      key: const ValueKey('web-composer-ai-error'),
                      message: keepWordsTogether(error),
                    ),
                  ),
                ],
                if (limitError != null) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  PostDeeNotice(
                    key: const ValueKey('web-composer-caption-limit'),
                    message: keepWordsTogether(limitError),
                  ),
                ],
                if (_selected.contains(SocialPlatform.instagramReels))
                  InstagramHashtagWarning(caption: _caption.text),
              ],
            ),
          ),
          if (quota != null && quota.canUseCaptions) ...[
            const SizedBox(height: AppTheme.spaceSm),
            CaptionQuotaStrip(
                plan: quota.plan,
                quota: quota.quota,
                freeWelcome: quota.freeWelcome),
          ],
        ],
      ),
    );
  }

  /// The automatic channels among [platforms] whose connection says
  /// PostDee posts the first comment and whose [settings] allow it (round 2,
  /// 2026-12-17; TikTok, YouTube Shorts and Threads since round 3). Older
  /// servers never say so, so they are never sent one.
  Set<SocialPlatform> _automaticFirstCommentPlatformsOf(
          Iterable<SocialPlatform> platforms,
          [PlatformPublishSettings? settings]) =>
      automaticFirstCommentPlatforms(platforms, _connectionFor,
          settings: settings ?? _settings);

  /// Why the post cannot go while its first comment is longer than a
  /// chosen channel that takes it allows (TikTok 150, Threads 500); null
  /// while it fits.
  String? _firstCommentTooLongText() =>
      switch (firstCommentTooLongFor(_settings.firstComment,
          _automaticFirstCommentPlatformsOf(_selected))) {
        final platform? => firstCommentTooLongText(context, platform),
        null => null,
      };

  /// The post's first comment, while a chosen channel takes it (a reminder
  /// channel, 2026-12-17, or since round 2 an automatic channel whose
  /// connection says so and whose settings allow it), and the note to self
  /// with a reminder channel. Hidden otherwise; what was typed stays, and
  /// only those channels are sent it. Titled for reminder channels only
  /// when they alone take the comment.
  Widget _reminderTextsSection(BuildContext context) {
    final automatic = _automaticFirstCommentPlatformsOf(_selected);
    final targets = FirstCommentTargets.of(_selected, automatic: automatic);
    if (targets == null) return const SizedBox.shrink();
    final card = ReminderPostTextsCard(
      key: const ValueKey('web-composer-reminder-texts'),
      keyPrefix: 'web-composer-reminder',
      showTitle: false,
      targets: targets,
      automaticPlatforms: automatic,
      firstComment: _settings.firstComment,
      note: _settings.reminderNote,
      readOnly: _phase != _SubmitPhase.idle || _result != null,
      onFirstCommentChanged: (text) =>
          setState(() => _settings = _settings.copyWith(firstComment: text)),
      onNoteChanged: (text) =>
          setState(() => _settings = _settings.copyWith(reminderNote: text)),
    );
    if (targets != FirstCommentTargets.reminder) {
      return Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
          child: card);
    }
    return WebComposerSection(
        title: _t('สำหรับช่องทางแจ้งเตือน', 'For reminder channels'),
        child: card);
  }

  Widget _timeSection(BuildContext context) => WebComposerSection(
        title: _t('เวลาโพสต์', 'Posting time'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeCard(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: PublishSchedulePanel(
                now: widget.now,
                selectedDate: _scheduleDate,
                selectedTime: _scheduleTime,
                scheduled: _scheduled,
                schedulePlan: _subscription?.plan,
                scheduleMaxAheadDays: _subscription?.maxScheduleAheadDays,
                enabled: !_busy,
                showTitle: false,
                keyPrefix: 'web-composer',
                onPostNow: () => _changeSchedule(() {
                  _scheduled = false;
                  _scheduleError = null;
                }),
                onSchedule: () => unawaited(_startSchedule()),
                onQuickDaySelected: _setScheduleDay,
                onTimeSelected: _setScheduleTime,
                onPickCustomTime: () => unawaited(_pickScheduleTime()),
                onPickCustomDate: () => unawaited(_pickScheduleDate()),
              ),
            ),
            // Said once, where the time is chosen; every time on the page
            // is the member's own clock time.
            if (_scheduled) ...[
              const SizedBox(height: AppTheme.spaceSm),
              PostDeeBalancedWrap(
                  child: Text(postDeeLocalTimeZoneNote(context, now: widget.now()),
                      key: const ValueKey('web-composer-time-zone'),
                      style: AppTheme.captionText)),
            ],
            if (_scheduleError case final error?) ...[
              const SizedBox(height: AppTheme.spaceSm),
              Semantics(
                liveRegion: true,
                child: PostDeeNotice(
                  key: const ValueKey('web-composer-schedule-error'),
                  message: keepWordsTogether(error),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _actionPanel(BuildContext context) {
    final subscription = _subscription;
    final count = _selected.length;
    final at = _scheduledAt;
    final problems = _blockingProblems();
    final canPost = !_busy && problems.isEmpty;
    final language = postDeeLanguageCode(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeCard(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WebComposerSummaryRow(
                key: const ValueKey('web-composer-summary-channels'),
                label: _t('ช่องทาง', 'Channels'),
                value: '$count',
              ),
              WebComposerSummaryRow(
                key: const ValueKey('web-composer-summary-time'),
                label: _t('เวลา', 'Time'),
                value: at == null
                    ? _t('โพสต์เลย', 'Post now')
                    : postDeeDateTime(at,
                        languageCode: language, now: widget.now()),
              ),
              if (subscription == null || !subscription.unlimitedPosts)
                WebComposerSummaryRow(
                  key: const ValueKey('web-composer-summary-credits'),
                  label: _t('ใช้เครดิตโพสต์', 'Post credits used'),
                  value: '$_creditsUsed',
                ),
            ],
          ),
        ),
        if (subscription != null) ...[
          const SizedBox(height: AppTheme.spaceSm),
          PostQuotaStrip(
              subscription: subscription,
              reminderChannelsOnly: _selected.isNotEmpty &&
                  _selected.every((platform) => platform.isReminder)),
        ],
        const SizedBox(height: AppTheme.spaceLg),
        if (_phase != _SubmitPhase.idle) ...[
          _progress(context),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('web-composer-submit'),
            onPressed: canPost ? () => unawaited(_submit()) : null,
            child: PostDeeBalancedWrap(
                child: Text(webComposerSubmitLabel(context,
                    count: count, scheduled: _scheduled))),
          ),
        ),
        if (_submitError case final error?) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Semantics(
            liveRegion: true,
            child: PostDeeNotice(
              key: const ValueKey('web-composer-submit-error'),
              message: keepWordsTogether(error),
              actionLabel: _submitErrorOffersCalendar
                  ? _t('ดูในปฏิทิน', 'View in Calendar')
                  : null,
              onAction: _submitErrorOffersCalendar ? _openCalendar : null,
            ),
          ),
        ] else if (_submitNote case final note?) ...[
          const SizedBox(height: AppTheme.spaceSm),
          PostDeeNotice(
            key: const ValueKey('web-composer-submit-note'),
            subtle: true,
            icon: Icons.info_outline_rounded,
            message: keepWordsTogether(note),
          ),
        ] else if (problems.isNotEmpty && _phase == _SubmitPhase.idle) ...[
          const SizedBox(height: AppTheme.spaceSm),
          WebComposerMissingSteps(
              key: const ValueKey('web-composer-next-step'),
              problems: problems),
        ],
      ],
    );
  }

  Widget _progress(BuildContext context) {
    final uploading = _phase == _SubmitPhase.uploading;
    final percent = ((_uploadFraction ?? 0) * 100).floor();
    final label = switch (_phase) {
      _SubmitPhase.uploading =>
        _t('กำลังอัปโหลดวิดีโอ $percent%', 'Uploading video $percent%'),
      _SubmitPhase.sending => _t('กำลังส่งโพสต์', 'Sending the post'),
      _ => _t('กำลังเตรียมโพสต์', 'Getting the post ready'),
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: PostDeeBalancedWrap(child: Text(label,
                  key: const ValueKey('web-composer-progress-label'),
                  style: AppTheme.labelText)),
            ),
            if (uploading)
              TextButton(
                key: const ValueKey('web-composer-cancel-upload'),
                onPressed: _cancelRequested ? null : _cancelUpload,
                child: PostDeeBalancedWrap(child: Text(_t('ยกเลิก', 'Cancel'))),
              ),
          ]),
          const SizedBox(height: AppTheme.spaceXs),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            child: LinearProgressIndicator(
              key: const ValueKey('web-composer-progress'),
              value: uploading ? _uploadFraction : null,
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _successView(BuildContext context, _WebComposerOutcome result) {
    final language = postDeeLanguageCode(context);
    final channels =
        result.platforms.map((p) => p.localizedLabel(language)).join(', ');
    final at = result.scheduledAt;
    final when = at == null
        ? null
        : postDeeDateTime(at, languageCode: language, now: widget.now());
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spaceXl),
        // The narrow reading column of the website's sign-in screens.
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: PostDeeLayout.webPreShellMaxWidth),
          child: Column(
            key: const ValueKey('web-composer-success'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PostDeeSuccessMark(size: 96),
              const SizedBox(height: AppTheme.spaceLg),
              Semantics(
                liveRegion: true,
                child: PostDeeBalancedWrap(child: Text(
                    at == null
                        ? _t('ส่งโพสต์แล้ว', 'Post sent')
                        : _t('ตั้งเวลาโพสต์แล้ว', 'Post scheduled'),
                    key: const ValueKey('web-composer-success-title'),
                    textAlign: TextAlign.center,
                    style: AppTheme.sectionTitle)),
              ),
              const SizedBox(height: AppTheme.spaceSm),
              PostDeeBalancedWrap(child: Text(
                  keepWordsTogether(when == null
                      ? _t('กำลังส่งไป $channels ดูผลได้ในปฏิทิน',
                          'Sending to $channels. See how it goes in Calendar.')
                      : _t('จะโพสต์ $when ไปที่ $channels',
                          'Will post on $when to $channels.')),
                  key: const ValueKey('web-composer-success-body'),
                  textAlign: TextAlign.center,
                  style: AppTheme.bodyText
                      .copyWith(color: AppTheme.textSecondary))),
              const SizedBox(height: AppTheme.spaceXl),
              PostDeePressFeedback(
                child: FilledButton(
                  key: const ValueKey('web-composer-open-calendar'),
                  onPressed: _openCalendar,
                  child: PostDeeBalancedWrap(child: Text(_t('ดูในปฏิทิน', 'View in Calendar'))),
                ),
              ),
              const SizedBox(height: AppTheme.spaceSm),
              PostDeePressFeedback(
                child: OutlinedButton(
                  key: const ValueKey('web-composer-new-post'),
                  onPressed: _startNewPost,
                  child: PostDeeBalancedWrap(child: Text(_t('สร้างโพสต์ใหม่', 'Create another post'))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
