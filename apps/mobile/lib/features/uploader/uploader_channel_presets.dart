part of 'uploader_screen.dart';

/// Saved channel presets on the single-clip channels step: load them for the
/// signed-in member, apply one in a tap, save the current channels as a new
/// one, and rename, replace or delete them. See channel_presets.dart.
extension _UploaderChannelPresets on _UploaderScreenState {
  ChannelPresetApi get _channelPresetApi =>
      widget.channelPresetApi ?? PostDeeChannelPresetApi(_apiClient);

  /// Clip sets choose channels per clip elsewhere and never show presets.
  bool get _channelPresetsAvailable =>
      !widget.clipGroupEditor && _clipCaptionComposer == null;

  bool get _channelPresetOwnerCurrent =>
      _channelPresetsOwner != null &&
      _channelPresetsOwner ==
          PostDeeAuthSessionStore.instance.session.stableUserId;

  /// The post's channels as a preset would store them right now.
  List<ChannelPresetChannel> get _currentChannelPresetChannels =>
      channelPresetChannelsFor(
        platforms: _selectedPlatforms,
        connectionIdFor: (platform) =>
            _connectionDetails[platform]?.connectionId,
        settings: _platformSettings,
      );

  Future<void> _loadChannelPresets() async {
    if (widget.clipGroupEditor) return;
    final session = PostDeeAuthSessionStore.instance.session;
    final owner = session.stableUserId;
    final generation = ++_channelPresetsGeneration;
    if (owner == null || !session.isSignedIn) {
      _updateChannelPresetState(() {
        _channelPresetsOwner = null;
        _channelPresets = const [];
        _channelPresetApplied = null;
        _channelPresetsLoading = false;
        _channelPresetsFailed = false;
      });
      return;
    }
    _updateChannelPresetState(() {
      if (_channelPresetsOwner != owner) {
        _channelPresets = const [];
        _channelPresetApplied = null;
      }
      _channelPresetsOwner = owner;
      _channelPresetsLoading = true;
      _channelPresetsFailed = false;
    });
    bool isCurrent() =>
        mounted &&
        generation == _channelPresetsGeneration &&
        owner == PostDeeAuthSessionStore.instance.session.stableUserId;
    try {
      final result = await _channelPresetApi.list();
      if (!isCurrent()) return;
      _updateChannelPresetState(() {
        _channelPresets = result.presets;
        _channelPresetLimit = result.limit;
        _channelPresetsUnsupported = false;
      });
    } catch (error) {
      if (!isCurrent()) return;
      _updateChannelPresetState(() {
        // An older API has no preset routes: keep the feature out of sight.
        if (channelPresetsUnsupported(error)) {
          _channelPresetsUnsupported = true;
        } else {
          _channelPresetsFailed = true;
        }
      });
    } finally {
      if (mounted && generation == _channelPresetsGeneration) {
        _updateChannelPresetState(() => _channelPresetsLoading = false);
      }
    }
  }

  Widget? _channelPresetBar(BuildContext context) {
    if (!_channelPresetsAvailable ||
        _channelPresetsUnsupported ||
        !_channelPresetOwnerCurrent) {
      return null;
    }
    final current = _currentChannelPresetChannels;
    final applied = _channelPresetApplied;
    final showApplied = applied != null &&
        applied.selection.length == _selectedPlatforms.length &&
        applied.selection.containsAll(_selectedPlatforms);
    return ChannelPresetBar(
      presets: _channelPresets,
      limit: _channelPresetLimit,
      loading: _channelPresetsLoading,
      failed: _channelPresetsFailed,
      enabled: !_formBusy && !_channelPresetBusy && !_isLoadingConnections,
      matchingPresetId: current.isEmpty
          ? null
          : _channelPresets
              .where((preset) => channelPresetMatches(preset, current))
              .firstOrNull
              ?.id,
      notice: showApplied
          ? channelPresetAppliedMessage(context, applied.name, applied.plan,
              // Whenever the preset chooses TikTok and the post sends it as
              // a Direct Post: a set saved with a TikTok draft goes out
              // directly too (owner decision 2026-12-15), and a closed
              // Direct Post switch turns it into an inbox draft.
              tikTokChoicesPerClip: applied.plan.platforms
                      .contains(SocialPlatform.tiktok) &&
                  _platformSettings.tiktokPublishMode ==
                      TikTokPublishMode.directPost)
          : null,
      noticeIsWarning: showApplied && applied.plan.skipped.isNotEmpty,
      onApply: _applyChannelPreset,
      onSave: () => unawaited(_saveCurrentChannelPreset()),
      onManage: () => unawaited(_manageChannelPresets()),
      onRetry: () => unawaited(_loadChannelPresets()),
    );
  }

  /// Replaces the post's channels with the preset's: its channels, the
  /// account set its accounts belong to and their reusable settings.
  /// Per-clip choices still have to be made in each channel's settings, as
  /// before.
  void _applyChannelPreset(ChannelPresetResult preset) {
    if (!_channelPresetsAvailable ||
        _formBusy ||
        _channelPresetBusy ||
        _isLoadingConnections ||
        !_channelPresetOwnerCurrent) {
      return;
    }
    final plan = planChannelPreset(
      preset,
      // The set this post goes to now, exactly as the channel list shows it.
      current: ChannelPresetAccountSet(
        setNumber: _accountSetForRequest,
        accounts: {
          for (final platform in _connectedPlatforms)
            platform: _connectionDetails[platform]?.connectionId,
        },
      ),
      activeSets: [
        for (final set in _activeAccountSets)
          ChannelPresetAccountSet.of(set,
              connectAgain: _platformsToConnectAgainInSet(set)),
      ],
      planLocked: _planLockedPlatforms,
    );
    final channelsError = _channelsRefusal()?.message;
    // The set first, so each channel's binding below is that set's account.
    final setNumber = plan.setNumber;
    if (setNumber != null && setNumber != _accountSetForRequest) {
      _chooseAccountSet(setNumber);
      // The set could not be chosen: leave the post as it is.
      if (_accountSetForRequest != setNumber) return;
    }
    _updateChannelPresetState(() {
      _clearTikTokFreshness();
      var settings = _platformSettings;
      for (final platform in plan.platforms) {
        final values = plan.values[platform];
        if (values == null) continue;
        final binding = _connectionBinding(platform);
        final saved = _savedPlatformSettingsBindings[platform];
        // Choices made for another account never carry over to this one.
        if (saved != null && saved != binding) {
          settings = _resetPlatformSettings(platform, settings);
        }
        settings = values.applyTo(settings);
        // The preset's values win over this device's remembered ones.
        _savedPlatformSettingsBindings[platform] = binding;
      }
      _platformSettings = settings;
      _switchClosedTikTokDirectPost();
      _selectedPlatforms
        ..clear()
        ..addAll(plan.platforms);
      _draftUnavailablePlatforms.clear();
      _draftUnavailableBlockedPlatforms = null;
      if (_platformValidationTarget != null) {
        _platformValidationTarget = null;
        _errorMessage = null;
      }
      _clearFixedChannelsError(channelsError);
      _channelPresetApplied = (
        id: preset.id,
        name: preset.name,
        plan: plan,
        selection: {...plan.platforms},
      );
    });
    // TikTok's account details are read again for every set applied.
    _readyChosenChannels(plan.platforms);
  }

  void _showChannelPresetMessage(String message,
      {PostDeeToastTone tone = PostDeeToastTone.error}) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(Text(message),
          icon: Icons.bookmark_rounded,
          tone: tone, margin: postDeeToastAboveButtonsMargin));
  }

  String _channelPresetText(String thai, String english,
      [Map<String, String> values = const {}]) {
    var text = postDeeText(context, thai, english);
    for (final entry in values.entries) {
      text = text.replaceAll('{${entry.key}}', entry.value);
    }
    return text;
  }

  /// A save or replace confirmation, with TikTok's per-clip reminder on its
  /// own line when the saved channels send TikTok as a Direct Post.
  String _channelPresetSavedMessage(String thai, String english,
      ChannelPresetResult saved) {
    final message = _channelPresetText(thai, english, {'name': saved.name});
    return channelPresetSendsTikTokDirectPost(saved.channels)
        ? '$message\n${channelPresetTikTokChoicesLine(context)}'
        : message;
  }

  String get _channelPresetLimitMessage => _channelPresetText(
      'บันทึกได้สูงสุด {limit} ชุด ลบหรือบันทึกทับชุดเดิมได้ที่ปุ่ม "จัดการ"',
      'You can keep up to {limit} sets. Delete one or replace one in Manage.',
      {'limit': '$_channelPresetLimit'});

  Future<void> _saveCurrentChannelPreset() async {
    if (!_channelPresetsAvailable ||
        _formBusy ||
        _channelPresetBusy ||
        !_channelPresetOwnerCurrent) {
      return;
    }
    final channels = _currentChannelPresetChannels;
    if (channels.isEmpty) {
      _showChannelPresetMessage(_channelPresetText(
          'เลือกช่องทางก่อน แล้วค่อยบันทึกชุดนี้',
          'Choose channels first, then save this set.'),
          tone: PostDeeToastTone.info);
      return;
    }
    if (_channelPresets.length >= _channelPresetLimit) {
      _showChannelPresetMessage(_channelPresetLimitMessage,
          tone: PostDeeToastTone.info);
      return;
    }
    final owner = _channelPresetsOwner;
    final name = await showChannelPresetNameDialog(
      context,
      title: _channelPresetText('ตั้งชื่อชุด', 'Name this set'),
      initialName: nextChannelPresetName(
          (number) => _channelPresetText('ชุดช่องทาง {number}',
              'Channel set {number}', {'number': '$number'}),
          _channelPresets.map((preset) => preset.name)),
    );
    if (name == null || !mounted || owner != _channelPresetsOwner ||
        !_channelPresetOwnerCurrent) {
      return;
    }
    _updateChannelPresetState(() => _channelPresetBusy = true);
    try {
      final created =
          await _channelPresetApi.create(name: name, channels: channels);
      if (!mounted || !_channelPresetOwnerCurrent) return;
      _updateChannelPresetState(() {
        _channelPresets = [
          ..._channelPresets.where((preset) => preset.id != created.id),
          created,
        ];
      });
      _showChannelPresetMessage(_channelPresetSavedMessage(
          'บันทึกชุดช่องทาง “{name}” แล้ว', 'Channel set “{name}” saved', created),
          tone: PostDeeToastTone.success);
    } catch (error) {
      if (!mounted || !_channelPresetOwnerCurrent) return;
      if (error is ApiException &&
          error.code == 'CHANNEL_PRESET_LIMIT_REACHED') {
        _showChannelPresetMessage(_channelPresetLimitMessage,
            tone: PostDeeToastTone.info);
        unawaited(_loadChannelPresets());
      } else {
        _showChannelPresetMessage(_channelPresetText(
            'บันทึกชุดไม่สำเร็จ ลองใหม่อีกครั้ง',
            "Couldn't save the set. Try again."));
      }
    } finally {
      if (mounted) {
        _updateChannelPresetState(() => _channelPresetBusy = false);
      }
    }
  }

  Future<void> _manageChannelPresets() async {
    if (!_channelPresetsAvailable ||
        _formBusy ||
        _channelPresetBusy ||
        _channelPresets.isEmpty ||
        !_channelPresetOwnerCurrent) {
      return;
    }
    final owner = _channelPresetsOwner;
    final choice = await showChannelPresetManager(
      context,
      presets: _channelPresets,
      limit: _channelPresetLimit,
      canReplace: _currentChannelPresetChannels.isNotEmpty,
    );
    if (choice == null || !mounted || owner != _channelPresetsOwner) return;
    final (preset, action) = choice;
    switch (action) {
      case ChannelPresetAction.rename:
        final name = await showChannelPresetNameDialog(
          context,
          title: _channelPresetText('เปลี่ยนชื่อชุด', 'Rename set'),
          initialName: preset.name,
        );
        if (name == null || name == preset.name) return;
        await _changeChannelPreset(
          () => _channelPresetApi.update(preset.id,
              name: name, channels: preset.channels),
          doneThai: 'อัปเดตชุดช่องทาง “{name}” แล้ว',
          doneEnglish: 'Channel set “{name}” updated',
        );
      case ChannelPresetAction.replace:
        final channels = _currentChannelPresetChannels;
        if (channels.isEmpty) return;
        await _changeChannelPreset(
          () => _channelPresetApi.update(preset.id,
              name: preset.name, channels: channels),
          doneThai: 'อัปเดตชุดช่องทาง “{name}” แล้ว',
          doneEnglish: 'Channel set “{name}” updated',
          savedChannels: true,
        );
      case ChannelPresetAction.delete:
        final colors = Theme.of(context).colorScheme;
        final confirmed = await showPostDeeStatusSheet(
          context,
          data: PostDeeStatusSheetData(
            icon: Icons.delete_outline_rounded,
            iconColor: colors.error,
            iconTint: colors.error.withValues(alpha: 0.12),
            title: _channelPresetText('ลบชุดช่องทาง “{name}” ไหม', 'Delete channel set “{name}”?',
                {'name': preset.name}),
            body: _channelPresetText(
                'ช่องทางที่เชื่อมไว้และโพสต์ต่าง ๆ ยังอยู่เหมือนเดิม',
                'Your connected channels and posts stay as they are.'),
            primaryLabel: _channelPresetText('ลบ', 'Delete'),
            secondaryLabel: _channelPresetText('ยกเลิก', 'Cancel'),
            destructive: true,
          ),
        );
        if (confirmed != true || !mounted) return;
        await _changeChannelPreset(
          () async {
            await _channelPresetApi.delete(preset.id);
            return null;
          },
          removedId: preset.id,
          doneThai: 'ลบชุดช่องทาง “{name}” แล้ว',
          doneEnglish: 'Channel set “{name}” deleted',
          doneName: preset.name,
        );
    }
  }

  /// Runs one change on the server and mirrors it in the list. A preset that
  /// is gone on the server (deleted on another phone) reloads the list.
  /// [savedChannels] marks a change that stored the post's channels; its
  /// confirmation then adds TikTok's per-clip reminder when those channels
  /// send TikTok as a Direct Post.
  Future<void> _changeChannelPreset(
    Future<ChannelPresetResult?> Function() change, {
    required String doneThai,
    required String doneEnglish,
    String? removedId,
    String? doneName,
    bool savedChannels = false,
  }) async {
    if (!mounted || _channelPresetBusy || !_channelPresetOwnerCurrent) return;
    _updateChannelPresetState(() => _channelPresetBusy = true);
    try {
      final updated = await change();
      if (!mounted || !_channelPresetOwnerCurrent) return;
      _updateChannelPresetState(() {
        // The notice describes the preset as it was when applied; once that
        // preset is renamed, replaced or deleted it no longer holds.
        final appliedId = _channelPresetApplied?.id;
        if (appliedId != null &&
            (appliedId == removedId || appliedId == updated?.id)) {
          _channelPresetApplied = null;
        }
        _channelPresets = [
          for (final preset in _channelPresets)
            if (preset.id == removedId)
              ...const <ChannelPresetResult>[]
            else if (updated != null && preset.id == updated.id)
              updated
            else
              preset,
        ];
      });
      _showChannelPresetMessage(savedChannels && updated != null
          ? _channelPresetSavedMessage(doneThai, doneEnglish, updated)
          : _channelPresetText(doneThai, doneEnglish,
              {'name': updated?.name ?? doneName ?? ''}),
          tone: PostDeeToastTone.success);
    } catch (error) {
      if (!mounted || !_channelPresetOwnerCurrent) return;
      _showChannelPresetMessage(_channelPresetText(
          'ทำรายการไม่สำเร็จ ลองใหม่อีกครั้ง',
          "Couldn't finish that. Try again."));
      if (error is ApiException && error.statusCode == HttpStatus.notFound) {
        unawaited(_loadChannelPresets());
      }
    } finally {
      if (mounted) {
        _updateChannelPresetState(() => _channelPresetBusy = false);
      }
    }
  }
}
