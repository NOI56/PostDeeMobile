import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_problem.dart';
// The view type belongs to the platform interface video_player uses.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  group('previewPlayerErrorLabels', () {
    test("reads the phone player's verdict on the clip's picture", () {
      final labels = previewPlayerErrorLabels(PlatformException(
          code: 'VideoError',
          message: 'Video player had error androidx.media3.exoplayer.'
              'ExoPlaybackException: MediaCodecVideoRenderer error, index=0, '
              'format=Format(1, null, video/mp4, video/hevc, hvc1.2.4.L150.B0, '
              '-1, tha, [3840, 2160, 59.94, ColorInfo(BT2020, Limited range, '
              'HLG, false, 10bit Luma, 10bit Chroma)], [-1, -1]), '
              'format_supported=NO_EXCEEDS_CAPABILITIES'));

      expect(labels, {
        'error': 'VideoError',
        'part': 'MediaCodecVideoRenderer',
        'supported': 'NO_EXCEEDS_CAPABILITIES',
        'codec': 'hevc',
        'size': '3840x2160',
        'fps': '60',
        'bit_depth': '10',
      });
    });

    test('a source error names only its part', () {
      expect(
          previewPlayerErrorLabels(PlatformException(
              code: 'VideoError',
              message: 'Video player had error androidx.media3.exoplayer.'
                  'ExoPlaybackException: Source error')),
          {'error': 'VideoError', 'part': 'Source'});
    });

    test('never carries a file path, a link, a clip name or free text', () {
      final labels = previewPlayerErrorLabels(PlatformException(
          code: 'VideoError',
          message: 'Video player had error FileDataSourceException: '
              '/data/user/0/com.postdee.postdee_mobile/cache/ร้านของฉัน.mp4 '
              '(No such file) at file:///storage/emulated/0/DCIM/clip.mp4 '
              'and content://media/external/video/media/42 '
              'format_supported=MADE_UP video/unknown-codec'));

      expect(labels, {'error': 'VideoError'});
      expect(previewPlayerErrorLabels(PlatformException(code: '/data/x y')),
          {'error': 'platform'});
    });

    test('names other failures by their kind only', () {
      expect(previewPlayerErrorLabels(TimeoutException('Video open')),
          {'error': 'timeout'});
      expect(
          previewPlayerErrorLabels(
              const FileSystemException('gone', '/data/clip.mp4')),
          {'error': 'file_system'});
      expect(previewPlayerErrorLabels(StateError('/data/clip.mp4')),
          {'error': 'state_error'});
      expect(previewPlayerErrorLabels(ArgumentError('/data/clip.mp4')),
          {'error': 'other'});
      expect(previewPlayerErrorLabels(null), {'error': 'unknown'});
    });

    test("a playing clip's description is read the same way", () {
      expect(
          previewPlayerErrorLabels('Video player had error androidx.media3.'
              'exoplayer.ExoPlaybackException: MediaCodecVideoRenderer error, '
              'index=0, format=Format(1, null, video/mp4, video/avc, '
              'avc1.640028, -1, null, [1080, 1920, 30.0, null], [-1, -1]), '
              'format_supported=YES'),
          {
            'error': 'player',
            'part': 'MediaCodecVideoRenderer',
            'supported': 'YES',
            'codec': 'h264',
            'size': '1080x1920',
            'fps': '30',
          });
    });
  });

  test('a preview problem carries only technical labels', () {
    final problem = previewOpenProblem(
      stage: PreviewProblemStage.open,
      attempts: 2,
      error: TimeoutException('Video open timed out'),
      view: VideoViewType.platformView,
      hdr: true,
      videoEngine: PreviewVideoEngine.busy,
    );

    expect(problem.kind, 'preview_open_failed');
    expect(problem.details, {
      'stage': 'open',
      'attempts': '2',
      'timed_out': 'yes',
      'view': 'platform',
      'hdr': 'yes',
      'video_engine': 'busy',
      'error': 'timeout',
    });

    final playing = previewOpenProblem(
      stage: PreviewProblemStage.playing,
      attempts: 1,
      error: 'Video player had error Decoder stopped',
      view: null,
      hdr: null,
      videoEngine: PreviewVideoEngine.none,
    );
    expect(playing.details['stage'], 'playing');
    expect(playing.details['timed_out'], 'no');
    expect(playing.details['view'], 'unknown');
    expect(playing.details['hdr'], 'unknown');
    expect(playing.details['video_engine'], 'none');
    expect(playing.details['error'], 'player');
  });
}
