part of 'uploader_screen.dart';

/// The clip-step trim warning already shown: for this clip and these
/// channels, covering the channels in [asked].
typedef _ChannelTrimPrompt = ({
  String path,
  double durationSeconds,
  Set<SocialPlatform> considered,
  Set<SocialPlatform> asked,
});

/// Where the seller meets "trim to fit" in the wizard: the warning when Next
/// leaves the clip step, the channel rows and the review lines. Choices only
/// record ranges through [_setChannelTrimRanges]; nothing is cut until the
/// post is sent (uploader_trim_send.dart).
extension _UploaderTrimFlow on _UploaderScreenState {
  /// Ranges can be chosen or changed now.
  bool get _channelTrimEditable => _channelTrimAvailable && !_channelTrimLocked;

  /// The channels the clip-step warning checks: the post's own channels
  /// when it has some, otherwise every connected channel once they are
  /// known; none while they are still loading or failed to load.
  Set<SocialPlatform> get _trimPromptChannels {
    final selected = {..._selectedPlatforms, ..._draftUnavailablePlatforms};
    if (selected.isNotEmpty) return selected;
    if (_isLoadingConnections || _connectionsErrorMessage != null) {
      return const {};
    }
    return {..._connectedPlatforms};
  }

  Map<SocialPlatform, PlatformVideoDurationRule> _channelTrimRulesFor(
          Iterable<SocialPlatform> platforms) =>
      {
        for (final platform in SocialPlatform.values.where(platforms.contains))
          if (_channelTrimRule(platform) case final rule?) platform: rule,
      };

  /// Called by Next on the clip step. Shows the trim warning once per clip
  /// and channel set when a channel is too long and has no part yet, and
  /// acts on the choice. Returns true to go on to the caption step.
  Future<bool> _offerChannelTrimBeforeCaption() async {
    final source = _videoDurationSeconds;
    final path = _localFilePathController.text.trim();
    if (!_channelTrimEditable ||
        _channelTrimFlowOpen ||
        source == null ||
        path.isEmpty) {
      return true;
    }
    final considered = _trimPromptChannels;
    final needing = {
      for (final platform in considered)
        if (_channelNeedsTrimRange(platform)) platform,
    };
    final rules = _channelTrimRulesFor(needing);
    if (rules.isEmpty) return true;
    final previous = _channelTrimPrompted;
    if (previous != null &&
        previous.path == path &&
        previous.durationSeconds == source &&
        previous.considered.length == considered.length &&
        previous.considered.containsAll(considered) &&
        previous.asked.containsAll(rules.keys)) {
      return true;
    }
    _channelTrimPrompted = (
      path: path,
      durationSeconds: source,
      considered: {...considered},
      asked: {...rules.keys},
    );
    final session = PostDeeAuthSessionStore.instance.captureSession();
    bool stillHere() =>
        mounted &&
        session.isCurrent &&
        _currentStep == 0 &&
        _localFilePathController.text.trim() == path &&
        _videoDurationSeconds == source &&
        _channelTrimEditable;
    final fitting = {
      for (final platform in considered)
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
      );
      if (!stillHere()) return false;
      switch (choice) {
        case VideoTrimChoice.automatic:
          _setChannelTrimRanges({
            for (final entry in rules.entries)
              entry.key: automaticChannelTrimRange(
                  sourceDurationSeconds: source, rule: entry.value),
          });
          return true;
        case VideoTrimChoice.choose:
          final ranges = await _openChannelTrimmer(rules);
          if (!stillHere()) return false;
          if (ranges == null) {
            // Closing the trimmer is a step back, not an answer: the next
            // Next asks again.
            _channelTrimPrompted = previous;
            return false;
          }
          _setChannelTrimRanges(ranges);
          return true;
        case VideoTrimChoice.split:
          // The split plan handles its own result and stays on this step. A
          // cancelled plan is a step back too, so the next Next asks again.
          _channelTrimPrompted = previous;
          _channelTrimFlowOpen = false;
          await _openClipSplitPlan();
          return false;
        case VideoTrimChoice.later:
        case null:
          return true;
      }
    } finally {
      _channelTrimFlowOpen = false;
    }
  }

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
          ranges = await _openChannelTrimmer({platform: rule},
              initialPlatform: platform);
          if (!isCurrent()) return;
        case VideoTrimChoice.split:
        case VideoTrimChoice.later:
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
                    child: Text(
                      keepWordsTogether(_channelTrimSendLabel(context, range)),
                      key: ValueKey('publish-review-trim-${platform.apiValue}'),
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (trimmedCoverFrameTime(coverMs, range).wasOutside) ...[
                const SizedBox(height: 3),
                Text(
                  keepWordsTogether(trimText(
                      context,
                      'หน้าปกอยู่นอกช่วงที่ตัด จะใช้เฟรมที่ใกล้ที่สุดในช่วงแทน',
                      'The cover frame is outside this part; the nearest frame in the part is used.')),
                  key: ValueKey(
                      'publish-review-trim-cover-${platform.apiValue}'),
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.4,
                    color: AppTheme.textMuted,
                  ),
                ),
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
