import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'android_clip_picker.dart';
import 'uploader_localizations.dart';

/// What the composer says while [clip] is still on its way into the app:
/// "preparing" for a clip on the phone, "downloading from ..." for a clip
/// kept only online (owner request 2026-12-10), with the percentage when
/// the size is known.
String preparingClipStatus(
    BuildContext context, PickedClipSource source, int? percent) {
  switch (source) {
    case PickedClipSource.phone:
      return percent == null
          ? uploaderText(context, 'กำลังเตรียมคลิป', 'Preparing clip')
          : uploaderText(context, 'กำลังเตรียมคลิป $percent%',
              'Preparing clip $percent%');
    case PickedClipSource.googlePhotos:
      return percent == null
          ? uploaderText(context, 'กำลังดาวน์โหลดคลิปจาก Google Photos...',
              'Downloading the clip from Google Photos...')
          : uploaderText(context, 'กำลังดาวน์โหลดคลิปจาก Google Photos $percent%',
              'Downloading the clip from Google Photos $percent%');
    case PickedClipSource.online:
      return percent == null
          ? uploaderText(context, 'กำลังดาวน์โหลดคลิปจากที่เก็บออนไลน์...',
              'Downloading the clip from online storage...')
          : uploaderText(
              context,
              'กำลังดาวน์โหลดคลิปจากที่เก็บออนไลน์ $percent%',
              'Downloading the clip from online storage $percent%');
  }
}

int? _percentOf(double? progress) =>
    progress == null ? null : (progress * 100).floor();

/// The clip step's card for a clip still copying into the app: its still,
/// name and progress. A clip kept only online also carries a mark naming
/// where it comes from and says it is downloading, so a long wait reads as
/// the download it is.
class UploaderPreparingClipCard extends StatelessWidget {
  const UploaderPreparingClipCard({
    super.key,
    required this.clip,
    this.imagePath,
  });

  final PendingPickedClip clip;
  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final imagePath = this.imagePath;
    final hasImage = imagePath != null && File(imagePath).existsSync();
    final online = clip.source != PickedClipSource.phone;
    return Container(
      key: const ValueKey('uploader-clip-preparing'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F3A2C), Color(0xFF0E9F6E)],
        ),
      ),
      child: Stack(
        children: [
          if (hasImage)
            Positioned.fill(
              child: Image.file(
                File(imagePath),
                key: const ValueKey('uploader-clip-preparing-image'),
                fit: BoxFit.cover,
              ),
            ),
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _progressRing(context),
                if (online) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  Padding(
                    key: const ValueKey('uploader-clip-preparing-note'),
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceSm),
                    // The ring's label already says it.
                    child: ExcludeSemantics(
                      child: PostDeeBalancedWrap(
                        child: Text(
                          preparingClipStatus(context, clip.source, null),
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: AppTheme.spaceSm,
            left: AppTheme.spaceSm,
            right: AppTheme.spaceSm,
            child: Text(
              clip.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontMicro,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ),
          if (online)
            Positioned(
              left: AppTheme.spaceSm,
              right: AppTheme.spaceSm,
              bottom: AppTheme.spaceSm,
              child: Center(
                child: UploaderClipSourceMark(
                  key: const ValueKey('uploader-clip-preparing-source'),
                  source: clip.source,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _progressRing(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: clip.progress,
      builder: (context, progress, _) {
        final percent = _percentOf(progress);
        return Semantics(
          label: preparingClipStatus(context, clip.source, percent),
          child: SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 4,
                    color: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                if (percent != null)
                  ExcludeSemantics(
                    child: PostDeeBalancedWrap(
                      child: Text(
                        '$percent%',
                        style: const TextStyle(
                          fontSize: AppTheme.fontMicro,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Where an online clip comes from, as plain text with a cloud: Google's
/// guidelines ask other apps to name Google Photos in text rather than show
/// its logo. The preparing card shows it while the clip downloads, and the
/// clip step's card keeps it once the clip is ready (owner request
/// 2026-12-13), because the photo picker often downloads the clip behind its
/// own dialog and the preparing card then lasts only a moment.
class UploaderClipSourceMark extends StatelessWidget {
  const UploaderClipSourceMark({super.key, required this.source});

  final PickedClipSource source;

  @override
  Widget build(BuildContext context) {
    final label = source == PickedClipSource.googlePhotos
        ? uploaderText(context, 'Google Photos', 'Google Photos')
        : uploaderText(context, 'คลิปออนไลน์', 'Online clip');
    const ink = Color(0xFF1F3A2C);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceXs),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_download_rounded, size: 14, color: ink),
          const SizedBox(width: AppTheme.spaceXs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The action bar's status line while an online clip downloads, following
/// the percentage as it grows.
class UploaderPreparingClipStatus extends StatelessWidget {
  const UploaderPreparingClipStatus({
    super.key,
    required this.clip,
    this.style,
  });

  final PendingPickedClip clip;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: clip.progress,
      builder: (context, progress, _) => PostDeeBalancedWrap(
        child: Text(
          preparingClipStatus(context, clip.source, _percentOf(progress)),
          key: const ValueKey('uploader-clip-preparing-status'),
          style: style,
        ),
      ),
    );
  }
}
