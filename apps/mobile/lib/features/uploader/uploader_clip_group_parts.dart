part of 'uploader_screen.dart';

/// "คลิปที่แบ่งไว้" on the clip step of a split clip set: each part's label
/// and channels. Parts are edited while the clip is split ("ปรับ" on the split
/// screen); the scissors added to these rows on 2026-12-11 were removed the
/// same day (owner decision).
extension _UploaderClipGroupParts on _UploaderScreenState {
  Widget _buildPreparedClips(BuildContext context) {
    final composer = _clipCaptionComposer!;
    return PostDeeCard(
      key: const ValueKey('uploader-prepared-clips'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(child: Text(uploaderText(context, 'คลิปที่แบ่งไว้', 'Split parts'),
              style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: AppTheme.spaceSm),
          for (final item
              in clipGroupDisplayOrder(composer.group, composer.group.items))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: PostDeeBalancedWrap(child: Text(clipGroupPartLabel(context, composer.group, item))),
              subtitle: PostDeeBalancedWrap(child: Text(captionPlatforms
                  .where((platform) => item.platformApiValues.contains(platform.apiValue))
                  .map((platform) => platform.localizedLabel(postDeeLanguageCode(context))).join(' · '))),
            ),
          PostDeeBalancedWrap(child: Text(uploaderText(context,
              'ชุดคลิปนี้แบ่งคลิปไว้แล้ว หากต้องการเปลี่ยนต้นฉบับ ให้สร้างโพสต์ใหม่',
              'This set is already split into parts. To use a different original video, create a new post.'),
              style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }
}
