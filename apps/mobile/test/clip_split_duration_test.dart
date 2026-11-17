import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_media_probe.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

// A real phone recording seen on a POCO M6 Pro (2026-11-18): the audio, and
// so the file, runs 0.03 s past the last video frame.
const _formatDuration = '163.221333';
const _videoStream = <String, Object?>{
  'codec_type': 'video',
  'codec_name': 'h264',
  'width': 1920,
  'height': 1080,
  'duration': '163.191778',
  'avg_frame_rate': '43560000/734363',
  'side_data_list': [
    {'side_data_type': 'Display Matrix', 'rotation': -90},
  ],
};
const _audioStream = <String, Object?>{
  'codec_type': 'audio',
  'codec_name': 'aac',
  'duration': '163.221333',
  'sample_rate': '48000',
  'channels': 2,
};

void main() {
  test('the composer reads the video track length, not the longer file', () {
    expect(
        preferredVideoDurationSeconds(
            formatDuration: _formatDuration,
            videoStreamProperties: _videoStream),
        163.191778);
  });

  test('the file length is used when the video track has none', () {
    for (final stream in <Map<String, Object?>?>[
      null,
      const {'codec_type': 'video'},
      const {'codec_type': 'video', 'duration': '0'},
      const {'codec_type': 'video', 'duration': 'N/A'},
    ]) {
      expect(
          preferredVideoDurationSeconds(
              formatDuration: _formatDuration, videoStreamProperties: stream),
          163.221333,
          reason: '$stream');
    }
    expect(
        preferredVideoDurationSeconds(
            formatDuration: null, videoStreamProperties: null),
        isNull);
  });

  test('split planning and the splitter agree on the clip length', () {
    // The split plan starts from the composer's reading; the splitter checks
    // every range against its own probe. A different length rejected the
    // last part ("ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง") before any encoding.
    final splitter = readPublishMediaMetadata({
      'format': {'duration': _formatDuration, 'format_name': 'mov,mp4'},
      'streams': [_videoStream, _audioStream],
    }, sizeBytes: 415262418);
    final composer = preferredVideoDurationSeconds(
        formatDuration: _formatDuration, videoStreamProperties: _videoStream);
    expect(composer, splitter.durationSeconds);
  });
}
