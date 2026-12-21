part of 'uploader_screen.dart';

/// The line beside a single post's confirm button on review (Codex review
/// 2026-12-18, owner go-ahead 2026-12-21): how many post credits this send
/// uses out of what the seller can spend now, or that they are not enough.
/// A clip set's review says the same in its own footer. The count follows
/// the send: one credit per channel still to send, reminder channels free on
/// Pro and Business, and the balance read like the send's own check.
typedef _ReviewCreditLine = ({String text, bool short});

extension _UploaderReviewCredits on _UploaderScreenState {
  /// Post credits a send of [platforms] uses on [subscription]'s plan: one
  /// per channel, reminder channels free on Pro and Business. The review
  /// line and both send checks count with this, so they always agree.
  int _postCreditsCharged(SubscriptionStatusResult subscription,
      Iterable<SocialPlatform> platforms) {
    final freeReminders = reminderPostsFreeOnPlan(subscription.plan);
    return platforms
        .where((platform) => !(freeReminders && _isReminderChannel(platform)))
        .length;
  }

  /// The send is scheduled, or some of its channels are: the confirm button
  /// then reads "ยืนยันตั้งเวลา" without a channel count (as
  /// [_reviewConfirmLabel] decides).
  bool get _reviewSchedules {
    final plan = _separateSendPlan;
    if (plan == null || plan.splitForTrim || plan.splitForReminder) {
      return _readScheduledAt() != null;
    }
    return plan
        .pendingParts(_selectedPlatforms)
        .any((part) => part.scheduledAt != null);
  }

  /// Null when the plain "ส่ง N ช่องทาง" summary shows instead: the count is
  /// not known, the plan has no count (Business), the phone still needs
  /// verifying (the send asks for that), nothing is charged (only free
  /// reminder channels), or a retry whose upload is saved (the server may
  /// have charged it already and answers it from the first request).
  _ReviewCreditLine? get _reviewCreditLine {
    final quota = _postQuota;
    if (quota == null) {
      return _isLoadingPostQuota
          ? (
              text: uploaderText(
                  context, 'กำลังตรวจเครดิตโพสต์...', 'Checking post credits...'),
              short: false
            )
          : null;
    }
    if (_postQuotaLoadFailed ||
        quota.unlimitedPosts ||
        _phoneBlocksFreeCredits(quota) ||
        _activeDraftUploadedMedia != null ||
        _requiresNewSubmissionAttempt) {
      return null;
    }
    final available = _spendablePostCredits(quota);
    if (available == null || available < 0) return null;
    final cost = _postCreditsCharged(quota, _platformsToSend(_separateSendPlan));
    if (cost == 0) return null;
    if (available < cost) {
      return (
        text: uploaderText(
            context,
            'เครดิตโพสต์ไม่พอ ครั้งนี้ใช้ $cost มี $available',
            'Not enough post credits: this send needs $cost and you have $available'),
        short: true
      );
    }
    return (
      text: uploaderText(
          context,
          'ครั้งนี้ใช้ $cost จาก $available เครดิตโพสต์',
          available == 1
              ? 'This send uses your last post credit'
              : 'This send uses $cost of your $available post credits'),
      short: false
    );
  }
}
