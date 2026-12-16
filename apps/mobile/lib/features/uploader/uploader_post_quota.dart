part of 'uploader_screen.dart';

// The post credit line on the caption step ("เหลือ N เครดิตโพสต์"), moved out of
// uploader_screen.dart on 2026-12-17 so that file does not grow.
extension _UploaderPostQuota on _UploaderScreenState {
  Widget _buildPostQuota() {
    if (_isLoadingPostQuota) {
      return UploaderText('กำลังโหลดเครดิตโพสต์...',
          key: const ValueKey('uploader-post-quota-loading'),
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: AppTheme.textSecondary));
    }
    if (_postQuotaLoadFailed) {
      return Row(children: [
        Expanded(
          child: UploaderText('โหลดเครดิตโพสต์ไม่สำเร็จ',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.textSecondary)),
        ),
        IconButton(
          key: const ValueKey('uploader-post-quota-retry'),
          tooltip: localizeUploaderMessage(context, 'โหลดเครดิตโพสต์อีกครั้ง'),
          onPressed: _loadPostQuota,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ]);
    }
    final quota = _postQuota;
    return quota == null
        ? const SizedBox.shrink()
        : PostQuotaStrip(
            subscription: quota,
            reminderChannelsOnly: _selectionIsReminderOnly);
  }
}
