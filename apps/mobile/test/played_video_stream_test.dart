import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/played_video_stream.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

// FFprobe streams of the 2026-12-14 clip-shape check: a one-frame portrait
// track before a landscape clip (MP4), and a portrait picture before it in
// a Matroska file, where only tags give the lengths.
const _portraitTrackFirst = [
  {
    'index': 0,
    'codec_type': 'video',
    'codec_name': 'h264',
    'width': 720,
    'height': 1600,
    'duration': '0.040000',
    'nb_frames': '1',
    'disposition': {'default': 0, 'attached_pic': 0},
  },
  {
    'index': 1,
    'codec_type': 'video',
    'codec_name': 'h264',
    'width': 1600,
    'height': 720,
    'duration': '2.000000',
    'nb_frames': '60',
    'disposition': {'default': 1, 'attached_pic': 0},
  },
  {'index': 2, 'codec_type': 'audio', 'codec_name': 'aac'},
];

const _matroskaPictureFirst = [
  {
    'index': 0,
    'codec_type': 'video',
    'codec_name': 'png',
    'width': 720,
    'height': 1600,
    'disposition': {'default': 0, 'attached_pic': 0},
    'tags': {'DURATION': '00:00:00.063000000'},
  },
  {
    'index': 1,
    'codec_type': 'video',
    'codec_name': 'h264',
    'width': 1600,
    'height': 720,
    'disposition': {'default': 1, 'attached_pic': 0},
    'tags': {'DURATION': '00:00:02.023000000'},
  },
];

Map<String, Object?> _video(int index,
        {int width = 1080,
        int height = 1920,
        String? duration = '10.0',
        int isDefault = 0}) =>
    {
      'index': index,
      'codec_type': 'video',
      'width': width,
      'height': height,
      if (duration != null) 'duration': duration,
      'disposition': {'default': isDefault, 'attached_pic': 0},
    };

void main() {
  group('the video a clip plays', () {
    test('is the clip, not a short track or picture stored before it', () {
      for (final streams in [_portraitTrackFirst, _matroskaPictureFirst]) {
        final videos = pickedVideoStreams(streams);
        expect(videos, hasLength(2));
        final played = playedVideoStream(videos)!;
        expect((played['index'], played['width'], played['height']),
            (1, 1600, 720));
      }
    });

    test('a single video is itself; none gives null', () {
      final only = _video(0);
      expect(playedVideoStream([only]), same(only));
      expect(playedVideoStream(const []), isNull);
    });

    test('lengths a frame apart tie; then the default, then the largest', () {
      expect(
          playedVideoStream([
            _video(0, duration: '10.00'),
            _video(1, duration: '10.04', isDefault: 1),
          ])!['index'],
          1);
      expect(
          playedVideoStream([
            _video(0, width: 640, height: 360, duration: '10.0'),
            _video(1, width: 1920, height: 1080, duration: '10.02'),
          ])!['index'],
          1);
      // The first wins a full tie.
      expect(playedVideoStream([_video(0), _video(1)])!['index'], 0);
      // A known length beats an unknown one.
      expect(
          playedVideoStream([_video(0, duration: null), _video(1)])!['index'],
          1);
    });

    test('cover art and streams without a size never count', () {
      final videos = pickedVideoStreams([
        {
          'index': 0,
          'codec_type': 'video',
          'width': 720,
          'height': 1600,
          'disposition': {'attached_pic': 1},
        },
        {'index': 1, 'codec_type': 'video', 'width': 0, 'height': 0},
        _video(2),
        {'index': 3, 'codec_type': 'audio'},
      ]);
      expect(videos.map((stream) => stream['index']), [2]);
    });

    test('reads a stream length or a Matroska duration tag', () {
      expect(videoStreamDurationSeconds(const {'duration': '2.5'}), 2.5);
      expect(
          videoStreamDurationSeconds(const {
            'tags': {'DURATION': '01:02:03.500000000'}
          }),
          3723.5);
      expect(videoStreamDurationSeconds(const {'duration': 'N/A'}), isNull);
      expect(
          videoStreamDurationSeconds(const {
            'tags': {'DURATION': 'soon'}
          }),
          isNull);
    });
  });

  group('the copy that keeps only that video', () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-played-video-');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
    });

    test('copies the played stream and every sound track without re-encoding',
        () {
      expect(
          playedVideoCopyArguments(
              inputPath: 'in.mkv', outputPath: 'out.mp4', streamIndex: 1),
          [
            '-y', '-i', 'in.mkv', '-map', '0:1', '-map', '0:a?', //
            '-c', 'copy', '-map_metadata', '0', '-movflags', '+faststart',
            'out.mp4',
          ]);
      expect(playedVideoCopyName('Screenrecording_20260712.mkv'),
          'Screenrecording_20260712.mp4');
      expect(playedVideoCopyName('clip'), 'clip.mp4');
    });

    test('a file with one video is used as picked', () async {
      var runs = 0;
      final copy = await copyPlayedVideoOnly(
        path: 'clip.mp4',
        name: 'clip.mp4',
        videoStreamCount: 1,
        streamIndex: 0,
        runCopy: (_) async {
          runs++;
          return true;
        },
        createDirectory: () async => root,
      );
      expect(copy, isNull);
      expect(runs, 0);
    });

    test('a file with two videos is copied down to the played one', () async {
      final folder = Directory('${root.path}/copy')..createSync();
      List<String>? ran;
      final copy = await copyPlayedVideoOnly(
        path: 'game.mkv',
        name: 'game.mkv',
        videoStreamCount: 2,
        streamIndex: 1,
        runCopy: (arguments) async {
          ran = arguments;
          File(arguments.last).writeAsBytesSync(List.filled(64, 1));
          return true;
        },
        createDirectory: () async => folder,
      );
      expect(ran, containsAllInOrder(['-i', 'game.mkv', '-map', '0:1']));
      expect(copy?.name, 'game.mp4');
      expect(copy?.path, endsWith('game.mp4'));
      expect(copy?.sizeBytes, 64);
    });

    test('a copy MP4 cannot hold is tried again with the sound made AAC',
        () async {
      final folder = Directory('${root.path}/sound')..createSync();
      final runs = <List<String>>[];
      final copy = await copyPlayedVideoOnly(
        path: 'game.mkv',
        name: 'game.mkv',
        videoStreamCount: 2,
        streamIndex: 1,
        runCopy: (arguments) async {
          runs.add(arguments);
          if (runs.length == 1) return false;
          File(arguments.last).writeAsBytesSync(List.filled(8, 1));
          return true;
        },
        createDirectory: () async => folder,
      );
      expect(runs, hasLength(2));
      expect(runs.first, isNot(contains('aac')));
      expect(runs.last,
          containsAllInOrder(['-c', 'copy', '-c:a', 'aac', '-b:a', '192k']));
      expect(copy?.sizeBytes, 8);
    });

    test('a failed copy leaves the clip as picked and removes its folder',
        () async {
      final folder = Directory('${root.path}/failed')..createSync();
      final copy = await copyPlayedVideoOnly(
        path: 'game.mp4',
        name: 'game.mp4',
        videoStreamCount: 2,
        streamIndex: 1,
        runCopy: (_) async => false,
        createDirectory: () async => folder,
      );
      expect(copy, isNull);
      expect(folder.existsSync(), isFalse);
    });

    test('the gallery picker hands on the copy with the read size', () async {
      final picked = File('${root.path}/Screenrecording.mp4')
        ..writeAsBytesSync(List.filled(32, 2));
      final folder = Directory('${root.path}/gallery')..createSync();
      final video = await keepPlayedVideoOnly(
        PickedVideoFile(
          name: 'Screenrecording.mp4',
          path: picked.path,
          sizeBytes: 32,
          width: 1600,
          height: 720,
          durationSeconds: 2,
        ),
        const VideoDimensions(
          width: 1600,
          height: 720,
          durationSeconds: 2,
          videoStreamCount: 2,
          playedStreamIndex: 1,
        ),
        runCopy: (arguments) async {
          File(arguments.last).writeAsBytesSync(List.filled(16, 3));
          return true;
        },
        createDirectory: () async => folder,
      );
      expect(video.path, startsWith(folder.path));
      expect(video.name, 'Screenrecording.mp4');
      expect(video.sizeBytes, 16);
      expect((video.width, video.height, video.durationSeconds), (1600, 720, 2));
      // The picked file itself is left alone.
      expect(picked.existsSync(), isTrue);
    });

    test('the app\'s own picked copy is deleted once the copy replaces it',
        () async {
      final picked = File('${root.path}/picked.mp4')
        ..writeAsBytesSync(List.filled(32, 2));
      final folder = Directory('${root.path}/android')..createSync();
      PickedVideoFile pickedFile() => PickedVideoFile(
          name: 'picked.mp4', path: picked.path, sizeBytes: 32);
      const twoVideos = VideoDimensions(
          width: 1600, height: 720, videoStreamCount: 2, playedStreamIndex: 1);
      final video = await keepPlayedVideoOnly(pickedFile(), twoVideos,
          runCopy: (arguments) async {
            File(arguments.last).writeAsBytesSync(List.filled(16, 3));
            return true;
          },
          createDirectory: () async => folder,
          deletePicked: true);
      expect(video.path, startsWith(folder.path));
      expect(picked.existsSync(), isFalse);

      // A failed copy keeps the picked file.
      picked.writeAsBytesSync(List.filled(32, 2));
      final kept = await keepPlayedVideoOnly(pickedFile(), twoVideos,
          runCopy: (_) async => false,
          createDirectory: () async =>
              Directory('${root.path}/android-failed')..createSync(),
          deletePicked: true);
      expect(kept.path, picked.path);
      expect(picked.existsSync(), isTrue);
    });
  });
}
