part of 'uploader_screen.dart';

/// A clip set part whose upload was kept but whose posting time passed can
/// never be sent as it is: the server refuses a past time, so that part and
/// every part after it waited for good (2026-12-15). Once the server says it
/// has no post for the part's stable request id, no late copy of the old
/// request can make one either, because its time has passed. Only then may
/// the part take a new time and go again with the same request id and the
/// kept upload. Anything but that explicit "no post" (a network error, a
/// post with other details, a found post) opens nothing.
extension _UploaderClipGroupRetime on _UploaderScreenState {
  /// Asks the server about [item]'s kept upload. A "not sent" answer is
  /// recorded in [verified], the parts of this clip-set session whose time
  /// [_persistClipGroupEdits] may replace; it lives as long as the session.
  Future<ClipGroupPartSendCheck> _checkClipGroupPartNotSent({
    required PublishDraftStore store,
    required ClipGroupDraftStore groupStore,
    required String groupId,
    required AuthSessionBinding session,
    required ClipGroupItem item,
    required Set<String> verified,
  }) async {
    // An earlier answer never outlives a new question.
    verified.remove(item.draftId);
    final owner = session.userId;
    if (owner == null) {
      throw const ClipGroupDraftException(
          'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
    }
    _guardClipGroup(session, owner);
    final group = await groupStore.loadClipGroup(groupId);
    _guardClipGroup(session, owner);
    final member = group?.items
        .where((entry) => entry.draftId == item.draftId)
        .firstOrNull;
    final draft = await store.loadDraft(item.draftId);
    _guardClipGroup(session, owner);
    final savedAt = draft?.scheduledAt;
    if (group == null ||
        group.ownerUserId != owner ||
        group.deliveryMode != ClipGroupDeliveryMode.scheduled ||
        member == null ||
        member.isAccepted ||
        draft == null ||
        draft.ownerUserId != owner ||
        draft.clipGroupId != group.id ||
        draft.uploadedMedia == null ||
        savedAt == null ||
        savedAt.isAfter(widget.now())) {
      throw const ClipGroupDraftException(
          'รายการคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง');
    }
    // The same lookup the send makes: the set's own account set and the
    // unchanged draft, so it asks about exactly what was sent before.
    if (group.accountSet != null) {
      _updateClipGroupState(() => _adoptClipGroupAccountSet(group));
    }
    await _loadConnections();
    _guardClipGroup(session, owner);
    _requireClipGroupAccountSet();
    final post = await _recoverClipGroupMember(
        draft, ClipPartNumbering.forItem(group, member));
    _guardClipGroup(session, owner);
    if (post == null) {
      verified.add(draft.id);
      return ClipGroupPartSendCheck.notSent;
    }
    // The same answers the send gives a found post, so "Send the rest" is
    // offered only when the send will keep it.
    if (post.videoS3Key != draft.uploadedMedia!.videoS3Key) {
      throw const ClipGroupDraftException(
          'ยังยืนยันผลการส่งครั้งก่อนไม่ได้ ดูในรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ');
    }
    if (!const {'QUEUED', 'PUBLISHING', 'PUBLISHED', 'PARTIAL_PUBLISHED'}
        .contains(post.status.toUpperCase())) {
      throw const ClipGroupDraftException(
          'การส่งครั้งก่อนยังไม่เสร็จ ดูรายละเอียดในรายการโพสต์');
    }
    return ClipGroupPartSendCheck.alreadyReceived;
  }
}
