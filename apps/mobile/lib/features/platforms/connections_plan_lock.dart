part of 'connections_screen.dart';

/// Platforms the member's plan does not include and accounts to connect
/// again after a plan change (2026-12-01). While the free plan posts through
/// its own service, the API marks Instagram and Facebook `planLocked` for a
/// Basic member, and accounts saved through the other plan's service read
/// `reconnectReason: plan_changed`. Without those fields (the switch off,
/// older APIs) nothing here shows and the screen behaves as before.
extension _ConnectionsPlanLock on _ConnectedPlatformsCardState {
  /// Whether [status]'s platform needs a paid plan.
  bool _planLocked(SocialConnectionResult? status) =>
      status?.planLocked ?? false;

  String get _planLockedNote =>
      _text('ใช้ได้เมื่อสมัครแพ็กเกจ', 'Available with a paid plan');

  String get _planChangedNote => _text(
      'แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ',
      'Your plan changed. Connect again to keep posting.');

  String get _seePlansLabel => _text('ดูแพ็กเกจ', 'See plans');

  /// The line under a channel's name that says why it cannot post now, or
  /// null when it can (or is simply not connected).
  String? _channelNote(SocialConnectionResult? status) {
    if (_planLocked(status)) return _planLockedNote;
    if (status?.needsPlanChangeReconnect ?? false) return _planChangedNote;
    if (status?.needsReconnect ?? false) return _reconnectNote;
    return null;
  }

  TextStyle get _planLockedNoteStyle => TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.textSecondary);

  TextStyle _channelNoteStyle(SocialConnectionResult? status) =>
      _planLocked(status) ? _planLockedNoteStyle : _reconnectNoteStyle;

  /// The small lock beside a locked channel's name.
  Widget _planLockIcon(SocialPlatform platform, {double size = 16}) => Icon(
      Icons.lock_outline_rounded,
      key: ValueKey('profile-platform-plan-locked-${platform.apiValue}'),
      size: size,
      color: AppTheme.textSecondary);

  /// A locked channel that is not connected offers the plans instead of
  /// connecting. [style] sizes it like the row's other buttons.
  Widget _buildPlanLockedAction(SocialPlatform platform,
      {ButtonStyle? style}) {
    final label = _seePlansLabel;
    return PostDeePressFeedback(
      child: OutlinedButton.icon(
        key: ValueKey('profile-platform-plan-locked-action-${platform.apiValue}'),
        onPressed: _busyPlatform != null ? null : () => unawaited(_openPlans()),
        style: style ?? _actionStyle,
        icon: const Icon(Icons.lock_outline_rounded, size: 16),
        label: Text(label,
            semanticsLabel: '$label ${platform.label} $_planLockedNote'),
      ),
    );
  }

  /// Whether the explanation card after a plan change shows: it was asked
  /// for, the channels are known, and an account still has to be connected
  /// again because of the plan change.
  bool get _showsPlanChangeIntro {
    if (!_planChangeIntro || !_statusKnown) return false;
    final sets = _accountSets;
    if (sets != null) {
      return sets.accountSets.any((set) => set.connections
          .any((connection) => connection.needsPlanChangeReconnect));
    }
    return _statuses.values
        .any((connection) => connection.needsPlanChangeReconnect);
  }

  /// "เชื่อมช่องทางอีกครั้ง": why every channel has to be connected again
  /// right after a new plan, without naming any posting service.
  Widget _buildPlanChangeIntro() => PostDeeCard(
        key: const ValueKey('connections-plan-change-intro'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.mint,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              child: Icon(Icons.link_rounded,
                  color: AppTheme.accentCyanInk, size: 22),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    keepWordsTogether(_text(
                        'เชื่อมช่องทางอีกครั้ง', 'Connect your channels again')),
                    key: const ValueKey('connections-plan-change-intro-title'),
                    style: AppTheme.bodyStrong,
                  ),
                  const SizedBox(height: AppTheme.spaceXs),
                  Text(
                    keepWordsTogether(_text(
                        'แพ็กเกจใหม่ใช้ระบบส่งโพสต์ที่รองรับทุกช่องทาง เชื่อมช่องทางของคุณอีกครั้ง ใช้เวลาไม่กี่วินาที',
                        'Your new plan posts through a service that supports every channel. Connect your channels again. It only takes a few seconds.')),
                    key: const ValueKey('connections-plan-change-intro-body'),
                    style: AppTheme.labelText,
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  /// A connect refused because the plan does not include the platform: say
  /// so, offer the plans, and read the channels again so the lock shows.
  void _showPlanLockedRefusal() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
        key: const ValueKey('connections-plan-locked-refusal'),
        Text(_text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ',
            'This channel needs a paid plan')),
        tone: PostDeeToastTone.info,
        actionLabel: _seePlansLabel,
        onAction: () => unawaited(_openPlans()),
      ));
    unawaited(_loadConnections());
  }
}
