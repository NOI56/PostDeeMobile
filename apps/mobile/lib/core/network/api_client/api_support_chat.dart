part of '../postdee_api_client.dart';

/// Support chat extras (2026-12-03): the app's stickers, member pictures and
/// the typing signal. See "Support Chat" in API.md. An older server answers
/// these routes with 404; the chat then keeps working with text only.

/// The largest picture the server accepts. The app shrinks a picture to
/// this before sending it.
const supportImageMaxBytes = 1024 * 1024;

/// The picture types the server accepts.
const supportImageContentTypes = {'image/jpeg', 'image/png', 'image/webp'};

final _supportImageIdPattern = RegExp(r'^[A-Za-z0-9-]{1,64}$');

extension SupportChatMediaApi on PostDeeApiClient {
  /// Sends one of the app's stickers. Reuse the same [id] to retry.
  Future<SupportMessageResult> sendSupportSticker({
    required String id,
    required String sticker,
  }) async {
    final response = await _postJson(
        '/support/chat/messages', {'id': id, 'sticker': sticker});
    return _supportMessageFrom(response);
  }

  /// Sends a picture the app already shrank to [supportImageMaxBytes]. Reuse
  /// the same [id] to retry; the server stores the picture once.
  Future<SupportMessageResult> sendSupportImage({
    required String id,
    required Uint8List bytes,
    required String contentType,
  }) {
    if (!supportImageContentTypes.contains(contentType) ||
        bytes.isEmpty ||
        bytes.length > supportImageMaxBytes) {
      return Future.error(const ApiException(
          'Support pictures must be JPEG, PNG or WebP files up to 1 MB',
          code: 'SUPPORT_IMAGE_INVALID'));
    }
    // A slow phone connection may need longer than an ordinary request.
    return _withRequestDeadline(const Duration(seconds: 60), (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final uri = _baseUri
          .resolve('/support/chat/images')
          .replace(queryParameters: {'id': id});
      final request = await scope.open(_httpClient.openUrl('POST', uri));
      _sessionBinding?.ensureCurrent();
      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.headers.set(postDeePlatformsHeader, postDeeListedPlatforms);
      final [type, subtype] = contentType.split('/');
      request.headers.contentType = ContentType(type, subtype);
      request.contentLength = bytes.length;
      request.add(bytes);
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      return _supportMessageFrom(await _readJsonResponse(request, scope,
          operation: _monitoringOperation('POST', '/support/chat/images')));
    });
  }

  /// The bytes of one of the member's own pictures. Throws an
  /// [ApiException] with code `SUPPORT_IMAGE_EXPIRED` once its file was
  /// deleted after the retention period.
  Future<Uint8List> loadSupportImage(String imageId) {
    if (!_supportImageIdPattern.hasMatch(imageId)) {
      return Future<Uint8List>.error(
          const ApiException('Invalid support picture id'));
    }
    return _withRequestDeadline(requestTimeout, (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final request = await scope.open(_httpClient.openUrl(
          'GET', _baseUri.resolve('/support/chat/images/$imageId')));
      _sessionBinding?.ensureCurrent();
      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.headers.set(postDeePlatformsHeader, postDeeListedPlatforms);
      request.headers.set(HttpHeaders.acceptHeader, 'image/*');
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final response = await request.close();
      final bytes =
          await scope.readBytes(response, maxBytes: supportImageMaxBytes);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Object? error;
        try {
          error = jsonDecode(utf8.decode(bytes));
        } on FormatException {
          error = null;
        }
        final json =
            error is Map<String, Object?> ? error : <String, Object?>{};
        throw ApiException(
            json['message'] is String
                ? json['message'] as String
                : 'Support picture request failed',
            statusCode: response.statusCode,
            code: json['code'] is String ? json['code'] as String : null);
      }
      if (!supportImageContentTypes
          .contains(response.headers.contentType?.mimeType)) {
        throw const ApiException('Support picture response is not a picture');
      }
      return bytes;
    });
  }

  /// Tells the team the member is typing. The app sends it at most every few
  /// seconds while the member types; a failure is harmless.
  Future<void> sendSupportTyping() async {
    await _postJson('/support/chat/typing', const {});
  }

  SupportMessageResult _supportMessageFrom(Map<String, Object?> response) {
    final message = SupportMessageResult.tryParse(response['message']);
    if (message == null) {
      throw const ApiException('Support chat response is missing the message');
    }
    return message;
  }
}
