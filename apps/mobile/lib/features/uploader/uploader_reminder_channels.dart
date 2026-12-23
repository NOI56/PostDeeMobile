part of 'uploader_screen.dart';

// Reminder channels in the create-post flow (reminder channels, 2026-12-16).
//
// A reminder channel (an Instagram personal account, a Facebook profile or
// group) is chosen like any channel, but PostDee only reminds the seller to
// post it by hand, so it has no settings to set. Since 2026-12-17 each kind
// is a platform of its own (social_platform_kinds.dart), listed right after
// its brand and ticked on its own row, so one account set may offer an
// automatic Instagram account and a personal one. The server takes reminder
// channels and automatic ones only as separate posts
// (`REMINDER_CHANNEL_SEPARATE_POST`); a mixed choice therefore goes the way
// "schedule each channel separately" sends (uploader_separate_schedule.dart):
// one post per channel in one send group, sharing one upload, every post at
// the post's one shared time. A choice of reminder channels only stays one
// post.

/// What a reminder channel's row says instead of its settings.
const _reminderChannelRowSummary = reminderChannelOutcome;

/// Short per-platform descriptions from the prototype's connection list,
/// read out as each channel row's hint.
const _channelSubLabels = {
  SocialPlatform.tiktok: 'ส่งคลิปไปแก้ต่อใน TikTok',
  SocialPlatform.youtubeShorts: 'อัปขึ้น YouTube Shorts จากคลิปเดียว',
  SocialPlatform.instagramReels: 'เผยแพร่ Reels ตามบัญชีที่เชื่อม',
  SocialPlatform.instagramPersonal: _reminderChannelRowSummary,
  SocialPlatform.facebookReels: 'เลือกเผยแพร่หรือร่างบนเพจ',
  SocialPlatform.facebookProfile: _reminderChannelRowSummary,
  SocialPlatform.facebookGroup: _reminderChannelRowSummary,
  SocialPlatform.threads: 'โพสต์วิดีโอพร้อมหัวข้อขึ้น Threads',
  SocialPlatform.shopeeVideo: 'โพสต์วิดีโอขึ้น Shopee Video',
  SocialPlatform.lazadaVideo: 'โพสต์วิดีโอขึ้น Lazada Video',
};

extension _UploaderReminderChannels on _UploaderScreenState {
  /// Whether [platform] is a reminder channel: a reminder kind's platform
  /// (2026-12-17).
  bool _isReminderChannel(SocialPlatform platform) => platform.isReminder;

  /// The connected channels PostDee posts to itself: only they have a
  /// posting check (a reminder kind is posted by hand).
  Iterable<SocialPlatform> get _checkedConnectedPlatforms =>
      _connectedPlatforms.where((platform) => !_isReminderChannel(platform));

  /// The connected reminder channels of the chosen account.
  Set<SocialPlatform> get _reminderChannelPlatforms =>
      {for (final platform in _connectedPlatforms)
        if (_isReminderChannel(platform)) platform};

  /// Every chosen channel is a reminder channel: the clip step's credit line
  /// then says that Pro and Business use no post credit for it.
  bool get _selectionIsReminderOnly {
    final selection = _scheduleSelection;
    return selection.isNotEmpty && selection.every(_isReminderChannel);
  }

  /// The choice holds reminder channels and automatic ones.
  bool get _selectionMixesReminderChannels {
    final selection = _scheduleSelection;
    final reminders = selection.where(_isReminderChannel).length;
    return reminders > 0 && reminders < selection.length;
  }

  /// A mixed choice sends one post per channel at the shared time. As with a
  /// trimmed send, once a file is uploaded for a send the choice is fixed:
  /// a combined request may already have reached the server under the
  /// draft's own request id, and per-channel ids could not match it. The
  /// seller's own per-channel times and a trimmed send already split.
  bool get _reminderSplitActive {
    if (!_separateScheduleAvailable || _separateSchedule || _trimSplitActive) {
      return false;
    }
    final plan = _schedulePlan;
    if (plan.splitForReminder &&
        (plan.submissionStarted ||
            plan.hasAccepted ||
            _activeDraftUploadedMedia != null)) {
      return true;
    }
    if (_activeDraftUploadedMedia != null) return false;
    return _selectionMixesReminderChannels;
  }

  /// A mixed choice that would still go as one combined post, which the
  /// server refuses: where separate posts are not available (a clip set,
  /// its shared caption, the set editor) or a draft's clip was already
  /// uploaded for one combined post. The channels step refuses it with
  /// [reminderMixedSendMessage] ([_selectedReadinessIssue]); splitting a
  /// clip set per channel would change how its parts are sent and receipted.
  bool get _reminderMixBlocked =>
      _selectionMixesReminderChannels && _separateSendPlan == null;

  /// The clip step's answer to "split into parts" for a mixed choice.
  Future<void> _refuseSplitForReminderMix() => _refuse(
      const _StepRefusal(UploaderStep.clip, reminderMixedSendMessage));

  /// Whether [platformApiValues] (a clip set part's channels) mix reminder
  /// channels and automatic ones.
  bool _platformValuesMixReminderChannels(Iterable<String> platformApiValues) {
    var reminders = 0;
    var automatic = 0;
    for (final value in platformApiValues) {
      final platform = _platformFromApiValue(value);
      if (platform != null && _isReminderChannel(platform)) {
        reminders++;
      } else {
        automatic++;
      }
    }
    return reminders > 0 && automatic > 0;
  }

  /// The per-channel plan of a mixed send: every channel at the shared
  /// time, plus what was already started or accepted.
  PlatformSchedulePlan get _reminderSplitPlan {
    final shared = _readScheduledAt();
    final plan = _schedulePlan;
    final own = plan.splitForReminder;
    return PlatformSchedulePlan(
      times: {for (final platform in _scheduleSelection) platform: shared},
      acceptedPostIds: own ? plan.acceptedPostIds : const {},
      submissionStarted: own && plan.submissionStarted,
      splitForReminder: true,
    );
  }

  /// The channel rows' notes (app-owned Thai copy, translated by
  /// channel_localizations.dart): TikTok's Direct Post line, and what a
  /// reminder channel does.
  Map<SocialPlatform, String> get _channelRowNotes {
    final reminders = _reminderChannelPlatforms;
    if (reminders.isEmpty) return _tikTokDirectPostNotes;
    return {
      ..._tikTokDirectPostNotes,
      for (final platform in reminders)
        platform: 'PostDee เตือนเมื่อถึงเวลา แล้วคุณโพสต์ในแอปเอง',
    };
  }

  String _platformSettingsError(SocialPlatform platform) {
    // An answer the channels step asks comes first: it is the one the
    // channel's settings show at the top.
    if (_platformSettings.channelStepMessage(platform) case final message?) {
      return message;
    }
    switch (platform) {
      case SocialPlatform.tiktok:
        return _platformSettings.tiktokValidationMessage ??
            'ตั้งค่า TikTok ในหน้านี้ก่อนโพสต์: เลือกว่าใครดูได้ แล้วยืนยัน';
      case SocialPlatform.youtubeShorts:
        return _resolvedPlatformSettings.youtubeValidationMessage ??
            'ตั้งค่า YouTube ให้ครบก่อนโพสต์';
      case SocialPlatform.facebookReels:
        return 'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน';
      case SocialPlatform.instagramReels:
        return 'ตั้งค่า Instagram ให้ครบก่อนโพสต์';
      case SocialPlatform.threads:
        return 'ตั้งค่า Threads ให้ครบก่อนโพสต์';
      // A reminder kind has no settings, so nothing can be missing.
      case SocialPlatform.instagramPersonal:
      case SocialPlatform.facebookProfile:
      case SocialPlatform.facebookGroup:
      case SocialPlatform.shopeeVideo:
      case SocialPlatform.lazadaVideo:
        return 'ช่องทางนี้ยังไม่พร้อมให้โพสต์';
    }
  }
}

/// A reminder channel still named after its kind ("Instagram ส่วนตัว" under
/// the title "Instagram ส่วนตัว") shows its name once: the row hides the
/// account line (owner's emulator walk, 2026-12-17).
extension _PlatformRowIdentity on _PlatformRow {
  bool _identityRepeatsTitle(BuildContext context) =>
      reminder &&
      reminderNameRepeats(connectionDisplayName,
          platform.localizedLabel(postDeeLanguageCode(context)));
}
