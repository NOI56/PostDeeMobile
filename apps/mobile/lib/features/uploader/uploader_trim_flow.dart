part of 'uploader_screen.dart';

/// Where the seller meets "trim to fit" in the wizard: the clip step's
/// long-clip box ("Trim video to fit", uploader_long_clip.dart), the length
/// card's "Edit part" on each trimmed channel, the channel rows and the
/// review lines. Next never opens a trim sheet: a channel that is still too
/// long stays marked on the clip step and the channels step, and the clip
/// step's Next refuses while a selected one is. Choices only record ranges through
/// [_setChannelTrimRanges]; nothing is cut until the post is sent
/// (uploader_trim_send.dart). On phones "Choose" opens the clip editor,
/// where any edit beyond a plain part replaces the clip on every channel
/// instead (uploader_clip_editor.dart).
extension _UploaderTrimFlow on _UploaderScreenState {
  /// Ranges can be chosen or changed now.
  bool get _channelTrimEditable => _channelTrimAvailable && !_channelTrimLocked;

  Map<SocialPlatform, PlatformVideoDurationRule> _channelTrimRulesFor(
          Iterable<SocialPlatform> platforms) =>
      {
        for (final platform in SocialPlatform.values.where(platforms.contains))
          if (_channelTrimRule(platform) case final rule?) platform: rule,
      };

  /// The channels the length card lists as too long that have no part yet:
  /// what the long-clip box's "Trim video to fit" trims. Only the listed
  /// channels count (the selected ones, else the connected ones, else all),
  /// so no red row is left after a trim and no hidden channel is trimmed.
  Map<SocialPlatform, PlatformVideoDurationRule> get _guideTrimRules =>
      _channelTrimRulesFor(_lengthGuidePlatforms.where(_channelNeedsTrimRange));

  /// The long-clip box's "Trim video to fit": asks how to trim, then trims
  /// every over-length channel on the card automatically or opens the
  /// trimmer for them. Stays on the clip step either way.
  Future<void> _offerChannelTrimFromGuide() async {
    final source = _videoDurationSeconds;
    final path = _localFilePathController.text.trim();
    final rules = _guideTrimRules;
    if (!_channelTrimEditable ||
        _channelTrimFlowOpen ||
        source == null ||
        path.isEmpty ||
        rules.isEmpty) {
      return;
    }
    final isCurrent = _trimStepGuard(0);
    final fitting = {
      for (final platform in _lengthGuidePlatforms)
        if (!rules.containsKey(platform) &&
            _channelTrimRule(platform) != null &&
            _channelTrimRangeFor(platform) == null &&
            _durationProblem(platform) == null)
          platform,
    };
    _channelTrimFlowOpen = true;
    try {
      final choice = await showVideoTrimChoiceSheet(
        context,
        sourceDurationSeconds: source,
        overLength: rules,
        fitting: fitting,
        showSplitOption: _clipSplitOfferable,
      );
      if (!isCurrent()) return;
      switch (choice) {
        case VideoTrimChoice.automatic:
          _setChannelTrimRanges({
            for (final entry in rules.entries)
              entry.key: automaticChannelTrimRange(
                  sourceDurationSeconds: source, rule: entry.value),
          });
        case VideoTrimChoice.choose:
          final ranges = await _openChannelTrimmer(rules);
          if (ranges == null || !isCurrent()) return;
          _setChannelTrimRanges(ranges);
        case VideoTrimChoice.split:
          // The split plan handles its own result and stays on this step.
          _channelTrimFlowOpen = false;
          await _openClipSplitPlan();
        case null:
          return;
      }
    } finally {
      _channelTrimFlowOpen = false;
    }
  }

  /// The split plan can be offered beside trimming: the same conditions as
  /// the long-clip box's split tile being enabled, so the trim sheet's
  /// "Split into parts instead" agrees with the box.
  bool get _clipSplitOfferable =>
      _clipCaptionComposer == null &&
      _clipSplitExceededPlatforms.any(_lengthGuidePlatforms.contains) &&
      !_formBusy &&
      !_isGeneratingCaption &&
      _activeDraftUploadedMedia == null &&
      !_requiresNewSubmissionAttempt;

  /// A tap on a too-long channel row without a part: trim it for that
  /// channel (automatically or with the trimmer), then select it.
  Future<void> _offerChannelTrim(SocialPlatform platform) async {
    final source = _videoDurationSeconds;
    final rule = _channelTrimRule(platform);
    if (!_channelTrimEditable ||
        _channelTrimFlowOpen ||
        widget.clipGroupEditor ||
        source == null ||
        rule == null ||
        !_channelNeedsTrimRange(platform)) {
      return;
    }
    final isCurrent = _trimStepGuard(2);
    _channelTrimFlowOpen = true;
    try {
      final choice = await showVideoTrimChoiceSheet(
        context,
        sourceDurationSeconds: source,
        overLength: {platform: rule},
        showSplitOption: false,
      );
      if (!isCurrent()) return;
      final Map<SocialPlatform, ChannelTrimRange>? ranges;
      switch (choice) {
        case VideoTrimChoice.automatic:
          ranges = {
            platform: automaticChannelTrimRange(
                sourceDurationSeconds: source, rule: rule),
          };
        case VideoTrimChoice.choose:
          final session = PostDeeAuthSessionStore.instance.captureSession();
          final clip = _localFilePathController.text.trim();
          ranges = await _openChannelTrimmer({platform: rule},
              initialPlatform: platform);
          if (!isCurrent()) {
            // The editor's new clip replaced this one on every channel: send
            // this channel the new clip when it fits.
            if (mounted &&
                session.isCurrent &&
                _currentStep == 2 &&
                _localFilePathController.text.trim() != clip &&
                !_channelNeedsTrimRange(platform) &&
                _durationProblem(platform) == null) {
              _setPlatformSelected(platform, true);
            }
            return;
          }
        case VideoTrimChoice.split:
        case null:
          ranges = null;
      }
      if (ranges != null && _setChannelTrimRanges(ranges)) {
        _setPlatformSelected(platform, true);
      }
    } finally {
      _channelTrimFlowOpen = false;
    }
  }

  /// "Edit part" on a trimmed channel's row.
  Future<void> _editChannelTrimRange(SocialPlatform platform) async {
    final rule = _channelTrimRule(platform);
    if (!_channelTrimEditable ||
        _channelTrimFlowOpen ||
        rule == null ||
        _videoDurationSeconds == null ||
        _channelTrimRangeFor(platform) == null) {
      return;
    }
    final isCurrent = _trimStepGuard(_currentStep);
    _channelTrimFlowOpen = true;
    try {
      final ranges = await _openChannelTrimmer({platform: rule},
          initialPlatform: platform);
      if (ranges == null || !isCurrent()) return;
      _setChannelTrimRanges(ranges);
    } finally {
      _channelTrimFlowOpen = false;
    }
  }

  /// True while the form still shows [step] for the same clip and owner.
  bool Function() _trimStepGuard(int step) {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final path = _localFilePathController.text.trim();
    final source = _videoDurationSeconds;
    return () =>
        mounted &&
        session.isCurrent &&
        _currentStep == step &&
        _localFilePathController.text.trim() == path &&
        _videoDurationSeconds == source &&
        _channelTrimEditable;
  }

  Future<Map<SocialPlatform, ChannelTrimRange>?> _openChannelTrimmer(
    Map<SocialPlatform, PlatformVideoDurationRule> rules, {
    SocialPlatform? initialPlatform,
  }) async {
    final source = _videoDurationSeconds;
    final path = _localFilePathController.text.trim();
    if (source == null || path.isEmpty || rules.isEmpty) return null;
    // Phones choose the part in the clip editor (owner decision 2026-11-30).
    if (_clipEditorAvailable) {
      return _openClipEditorForSection(rules, initialPlatform: initialPlatform);
    }
    return showVideoTrimScreen(
      context,
      videoFile: File(path),
      sourceDurationSeconds: source,
      rules: rules,
      initialRanges: {
        for (final platform in rules.keys)
          if (_channelTrimRangeFor(platform) case final range?) platform: range,
      },
      initialPlatform: initialPlatform,
      frameSource: widget.trimFrameSource,
      ownerSession: PostDeeAuthSessionStore.instance.captureSession(),
    );
  }

  /// The ranges that apply now, in channel order.
  Map<SocialPlatform, ChannelTrimRange> get _channelTrimRangesInOrder {
    final ranges = _effectiveChannelTrimPlan.ranges;
    return {
      for (final platform in SocialPlatform.values)
        if (ranges[platform] case final range?) platform: range,
    };
  }

  /// "Trimmed to 1:29.5 (0:00.0–1:29.5)" for each channel row with a part.
  Map<SocialPlatform, String> _channelTrimRowLabels(BuildContext context) => {
        for (final entry in _channelTrimRangesInOrder.entries)
          entry.key:
              keepWordsTogether(_channelTrimPartLabel(context, entry.value)),
      };

  String _channelTrimPartLabel(BuildContext context, ChannelTrimRange range) {
    final length = formatTrimTime(range.durationSeconds);
    final start = formatTrimTime(range.startSeconds);
    final end = formatTrimTime(range.endSeconds);
    return trimText(context, 'ตัดเหลือ $length ($start–$end)',
        'Trimmed to $length ($start–$end)');
  }

  /// Quiet clip-step lines for the post's trimmed channels, next to the
  /// warnings of the channels that are still too long.
  Map<SocialPlatform, String> _channelTrimStatusLabels(BuildContext context) {
    final shown = {
      ..._connectedPlatforms,
      ..._selectedPlatforms,
      ..._draftUnavailablePlatforms,
    };
    return {
      for (final entry in _channelTrimRangesInOrder.entries)
        if (shown.contains(entry.key))
          entry.key: keepWordsTogether(
              '${entry.key.label} · ${_channelTrimPartLabel(context, entry.value)}'),
    };
  }

  /// The review lines under each sent channel with a part: which part is
  /// sent, and a note when the cover frame lies outside it.
  Map<SocialPlatform, Widget> _channelTrimReviewFooters(BuildContext context) {
    final coverMs = _coverResult?.coverFrameTimeMs;
    final ranges = _channelTrimRangesInOrder;
    return {
      for (final platform in _selectedPlatforms)
        if (ranges[platform] case final range?)
          platform: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.content_cut_rounded,
                        size: 14, color: AppTheme.accentCyanInk),
                  ),
                  const SizedBox(width: AppTheme.spaceXs),
                  Expanded(
                    child: PostDeeBalancedWrap(child: Text(
                      keepWordsTogether(_channelTrimSendLabel(context, range)),
                      key: ValueKey('publish-review-trim-${platform.apiValue}'),
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                  ),
                ],
              ),
              if (trimmedCoverFrameTime(coverMs, range).wasOutside) ...[
                const SizedBox(height: 3),
                PostDeeBalancedWrap(child: Text(
                  keepWordsTogether(trimText(
                      context,
                      'หน้าปกอยู่นอกช่วงที่ตัด จะใช้เฟรมที่ใกล้ที่สุดในช่วงแทน',
                      'The cover frame is outside this section; the nearest frame in the section is used.')),
                  key: ValueKey(
                      'publish-review-trim-cover-${platform.apiValue}'),
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.4,
                    color: AppTheme.textMuted,
                  ),
                )),
              ],
            ],
          ),
    };
  }

  String _channelTrimSendLabel(BuildContext context, ChannelTrimRange range) {
    final length = formatTrimTime(range.durationSeconds);
    final start = formatTrimTime(range.startSeconds);
    final end = formatTrimTime(range.endSeconds);
    return trimText(context, 'ส่งช่วง $start–$end ($length)',
        'Sends $start–$end ($length)');
  }
}
