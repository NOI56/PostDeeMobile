import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_toast.dart';
import 'channel_localizations.dart';
import 'platform_publish_settings.dart';
import 'platform_settings_scaffold.dart';

String tikTokPrivacyLabel(TikTokPrivacyLevel value) => switch (value) {
      TikTokPrivacyLevel.publicToEveryone => 'ทุกคน',
      TikTokPrivacyLevel.mutualFollowFriends => 'เพื่อนที่ติดตามกัน',
      TikTokPrivacyLevel.followerOfCreator => 'ผู้ติดตาม',
      TikTokPrivacyLevel.selfOnly => 'เฉพาะฉัน',
    };

class TikTokSettingsSelection {
  const TikTokSettingsSelection(this.settings, this.options);
  final PlatformPublishSettings settings;
  final TikTokPublishingOptionsResult? options;
}

const tikTokOptionsChangedMessage =
    'ข้อมูลบัญชี TikTok เปลี่ยนแล้ว ตรวจตัวเลือกอีกครั้ง';

/// Whether a newer lookup changes anything the member chooses from. The
/// avatar address and the duration limit are not choices here.
bool _sameTikTokChoices(
    TikTokPublishingOptionsResult a, TikTokPublishingOptionsResult b) {
  final x = a.creatorInfo;
  final y = b.creatorInfo;
  return a.connectionId == b.connectionId &&
      a.creatorInfoRevision == b.creatorInfoRevision &&
      x.creatorUsername == y.creatorUsername &&
      x.creatorNickname == y.creatorNickname &&
      setEquals(x.privacyLevelOptions.toSet(), y.privacyLevelOptions.toSet()) &&
      x.commentDisabled == y.commentDisabled &&
      x.duetDisabled == y.duetDisabled &&
      x.stitchDisabled == y.stitchDisabled;
}

/// The capabilities belong to this opening/account, never to a saved draft.
class TikTokPublishingSettingsSheet extends StatefulWidget {
  const TikTokPublishingSettingsSheet(
      {super.key,
      required this.initialSettings,
      this.connectionDisplayName,
      this.clipContextLabel,
      this.memoryMessage,
      required this.directPostAvailable,
      this.directPostPublicOnly = false,
      this.inboxDraftCaptionIncluded = true,
      required this.loadOptions,
      required this.isCurrent,
      this.recentOptions,
      this.agreementsAtReview = false,
      this.onDirectPostUnavailable});
  final PlatformPublishSettings initialSettings;
  final String? connectionDisplayName;
  final String? clipContextLabel;
  final String? memoryMessage;
  final Future<TikTokPublishingOptionsResult> Function() loadOptions;
  final bool Function() isCurrent;

  /// Account details the caller read a short while ago for this same account.
  /// Direct Post shows them at once so the member can choose without waiting;
  /// the sheet still loads the latest details and Save waits for them.
  final TikTokPublishingOptionsResult? recentOptions;

  /// Whether the server currently offers TikTok Direct Post. When false the
  /// sheet offers only the draft delivery and never loads Direct options.
  final bool directPostAvailable;

  /// The connection's `directPostPublicOnly`: Direct Post videos are always
  /// public, so the audience is shown as fixed and music usage is confirmed by
  /// the "By posting, you agree" line instead of a checkbox.
  final bool directPostPublicOnly;

  /// The connection's `inboxDraftCaptionIncluded`. When false the draft choice
  /// says that the caption must be written in TikTok.
  final bool inboxDraftCaptionIncluded;

  /// Called when loading Direct options finds that Direct Post was closed, so
  /// the caller can refresh its connections.
  final VoidCallback? onDirectPostUnavailable;

  /// Opened on the channels step, before the clip (owner decision
  /// 2026-12-13): Save keeps the choices without TikTok's agreements, which
  /// cover the clip and caption and are asked when the post enters review.
  final bool agreementsAtReview;

  @override
  State<TikTokPublishingSettingsSheet> createState() => _TikTokSettingsState();
}

class _TikTokSettingsState extends State<TikTokPublishingSettingsSheet> {
  late PlatformPublishSettings _settings;
  TikTokPublishingOptionsResult? _options;
  // True once [_options] came from this opening's own lookup. Until then the
  // choices may show the caller's recent details, but Save stays off.
  bool _optionsLatest = false;
  // The latest lookup changed details shown from the recent copy.
  bool _optionsChanged = false;
  bool _loading = false;
  bool _commercial = false;
  String? _error;
  int _generation = 0;
  // Set when the options request reports that Direct Post is closed.
  bool _directPostClosed = false;

  bool get _directPostAvailable =>
      widget.directPostAvailable && !_directPostClosed;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings.copyWith(
      // A remembered default, restored draft or "post again" may still ask
      // for Direct Post after it was closed. Start in draft mode instead.
      tiktokPublishMode: widget.directPostAvailable
          ? widget.initialSettings.tiktokPublishMode
          : TikTokPublishMode.inboxDraft,
      tiktokMusicUsageConfirmed: false,
      tiktokBrandedContentPolicyConfirmed: false,
      tiktokCreatorInfoRevision: null,
      tiktokVideoDurationSeconds: null,
    );
    _commercial = _settings.tiktokBrandContentToggle ||
        _settings.tiktokBrandOrganicToggle;
    PostDeeAuthSessionStore.instance.addListener(_ownerChanged);
    if (_settings.tiktokPublishMode == TikTokPublishMode.directPost) {
      _showRecent();
      unawaited(_load());
    }
  }

  /// Show the caller's recent account details while the latest load runs.
  void _showRecent() {
    final recent = widget.recentOptions;
    if (recent == null || !widget.isCurrent()) return;
    _options = recent;
    _settings = _fitted(recent, resetConsents: true);
  }

  /// Whether Direct Post shows the fixed public audience for [info]: the
  /// server said so and these options offer public viewing.
  bool _publicOnly(TikTokCreatorInfo? info) =>
      widget.directPostPublicOnly &&
      info != null &&
      info.privacyLevelOptions.contains(TikTokPrivacyLevel.publicToEveryone);

  /// The choices as saved. With the fixed public audience the music usage
  /// line on screen is the confirmation, so it is not a separate tick.
  PlatformPublishSettings get _chosen =>
      _settings.tiktokPublishMode == TikTokPublishMode.directPost &&
              _publicOnly(_options?.creatorInfo)
          ? _settings.copyWith(tiktokMusicUsageConfirmed: true)
          : _settings;

  /// The current choices limited to what [options] allows. Confirmations are
  /// cleared when the context they were given in may have changed.
  PlatformPublishSettings _fitted(TikTokPublishingOptionsResult options,
      {required bool resetConsents}) {
    final info = options.creatorInfo;
    final fitted = _settings.copyWith(
      tiktokCreatorInfoRevision: options.creatorInfoRevision,
      // The only audience there is needs no choice.
      tiktokPrivacyLevel: _publicOnly(info)
          ? TikTokPrivacyLevel.publicToEveryone
          : info.privacyLevelOptions.contains(_settings.tiktokPrivacyLevel)
              ? _settings.tiktokPrivacyLevel
              : null,
      tiktokAllowComment: !info.commentDisabled && _settings.tiktokAllowComment,
      tiktokAllowDuet: !info.duetDisabled && _settings.tiktokAllowDuet,
      tiktokAllowStitch: !info.stitchDisabled && _settings.tiktokAllowStitch,
    );
    return resetConsents
        ? fitted.copyWith(
            tiktokMusicUsageConfirmed: false,
            tiktokBrandedContentPolicyConfirmed: false)
        : fitted;
  }

  @override
  void dispose() {
    _generation++;
    PostDeeAuthSessionStore.instance.removeListener(_ownerChanged);
    super.dispose();
  }

  void _ownerChanged() {
    if (!widget.isCurrent() && mounted) {
      _generation++;
      setState(() {
        _options = null;
        _optionsLatest = false;
        _optionsChanged = false;
        _loading = false;
        _settings = _settings.copyWith(
            tiktokMusicUsageConfirmed: false,
            tiktokBrandedContentPolicyConfirmed: false,
            tiktokCreatorInfoRevision: null);
        _error = 'บัญชีหรือโพสต์นี้เปลี่ยนแล้ว กรุณาปิดแล้วเปิดการตั้งค่า TikTok อีกครั้ง';
      });
    }
  }

  /// Loads this opening's latest account details. Details already on screen
  /// (recent ones) stay visible meanwhile; Save waits for this result.
  Future<void> _load() async {
    if (!widget.isCurrent() ||
        _settings.tiktokPublishMode != TikTokPublishMode.directPost) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _optionsLatest = false;
      _optionsChanged = false;
    });
    try {
      final options = await widget.loadOptions();
      if (!mounted || generation != _generation || !widget.isCurrent()) return;
      final shown = _options;
      final unchanged = shown != null && _sameTikTokChoices(shown, options);
      setState(() {
        _options = options;
        _optionsLatest = true;
        _optionsChanged = shown != null && !unchanged;
        // Confirmations given against the same details still hold.
        _settings = _fitted(options, resetConsents: !unchanged);
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        if (error is ApiException &&
            error.code == tikTokDirectPostDisabledCode) {
          _generation++;
          setState(() {
            _directPostClosed = true;
            _loading = false;
            _options = null;
            _optionsLatest = false;
            _optionsChanged = false;
            _error = null;
            _settings = _settings.copyWith(
                tiktokPublishMode: TikTokPublishMode.inboxDraft,
                tiktokCreatorInfoRevision: null,
                tiktokVideoDurationSeconds: null,
                tiktokMusicUsageConfirmed: false,
                tiktokBrandedContentPolicyConfirmed: false);
          });
          widget.onDirectPostUnavailable?.call();
          return;
        }
        setState(
            () => _error = 'โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ กรุณาลองใหม่');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _change(PlatformPublishSettings settings, {bool resetConsents = false}) =>
      setState(() {
        // Viewer/interaction choices do not change the music or policy text.
        // Disclosure changes must be acknowledged in their new context.
        _settings = resetConsents
            ? settings.copyWith(
                tiktokMusicUsageConfirmed: false,
                tiktokBrandedContentPolicyConfirmed: false)
            : settings;
      });

  void _selectMode(TikTokPublishMode mode) {
    if (_settings.tiktokPublishMode == mode || !widget.isCurrent()) return;
    if (mode == TikTokPublishMode.directPost && !_directPostAvailable) return;
    // A late result from a previous Direct opening cannot restore its consent.
    _generation++;
    setState(() {
      _options = null;
      _optionsLatest = false;
      _optionsChanged = false;
      _loading = false;
      _error = null;
      _settings = _settings.copyWith(
          tiktokPublishMode: mode,
          tiktokCreatorInfoRevision: null,
          tiktokVideoDurationSeconds: null,
          tiktokMusicUsageConfirmed: false,
          tiktokBrandedContentPolicyConfirmed: false);
      if (mode == TikTokPublishMode.directPost) _showRecent();
    });
    if (mode == TikTokPublishMode.directPost) unawaited(_load());
  }

  Future<void> _policy(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      // Reading a policy must never accept it or interrupt the current choices.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
          ChannelText('เปิดเงื่อนไข TikTok ไม่สำเร็จ '
              'ลองใหม่หรือเปิดลิงก์นี้ในเบราว์เซอร์: $url'),
          tone: PostDeeToastTone.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final direct = _settings.tiktokPublishMode == TikTokPublishMode.directPost;
    final info = _options?.creatorInfo;
    final publicOnly = _publicOnly(info);
    final chosen = _chosen;
    final commercialIncomplete = _commercial &&
        !_settings.tiktokBrandContentToggle &&
        !_settings.tiktokBrandOrganicToggle;
    const waitingForLatest = 'รอข้อมูลบัญชี TikTok ล่าสุดก่อนตั้งค่าโพสต์ตรง';
    // Before the clip the agreements are not asked, so they cannot stop Save.
    final checked = widget.agreementsAtReview
        ? chosen.copyWith(
            tiktokMusicUsageConfirmed: true,
            tiktokBrandedContentPolicyConfirmed: true)
        : chosen;
    final validation = direct
        ? info == null
            ? waitingForLatest
            : commercialIncomplete
                ? 'เลือกชนิดเนื้อหาเชิงพาณิชย์ก่อน'
                : checked.validateTikTokCreatorInfo(info,
                        validateDuration: false) ??
                    (_optionsLatest ? null : waitingForLatest)
        : null;
    final canSave = widget.isCurrent() &&
        checked.canSubmit(SocialPlatform.tiktok) &&
        (!direct || (!_loading && _optionsLatest && validation == null));
    return PlatformSettingsScaffold(
      platform: SocialPlatform.tiktok,
      displayName: info?.creatorNickname ?? widget.connectionDisplayName ?? '',
      memoryMessage: widget.memoryMessage,
      onSave: canSave
          ? () => Navigator.pop(context,
              TikTokSettingsSelection(chosen, direct ? _options : null))
          : null,
      validationMessage: !widget.isCurrent()
          ? 'บัญชีหรือโพสต์นี้เปลี่ยนแล้ว กรุณาปิดแล้วเปิดการตั้งค่า TikTok อีกครั้ง'
          : direct
              ? _error ?? validation
              : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.clipContextLabel case final label?) ...[
          PostDeeBalancedWrap(child: Text(label,
              key: const ValueKey('tiktok-clip-context'),
              style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: 12),
        ],
        // With Direct Post closed only one way to send is left, so there is
        // no chooser; the draft section below explains what happens.
        if (_directPostAvailable) ...[
          const ChannelText('วิธีส่งวิดีโอ',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            PostDeePressFeedback(child: ChoiceChip(
                key: const ValueKey('uploader-tiktok-mode-inbox'),
                label: const ChannelText('ส่งเป็นร่างเข้า TikTok'),
                selected: !direct,
                onSelected: (_) => _selectMode(TikTokPublishMode.inboxDraft))),
            PostDeePressFeedback(child: ChoiceChip(
                key: const ValueKey('uploader-tiktok-mode-direct'),
                label: const ChannelText('โพสต์ตรง'),
                selected: direct,
                onSelected: (_) => _selectMode(TikTokPublishMode.directPost))),
          ]),
          const SizedBox(height: 12),
        ],
        if (_directPostClosed) ...[
          PostDeeNotice(
              key: const ValueKey('uploader-tiktok-direct-closed'),
              subtle: true,
              icon: Icons.info_outline,
              message: localizeChannelMessage(
                  context, tikTokDirectPostClosedMessage)),
          const SizedBox(height: 8),
        ],
        if (!direct)
          PlatformSettingsSection(
              title: 'ตั้งค่าต่อใน TikTok',
              description: 'คลิปจะถูกส่งเข้า TikTok จริง และใช้เครดิตโพสต์',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ChannelText('วิดีโอจะถูกส่งเข้า TikTok Inbox '
                        'ให้คุณเปิด TikTok เพื่อตรวจ แก้ไข และยืนยันเผยแพร่ต่อ'),
                    // The draft carries only the video here.
                    if (!widget.inboxDraftCaptionIncluded) ...[
                      const SizedBox(height: 8),
                      PostDeeNotice(
                          key: const ValueKey('uploader-tiktok-inbox-no-caption'),
                          subtle: true,
                          icon: Icons.info_outline,
                          message: channelText(
                              context,
                              'แคปชั่นจะไม่ถูกส่งไปกับร่างใน TikTok '
                                  'เขียนแคปชั่นในแอป TikTok ตอนโพสต์',
                              'The caption is not sent with the TikTok draft. '
                                  'Write it in the TikTok app when you post.')),
                    ],
                  ])),
        // Recent details already on screen need no bar; Save shows the wait.
        if (direct && _loading && info == null) const LinearProgressIndicator(),
        if (direct && _error != null) ...[
          TextButton(
              key: const ValueKey('uploader-tiktok-options-retry'),
              onPressed: widget.isCurrent() ? _load : null,
              child: const ChannelText('ลองใหม่')),
        ],
        if (direct && info != null && _optionsChanged) ...[
          PostDeeNotice(
              key: const ValueKey('uploader-tiktok-options-changed'),
              subtle: true,
              icon: Icons.info_outline,
              message: localizeChannelMessage(
                  context, tikTokOptionsChangedMessage)),
          const SizedBox(height: 8),
        ],
        if (direct && info != null) ...[
          PlatformSettingsSection(
              title: 'ผู้ชมและการโต้ตอบ',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (publicOnly)
                      _publicAudience(context)
                    else ...[
                    if (largeText) ...[
                      ExcludeSemantics(child: ChannelText('ใครดูวิดีโอนี้ได้',
                          style: Theme.of(context).textTheme.bodyLarge)),
                      const SizedBox(height: 8),
                    ],
                    Semantics(
                      label: largeText ? localizeChannelMessage(context, 'ใครดูวิดีโอนี้ได้') : null,
                      child: DropdownButtonFormField<TikTokPrivacyLevel>(
                        isExpanded: true,
                        isDense: !largeText,
                        itemHeight: largeText ? null : kMinInteractiveDimension,
                        key: ValueKey('uploader-tiktok-privacy'),
                        initialValue: _settings.tiktokPrivacyLevel,
                        decoration: InputDecoration(
                            labelText: largeText ? null : localizeChannelMessage(context, 'ใครดูวิดีโอนี้ได้'),
                            hintText: localizeChannelMessage(context, 'เลือกว่าใครดูได้')),
                        items: info.privacyLevelOptions
                            .map((value) => DropdownMenuItem(
                                value: value,
                                enabled:
                                    !(value == TikTokPrivacyLevel.selfOnly &&
                                        _settings.tiktokBrandContentToggle),
                                child: ChannelText(tikTokPrivacyLabel(value))))
                            .toList(),
                        onChanged: (value) => _change(
                            _settings.copyWith(tiktokPrivacyLevel: value)))),
                    ],
                    const SizedBox(height: 12),
                    _interaction(
                        'comment',
                        'อนุญาตความคิดเห็น',
                        _settings.tiktokAllowComment,
                        info.commentDisabled,
                        (value) =>
                            _settings.copyWith(tiktokAllowComment: value)),
                    _interaction(
                        'duet',
                        'อนุญาต Duet',
                        _settings.tiktokAllowDuet,
                        info.duetDisabled,
                        (value) => _settings.copyWith(tiktokAllowDuet: value)),
                    _interaction(
                        'stitch',
                        'อนุญาต Stitch',
                        _settings.tiktokAllowStitch,
                        info.stitchDisabled,
                        (value) =>
                            _settings.copyWith(tiktokAllowStitch: value)),
                  ])),
          const SizedBox(height: 12),
          PlatformSettingsSection(
              title: 'เนื้อหาโปรโมตและผู้สนับสนุน',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                        key: const ValueKey('uploader-tiktok-commercial'),
                        title: const ChannelText('เนื้อหาเชิงพาณิชย์'),
                        value: _commercial,
                        onChanged: (value) {
                          _commercial = value;
                          _change(
                              _settings.copyWith(
                                  tiktokBrandContentToggle: false,
                                  tiktokBrandOrganicToggle: false),
                              resetConsents: true);
                        }),
                    if (_commercial) ...[
                      CheckboxListTile(
                          key: const ValueKey('uploader-tiktok-own-brand'),
                          title: const ChannelText('โปรโมตแบรนด์ของฉัน'),
                          value: _settings.tiktokBrandOrganicToggle,
                          onChanged: (value) => _change(
                              _settings.copyWith(
                                  tiktokBrandOrganicToggle: value ?? false),
                              resetConsents: true)),
                      CheckboxListTile(
                          key: const ValueKey('uploader-tiktok-third-party'),
                          title: const ChannelText('โปรโมตแบรนด์ของบุคคลอื่น'),
                          value: _settings.tiktokBrandContentToggle,
                          onChanged: _settings.tiktokPrivacyLevel ==
                                  TikTokPrivacyLevel.selfOnly
                              ? null
                              : (value) => _change(
                                  _settings.copyWith(
                                      tiktokBrandContentToggle: value ?? false),
                                  resetConsents: true)),
                      if (_settings.tiktokPrivacyLevel ==
                          TikTokPrivacyLevel.selfOnly)
                        const ChannelText(
                            'ถ้าเลือก “โปรโมตแบรนด์ของบุคคลอื่น” จะตั้งเป็นเฉพาะฉันไม่ได้ เปลี่ยน “ใครดูได้” ก่อน'),
                      if (_settings.tiktokBrandContentToggle)
                        const ChannelText(
                            'วิดีโอนี้จะแสดงป้าย Paid partnership / มีผู้สนับสนุน')
                      else if (_settings.tiktokBrandOrganicToggle)
                        const ChannelText('วิดีโอนี้จะแสดงป้ายเนื้อหาโปรโมต'),
                    ],
                  ])),
          const SizedBox(height: 12),
          PlatformSettingsSection(
              title: 'เนื้อหา AI และสิทธิ์ใช้งาน',
              description: 'เปิดเผย AI เมื่อภาพหรือเสียงในวิดีโอสร้างด้วย AI '
                  'ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckboxListTile(
                        key: const ValueKey('uploader-tiktok-aigc'),
                        title: const ChannelText('มีเนื้อหาที่สร้างโดย AI'),
                        value: _settings.tiktokIsAigc,
                        onChanged: (value) => _change(
                            _settings.copyWith(tiktokIsAigc: value ?? false))),
                    if (widget.agreementsAtReview && !publicOnly)
                      Padding(
                          key: const ValueKey('uploader-tiktok-agreements-at-review'),
                          padding: const EdgeInsets.only(top: 8),
                          child: PostDeeBalancedWrap(child: Text(channelText(
                              context,
                              'คุณจะยืนยันเงื่อนไขของ TikTok ตอนตรวจทาน หลังเลือกคลิปและเขียนแคปชั่นแล้ว',
                              'You confirm TikTok’s terms at review, after you choose the clip and write the caption.'))))
                    else if (publicOnly)
                      Padding(
                          key: const ValueKey('uploader-tiktok-music-line'),
                          padding: const EdgeInsets.only(top: 8),
                          child: PostDeeBalancedWrap(child: Text(channelText(
                              context,
                              'เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok',
                              'By posting, you agree to TikTok’s Music Usage Confirmation.'))))
                    else
                    CheckboxListTile(
                        key: const ValueKey('uploader-tiktok-music-consent'),
                        title: const ChannelText(
                            'ฉันยืนยันสิทธิ์การใช้เพลงและยอมรับเงื่อนไขการใช้เพลงของ TikTok'),
                        value: _settings.tiktokMusicUsageConfirmed,
                        onChanged: (value) => setState(() => _settings =
                            _settings.copyWith(
                                tiktokMusicUsageConfirmed: value ?? false))),
                    TextButton(
                        onPressed: () => _policy(
                            'https://www.tiktok.com/legal/page/global/music-usage-confirmation/en'),
                        child: const ChannelText('อ่านเงื่อนไขการใช้เพลง')),
                    if (_settings.tiktokBrandContentToggle) ...[
                      // The public-only line above names only music, so the
                      // policy box that waits for review is named here.
                      if (widget.agreementsAtReview && publicOnly)
                        Padding(
                            key: const ValueKey(
                                'uploader-tiktok-brand-agreement-at-review'),
                            padding: const EdgeInsets.only(top: 8),
                            child: PostDeeBalancedWrap(child: Text(channelText(
                                context,
                                'คุณจะยืนยันเงื่อนไขของ TikTok ตอนตรวจทาน หลังเลือกคลิปและเขียนแคปชั่นแล้ว',
                                'You confirm TikTok’s terms at review, after you choose the clip and write the caption.'))))
                      else if (!widget.agreementsAtReview)
                      CheckboxListTile(
                          key: const ValueKey('uploader-tiktok-brand-consent'),
                          title: const ChannelText(
                              'ฉันยอมรับนโยบาย Branded Content ของ TikTok'),
                          value: _settings.tiktokBrandedContentPolicyConfirmed,
                          onChanged: (value) => setState(() => _settings =
                              _settings.copyWith(
                                  tiktokBrandedContentPolicyConfirmed:
                                      value ?? false))),
                      TextButton(
                          onPressed: () => _policy(
                              'https://www.tiktok.com/legal/page/global/bc-policy/en'),
                          child: const ChannelText('อ่านนโยบาย Branded Content')),
                    ],
                    const ChannelText(
                        'หลังส่ง TikTok อาจใช้เวลาหลายนาทีกว่าคลิปจะขึ้นบนโปรไฟล์'),
                  ])),
        ],
      ]),
    );
  }

  /// The fixed audience of a public-only Direct Post, in place of the
  /// audience menu.
  Widget _publicAudience(BuildContext context) => Semantics(
        key: const ValueKey('uploader-tiktok-privacy-public'),
        container: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ChannelText('ใครดูวิดีโอนี้ได้', style: AppTheme.labelText),
          const SizedBox(height: AppTheme.spaceXs),
          ChannelText(tikTokPrivacyLabel(TikTokPrivacyLevel.publicToEveryone),
              style: AppTheme.bodyStrong),
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(
              channelText(context, 'โพสต์ตรงไป TikTok จะเผยแพร่ให้ทุกคนเห็นเสมอ',
                  'Direct posts to TikTok are always public.'),
              style: AppTheme.captionText)),
        ]),
      );

  Widget _interaction(String key, String title, bool value, bool disabled,
          PlatformPublishSettings Function(bool) update) =>
      CheckboxListTile(
        key: ValueKey('uploader-tiktok-allow-$key'),
        contentPadding: EdgeInsets.zero,
        title: ChannelText(title),
        subtitle: disabled ? const ChannelText('บัญชี TikTok นี้ไม่อนุญาต') : null,
        value: !disabled && value,
        onChanged: disabled ? null : (next) => _change(update(next ?? false)),
      );
}
