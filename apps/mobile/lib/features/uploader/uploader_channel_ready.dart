part of 'uploader_screen.dart';

// A channel is ready the moment it is chosen (owner decision 2026-12-17):
// choosing TikTok, YouTube or Facebook on the channels step sets it up
// straight away, and a short toast says so with a way to change it, so
// nothing opens by surprise when the seller taps Next. Every plan works the
// same way. The one exception is TikTok on an account that lets the seller
// pick who can view (the free plan): TikTok does not let an app choose the
// audience, so the choice appears below the channels without covering them.
//
// What is set up is what the settings sheet would save if it were opened
// and saved untouched, with the questions it requires answered "no": the
// post's own answers first, then this device's remembered ones; YouTube is
// not made for kids and has no realistic AI content; TikTok keeps comments,
// Duet and Stitch off and nothing commercial or AI-made, and its music
// declaration is shown before posting (the audience choice and review). The
// seller changes any of it with "แก้ไข" on the toast or the channel's own
// settings button. Next still opens a channel's sheet for whatever could
// not be set up (no network, a choice that needs an agreement). Kept out of
// uploader_screen.dart so that file does not grow.

/// Whether the "set up" toast is shown. Tests that do not test it turn it
/// off (`flutter_test_config.dart`), so it covers nothing they tap next.
bool debugChannelReadyToasts = true;

/// Channels whose setup the toast tells about. Instagram and Threads have
/// nothing to answer.
const _channelsReadyTold = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.facebookReels,
};

typedef _PendingTikTokAudience = ({
  TikTokPublishingOptionsResult options,
  bool Function() isCurrent,
  bool tell,
});

extension _UploaderChannelReady on _UploaderScreenState {
  void _clearTikTokFreshness() {
    _pendingTikTokAudience = null;
    _tikTokIntentGeneration++;
    _tikTokPublishingOptions = null;
    _tikTokConsentedIntent = null;
    _platformSettings = _platformSettings.copyWith(
        tiktokMusicUsageConfirmed: false,
        tiktokBrandedContentPolicyConfirmed: false,
        tiktokCreatorInfoRevision: null,
        tiktokVideoDurationSeconds: null);
  }

  void _cancelTikTokChoice() {
    _tikTokChoiceGeneration++;
    _pendingTikTokAudience = null;
  }

  void _setPlatformSelected(SocialPlatform platform, bool isSelected) {
    if (widget.clipGroupEditor) return;
    _changeChannelChoice(() {
      if (isSelected && _connectedPlatforms.contains(platform)) {
        _selectedPlatforms.add(platform);
        _draftUnavailablePlatforms.remove(platform);
      } else {
        if (platform == SocialPlatform.tiktok) _cancelTikTokChoice();
        _selectedPlatforms.remove(platform);
        _draftUnavailablePlatforms.remove(platform);
      }
    });
    if (isSelected) _readyChosenChannels([platform]);
  }

  void _selectAllConnectedPlatforms() {
    if (widget.clipGroupEditor) return;
    final before = {..._selectedPlatforms};
    _changeChannelChoice(() {
      _selectedPlatforms.addAll(_connectedPlatforms);
    });
    _readyChosenChannels(_selectedPlatforms.difference(before));
  }

  void _clearSelectedPlatforms() {
    if (widget.clipGroupEditor) return;
    _changeChannelChoice(() {
      _cancelTikTokChoice();
      _selectedPlatforms.clear();
      _draftUnavailablePlatforms.clear();
    });
  }

  /// Sets up each of [added] that is chosen. [tell] false sets up without
  /// the toast; [ask] false never opens TikTok's audience question, for set
  /// ups the seller did not start with a tap.
  void _readyChosenChannels(Iterable<SocialPlatform> added,
      {bool tell = true, bool ask = true}) {
    // A clip set keeps each part's settings and asks for them its own way;
    // a post already uploaded and sent keeps the settings it was sent with,
    // so checking its earlier result still finds every part.
    if (widget.clipGroupEditor ||
        _clipCaptionComposer != null ||
        _activeDraftUploadedMedia != null ||
        _currentStep != UploaderStep.channels) {
      return;
    }
    final chosen = added.where(_selectedPlatforms.contains).toList();
    if (chosen.isEmpty) return;
    unawaited(_readyChannels(chosen, tell: tell, ask: ask));
  }

  Future<void> _readyChannels(List<SocialPlatform> platforms,
      {required bool tell, required bool ask}) async {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final ready = <SocialPlatform>[];
    // TikTok last, so its question comes after the others are set up.
    final ordered = [
      ...platforms.where((p) => p != SocialPlatform.tiktok),
      ...platforms.where((p) => p == SocialPlatform.tiktok),
    ];
    for (final platform in ordered) {
      if (!mounted || !session.isCurrent) return;
      if (await _readyChannel(platform, ask: ask, tell: tell)) {
        ready.add(platform);
      }
    }
    if (!tell ||
        !debugChannelReadyToasts ||
        !mounted ||
        !session.isCurrent ||
        _currentStep != UploaderStep.channels) {
      return;
    }
    final told = ready
        .where((p) =>
            _channelsReadyTold.contains(p) && _selectedPlatforms.contains(p))
        .toList();
    if (told.isEmpty) return;
    _showChannelReadyToast(told.length == 1 ? told.single : null);
  }

  /// Sets [platform] up; true when it has nothing left to answer.
  Future<bool> _readyChannel(SocialPlatform platform,
      {required bool ask, required bool tell}) async {
    if (!await _applyRememberedChoices(platform)) return false;
    if (!mounted || !_selectedPlatforms.contains(platform)) return false;
    switch (platform) {
      case SocialPlatform.youtubeShorts:
        final settings = _platformSettings;
        // A sheet open now shows the settings it opened with; its Save or
        // Next sets up the rest.
        if (_platformSettingsSheetOpen) return false;
        if (settings.youtubeMadeForKids == null ||
            settings.youtubeContainsSyntheticMedia == null) {
          _setUpChannel(() {
            _platformSettings = _platformSettings.copyWith(
                youtubeMadeForKids:
                    _platformSettings.youtubeMadeForKids ?? false,
                youtubeContainsSyntheticMedia:
                    _platformSettings.youtubeContainsSyntheticMedia ?? false);
            _clearChannelReadyError(platform);
          });
        }
      case SocialPlatform.tiktok:
        if (_platformSettings.tiktokPublishMode ==
                TikTokPublishMode.directPost &&
            _platformSettings.channelStepMessage(platform) != null) {
          await _readyTikTokDirectPost(ask: ask, tell: tell);
        }
      default:
        break;
    }
    return mounted &&
        _selectedPlatforms.contains(platform) &&
        _platformSettings.channelStepMessage(platform) == null;
  }

  /// This device's remembered choices for [platform]'s account, read once,
  /// as the settings sheet or review would read them. False when the post
  /// or the account changed meanwhile.
  Future<bool> _applyRememberedChoices(SocialPlatform platform) async {
    final binding = _connectionBinding(platform);
    if (_savedPlatformSettingsBindings[platform] == binding) return true;
    final sessions = PostDeeAuthSessionStore.instance;
    final owner = sessions.session.stableUserId;
    // A restored draft keeps its own answers, as on review.
    if (owner == null ||
        !sessions.session.isSignedIn ||
        _platformSettingsFromRestoredDraft ||
        _isRestoringInitialDraft) {
      return true;
    }
    final scope = PlatformPublishDefaultsScope.fromConnection(
        apiBaseUrl: AppConfig.apiBaseUrl,
        ownerUserId: owner,
        platform: platform,
        connection: _connectionDetails[platform]);
    if (scope == null) return true;
    final session = sessions.captureSession();
    final remembered = await _readPlatformDefaults(scope);
    if (!mounted ||
        !session.isCurrent ||
        binding != _connectionBinding(platform) ||
        !_selectedPlatforms.contains(platform)) {
      return false;
    }
    // Saved in its sheet meanwhile, or read by review: nothing to add.
    if (_savedPlatformSettingsBindings[platform] == binding) return true;
    // A sheet open now shows the settings it opened with, and reads the
    // remembered ones itself.
    if (_platformSettingsSheetOpen) return false;
    // Review reads them again and says so when this failed.
    if (remembered.failed) return true;
    _setUpChannel(() {
      var settings = _platformSettings;
      final previous = _savedPlatformSettingsBindings[platform];
      // Choices made for another account never carry over to this one.
      if (previous != null && previous != binding) {
        settings = _resetPlatformSettings(platform, settings);
      }
      if (remembered.value?.platform == platform) {
        settings = remembered.value!.applyTo(settings);
      }
      _platformSettings = settings;
      _savedPlatformSettingsBindings[platform] = binding;
    });
    return true;
  }

  /// TikTok's Direct Post set up when chosen: this account's latest
  /// details, the audience (everyone where the account posts only publicly,
  /// else the post's own choice or the seller's one answer), and the post's
  /// other TikTok choices kept as far as the account allows.
  Future<void> _readyTikTokDirectPost(
      {required bool ask, required bool tell}) async {
    const platform = SocialPlatform.tiktok;
    if (_platformSettingsSheetOpen) return;
    final session = PostDeeAuthSessionStore.instance.captureSession();
    final binding = _connectionBinding(platform);
    final choice = ++_tikTokChoiceGeneration;
    final intent = _tikTokIntentGeneration;
    final connections = _connectionLoadGeneration;
    bool isCurrent() =>
        mounted &&
        session.isCurrent &&
        choice == _tikTokChoiceGeneration &&
        intent == _tikTokIntentGeneration &&
        connections == _connectionLoadGeneration &&
        binding == _connectionBinding(platform) &&
        _selectedPlatforms.contains(platform) &&
        _currentStep == UploaderStep.channels &&
        _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost &&
        _platformSettings.channelStepMessage(platform) != null;
    final TikTokPublishingOptionsResult options;
    try {
      options = await _loadBoundTikTokOptions();
    } catch (error) {
      // Direct Post closed since the connections were read: read them
      // again, so TikTok shows the way it can still send.
      if (mounted &&
          error is ApiException &&
          error.code == tikTokDirectPostDisabledCode) {
        unawaited(_loadConnections());
      }
      return;
    }
    if (!isCurrent() || _platformSettingsSheetOpen) return;
    final info = options.creatorInfo;
    final publicOnly =
        (_connectionDetails[platform]?.directPostPublicOnly ?? false) &&
            info.privacyLevelOptions
                .contains(TikTokPrivacyLevel.publicToEveryone);
    final current = _platformSettings.tiktokPrivacyLevel;
    final level = publicOnly
        ? TikTokPrivacyLevel.publicToEveryone
        : info.privacyLevelOptions.contains(current)
            ? current
            : null;
    if (level == null) {
      if (!ask || info.privacyLevelOptions.isEmpty) return;
      setState(() {
        _pendingTikTokAudience =
            (options: options, isCurrent: isCurrent, tell: tell);
      });
      return;
    }
    _applyTikTokAudience(options, level);
  }

  void _applyTikTokAudience(
      TikTokPublishingOptionsResult options, TikTokPrivacyLevel level) {
    const platform = SocialPlatform.tiktok;
    final info = options.creatorInfo;
    final settings = _platformSettings;
    final next = settings.copyWith(
      tiktokPrivacyLevel: level,
      tiktokCreatorInfoRevision: options.creatorInfoRevision,
      tiktokAllowComment: !info.commentDisabled && settings.tiktokAllowComment,
      tiktokAllowDuet: !info.duetDisabled && settings.tiktokAllowDuet,
      tiktokAllowStitch: !info.stitchDisabled && settings.tiktokAllowStitch,
      // TikTok's declaration ("by posting, you agree"), shown on the
      // audience question and on review before the seller posts.
      tiktokMusicUsageConfirmed: true,
    );
    // A choice that needs an agreement (another brand's content) waits for
    // the settings sheet.
    if (next.validateTikTokCreatorInfo(info, validateDuration: false) !=
        null) {
      return;
    }
    _setUpChannel(() {
      _pendingTikTokAudience = null;
      _tikTokDirectPostSwitched = false;
      _platformSettings = next;
      _tikTokPublishingOptions = options;
      _tikTokConsentedIntent = _tikTokConsentIntent;
      _savedPlatformSettingsBindings[platform] = _connectionBinding(platform);
      _clearChannelReadyError(platform);
    });
  }

  /// A tap is valid only for the post and account that supplied the options.
  /// Dismissing the question leaves the full settings available on Next.
  Widget? _buildTikTokAudience() {
    final pending = _pendingTikTokAudience;
    if (pending == null || !pending.isCurrent()) return null;
    const platform = SocialPlatform.tiktok;
    final info = pending.options.creatorInfo;
    return TikTokAudienceChoice(
      key: _tikTokAudienceAnchor,
      levels: info.privacyLevelOptions,
      displayName: info.creatorNickname.trim().isEmpty
          ? _connectionDetails[platform]?.displayName ?? ''
          : info.creatorNickname,
      onDismiss: () {
        if (pending.isCurrent()) setState(_cancelTikTokChoice);
      },
      onSelected: (level) {
        if (!pending.isCurrent() || _platformSettingsSheetOpen) return;
        _applyTikTokAudience(pending.options, level);
        if (_platformSettings.channelStepMessage(platform) != null) {
          // A separate agreement is required. Use the full settings.
          setState(_cancelTikTokChoice);
          unawaited(_openPlatformSettings(platform,
              beforeClip: _channelSettingsBeforeClip));
        } else if (pending.tell && debugChannelReadyToasts) {
          _showChannelReadyToast(platform);
        }
      },
    );
  }

  /// Applies [change], an automatic set up. A post with no unsaved change
  /// keeps none: setting a channel up is not the seller's edit, so an
  /// opened draft is neither saved again nor asked about only for it.
  void _setUpChannel(VoidCallback change) {
    final before = _formSnapshot;
    final unchanged = before == _savedFormSnapshot;
    final autosaved = _autosave.savedSnapshot == before;
    setState(change);
    final after = _formSnapshot;
    if (unchanged) _savedFormSnapshot = after;
    if (autosaved) _autosave.savedSnapshot = after;
  }

  void _clearChannelReadyError(SocialPlatform platform) {
    if (_platformValidationTarget == platform) {
      _platformValidationTarget = null;
      _errorMessage = null;
    }
  }

  /// "Set up" for one channel, with "แก้ไข" opening its settings, or for
  /// several chosen together. It leaves by itself after a few seconds.
  void _showChannelReadyToast(SocialPlatform? platform) {
    final message = switch (platform) {
      SocialPlatform.tiktok => 'ตั้งค่า TikTok ให้แล้ว',
      SocialPlatform.youtubeShorts => 'ตั้งค่า YouTube ให้แล้ว',
      SocialPlatform.facebookReels => 'ตั้งค่า Facebook ให้แล้ว',
      _ => 'ตั้งค่าช่องทางที่เลือกให้แล้ว แก้ได้ที่ “ตั้งค่าช่องทาง”',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
        ChannelText(message),
        key: const ValueKey('uploader-channel-ready-toast'),
        icon: platform == null ? Icons.tune_rounded : null,
        picture: platform == null
            ? null
            : SocialPlatformLogo(platform: platform, size: 40),
        tone: PostDeeToastTone.success,
        margin: postDeeToastAboveButtonsMargin,
        duration: const Duration(seconds: 3),
        actionLabel: platform == null
            ? null
            : localizeChannelMessage(context, 'แก้ไข'),
        onAction: platform == null
            ? null
            : () => unawaited(_openPlatformSettings(platform,
                beforeClip: _channelSettingsBeforeClip)),
      ));
  }
}
