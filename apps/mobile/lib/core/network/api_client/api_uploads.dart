part of '../postdee_api_client.dart';

class CreateUploadRequest {
  const CreateUploadRequest({
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    this.purpose,
    this.width,
    this.height,
  });

  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String? purpose;
  final int? width;
  final int? height;

  Map<String, Object?> toJson() => {
        'fileName': fileName,
        'contentType': contentType,
        'sizeBytes': sizeBytes,
        'uploadProtocol': _multipartUploadProtocol,
        if (purpose != null) 'purpose': purpose,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}

class UploadResult {
  const UploadResult({
    required this.id,
    required this.videoS3Key,
    required this.storageProvider,
    this.uploadUrl,
    this.uploadMethod,
    this.uploadHeaders = const {},
    this.uploadExpiresAt,
    this.uploadProtocol,
    this.partSizeBytes,
    this.partCount,
    this.sessionExpiresAt,
  });

  final String id;
  final String videoS3Key;
  final String storageProvider;
  final String? uploadUrl;
  final String? uploadMethod;
  final Map<String, String> uploadHeaders;
  final DateTime? uploadExpiresAt;
  final String? uploadProtocol;
  final int? partSizeBytes;
  final int? partCount;
  final DateTime? sessionExpiresAt;

  factory UploadResult.fromJson(Map<String, Object?> json) {
    final rawHeaders = json['uploadHeaders'];

    return UploadResult(
      id: json['id'] as String,
      videoS3Key: json['videoS3Key'] as String,
      storageProvider: json['storageProvider'] as String? ?? 'private',
      uploadUrl: json['uploadUrl'] as String?,
      uploadMethod: json['uploadMethod'] as String?,
      uploadHeaders: rawHeaders is Map
          ? rawHeaders.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      uploadExpiresAt: json['uploadExpiresAt'] is String
          ? DateTime.tryParse(json['uploadExpiresAt'] as String)
          : null,
      uploadProtocol: json['uploadProtocol'] as String?,
      partSizeBytes: (json['partSizeBytes'] as num?)?.toInt(),
      partCount: (json['partCount'] as num?)?.toInt(),
      sessionExpiresAt: json['sessionExpiresAt'] is String
          ? DateTime.tryParse(json['sessionExpiresAt'] as String)
          : null,
    );
  }
}

const _uploadUrlExpirySafetyMargin = Duration(seconds: 30);
const _uploadUrlExpiredCode = 'UPLOAD_URL_EXPIRED';
const _uploadCompletionInProgressCode = 'UPLOAD_COMPLETION_IN_PROGRESS';
const _multipartUploadProtocol = 'multipart-v1';
const _multipartPartMaxAttempts = 3;
const _multipartCompletionPollDelays = <Duration>[
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

enum _MultipartCompletionResolution {
  completed,
  stillCompleting,
  notCompleted,
}

class _MultipartCompletionStillInProgress implements Exception {
  const _MultipartCompletionStillInProgress({
    required this.originalError,
    required this.originalStackTrace,
  });

  final Object originalError;
  final StackTrace originalStackTrace;
}

class _MultipartUploadPart {
  const _MultipartUploadPart({
    required this.partNumber,
    required this.sizeBytes,
    required this.uploadUrl,
    required this.uploadMethod,
    required this.uploadHeaders,
    this.uploadExpiresAt,
  });

  final int partNumber;
  final int sizeBytes;
  final String uploadUrl;
  final String uploadMethod;
  final Map<String, String> uploadHeaders;
  final DateTime? uploadExpiresAt;

  factory _MultipartUploadPart.fromJson(Map<String, Object?> json) {
    final rawHeaders = json['uploadHeaders'];

    return _MultipartUploadPart(
      partNumber: (json['partNumber'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      uploadUrl: json['uploadUrl'] as String? ?? '',
      uploadMethod: json['uploadMethod'] as String? ?? '',
      uploadHeaders: rawHeaders is Map
          ? rawHeaders.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      uploadExpiresAt: json['uploadExpiresAt'] is String
          ? DateTime.tryParse(json['uploadExpiresAt'] as String)
          : null,
    );
  }
}

class _CompletedMultipartPart {
  const _CompletedMultipartPart({
    required this.partNumber,
    required this.etag,
  });

  final int partNumber;
  final String etag;

  Map<String, Object?> toJson() => {
        'partNumber': partNumber,
        'etag': etag,
      };
}

typedef UploadCreator = Future<UploadResult> Function(
  CreateUploadRequest request,
);
typedef UploadFileSender = Future<void> Function(
  UploadResult upload,
  File file,
);
typedef UploadSourceSender = Future<void> Function(
  UploadResult upload,
  UploadSource source,
);

/// How much of one file [PostDeeApiClient.uploadVideoSource] has handed to
/// the network: [sentBytes] of [totalBytes]. It goes back when a part (or a
/// legacy single request) is sent again, by the bytes of that attempt, and it
/// reaches each multipart part's end once that part is stored.
typedef UploadProgressCallback = void Function(int sentBytes, int totalBytes);

/// A multipart part failed and is sent again: [attempt] (2 or later) of
/// [maxAttempts] for [partNumber]. Its bytes were already taken back from
/// the [UploadProgressCallback] count.
typedef UploadRetryCallback = void Function(
    int partNumber, int attempt, int maxAttempts);

/// Thrown by [PostDeeApiClient.uploadVideoFile] when its `isCancelled` check
/// asks it to stop. The check is read before each part and while a request
/// is on its way, which is then closed. A multipart upload is aborted on the
/// server before this is thrown, so no half-finished upload is left open.
class UploadCancelledException implements Exception {
  const UploadCancelledException();

  @override
  String toString() => 'UploadCancelledException';
}

// Turns a polled `isCancelled` check into a signal that fires once, so a
// request on its way can be closed instead of waiting for its answer.
class _UploadCancelWatch {
  /// Without [isCancelled] nothing is polled; only [fire] sets it off.
  _UploadCancelWatch(bool Function()? isCancelled)
      : _isCancelled = isCancelled ?? _neverCancelled {
    if (isCancelled != null) {
      _timer = Timer.periodic(uploadCancelPollInterval, (_) => check());
    }
  }

  static bool _neverCancelled() => false;

  final bool Function() _isCancelled;
  final _fired = Completer<void>();
  Timer? _timer;

  Future<void> get signal => _fired.future;

  /// Reads the check now; true once it has asked to stop.
  bool check() {
    if (_fired.isCompleted) return true;
    var cancelled = false;
    try {
      cancelled = _isCancelled();
    } catch (_) {/* The checks before each part still report this. */}
    if (cancelled) {
      _fired.complete();
      stop();
    }
    return cancelled;
  }

  /// Sets the signal off now, as a cancel would: every request listening to
  /// it is closed, and [check] reads true from here on.
  void fire() {
    if (!_fired.isCompleted) _fired.complete();
    stop();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Thrown when the caller's cancel signal closes a request before it answered.
/// The connection is closed at once, so the server sees the client leave and
/// releases any AI caption credits it reserved for the request.
class ApiRequestCancelledException implements Exception {
  const ApiRequestCancelledException();

  @override
  String toString() => 'ApiRequestCancelledException';
}

/// Creates an upload and retries a legacy signed URL once only when R2 says
/// that the first URL expired. Managed multipart uploads refresh and retry each
/// part inside [PostDeeApiClient.uploadVideoFile] instead.
Future<UploadResult> createAndUploadFileWithRetry({
  required CreateUploadRequest request,
  required File file,
  required UploadCreator createUpload,
  required UploadFileSender uploadFile,
  void Function()? onRetry,
}) =>
    createAndUploadSourceWithRetry(
      request: request,
      source: FileUploadSource(file),
      createUpload: createUpload,
      // The caller's sender still receives the very same File object.
      uploadSource: (upload, _) => uploadFile(upload, file),
      onRetry: onRetry,
    );

/// [createAndUploadFileWithRetry] for any [UploadSource], such as a video
/// picked in a browser, where there is no `dart:io` file.
Future<UploadResult> createAndUploadSourceWithRetry({
  required CreateUploadRequest request,
  required UploadSource source,
  required UploadCreator createUpload,
  required UploadSourceSender uploadSource,
  void Function()? onRetry,
}) async {
  for (var attempt = 0; attempt < 2; attempt += 1) {
    final upload = await createUpload(request);

    try {
      await uploadSource(upload, source);
      return upload;
    } on ApiException catch (error) {
      if (upload.uploadProtocol == _multipartUploadProtocol ||
          error.code != _uploadUrlExpiredCode ||
          attempt > 0) {
        rethrow;
      }

      onRetry?.call();
    }
  }

  throw const ApiException(
    'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง',
    code: _uploadUrlExpiredCode,
  );
}
