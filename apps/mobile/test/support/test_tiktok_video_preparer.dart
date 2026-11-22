import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

// Unrelated uploader widget tests use small fixture bytes rather than native
// video. Native stream validation is covered by the preparer tests and smoke.
// A remux request answers like the engine's fallback: the original itself,
// unmeasured, so the uploader keeps its own size.
Future<TikTokPreparedVideoResult> testPrepareTikTokVideo(
  TikTokVideoPreparationRequest request,
) async =>
    request.remuxOnly
        ? TikTokPreparedVideoResult(
            file: request.inputFile,
            fileName: request.fileName,
            sizeBytes: request.inputFile.lengthSync(),
            width: 0,
            height: 0,
            isPassthrough: true,
            cleanup: () async {},
          )
        : TikTokPreparedVideoResult(
            file: request.inputFile,
            fileName: request.fileName,
            sizeBytes: request.inputFile.lengthSync(),
            width: 1080,
            height: 1920,
            durationSeconds: 10,
          );
