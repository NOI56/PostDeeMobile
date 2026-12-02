part of 'uploader_screen.dart';

/// One send attempt of a saved clip set, as [_submitSavedClipGroup] runs it.
typedef _ClipGroupSendAttempt = Future<ClipGroupSubmissionResult> Function(
  ClipGroupDraft group,
  void Function(ClipGroupSubmissionProgress progress) onProgress, {
  void Function(ClipGroupItem item, PublishFlowProgress progress)?
      onPublishProgress,
  void Function(ClipGroupItem item, QueuedPostResult post)? onAccepted,
});

/// A clip set stopped with parts PostDee has not received. The send screen
/// shows it as the attempt's failure, with Try again for the rest.
class _ClipGroupSendIncomplete implements Exception {
  const _ClipGroupSendIncomplete(this.result);
  final ClipGroupSubmissionResult result;
}

extension _UploaderClipGroupSend on _UploaderScreenState {
  /// Sends a saved clip set on the same full-screen send page as a single
  /// post (owner decision 2026-12-02: "ต้องการให้หน้าเหมือนกัน"). The page
  /// shows the part being sent ("ตอน 1/2") under the usual stage title, one
  /// bar for the whole set, and on success one row per part, each opening
  /// its post. A part PostDee did not receive turns the page into its usual
  /// failure view; Try again sends only the parts still waiting, and Back
  /// returns to the review, which lists what was received.
  ///
  /// [attempt] runs one send (the first one may save the reviewed set
  /// first); [onProgress] still receives the set's own progress. Returns
  /// the last attempt's result; [onFinished] runs when the seller leaves the
  /// done view with its finish button.
  Future<ClipGroupSubmissionResult> _sendClipGroupOnPublishScreen({
    required ClipGroupDraft group,
    required void Function(ClipGroupSubmissionProgress progress) onProgress,
    required _ClipGroupSendAttempt attempt,
    required VoidCallback onFinished,
  }) async {
    var working = group;
    ClipGroupSubmissionResult? latest;
    Object? attemptError;
    StackTrace? attemptStack;
    final posts = <String, QueuedPostResult>{};

    ClipGroupItem? itemFor(String? draftId) => draftId == null
        ? null
        : working.items.where((item) => item.draftId == draftId).firstOrNull;

    Future<QueuedPostResult?> publish(PublishProgressReporter report) async {
      final total = working.activeItems.length;
      var accepted = working.activeItems.where((item) => item.isAccepted).length;
      PublishFlowProgress setStep(PublishFlowProgress progress,
              ClipGroupItem? item) =>
          PublishFlowProgress(
            stage: progress.stage,
            // One bar for the whole set: the parts received plus this
            // part's own share.
            fraction: total == 0
                ? progress.fraction
                : ((accepted + progress.fraction) / total)
                    .clamp(PublishProgressBudget.preparing,
                        PublishProgressBudget.finalizing)
                    .toDouble(),
            detail: progress.detail,
            partLabel: item == null || !mounted
                ? null
                : clipGroupPartLabel(context, working, item),
          );
      void setProgress(ClipGroupSubmissionProgress progress) {
        onProgress(progress);
        accepted = progress.completed;
        if (progress.stage == ClipGroupSubmissionStage.checking) {
          report(setStep(
              const PublishFlowProgress(
                  stage: PublishFlowStage.checkingAvailability,
                  fraction: PublishProgressBudget.checkingAvailability),
              itemFor(progress.itemDraftId)));
        }
      }

      try {
        final result = await attempt(
          working,
          setProgress,
          onPublishProgress: (item, progress) =>
              report(setStep(progress, item)),
          onAccepted: (item, post) => posts[item.draftId] = post,
        );
        latest = result;
        working = result.group;
        attemptError = null;
        if (result.cancelled) return null;
        if (result.remaining > 0 || !result.group.isComplete) {
          throw _ClipGroupSendIncomplete(result);
        }
        // Every part was received earlier: the review says so instead.
        return posts.isEmpty ? null : posts.values.last;
      } on _ClipGroupSendIncomplete {
        rethrow;
      } catch (error, stack) {
        attemptError = error;
        attemptStack = stack;
        rethrow;
      }
    }

    final action = await Navigator.of(context).push<PublishFlowAction>(
      MaterialPageRoute<PublishFlowAction>(
        builder: (_) => PublishFlowScreen(
          platforms: _clipGroupSendPlatforms(group),
          isScheduled: group.deliveryMode == ClipGroupDeliveryMode.scheduled,
          publish: publish,
          onViewPost: _openOriginalPost,
          readErrorNote: () {
            final result = latest;
            if (result == null || result.completed == 0 || !mounted) {
              return null;
            }
            final total = result.group.activeItems.length;
            return clipGroupText(
                context,
                'PostDee รับแล้ว ${result.completed}/$total',
                'Received by PostDee: ${result.completed}/$total');
          },
          describeError: _describeClipGroupSendError,
          readSetResult: () =>
              _clipGroupSetResult(working, posts.values.toList()),
        ),
      ),
    );
    if (action == PublishFlowAction.finish) onFinished();
    final result = latest;
    if (result != null) return result;
    // The first attempt failed before the set was sent (saving the reviewed
    // set, for example): the review explains it as before.
    final error = attemptError;
    if (error != null) Error.throwWithStackTrace(error, attemptStack!);
    final received = working.activeItems.where((item) => item.isAccepted);
    return ClipGroupSubmissionResult(
        group: working,
        completed: received.length,
        remaining: working.activeItems.length - received.length);
  }

  /// The set's channels in the app's order, for the send page.
  List<SocialPlatform> _clipGroupSendPlatforms(ClipGroupDraft group) {
    final used = {
      for (final item in group.activeItems)
        ...group.effectivePlatformApiValues(item),
    };
    return [
      for (final platform in SocialPlatform.values)
        if (used.contains(platform.apiValue)) platform,
    ];
  }

  String _describeClipGroupSendError(BuildContext context, Object error) {
    if (error is! _ClipGroupSendIncomplete) {
      return clipGroupErrorText(context, error);
    }
    final summary = clipGroupText(
        context,
        'บางคลิปส่งไม่สำเร็จ ดูในรายการโพสต์ก่อนส่งส่วนที่เหลือ',
        'Some did not go through. Check your post list before sending the rest.');
    final cause = error.result.error;
    if (cause == null) return summary;
    final reason = clipGroupErrorText(context, cause);
    return reason == summary ? summary : '$summary\n$reason';
  }

  PublishFlowSetResult _clipGroupSetResult(
      ClipGroupDraft group, List<QueuedPostResult> posts) {
    return PublishFlowSetResult(
      title: clipGroupText(
          context, 'PostDee รับครบทั้งชุดแล้ว', 'PostDee has the whole set'),
      body: clipGroupText(
          context,
          'PostDee รับคลิปเหล่านี้แล้ว แต่ยังไม่ได้ยืนยันว่าขึ้นครบทุกช่องทาง ดูสถานะล่าสุดในรายละเอียดโพสต์',
          'PostDee has these clips. That does not mean they are live on every channel yet. Open post details for the latest status.'),
      parts: [
        for (final item in group.activeItems)
          PublishFlowSetPart(
            id: item.draftId,
            label: clipGroupPartLabel(context, group, item),
            platforms: [
              for (final platform in SocialPlatform.values)
                if (group
                    .effectivePlatformApiValues(item)
                    .contains(platform.apiValue))
                  platform,
            ],
            scheduledAt: item.acceptedScheduledAt,
            postId: item.acceptedPostId,
          ),
      ],
      posts: posts,
    );
  }

  /// Closes the composer after a set's done view, as after a single post.
  void _finishAfterClipGroupSend() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onPublishFinished?.call();
    });
  }
}
