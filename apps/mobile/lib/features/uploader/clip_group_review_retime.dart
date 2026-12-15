part of 'clip_group_review_screen.dart';

/// A part of a scheduled split set whose upload was kept but whose time
/// passed (2026-12-15). The server refuses a past time, so the part waits
/// until PostDee says it never posted the part's request; only then do its
/// date and time open, and nothing else about it.
extension _ClipGroupReviewRetime on _ClipGroupReviewScreenState {
  /// A kept upload whose posting time has passed: the server refuses that
  /// time, so the part can go only with a new one.
  bool _timePassedWithUpload(ClipGroupItem item) =>
      _hasReceipt(item) &&
      _group.deliveryMode == ClipGroupDeliveryMode.scheduled &&
      item.scheduledAt != null &&
      !item.scheduledAt!.isAfter(widget.now());

  /// [item] may take a new time: PostDee said it was not sent, and the time
  /// saved with its upload has passed.
  bool _retimeOpen(ClipGroupItem item) {
    final saved = _drafts[item.draftId]?.scheduledAt;
    return _retimeUnlocked.contains(item.draftId) &&
        _hasReceipt(item) &&
        _group.deliveryMode == ClipGroupDeliveryMode.scheduled &&
        saved != null &&
        !saved.isAfter(widget.now());
  }

  /// Whether [item]'s time is the seller's to set, and so is checked before
  /// the set moves on. A kept upload keeps the time it was sent with.
  bool _timeChecked(ClipGroupItem item) =>
      !_hasReceipt(item) || _retimeOpen(item);

  /// [group] as a save carries it. A part open for a new time keeps the time
  /// the seller picked only when the send could use it: in the future and
  /// inside the plan window. Otherwise it keeps the time saved with its
  /// upload, so the set and the part's draft agree, the save is never
  /// refused, and the part stays open (review round 2026-12-15). A picked
  /// time that cannot be used still stops Next and Confirm through
  /// [_scheduleError] before any save.
  ClipGroupDraft _withUsableRetimes(ClipGroupDraft group) {
    final now = widget.now();
    final subscription = _subscription;
    bool usable(DateTime? at) =>
        at != null &&
        at.isAfter(now) &&
        subscription != null &&
        subscription.allowsScheduleAt(at, now: now);
    return group.copyWith(items: [
      for (final item in group.items)
        if (_retimeOpen(item) && !usable(item.scheduledAt))
          item.copyWith(scheduledAt: _drafts[item.draftId]!.scheduledAt)
        else
          item
    ]);
  }

  /// After a save: a part still open for a new time shows the time the save
  /// kept, so the screen and the saved set agree and nothing is left unsaved.
  void _showSavedRetimes() {
    for (final item in _group.items.where(_retimeOpen)) {
      final at = item.scheduledAt?.toLocal();
      if (at == null) continue;
      _dates[item.draftId] = DateTime(at.year, at.month, at.day);
      _times[item.draftId] = TimeOfDay(hour: at.hour, minute: at.minute);
    }
  }

  /// [_editable] for the date and time alone.
  bool _scheduleEditable(ClipGroupItem item) =>
      _editable(item) ||
      (_owned && !_actionBusy && !_navigating && _retimeOpen(item));

  /// Forgets answers that no longer apply: a part sent, gone, or saved with
  /// its new time. A new time that passes in turn needs a new check.
  void _pruneRetime() {
    ClipGroupItem? find(String id) =>
        _group.items.where((item) => item.draftId == id).firstOrNull;
    _retimeUnlocked.removeWhere((id) {
      final item = find(id);
      return item == null || !_retimeOpen(item);
    });
    _retimeReceived.removeWhere((id) {
      final item = find(id);
      return item == null || !_timePassedWithUpload(item);
    });
  }

  /// Asks whether [item]'s kept upload was ever sent. Only "not sent" opens
  /// its date and time; any failure opens nothing.
  Future<void> _checkNotSent(ClipGroupItem item) async {
    final check = widget.onCheckPartNotSent;
    if (check == null ||
        !_owned ||
        _actionBusy ||
        _navigating ||
        !_timePassedWithUpload(item)) {
      return;
    }
    final id = item.draftId;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
      _retimeUnlocked.remove(id);
      _retimeReceived.remove(id);
    });
    try {
      final answer = await check(item);
      if (!mounted || !_owned) return;
      setState(() {
        if (answer == ClipGroupPartSendCheck.notSent) {
          _retimeUnlocked.add(id);
        } else {
          _retimeReceived.add(id);
        }
      });
    } catch (error) {
      if (mounted && _owned) {
        setState(() => _error = clipGroupErrorText(context, error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The line under a kept upload whose time passed, with "เลือกเวลาใหม่"
  /// until PostDee answers; null for every other part.
  Widget? _retimeNote(ClipGroupItem item) {
    if (widget.onCheckPartNotSent == null) return null;
    final id = item.draftId;
    if (_retimeOpen(item)) {
      return ClipGroupRetimeNote(
          id: id,
          color: AppTheme.accentCyanInk,
          message: _text('คลิปนี้ยังไม่ได้ส่ง เลือกวันและเวลาใหม่ได้เลย',
              'This clip was not sent. Choose a new date and time.'));
    }
    if (!_timePassedWithUpload(item)) return null;
    if (_retimeReceived.contains(id)) {
      return ClipGroupRetimeNote(
          id: id,
          color: AppTheme.successInk,
          message: _text(
              'PostDee รับคลิปนี้ไว้แล้ว กด “ส่งส่วนที่เหลือ” เพื่อไปต่อ',
              'PostDee already has this clip. Tap “Send the rest” to continue.'));
    }
    return ClipGroupRetimeNote(
      id: id,
      color: AppTheme.statusWaitingInk,
      message: _text(
          'เวลาโพสต์ของคลิปนี้ผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งต่อได้เลย ไม่ต้องอัปโหลดซ้ำ',
          'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.'),
      buttonLabel: _text('เลือกเวลาใหม่', 'Choose a new time'),
      onRetime: _owned && !_actionBusy && !_navigating
          ? () => unawaited(_checkNotSent(item))
          : null,
    );
  }
}
