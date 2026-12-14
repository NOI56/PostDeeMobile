// Times the work PostDee does on the phone itself (copying a picked clip,
// reading it, AI caption files, clip splits, the clip editor export and the
// files made for posting) on real phones, for example in Firebase Test Lab.
// It calls the same code the app uses, makes local files only and deletes
// them: nothing is uploaded, posted, or charged. See docs/DEVICE_BENCHMARK.md.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_window_media.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_source_windows.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_visual_proxy_extractor.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_export.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/fast_clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_media_probe.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

import 'device_benchmark_support.dart';

const _stepTimeout = Timeout(Duration(minutes: 15));

/// What one split reported about its engines.
Map<String, Object?> _splitDetails(
        ClipSegmentBatchResult batch, ClipSplitEngineReport? report) =>
    {
      'parts': batch.parts.length,
      'engine': report?.firstEngine.name,
      'copyParts': report?.copyParts,
      'transcodeParts': report?.transcodeParts,
      'ffmpegParts': report?.ffmpegParts,
      'fallback': report?.fallbackReason,
      'skip': report?.skipReason,
      // What each engine attempt did and why a check failed (no paths).
      'why': report?.diagnostics.join(' | '),
    };

ClipSegmentRange _range(int index, double start, double end,
        {required bool automatic}) =>
    ClipSegmentRange(
      index: index,
      startSeconds: start,
      endSeconds: end,
      minimumDurationSeconds: 3,
      maximumDurationSeconds: 90,
      keyframeSnapSeconds: automatic ? clipSplitKeyframeSnapSeconds : 0,
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final recorder = BenchRecorder();
  late BenchClips clips;
  late PublishMediaMetadata portraitMedia;

  setUpAll(() async {
    clips = await locateBenchClips();
    recorder.device = await readBenchDevice();
    recorder.record('device', Duration.zero,
        ok: true, details: recorder.device);
  });

  tearDownAll(() => recorder.writeSummary());

  testWidgets('01 copy a picked clip into the app', (tester) async {
    final temporary = await getTemporaryDirectory();
    final copy = await recorder.time(
      'copy picked clip (92 MB)',
      () => clips.portrait.copy('${temporary.path}/postdee-bench-copy.mp4'),
    );
    await copy.delete();
  }, timeout: _stepTimeout);

  testWidgets('02 read the clip', (tester) async {
    portraitMedia = await recorder.time(
      'read clip details',
      () => const FfmpegPublishMediaProbe().call(clips.portrait),
      details: (media) => {
        'width': media.width,
        'height': media.height,
        'duration': media.durationSeconds,
      },
    );
    expect(portraitMedia.width, 1080);
  }, timeout: _stepTimeout);

  testWidgets('03 pictures for the cover and AI caption', (tester) async {
    final frames = await recorder.time(
      'extract 10 still pictures',
      () => FfmpegClipFrameExtractor().call(clips.portrait),
      details: (frames) => {'pictures': frames.length},
    );
    await cleanupExtractedCaptionFrames(frames, clips.portrait);
    expect(frames, isNotEmpty);
  }, timeout: _stepTimeout);

  testWidgets('04 AI caption Standard: sound file', (tester) async {
    final audio = await recorder.time(
      'AI caption Standard (sound)',
      () => CaptionAudioExtractor().extract(clips.portrait),
      details: (audio) => {'kb': audio.file.lengthSync() ~/ 1024},
    );
    await audio.cleanup();
  }, timeout: _stepTimeout);

  testWidgets('04b AI caption Standard: sound encoded as before',
      (tester) async {
    // Reads only whether there is sound, so the file is always encoded: the
    // way every build before 2026-12-12 made it, to compare with step 04.
    final audio = await recorder.time(
      'AI caption Standard (sound, encoded)',
      () => CaptionAudioExtractor(
              hasAudioStream: (file) async =>
                  (await inspectCaptionAudio(file))?.hasAudio)
          .extract(clips.portrait),
      details: (audio) => {'kb': audio.file.lengthSync() ~/ 1024},
    );
    await audio.cleanup();
  }, timeout: _stepTimeout);

  testWidgets('05 AI caption Smart: preview video', (tester) async {
    final preview = await recorder.time(
      'AI caption Smart (preview video)',
      () =>
          CaptionVisualProxyExtractor.captionPreview().extract(clips.portrait),
      details: (preview) => {'kb': preview.file.lengthSync() ~/ 1024},
    );
    await preview.cleanup();
  }, timeout: _stepTimeout);

  // The Smart preview's parts on their own (2026-12-12): the keyframe probe,
  // then each way of making the preview, so a slow phone shows which part is
  // slow. Test builds also log 'PostDee caption preview' and 'PostDee caption
  // sound' lines with the engine and times.
  testWidgets('05a Smart preview: keyframe probe', (tester) async {
    await recorder.time(
      'Smart preview keyframe probe',
      () => probeCaptionPreviewKeyframes(clips.portrait),
      details: (keyframes) => {
        'gap': keyframes?.largestGapSeconds,
        'duration': keyframes?.durationSeconds,
        'keyframesOnly': captionPreviewDecodesKeyframesOnly(keyframes),
      },
    );
  }, timeout: _stepTimeout);

  Future<void> timePreview(
      String label, CaptionVisualProxyExtractor extractor) async {
    final preview = await recorder.time(
      label,
      () => extractor.extract(clips.portrait),
      details: (preview) => {'kb': preview.file.lengthSync() ~/ 1024},
    );
    await preview.cleanup();
  }

  testWidgets('05b Smart preview: FFmpeg keyframes only', (tester) async {
    await timePreview(
        'Smart preview FFmpeg keyframes only',
        CaptionVisualProxyExtractor.captionPreview(
            probeKeyframeGap: (_) async =>
                const CaptionPreviewKeyframes(largestGapSeconds: 1)));
  }, timeout: _stepTimeout);

  testWidgets('05b2 Smart preview: keyframes only, sound encoded',
      (tester) async {
    await timePreview(
        'Smart preview keyframes only, sound encoded',
        CaptionVisualProxyExtractor.captionPreview(
            probeKeyframeGap: (_) async =>
                const CaptionPreviewKeyframes(largestGapSeconds: 1),
            inspectAudio: (_) async => null));
  }, timeout: _stepTimeout);

  testWidgets('05c Smart preview: FFmpeg every frame', (tester) async {
    await timePreview(
        'Smart preview FFmpeg every frame',
        CaptionVisualProxyExtractor.captionPreview(
            probeKeyframeGap: (_) async => null));
  }, timeout: _stepTimeout);

  // A split set from a clip over 10 minutes shows the AI the start of every
  // part (2026-12-12). Ten 3 s windows, 6 s apart, stand in for ten parts:
  // each window is a separate cut, which is what costs time.
  final tenParts = CaptionSourceWindows([
    for (var index = 0; index < 10; index++)
      CaptionSourceWindow(index * 6.0, 3),
  ]);

  Future<double?> mediaSeconds(File file) async =>
      (await inspectCaptionAudio(file))?.source?.durationSeconds;

  testWidgets('05d split set, 10 parts: sound file', (tester) async {
    final sound = await recorder.time(
      'split set 10 parts: sound',
      () => CaptionAudioExtractor().extract(clips.portrait, windows: tenParts),
      details: (sound) => {'kb': sound.file.lengthSync() ~/ 1024},
    );
    final seconds = await mediaSeconds(sound.file);
    recorder.record('split set 10 parts: sound length', Duration.zero,
        ok: seconds != null, details: {'mediaSeconds': seconds});
    await sound.cleanup();
    expect(seconds, closeTo(30, 1.5));
  }, timeout: _stepTimeout);

  testWidgets('05d2 split set, 10 parts: sound encoded', (tester) async {
    // Sound that cannot be copied is read window by window and encoded.
    final sound = await recorder.time(
      'split set 10 parts: sound encoded',
      () => CaptionAudioExtractor(inspectAudio: (file) async {
        final inspection = await inspectCaptionAudio(file);
        return inspection == null
            ? null
            : CaptionAudioInspection(hasAudio: inspection.hasAudio);
      }).extract(clips.portrait, windows: tenParts),
      details: (sound) => {'kb': sound.file.lengthSync() ~/ 1024},
    );
    final seconds = await mediaSeconds(sound.file);
    recorder.record('split set 10 parts: encoded length', Duration.zero,
        ok: seconds != null, details: {'mediaSeconds': seconds});
    await sound.cleanup();
    expect(seconds, closeTo(30, 1.5));
  }, timeout: _stepTimeout);

  testWidgets('05e split set, 10 parts: Smart as the app makes it',
      (tester) async {
    // The sound first, then the preview and the stills together.
    final made = await recorder.time(
      'split set 10 parts: Smart sound, preview and stills',
      () async {
        const media = NativeCaptionWindowMedia();
        final sound = await media.sound(clips.portrait, tenParts);
        final results = await Future.wait<Object>([
          media.preview(clips.portrait, tenParts,
              sound: sound.file,
              cancellation: CaptionVisualProxyCancellation()),
          media.frames(clips.portrait, tenParts),
        ]);
        await sound.cleanup();
        return (
          preview: results[0] as CaptionVisualProxyArtifact,
          frames: results[1] as List<File>,
        );
      },
      details: (made) => {
        'kb': made.preview.file.lengthSync() ~/ 1024,
        'pictures': made.frames.length,
      },
    );
    final seconds = await mediaSeconds(made.preview.file);
    recorder.record('split set 10 parts: preview length', Duration.zero,
        ok: seconds != null, details: {'mediaSeconds': seconds});
    await made.preview.cleanup();
    await cleanupExtractedCaptionFrames(made.frames, clips.portrait);
    expect(seconds, closeTo(30, 2));
  }, timeout: _stepTimeout);

  testWidgets('06 split into 2 parts at automatic points', (tester) async {
    ClipSplitEngineReport? report;
    final batch = await recorder.time(
      'split 60 s into 2 parts (automatic)',
      () => FastClipSegmenter(onReport: (value) => report = value)
          .call(ClipSegmentRequest(
        inputFile: clips.portrait,
        fileName: benchPortraitClipName,
        ranges: [
          _range(0, 0, 30, automatic: true),
          _range(1, 30, 60, automatic: true),
        ],
        displayWidth: portraitMedia.width,
        displayHeight: portraitMedia.height,
      )),
      details: (batch) => _splitDetails(batch, report),
    );
    await batch.cleanupTemporaryFiles();
    expect(batch.parts, hasLength(2));
  }, timeout: _stepTimeout);

  testWidgets('07 split into 3 parts at exact points', (tester) async {
    ClipSplitEngineReport? report;
    final batch = await recorder.time(
      'split 60 s into 3 parts (exact cuts)',
      () => FastClipSegmenter(onReport: (value) => report = value)
          .call(ClipSegmentRequest(
        inputFile: clips.portrait,
        fileName: benchPortraitClipName,
        ranges: [
          _range(0, 0, 20.4, automatic: false),
          _range(1, 20.4, 40.7, automatic: false),
          _range(2, 40.7, 60, automatic: false),
        ],
        displayWidth: portraitMedia.width,
        displayHeight: portraitMedia.height,
      )),
      details: (batch) => _splitDetails(batch, report),
    );
    await batch.cleanupTemporaryFiles();
    expect(batch.parts, hasLength(3));
  }, timeout: _stepTimeout);

  testWidgets('08 clip editor: split, delete the middle, export',
      (tester) async {
    final source = ClipEditSource(
      id: 's0',
      path: clips.portrait.path,
      name: benchPortraitClipName,
      sizeBytes: clips.portrait.lengthSync(),
      durationSeconds: portraitMedia.durationSeconds ?? 60,
      width: portraitMedia.width,
      height: portraitMedia.height,
    );
    final project =
        ClipEditProject.single(source).splitAt(20)!.splitAt(40)!.remove(1);
    final result = await recorder.time(
      'clip editor export (40 s from 2 pieces)',
      () => FfmpegClipEditExporter()
          .call(ClipEditExportRequest(project: project)),
      details: (result) => {
        'width': result.width,
        'height': result.height,
        'duration': result.durationSeconds,
      },
    );
    await result.cleanupTemporaryFiles();
  }, timeout: _stepTimeout);

  testWidgets('09 files for posting a landscape clip to 4 channels',
      (tester) async {
    final media = await const FfmpegPublishMediaProbe().call(clips.landscape);
    final source = PublishVideoSource.fromMediaMetadata(media)!;
    final plan = planPublishVideos(
      source: source,
      platforms: {
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      },
      mainMustBePrepared: true,
    );
    final prepare = FfmpegTikTokVideoPreparer().call;
    final files = <(String, PublishVideoEncodeSpec?, bool)>[
      ('main', plan.main, plan.mainMayPassThrough),
      for (final variant in plan.extraVariants)
        (variant.name, plan.specFor(variant), false),
    ];
    for (final (name, spec, passThrough) in files) {
      var renders = 1;
      final prepared = await recorder.time(
        'post file "$name" from 30 s landscape',
        () => prepare(TikTokVideoPreparationRequest(
          inputFile: clips.landscape,
          fileName: benchLandscapeClipName,
          maxDurationSeconds: 600,
          spec: spec,
          allowPassthrough: passThrough,
          onAttempt: (attempt, _) => renders = attempt,
        )),
        details: (prepared) => {
          'width': prepared.width,
          'height': prepared.height,
          'untouched': prepared.isPassthrough,
          // 1 is the phone's hardware engine; 2 or more means it fell back.
          'renders': renders,
        },
      );
      await prepared.cleanupTemporaryFiles();
    }
  }, timeout: _stepTimeout);

  // A 4K phone recording (2026-12-12, owner): every output is 1080p class, so
  // the phone decodes each 4K picture first and a cut cannot be a plain copy.
  // The clip is optional; a run that did not push it skips these steps.
  Future<File?> fourKClip() async {
    final support = await getApplicationSupportDirectory();
    final clip = File('${support.path}${Platform.pathSeparator}'
        '$benchClipFolderName${Platform.pathSeparator}$benchFourKClipName');
    return await clip.exists() && await clip.length() > 0 ? clip : null;
  }

  testWidgets('10a 4K: split 20 s into 2 parts (automatic)', (tester) async {
    final clip = await fourKClip();
    if (clip == null) return;
    final media = await const FfmpegPublishMediaProbe().call(clip);
    ClipSplitEngineReport? report;
    final batch = await recorder.time(
      '4K split 20 s into 2 parts (automatic)',
      () => FastClipSegmenter(onReport: (value) => report = value)
          .call(ClipSegmentRequest(
        inputFile: clip,
        fileName: benchFourKClipName,
        ranges: [
          _range(0, 0, 10, automatic: true),
          _range(1, 10, 20, automatic: true),
        ],
        displayWidth: media.width,
        displayHeight: media.height,
      )),
      details: (batch) => _splitDetails(batch, report),
    );
    await batch.cleanupTemporaryFiles();
  }, timeout: _stepTimeout);

  testWidgets('10b 4K: files for posting to 4 channels', (tester) async {
    final clip = await fourKClip();
    if (clip == null) return;
    final media = await const FfmpegPublishMediaProbe().call(clip);
    final source = PublishVideoSource.fromMediaMetadata(media)!;
    final plan = planPublishVideos(
      source: source,
      platforms: {
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      },
      mainMustBePrepared: true,
    );
    final prepare = FfmpegTikTokVideoPreparer().call;
    final files = <(String, PublishVideoEncodeSpec?, bool)>[
      ('main', plan.main, plan.mainMayPassThrough),
      for (final variant in plan.extraVariants)
        (variant.name, plan.specFor(variant), false),
    ];
    for (final (name, spec, passThrough) in files) {
      var renders = 1;
      final prepared = await recorder.time(
        '4K post file "$name" from 20 s',
        () => prepare(TikTokVideoPreparationRequest(
          inputFile: clip,
          fileName: benchFourKClipName,
          maxDurationSeconds: 600,
          spec: spec,
          allowPassthrough: passThrough,
          onAttempt: (attempt, _) => renders = attempt,
        )),
        details: (prepared) => {
          'width': prepared.width,
          'height': prepared.height,
          'untouched': prepared.isPassthrough,
          'renders': renders,
        },
      );
      await prepared.cleanupTemporaryFiles();
    }
  }, timeout: _stepTimeout);

  testWidgets('10c 4K: 10 still pictures', (tester) async {
    final clip = await fourKClip();
    if (clip == null) return;
    final frames = await recorder.time(
      '4K extract 10 still pictures',
      () => FfmpegClipFrameExtractor().call(clip),
      details: (frames) => {'pictures': frames.length},
    );
    await cleanupExtractedCaptionFrames(frames, clip);
  }, timeout: _stepTimeout);

  testWidgets('10d 4K: Smart preview as the app makes it', (tester) async {
    final clip = await fourKClip();
    if (clip == null) return;
    final preview = await recorder.time(
      '4K Smart preview (app default)',
      () => CaptionVisualProxyExtractor.captionPreview().extract(clip),
      details: (preview) => {'kb': preview.file.lengthSync() ~/ 1024},
    );
    await preview.cleanup();
  }, timeout: _stepTimeout);

  testWidgets('10e 4K: preview and stills together, as the app makes them',
      (tester) async {
    // Last, because a phone that runs out of memory here ends the run. The
    // caption step prepares the Smart preview and the 10 stills at once.
    final clip = await fourKClip();
    if (clip == null) return;
    final made = await recorder.time(
      '4K Smart preview and 10 stills together',
      () async {
        final results = await Future.wait<Object>([
          CaptionVisualProxyExtractor.captionPreview().extract(clip),
          FfmpegClipFrameExtractor().call(clip),
        ]);
        return (
          preview: results[0] as CaptionVisualProxyArtifact,
          frames: results[1] as List<File>,
        );
      },
      details: (made) => {
        'kb': made.preview.file.lengthSync() ~/ 1024,
        'pictures': made.frames.length,
      },
    );
    await made.preview.cleanup();
    await cleanupExtractedCaptionFrames(made.frames, clip);
  }, timeout: _stepTimeout);
}
