part of 'uploader_screen.dart';

/// "Trim to fit": a channel whose limit is shorter than the clip can be sent
/// only a chosen part of it, while channels that fit keep the whole clip.
/// The plan lives in [_UploaderScreenState._channelTrimPlan] and is read
/// through the getters here, which drop ranges that no longer apply.
///
/// The UI calls [_setChannelTrimRanges] and [_removeChannelTrimRange]; every
/// duration gate goes through `_durationProblem`, which sends a channel with
/// a range its range length. Members marked `unused_element` are the API the
/// trim UI calls; drop the marker when it is wired.
extension _UploaderChannelTrim on _UploaderScreenState {
  /// Trimming belongs to the one-clip post only. Clip sets cut their own
  /// parts, so every clip-set mode ignores any plan.
  bool get _channelTrimAvailable =>
      !widget.clipGroupEditor &&
      !_isClipGroupSharedCaption &&
      _clipCaptionComposer == null &&
      !_activeIsClipGroupSource &&
      _clipGroupAcceptedCheckpoint == null;

  /// Ranges cannot change while the form is busy, once a file may have been
  /// uploaded for them, once a per-channel request may have been sent, or
  /// while the draft needs a new submission attempt.
  bool get _channelTrimLocked =>
      _formBusy ||
      _activeDraftUploadedMedia != null ||
      _schedulePlan.submissionStarted ||
      _schedulePlan.hasAccepted ||
      _requiresNewSubmissionAttempt;

  /// The clip length ranges are checked against: the measured length, or
  /// while it is still unknown the length the ranges were chosen for. The
  /// plan is cleared whenever the clip changes, so it belongs to this clip.
  double? get _channelTrimSourceDuration =>
      _videoDurationSeconds ?? _channelTrimPlan.sourceDurationSeconds;

  /// [platform]'s current limit. TikTok Direct Post uses the account's
  /// limit when known ([tikTokMaxDurationSeconds] overrides the remembered
  /// one); [tikTokMode] checks TikTok as if it used that mode.
  PlatformVideoDurationRule? _channelTrimRule(
    SocialPlatform platform, {
    TikTokPublishMode? tikTokMode,
    int? tikTokMaxDurationSeconds,
  }) =>
      platformVideoDurationRule(
        platform,
        tikTokMaxDurationSeconds: platform == SocialPlatform.tiktok &&
                (tikTokMode ?? _platformSettings.tiktokPublishMode) ==
                    TikTokPublishMode.directPost
            ? tikTokMaxDurationSeconds ?? _tikTokGuideMaximum
            : null,
      );

  /// The ranges that apply now: same clip, channel still too long for its
  /// current limit, range valid for it. Empty in clip-set modes.
  ChannelTrimPlan _channelTrimPlanFor({
    ChannelTrimPlan? plan,
    TikTokPublishMode? tikTokMode,
    int? tikTokMaxDurationSeconds,
  }) {
    final source = _channelTrimSourceDuration;
    if (!_channelTrimAvailable) {
      return ChannelTrimPlan(sourceDurationSeconds: source);
    }
    final current = plan ?? _channelTrimPlan;
    return current.normalizedFor(
      sourceDurationSeconds:
          _videoDurationSeconds ?? current.sourceDurationSeconds,
      ruleFor: (platform) => _channelTrimRule(platform,
          tikTokMode: tikTokMode,
          tikTokMaxDurationSeconds: tikTokMaxDurationSeconds),
    );
  }

  ChannelTrimPlan get _effectiveChannelTrimPlan => _channelTrimPlanFor();

  /// [platform]'s chosen part, or null when it gets the whole clip.
  ChannelTrimRange? _channelTrimRangeFor(
    SocialPlatform platform, {
    TikTokPublishMode? tikTokMode,
  }) =>
      _channelTrimPlanFor(tikTokMode: tikTokMode).rangeFor(platform);

  /// The ranges of [platforms] that apply now.
  Map<SocialPlatform, ChannelTrimRange> _channelTrimRangesFor(
    Iterable<SocialPlatform> platforms, {
    ChannelTrimPlan? plan,
    TikTokPublishMode? tikTokMode,
    int? tikTokMaxDurationSeconds,
  }) {
    final effective = _channelTrimPlanFor(
        plan: plan,
        tikTokMode: tikTokMode,
        tikTokMaxDurationSeconds: tikTokMaxDurationSeconds);
    return {
      for (final platform in SocialPlatform.values.where(platforms.contains))
        if (effective.rangeFor(platform) case final range?) platform: range,
    };
  }

  /// The ranges a send (or its recovery) uses for [platforms]. Like
  /// [_channelTrimRangesFor], except that a TikTok Direct Post part the
  /// seller chose is kept while the account's limit is not known on this
  /// screen (still loading, or its check failed): without that limit the
  /// clip only meets PostDee's ceiling and would look short enough, so the
  /// part would silently fall back to the whole clip. TikTok's fresh check
  /// at send still decides whether the part itself may go.
  Map<SocialPlatform, ChannelTrimRange> _channelTrimSendRangesFor(
    Iterable<SocialPlatform> platforms, {
    ChannelTrimPlan? plan,
    TikTokPublishMode? tikTokMode,
  }) {
    final ranges =
        _channelTrimRangesFor(platforms, plan: plan, tikTokMode: tikTokMode);
    final saved = plan ?? _channelTrimPlan;
    final direct = (tikTokMode ?? _platformSettings.tiktokPublishMode) ==
        TikTokPublishMode.directPost;
    if (!direct ||
        _tikTokGuideMaximum != null ||
        ranges.containsKey(SocialPlatform.tiktok) ||
        !platforms.contains(SocialPlatform.tiktok) ||
        !_channelTrimAvailable ||
        !saved.matchesSource(
            _videoDurationSeconds ?? saved.sourceDurationSeconds)) {
      return ranges;
    }
    final tikTok = saved.rangeFor(SocialPlatform.tiktok);
    if (tikTok == null) return ranges;
    return {
      for (final platform in SocialPlatform.values)
        if (platform == SocialPlatform.tiktok)
          platform: tikTok
        else if (ranges[platform] case final range?)
          platform: range,
    };
  }

  /// [platform]'s length as it will be sent: its part when it has one,
  /// otherwise the whole clip. Null while the clip length is unknown.
  // ignore: unused_element
  double? _effectiveVideoDuration(SocialPlatform platform) =>
      _channelTrimRangeFor(platform)?.durationSeconds ?? _videoDurationSeconds;

  /// True when the clip is longer than [platform] allows and no part has
  /// been chosen for it yet.
  bool _channelNeedsTrimRange(SocialPlatform platform) =>
      _channelTrimAvailable &&
      channelNeedsTrim(
          sourceDurationSeconds: _videoDurationSeconds,
          rule: _channelTrimRule(platform)) &&
      _channelTrimRangeFor(platform) == null;

  /// Sends [ranges] to their channels instead of the whole clip. Each range
  /// must be valid for its channel's current limit; channels that already
  /// fit the clip are skipped, since they keep the whole clip. Returns false
  /// and changes nothing when trimming is unavailable or locked, the clip
  /// length is unknown, or a range is invalid.
  bool _setChannelTrimRanges(Map<SocialPlatform, ChannelTrimRange> ranges) {
    final source = _videoDurationSeconds;
    if (!_channelTrimAvailable ||
        _channelTrimLocked ||
        source == null ||
        ranges.isEmpty) {
      return false;
    }
    final accepted = <SocialPlatform, ChannelTrimRange>{};
    for (final entry in ranges.entries) {
      final rule = _channelTrimRule(entry.key);
      if (rule == null) return false;
      if (!channelNeedsTrim(sourceDurationSeconds: source, rule: rule)) {
        continue;
      }
      if (validateChannelTrimRange(entry.value,
              sourceDurationSeconds: source, rule: rule) !=
          null) {
        return false;
      }
      accepted[entry.key] = ChannelTrimRange.snapped(
          startSeconds: entry.value.startSeconds,
          endSeconds: entry.value.endSeconds);
    }
    if (accepted.isEmpty) return false;
    final base = _channelTrimPlan.matchesSource(source)
        ? _channelTrimPlan
        : ChannelTrimPlan(sourceDurationSeconds: source);
    _replaceChannelTrimPlan(base.withRanges(accepted));
    return true;
  }

  /// [platform] gets the whole clip again. False when it had no range or
  /// trimming is unavailable or locked.
  // ignore: unused_element
  bool _removeChannelTrimRange(SocialPlatform platform) {
    if (!_channelTrimAvailable ||
        _channelTrimLocked ||
        !_channelTrimPlan.hasRange(platform)) {
      return false;
    }
    _replaceChannelTrimPlan(_channelTrimPlan.without(platform));
    return true;
  }

  void _replaceChannelTrimPlan(ChannelTrimPlan plan) =>
      _updateChannelTrimState(() {
        final tikTokIntent = _tikTokConsentIntent;
        _channelTrimPlan = plan;
        // A new TikTok part is a new TikTok intent, as a new time is.
        if (_tikTokConsentIntent != tikTokIntent) _clearTikTokFreshness();
      });

  /// Saved with the draft as it is, so a channel the seller unselects keeps
  /// its part for later; ranges are checked again when read.
  ChannelTrimPlan? get _channelTrimPlanForDraft =>
      _channelTrimPlan.isEmpty ? null : _channelTrimPlan;

  /// A trimmed channel needs its own file, and one post carries one file, so
  /// two or more channels with any trimmed part go as one post per channel
  /// at the shared time. Once a file is uploaded for a send the choice is
  /// fixed: a combined request may already have reached the server under
  /// the draft's own request id, and per-channel ids could not match it.
  bool get _trimSplitActive {
    if (!_channelTrimAvailable || _separateSchedule) return false;
    final plan = _schedulePlan;
    if (plan.splitForTrim &&
        (plan.submissionStarted ||
            plan.hasAccepted ||
            _activeDraftUploadedMedia != null)) {
      return true;
    }
    if (_activeDraftUploadedMedia != null) return false;
    return _selectedPlatforms.length >= 2 &&
        _channelTrimRangesFor(_selectedPlatforms).isNotEmpty;
  }

  /// The per-channel plan of a trimmed send: every channel at the shared
  /// time, plus what was already started or accepted.
  PlatformSchedulePlan get _trimSplitPlan {
    final shared = _readScheduledAt();
    final plan = _schedulePlan;
    final own = plan.splitForTrim;
    return PlatformSchedulePlan(
      times: {for (final platform in _scheduleSelection) platform: shared},
      acceptedPostIds: own ? plan.acceptedPostIds : const {},
      submissionStarted: own && plan.submissionStarted,
      splitForTrim: true,
    );
  }
}
