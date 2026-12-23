import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../auth/auth_session.dart';
import '../auth/postdee_app_check.dart';
import '../config/app_config.dart';
import '../localization/language_controller.dart';
import '../models/caption_writing_style.dart';
import '../models/link_in_bio_appearance.dart';
import '../models/link_in_bio_destination.dart';
import '../models/profile_template_catalog.generated.dart';
import '../monitoring/postdee_sentry_monitoring.dart';
import 'browser_http_client.dart' show BrowserHttpClient;
import 'browser_http_client_factory.dart';
import 'upload_source.dart';

export 'upload_source.dart';

part 'api_client/api_common.dart';
part 'api_client/api_uploads.dart';
part 'api_client/api_multipart_parts.dart';
part 'api_client/api_upload_deadline.dart';
part 'api_client/api_posts.dart';
part 'api_client/api_captions.dart';
part 'api_client/api_store_link.dart';
part 'api_client/api_social.dart';
part 'api_client/api_billing.dart';
part 'api_client/api_free_welcome.dart';
part 'api_client/api_plan_sales.dart';
part 'api_client/api_post_stats.dart';
part 'api_client/api_support_chat.dart';
part 'api_client/api_reminders.dart';

typedef AuthTokenProvider = Future<String?> Function();

/// Returns the current App Check token, or null when there is none.
typedef AppCheckTokenProvider = Future<String?> Function();

/// The header the PostDee API reads the App Check token from. Only requests
/// to the PostDee API carry it, never signed storage upload URLs.
const appCheckTokenHeader = 'X-Firebase-AppCheck';

/// The longest a request waits for an App Check token before it goes out
/// without one; the server decides whether to accept it.
const appCheckTokenWait = Duration(seconds: 3);

typedef ApiServerErrorReporter = Future<void> Function({
  required String operation,
  required int statusCode,
});

// Owns only this request, so timing out never closes a shared HTTP client.
class _ApiRequestScope {
  Object? _cancellationError;
  HttpClientRequest? _request;
  // Each body subscription ends on its own (onDone, or cancelOnError) and
  // cancel() stops it early, so no dispose step owns it.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _bodySubscription;
  Completer<String>? _bodyResult;
  // ignore: cancel_subscriptions
  StreamSubscription<List<int>>? _binaryBodySubscription;
  Completer<Uint8List>? _binaryBodyResult;

  void checkActive() {
    final error = _cancellationError;
    if (error != null) throw error;
  }

  Future<HttpClientRequest> open(Future<HttpClientRequest> pending) async {
    final request = await pending;
    // A late connection may be aborted before close() has an error listener.
    unawaited(
        request.done.then<void>((_) {}, onError: (Object _, StackTrace __) {}));
    _request = request;
    final error = _cancellationError;
    if (error != null) request.abort(error);
    checkActive();
    return request;
  }

  Future<String> readBody(HttpClientResponse response) async {
    final error = _cancellationError;
    if (error != null) {
      // abort() has no effect after response headers have been received.
      try {
        await response.listen((_) {}).cancel();
      } catch (_) {
        // Preserve the original deadline error if transport cleanup also fails.
      }
      throw error;
    }
    final result = Completer<String>();
    final buffer = StringBuffer();
    _bodyResult = result;
    _bodySubscription = response.transform(utf8.decoder).listen(
      buffer.write,
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
      onDone: () {
        if (!result.isCompleted) result.complete(buffer.toString());
      },
      cancelOnError: true,
    );
    try {
      return await result.future;
    } finally {
      _bodyResult = null;
      _bodySubscription = null;
    }
  }

  Future<Uint8List> readBytes(HttpClientResponse response,
      {required int maxBytes}) async {
    final error = _cancellationError;
    if (error != null) {
      try {
        await response.listen((_) {}).cancel();
      } catch (_) {
        // Preserve the deadline error when transport cleanup fails.
      }
      throw error;
    }
    final result = Completer<Uint8List>();
    final buffer = BytesBuilder(copy: false);
    var length = 0;
    _binaryBodyResult = result;
    _binaryBodySubscription = response.listen((chunk) {
      if (result.isCompleted) return;
      length += chunk.length;
      if (length > maxBytes) {
        cancel(const ApiException('Profile image exceeds the allowed size'));
        return;
      }
      buffer.add(chunk);
    }, onError: (Object error, StackTrace stack) {
      if (!result.isCompleted) result.completeError(error, stack);
    }, onDone: () {
      if (!result.isCompleted) result.complete(buffer.takeBytes());
    }, cancelOnError: true);
    try {
      return await result.future;
    } finally {
      _binaryBodyResult = null;
      _binaryBodySubscription = null;
    }
  }

  void cancel(Object error) {
    _cancellationError ??= error;
    _request?.abort(error);
    final subscription = _bodySubscription;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    final result = _bodyResult;
    if (result != null && !result.isCompleted) result.completeError(error);
    final binarySubscription = _binaryBodySubscription;
    if (binarySubscription != null) {
      unawaited(binarySubscription.cancel().catchError((Object _) {}));
    }
    final binaryResult = _binaryBodyResult;
    if (binaryResult != null && !binaryResult.isCompleted) {
      binaryResult.completeError(error);
    }
  }
}

class PostDeeApiAuthHeaders {
  PostDeeApiAuthHeaders({
    AuthTokenProvider? authTokenProvider,
    PostDeeAuthSessionStore? sessionStore,
    this.sessionBinding,
    this.mockUserId = AppConfig.mockUserId,
    this.mockSubscriptionPlan = AppConfig.mockSubscriptionPlan,
    this.enableFirebaseAuth = AppConfig.enableFirebaseAuth,
    this.allowLocalMockAuth = AppConfig.allowLocalMockAuth,
    this.appCheckTokenProvider,
    this.appCheckTokenTimeout = appCheckTokenWait,
  }) : authTokenProvider = authTokenProvider ?? sessionBinding?.currentIdToken ??
            (sessionStore ?? PostDeeAuthSessionStore.instance).currentIdToken,
       _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance;

  final AuthTokenProvider authTokenProvider;

  /// Null uses the app's App Check token once App Check is switched on.
  final AppCheckTokenProvider? appCheckTokenProvider;
  final Duration appCheckTokenTimeout;
  final AuthSessionBinding? sessionBinding;
  final String mockUserId;
  final String mockSubscriptionPlan;
  final bool enableFirebaseAuth;
  final bool allowLocalMockAuth;
  final PostDeeAuthSessionStore _sessionStore;

  Future<Map<String, String>> load() async {
    sessionBinding?.ensureCurrent();
    // Started first so it overlaps the ID token lookup; it never throws.
    final appCheckToken = _loadAppCheckToken();
    final headers = <String, String>{
      'Accept': 'application/json',
    };

    // Dev-only subscription plan override. Sent alongside whichever auth method
    // is used so it also applies when signed in with a real token. The API
    // expects an uppercase plan code (e.g. PRO, STARTER). Empty in production.
    if (mockSubscriptionPlan.isNotEmpty) {
      headers['x-postdee-subscription-plan'] =
          mockSubscriptionPlan.trim().toUpperCase();
    }

    final token = (await authTokenProvider())?.trim();
    sessionBinding?.ensureCurrent();

    final appCheck = await appCheckToken;
    sessionBinding?.ensureCurrent();
    if (appCheck != null) headers[appCheckTokenHeader] = appCheck;

    if (token != null && token.isNotEmpty) {
      if (!enableFirebaseAuth && allowLocalMockAuth && token == 'local-mock-id-token') {
        final owner = mockUserId.trim();
        final binding = sessionBinding;
        final sessionOwner = binding != null ? binding.userId?.trim() : _sessionStore.session.stableUserId;
        if (owner.isEmpty || sessionOwner != owner) {
          throw const ApiException('ระบบบัญชีทดสอบยังไม่พร้อม', code: 'LOCAL_MOCK_IDENTITY_UNAVAILABLE');
        }
        headers['x-postdee-user-id'] = owner;
      }
      headers['Authorization'] = 'Bearer $token';
      return headers;
    }

    if (mockUserId.isNotEmpty) {
      headers['x-postdee-user-id'] = mockUserId;
    }

    return headers;
  }

  // The SDK caches the token, so this is normally instant. A slow, failed or
  // empty answer sends the request without the header instead of holding it.
  Future<String?> _loadAppCheckToken() async {
    final provider = appCheckTokenProvider ??
        (PostDeeAppCheck.isActive ? PostDeeAppCheck.currentToken : null);
    if (provider == null) return null;
    try {
      final token =
          await Future<String?>.sync(provider).timeout(appCheckTokenTimeout);
      final trimmed = token?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }
}

class PostDeeApiClient with ReminderApiCalls {
  PostDeeApiClient({
    HttpClient? httpClient,
    String baseUrl = AppConfig.apiBaseUrl,
    AuthTokenProvider? authTokenProvider,
    PostDeeApiAuthHeaders? authHeaders,
    AuthSessionBinding? sessionBinding,
    Future<void> Function(Duration)? multipartCompletionPollDelay,
    ApiServerErrorReporter? reportServerError,
    this.requestTimeout = const Duration(seconds: 20),
    this.aiRequestTimeout = const Duration(seconds: 120),
    this.uploadRequestTimeout = const Duration(seconds: 180),
    this.uploadIdleTimeout = defaultUploadIdleTimeout,
    this.coldStartReadRetryDelay = defaultColdStartReadRetryDelay,
    bool releaseMode = AppConfig.isReleaseBuild,
    bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  })  : assert(requestTimeout > Duration.zero),
        assert(aiRequestTimeout > Duration.zero),
        assert(uploadRequestTimeout > Duration.zero),
        assert(uploadIdleTimeout > Duration.zero),
        _customHttpClient = httpClient,
        _baseUri = Uri.parse(baseUrl),
        _refusesCleartextApi = releaseMode &&
            enableFirebaseAuth &&
            Uri.parse(baseUrl).scheme != 'https',
        _reportServerError = reportServerError ?? reportPostDeeApiServerError,
        _sessionBinding = sessionBinding,
        _authHeaders = authHeaders ??
            PostDeeApiAuthHeaders(
              authTokenProvider: authTokenProvider,
              sessionBinding: sessionBinding,
            ),
        _multipartCompletionPollDelay = multipartCompletionPollDelay ??
            ((duration) => Future<void>.delayed(duration));

  final HttpClient? _customHttpClient;
  final Duration requestTimeout;
  final Duration aiRequestTimeout;

  /// How long an upload waits for the storage answer after its last byte
  /// (longer when the body itself took longer to hand over). A browser, which
  /// cannot report body progress, gives each part this per part in flight.
  final Duration uploadRequestTimeout;

  /// An upload request that hands over no body bytes for this long is closed
  /// as stalled; one that keeps moving is never cut off for taking long.
  final Duration uploadIdleTimeout;

  /// The pause before a read-only `GET` tries once more after it timed out
  /// or could not connect, as happens while a just-deployed or sleeping
  /// server wakes up; null never tries again. Only plain reads of the PostDee
  /// API do this: never a request that changes something, an upload, an AI
  /// operation, a billing or store call, or one with its own deadline or
  /// cancel signal. An answer from the server (any status) is never retried
  /// by this rule. The wait is at most two [requestTimeout]s plus this pause
  /// (about 42 s by default) instead of one, and a changed sign-in between
  /// the tries stops it with [AuthSessionChangedException].
  final Duration? coldStartReadRetryDelay;

  // Instances without an injected client share one HttpClient (and so one
  // pool of warm connections) per requestTimeout, which stays its connect
  // timeout. Connections carry no identity: every request sets its own
  // Authorization and App Check headers. Nothing may ever close a shared
  // client; each request is aborted on its own by its _ApiRequestScope.
  static final Map<Duration, ({HttpOverrides? overrides, HttpClient client})>
      _sharedHttpClients = {};

  HttpClient get _httpClient =>
      _customHttpClient ?? _sharedHttpClient(requestTimeout);

  static HttpClient _sharedHttpClient(Duration connectionTimeout) {
    // A client made under other HttpOverrides (a test's fake network) is
    // never reused; the app itself always runs without overrides.
    final overrides = HttpOverrides.current;
    final shared = _sharedHttpClients[connectionTimeout];
    if (shared != null && identical(shared.overrides, overrides)) {
      return shared.client;
    }
    final client = _createHttpClientSafe(connectionTimeout);
    _sharedHttpClients[connectionTimeout] =
        (overrides: overrides, client: client);
    return client;
  }

  /// Forgets the shared clients so the next request creates a new one. It
  /// never closes them: requests that another test started keep running and
  /// their idle connections close on Dart's own idle timeout.
  @visibleForTesting
  static void resetSharedHttpClientsForTesting() => _sharedHttpClients.clear();

  static HttpClient _createHttpClientSafe(Duration connectionTimeout) {
    try {
      // dart:io cannot open connections in a browser; send through fetch.
      final client = kIsWeb ? createBrowserHttpClient() : HttpClient();
      return client..connectionTimeout = connectionTimeout;
    } catch (_) {
      throw const ApiException(
          'Network requests are not supported on this platform without a custom client.');
    }
  }

  final Uri _baseUri;
  final bool _refusesCleartextApi;
  final ApiServerErrorReporter _reportServerError;
  final PostDeeApiAuthHeaders _authHeaders;
  final AuthSessionBinding? _sessionBinding;
  final Future<void> Function(Duration) _multipartCompletionPollDelay;

  // Release Firebase builds send ID tokens on every call, so a cleartext base
  // URL (such as the localhost default) must fail before any request is made.
  void _ensureSecureApiTransport() {
    if (_refusesCleartextApi) {
      throw const ApiException(
        'API base URL must use HTTPS in release builds.',
        code: 'INSECURE_API_BASE_URL',
      );
    }
  }

  Future<LinkInBioProfileResult?> loadLinkInBioProfile() async {
    final response = await _getJson('/link-in-bio');
    if (response['status'] != 'ok' || !response.containsKey('profile')) {
      throw const ApiException('Link in Bio response is missing profile data');
    }
    if (response['profile'] == null) return null;
    return _readLinkInBioProfile(response);
  }

  /// [madeFrom] names the page this one was made from, with a null time when
  /// there was none: the server then refuses with
  /// `LINK_IN_BIO_CHANGED_ELSEWHERE` once another device changed it.
  Future<LinkInBioProfileResult> publishLinkInBioProfile({
    required String storeName,
    required String slug,
    required List<LinkInBioLinkResult> links,
    LinkInBioAppearance? appearance,
    ({DateTime? updatedAt})? madeFrom,
  }) async {
    Map<String, Object?>? appearanceJson;
    try {
      appearanceJson = appearance?.toJson();
    } on FormatException {
      throw const ApiException('Link in Bio contains invalid appearance');
    }
    if (appearance?.featuredLinkId != null &&
        !links.any((link) => link.id == appearance!.featuredLinkId)) {
      throw const ApiException(
          'Link in Bio references an unknown featured link');
    }
    final response = await _postJson('/link-in-bio/publish', {
      'storeName': storeName,
      'slug': slug,
      'links': links.map((link) => link.toJson()).toList(growable: false),
      if (appearanceJson != null) 'appearance': appearanceJson,
      if (madeFrom != null)
        'expectedUpdatedAt': madeFrom.updatedAt?.toUtc().toIso8601String(),
    });
    final profile = _readLinkInBioProfile(response);
    if (!profile.isPublished) {
      throw const ApiException(
          'Link in Bio response did not confirm publication');
    }
    return profile;
  }

  Future<LinkInBioProfileResult> unpublishLinkInBioProfile() async {
    final profile =
        _readLinkInBioProfile(await _deleteJson('/link-in-bio/publish'));
    if (profile.isPublished) {
      throw const ApiException(
          'Link in Bio response did not confirm unpublishing');
    }
    return profile;
  }

  LinkInBioProfileResult _readLinkInBioProfile(Map<String, Object?> response) {
    final profile = response['profile'];
    if (response['status'] != 'ok' || profile is! Map<String, Object?>) {
      throw const ApiException('Link in Bio response is missing profile data');
    }
    return LinkInBioProfileResult.fromJson(profile, apiBaseUri: _baseUri);
  }

  Future<void> protectLinkInBioDraftImages({required String draftId, required Set<String> keys, required String mode}) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(draftId) || keys.length > 3 ||
        keys.any((key) => !isSafeLinkInBioImageKey(key)) || !const {'add', 'replace'}.contains(mode)) {
      throw const ApiException('Invalid profile draft image references');
    }
    final response = await _requestJson('PUT', '/link-in-bio/draft-images', body: {
      'draftId': draftId, 'keys': keys.toList()..sort(), 'mode': mode,
    });
    if (response['status'] != 'ok') {
      throw const ApiException('Profile draft image protection was not confirmed');
    }
  }

  Future<String> uploadLinkInBioImage(
      {required String slot, required Uint8List bytes, String? draftId}) async {
    if (!const {'logo', 'cover', 'background'}.contains(slot) ||
        !_isProfilePng(bytes) || (draftId != null && !RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(draftId))) {
      throw const ApiException(
          'Profile images must be PNG files up to 512 KiB and 1280 pixels');
    }
    final response = await _postJson('/link-in-bio/images',
        {'slot': slot, 'imageBase64': base64Encode(bytes), if (draftId != null) 'draftId': draftId});
    final image = response['image'];
    final key = image is Map<String, Object?> ? image['key'] : null;
    if (response['status'] != 'ok' ||
        key is! String ||
        !isSafeLinkInBioImageKey(key)) {
      throw const ApiException(
          'Profile image upload did not return a valid storage key');
    }
    return key;
  }

  Future<Uint8List> loadLinkInBioImage(String key) {
    if (!isSafeLinkInBioImageKey(key)) {
      return Future<Uint8List>.error(
          const ApiException('Invalid profile image storage key'));
    }
    return _withRequestDeadline(requestTimeout, (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final uri = _baseUri
          .resolve('/link-in-bio/image')
          .replace(queryParameters: {'key': key});
      final request = await scope.open(_httpClient.openUrl('GET', uri));
      _sessionBinding?.ensureCurrent();
      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.headers.set(postDeePlatformsHeader, postDeeListedPlatforms);
      request.headers.set(HttpHeaders.acceptHeader, 'image/png');
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final response = await request.close();
      final bytes = await scope.readBytes(response, maxBytes: 512 * 1024);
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
                : 'Profile image request failed',
            statusCode: response.statusCode,
            code: json['code'] is String ? json['code'] as String : null);
      }
      if (response.headers.contentType?.mimeType != 'image/png' ||
          !_isProfilePng(bytes)) {
        throw const ApiException('Profile image response is not a valid PNG');
      }
      return bytes;
    });
  }

  static bool _isProfilePng(Uint8List bytes) {
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length < 33 || bytes.length > 512 * 1024) return false;
    for (var index = 0; index < signature.length; index++) {
      if (bytes[index] != signature[index]) return false;
    }
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(8) != 13 ||
        String.fromCharCodes(bytes.sublist(12, 16)) != 'IHDR') {
      return false;
    }
    final width = data.getUint32(16);
    final height = data.getUint32(20);
    return width > 0 && width <= 1280 && height > 0 && height <= 1280;
  }

  Future<T> _withRequestDeadline<T>(
    Duration timeout,
    Future<T> Function(_ApiRequestScope) operation, {
    Future<void>? cancelSignal,
  }) async {
    final scope = _ApiRequestScope();
    try {
      _sessionBinding?.ensureCurrent();
      var pending = operation(scope).timeout(timeout, onTimeout: () {
        scope.cancel(_requestTimeoutError);
        throw _requestTimeoutError;
      });
      if (cancelSignal != null) {
        // Cancel closes the connection like the deadline does; a request that
        // has not opened yet is never sent. A signal after the answer is a no-op.
        pending = Future.any([
          pending,
          cancelSignal.then<T>((_) {
            const error = ApiRequestCancelledException();
            scope.cancel(error);
            throw error;
          }),
        ]);
      }
      final result = await pending;
      _sessionBinding?.ensureCurrent();
      return result;
    } catch (error) {
      scope.cancel(error);
      rethrow;
    }
  }

  Future<ApiHealthResult> checkHealth() async {
    final response = await _getJson('/health');

    return ApiHealthResult.fromJson(response);
  }

  Future<List<ServiceIncidentResult>> loadServiceStatus() async {
    final response = await _getJson('/support/status');
    final incidents = response['incidents'];

    if (incidents is! List<Object?>) {
      throw const ApiException('Service status response is missing incidents');
    }

    return incidents
        .map(ServiceIncidentResult.tryParse)
        .whereType<ServiceIncidentResult>()
        .toList(growable: false);
  }

  Future<SupportChatResult> loadSupportChat({String? after}) async {
    final query =
        after == null ? '' : '?after=${Uri.encodeQueryComponent(after)}';
    final response = await _getJson('/support/chat$query');
    final messages = response['messages'];
    if (messages is! List<Object?>) {
      throw const ApiException('Support chat response is missing messages');
    }
    final thread = response['thread'];
    final cursor = response['cursor'];
    final bot = response['bot'];
    final access = response['access'];
    final email = access is Map<String, Object?> ? access['supportEmail'] : null;
    return SupportChatResult(
      threadStatus: thread is Map<String, Object?> && thread['status'] is String
          ? thread['status'] as String
          : null,
      botAvailable: bot is Map<String, Object?> && bot['available'] == true,
      botEnabled: !(thread is Map<String, Object?> && thread['botEnabled'] == false),
      teamRequested: thread is Map<String, Object?> && thread['teamRequested'] == true,
      teamTyping: thread is Map<String, Object?> && thread['teamTyping'] == true,
      canSend: !(access is Map<String, Object?> && access['canSend'] == false),
      supportEmail: email is String && email.contains('@') && email.length <= 254
          ? email
          : supportChatFallbackEmail,
      messages: messages
          .map(SupportMessageResult.tryParse)
          .whereType<SupportMessageResult>()
          .toList(growable: false),
      cursor: cursor is String ? cursor : after,
    );
  }

  /// Asks the team to look at the chat; they answer in the same chat and Dot
  /// keeps helping meanwhile.
  Future<void> requestSupportTeam() async {
    final response = await _postJson('/support/chat/handoff', const {});
    if (response['status'] != 'ok') {
      throw const ApiException('Support chat handoff was not confirmed');
    }
  }

  /// Sends one support message. Reuse the same [id] to retry after a failure;
  /// the server returns the stored message instead of a duplicate.
  Future<SupportMessageResult> sendSupportMessage({
    required String id,
    required String body,
  }) async {
    final response =
        await _postJson('/support/chat/messages', {'id': id, 'body': body});
    final message = SupportMessageResult.tryParse(response['message']);
    if (message == null) {
      throw const ApiException('Support chat response is missing the message');
    }
    return message;
  }

  /// Asks the server whether a purchase may start. Name [plan] (a
  /// [PlanSalesProduct] value) for every new sale; a paused or full one then
  /// throws [PlanSalesClosedException] before the store takes any payment.
  Future<void> prepareSubscriptionPurchase({String? plan}) async {
    final response = await _postPurchaseReadiness(plan);
    if (response['status'] != 'ok' || response['purchaseReady'] != true ||
        response['preparationProtocol'] is! int || response['preparationProtocol'] != 1) {
      throw const ApiException('Purchase preparation is not supported by this API.', code: 'PURCHASE_READINESS_UNSUPPORTED');
    }
  }

  Future<void> prepareBusinessSubscriptionPurchase() async {
    final response =
        await _postPurchaseReadiness(PlanSalesProduct.business);
    if (response['status'] != 'ok' || response['purchaseReady'] != true ||
        response['preparationProtocol'] is! int ||
        response['preparationProtocol'] != 1 || response['plan'] != 'BUSINESS') {
      throw const ApiException('Business purchase preparation is not supported by this API.',
          code: 'PURCHASE_READINESS_UNSUPPORTED');
    }
  }

  Future<void> checkPublishingReadiness() async {
    final response = await _getJson('/publishing/readiness');

    if (response['acceptingPosts'] != true) {
      throw const ApiException(
        'Social publishing is temporarily unavailable. Please try again later.',
        statusCode: HttpStatus.serviceUnavailable,
        code: socialPublishingUnavailableCode,
      );
    }

    final platformSettingsVersion = response['platformSettingsVersion'];
    if (platformSettingsVersion is! int || platformSettingsVersion < 1) {
      throw const ApiException(
        platformSettingsUnsupportedMessage,
        code: platformSettingsUnsupportedCode,
      );
    }
  }

  Future<UploadResult> createUpload(CreateUploadRequest request) async {
    final response = await _postJson('/uploads', request.toJson());
    final upload = response['upload'];

    if (upload is! Map<String, Object?>) {
      throw const ApiException('Upload response is missing upload data');
    }

    return UploadResult.fromJson(upload);
  }

  /// Adds the post's small still to new posts; see [PostThumbnailKeyResolver].
  static PostThumbnailKeyResolver? postThumbnailKeyResolver;

  /// The longest a new post waits for its still before it is sent without.
  static const postThumbnailWait = Duration(seconds: 5);

  Future<CreatePostRequest> _withPostThumbnail(
      CreatePostRequest request) async {
    final resolver = postThumbnailKeyResolver;
    if (request.thumbnailS3Key != null || resolver == null) return request;
    try {
      // Widened first: a resolver's Future<String> would refuse a null
      // timeout answer at run time.
      final pending = resolver(request).then<String?>((key) => key);
      final key = (await pending.timeout(postThumbnailWait,
              onTimeout: () => null))
          ?.trim();
      return key == null || key.isEmpty ? request : request.withThumbnail(key);
    } catch (_) {
      return request;
    }
  }

  Future<QueuedPostResult> createPost(CreatePostRequest request) async {
    final sent = await _withPostThumbnail(request);
    Map<String, Object?> response;
    try {
      response = await _postJson('/posts', sent.toJson());
    } on ApiException catch (error) {
      // The server checks the thumbnail before it accepts anything, so the
      // same post is sent again without it: a still never stops a post.
      if (sent.thumbnailS3Key == null || error.code != postThumbnailInvalidCode) {
        rethrow;
      }
      response = await _postJson('/posts', sent.withThumbnail(null).toJson());
    }
    final post = response['post'];

    if (post is! Map<String, Object?>) {
      throw const ApiException('Post response is missing post data');
    }

    return QueuedPostResult.fromJson(
      post,
      idempotentReplay: response['idempotentReplay'] == true,
    );
  }

  /// Asks whether [requested], all created now, would stay within each
  /// platform's daily limit per connected account. Read-only: nothing is
  /// queued or charged. Lists longer than [maxPlatformDailyLimitCheckPosts]
  /// are checked in chunks, and every chunk must pass.
  ///
  /// Returns true when every post was checked and fits, and false when this
  /// server cannot check (an older API without the route, or a request it
  /// does not read): the check is advisory, and each post is still checked
  /// when it is created. Throws the server's [ApiException], for example
  /// `409 PLATFORM_DAILY_LIMIT_REACHED`, and network errors as they come.
  Future<bool> checkPlatformDailyLimits(
      List<PlatformDailyLimitCheckPost> requested) async {
    // Reminder kinds have no daily limit: only automatic platforms are
    // checked.
    final posts = requested
        .map((post) => post.automaticOnly)
        .whereType<PlatformDailyLimitCheckPost>()
        .toList();
    if (posts.isEmpty) return true;
    for (var start = 0;
        start < posts.length;
        start += maxPlatformDailyLimitCheckPosts) {
      final chunk = posts.sublist(
          start,
          (start + maxPlatformDailyLimitCheckPosts).clamp(0, posts.length));
      final Map<String, Object?> response;
      try {
        response = await _postJson('/posts/daily-limit-check', {
          'posts': [for (final post in chunk) post.toJson()],
        });
      } on ApiException catch (error) {
        if (error.statusCode == HttpStatus.notFound ||
            error.statusCode == HttpStatus.methodNotAllowed ||
            error.code == 'INVALID_DAILY_LIMIT_CHECK') {
          return false;
        }
        rethrow;
      }
      if (response['status'] != 'ok') return false;
    }
    return true;
  }

  /// Looks up an already accepted immutable submission. This endpoint never
  /// creates or requeues a post, even when its previous response was lost.
  Future<QueuedPostResult?> recoverPostSubmission(CreatePostRequest request) async {
    const safeMessage =
        'ตรวจสอบผลการส่งเดิมไม่สำเร็จ เก็บร่างเดิมไว้แล้ว กรุณาลองใหม่ภายหลัง';
    try {
      final response = await _postJson('/posts/submissions/recover', request.toJson());
      final post = response['post'];
      if (response['status'] != 'ok' || response['recovered'] != true ||
          response['idempotentReplay'] != true || post is! Map<String, Object?>) {
        throw const ApiException(safeMessage,
            code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
      }
      final result = QueuedPostResult.fromJson(post, idempotentReplay: true);
      if (result.id.trim().isEmpty || result.videoS3Key != request.videoS3Key ||
          result.platforms.isEmpty ||
          result.platforms.length != request.platforms.length ||
          result.platforms.toSet().length != result.platforms.length ||
          !result.platforms.toSet().containsAll(request.platforms)) {
        throw const ApiException(safeMessage,
            code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
      }
      return result;
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      if (error.statusCode == HttpStatus.notFound &&
          error.code == 'POST_SUBMISSION_NOT_FOUND') {
        return null;
      }
      if (error.code == 'IDEMPOTENCY_KEY_REUSED') {
        throw ApiException('ข้อมูลโพสต์เปลี่ยนจากการส่งครั้งเดิม '
            'กรุณาตรวจสอบผลเดิมก่อนเริ่มการส่งใหม่',
            statusCode: error.statusCode, code: 'IDEMPOTENCY_KEY_REUSED');
      }
      throw ApiException(safeMessage, statusCode: error.statusCode,
          code: error.code == apiRequestTimeoutCode ? apiRequestTimeoutCode :
              'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
    } catch (_) {
      _sessionBinding?.ensureCurrent();
      throw const ApiException(safeMessage,
          code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
    }
  }

  Future<void> publishPostNow(String postId) async {
    final response = await _postJson(
      '/posts/${Uri.encodeComponent(postId)}/publish-now',
      const <String, Object?>{},
    );

    if (response['status'] != 'ok') {
      throw const ApiException('Publish-now response is missing ok status');
    }
  }

  Future<ScheduledPostResult> reschedulePost(
      String postId, DateTime scheduledAt) async {
    final response = await _patchJson('/posts/$postId', {
      'scheduledAt': scheduledAt.toUtc().toIso8601String(),
    });
    final post = response['post'];

    if (post is! Map<String, Object?>) {
      throw const ApiException('Reschedule response is missing post data');
    }

    return ScheduledPostResult.fromJson(post);
  }

  Future<void> cancelPost(String postId) async {
    await _deleteJson('/posts/$postId');
  }

  Future<PostSummaryResult> updatePostCaption(
    String postId, {
    required String caption,
    Map<String, String?>? platformCaptions,
    String? youtubeTitle,
    DateTime? expectedUpdatedAt,
    // `firstComment` / `note` of a reminder post ([ReminderPostTexts.changesFrom]).
    Map<String, String?> reminderTextChanges = const {},
  }) async {
    try {
      final response = await _patchJson(
          '/posts/${Uri.encodeComponent(postId)}/caption', {
        'caption': caption,
        if (platformCaptions != null) 'platformCaptions': platformCaptions,
        if (youtubeTitle != null) 'youtubeTitle': youtubeTitle,
        ...reminderTextChanges,
        if (expectedUpdatedAt != null)
          'expectedUpdatedAt': expectedUpdatedAt.toUtc().toIso8601String(),
      });
      final post = response['post'];
      if (response['status'] != 'ok' ||
          post is! Map<String, Object?> ||
          post['id'] != postId) {
        throw const ApiException('บันทึกแคปชั่นไม่สำเร็จ กรุณาลองใหม่',
            code: 'POST_CAPTION_RESPONSE_INVALID');
      }
      return PostSummaryResult.fromJson(post);
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      if (error.statusCode == HttpStatus.notFound &&
          error.code != 'POST_NOT_FOUND') {
        throw const ApiException('ตอนนี้ยังแก้แคปชั่นไม่ได้ กรุณาลองใหม่ภายหลัง',
            statusCode: 404, code: 'POST_CAPTION_EDIT_UNAVAILABLE');
      }
      rethrow;
    }
  }

  /// Checks deletion prerequisites and reports whether Firebase identity
  /// deletion already completed during an earlier request.
  Future<bool> checkAccountDeletionReady() async {
    final response = await _getJson('/account/deletion-readiness');

    return response['identityAlreadyDeleted'] == true;
  }

  /// Permanently deletes the signed-in user's account and all of their data.
  /// Backed by `DELETE /account`. Used by the profile account-deletion flow.
  /// It waits up to [accountDeletionRequestTimeout] for the server's cleanup;
  /// past that it throws an [ApiException] with [apiRequestTimeoutCode]
  /// (status 408) while the server may still be finishing.
  Future<void> deleteAccount() async {
    await _requestJson('DELETE', '/account',
        ownTimeout: accountDeletionRequestTimeout);
  }

  /// Reads whether the signed-in member has confirmed the age requirement.
  /// Backed by `GET /account/age-confirmation`; an older server answers 404.
  Future<AgeConfirmationStatusResult> loadAgeConfirmation() async {
    final response = await _getJson('/account/age-confirmation');

    return AgeConfirmationStatusResult.fromJson(response);
  }

  /// Records the member's age self-declaration. Backed by
  /// `POST /account/age-confirmation`; the first confirmation wins.
  Future<AgeConfirmationStatusResult> confirmAge() async {
    final response =
        await _postJson('/account/age-confirmation', {'confirmed': true});

    return AgeConfirmationStatusResult.fromJson(response);
  }

  /// Registers this device's FCM token so the backend can target it with push
  /// notifications. Backed by `POST /devices`.
  Future<void> registerDeviceToken(String token,
      {String? platform, required String language, List<String>? capabilities}) async {
    await _postJson('/devices', {
      'token': token,
      if (platform != null) 'platform': platform,
      'language': language,
      if (capabilities != null) 'capabilities': capabilities,
    });
  }

  /// Removes only this caller's binding; an old account cannot remove a token
  /// that has already been rebound to another account on a shared device.
  Future<void> unregisterDeviceToken(String token) async {
    await _requestJson('DELETE', '/devices', body: {'token': token});
  }

  Future<List<SocialConnectionResult>> listSocialConnections() async {
    final response = await _getJson('/social-connections');
    return _readRefreshedSocialConnections(response);
  }

  /// [connectionId] picks one of the member's TikTok accounts; null reads the
  /// primary account, exactly like older API versions.
  Future<TikTokPublishingOptionsResult> loadTikTokPublishingOptions(
      {String? connectionId}) async {
    final query = connectionId == null
        ? ''
        : '?connectionId=${Uri.encodeQueryComponent(connectionId)}';
    try {
      return TikTokPublishingOptionsResult.fromJson(
        await _getJson('/social-connections/TIKTOK/publishing-options$query'),
      );
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      throw ApiException(
        _tikTokPublishingOptionsMessage,
        statusCode: error.statusCode,
        code: error.code ?? 'TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE',
      );
    } catch (_) {
      throw const ApiException(
        _tikTokPublishingOptionsMessage,
        code: 'TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE',
      );
    }
  }

  Future<List<SocialPublishingConnectionReadiness>>
      loadSocialPublishingReadiness() async {
    try {
      final response = await _getJson('/social-connections/publishing-readiness');
      final connections = response['connections'];
      if (response['status'] != 'ok' || connections is! List ||
          connections.length > _socialPlatformCodes.length) {
        throw const ApiException(_socialPublishingReadinessMessage,
            code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
      }
      final results = <SocialPublishingConnectionReadiness>[];
      final platforms = <String>{};
      for (final connection in connections) {
        if (connection is! Map<String, Object?>) {
          throw const ApiException(_socialPublishingReadinessMessage,
              code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
        }
        final parsed = SocialPublishingConnectionReadiness.fromJson(connection);
        if (!platforms.add(parsed.platform)) {
          throw const ApiException(_socialPublishingReadinessMessage,
              code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
        }
        results.add(parsed);
      }
      return SocialPublishingReadinessList(results,
          accountSets:
              SocialPublishingReadinessList._readSets(response['accountSets']));
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      throw ApiException(_socialPublishingReadinessMessage,
          statusCode: error.statusCode,
          code: error.code == apiRequestTimeoutCode ? apiRequestTimeoutCode :
              'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
    } catch (_) {
      _sessionBinding?.ensureCurrent();
      throw const ApiException(_socialPublishingReadinessMessage,
          code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
    }
  }

  /// [setNumber] names the account set the new account joins; null keeps the
  /// original request, so the server uses set 1.
  Future<SocialConnectLinkResult> createSocialConnectionLink(
    String platform, {
    String? returnTarget,
    int? setNumber,
  }) async {
    final response = await _postJson('/social-connections/$platform/connect', {
      if (returnTarget != null) 'returnTarget': returnTarget,
      if (setNumber != null) 'setNumber': setNumber,
    });

    return SocialConnectLinkResult.fromJson(response);
  }

  /// Like [createSocialConnectionLink] for Instagram, but the seller signs in
  /// through Facebook: for an Instagram account linked to a Facebook Page
  /// they manage. Only where [SocialConnectionResult.facebookLoginAvailable].
  Future<SocialConnectLinkResult> createInstagramConnectionLinkThroughFacebook({
    String? returnTarget,
    int? setNumber,
  }) async {
    final response =
        await _postJson('/social-connections/INSTAGRAM_REELS/connect', {
      'instagramLogin': 'facebook',
      if (returnTarget != null) 'returnTarget': returnTarget,
      if (setNumber != null) 'setNumber': setNumber,
    });

    return SocialConnectLinkResult.fromJson(response);
  }

  /// Without [connectionId] the primary set's account is disconnected, as
  /// before; with it, only that account (in any set).
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    final query = connectionId == null
        ? ''
        : '?connectionId=${Uri.encodeQueryComponent(connectionId)}';
    await _deleteJson('/social-connections/$platform$query');
  }

  /// Makes [setNumbers] the active account sets, in that order. The other
  /// sets rank after them and are locked when over the plan.
  Future<List<SocialConnectionResult>> setActiveSocialAccountSets(
      List<int> setNumbers) async {
    final response = await _putJson('/social-connections/account-sets/active',
        {'setNumbers': setNumbers});
    return _readRefreshedSocialConnections(response);
  }

  /// Renames account set [setNumber]; a null or blank [name] restores the
  /// default label.
  Future<List<SocialConnectionResult>> renameSocialAccountSet(
      int setNumber, String? name) async {
    final trimmed = name?.trim() ?? '';
    final response = await _patchJson(
        '/social-connections/account-sets/$setNumber',
        {'name': trimmed.isEmpty ? null : trimmed});
    return _readRefreshedSocialConnections(response);
  }

  /// Moves a social account that another PostDee member holds to this
  /// account, after refresh answered `transferAvailable` for this nonce and the
  /// user confirmed.
  Future<SocialConnectionsRefreshResult> transferSocialConnection({
    required String nonce,
  }) async {
    final response = await _postJson('/social-connections/transfer', {
      'nonce': nonce,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  Future<List<SocialConnectionResult>> refreshSocialConnections() async {
    final response = await _postJson('/social-connections/refresh', {});
    return _readRefreshedSocialConnections(response);
  }

  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt({
    required String nonce,
  }) async {
    final response = await _postJson('/social-connections/refresh', {
      'nonce': nonce,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  /// Finishes a Facebook connect attempt that answered
  /// `SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED` with the Page the member picked.
  /// Answers like a successful attempt refresh; a Page the attempt did not
  /// offer fails with `SOCIAL_FACEBOOK_PAGE_INVALID`.
  Future<SocialConnectionsRefreshResult> chooseSocialFacebookPage({
    required String nonce,
    required String pageId,
  }) async {
    final response = await _postJson('/social-connections/FACEBOOK/page', {
      'nonce': nonce,
      'pageId': pageId,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  List<SocialConnectionResult> _readRefreshedSocialConnections(
    Map<String, Object?> response,
  ) {
    final connections = response['connections'];

    if (connections is! List<dynamic>) {
      throw const ApiException(
          'Social connections response is missing connections');
    }

    final accountSets = SocialConnectionList._readSets(response['accountSets']);
    return SocialConnectionList(
      connections.map((connection) =>
          SocialConnectionResult.fromJson(connection as Map<String, Object?>)),
      multiAccountEnabled: response['multiAccountEnabled'] == true,
      accountSetLimit:
          readSocialAccountSetCount(response['accountSetLimit']) ?? 1,
      accountSetMax: readSocialAccountSetCount(response['accountSetMax']),
      accountSets: accountSets,
      cleanupWarnings:
          SocialAccountSetCleanupWarning._readAll(response['cleanupWarnings']),
      accountSetIncluded:
          readSocialAccountSetCount(response['accountSetIncluded']),
      accountSetBought: readExtraAccountSetCount(response['accountSetBought']),
      extraSetsPurchasable: response['extraSetsPurchasable'] == true,
      reminderChannelsEnabled: response['reminderChannelsEnabled'] == true,
    );
  }

  /// Home's next-post card: only the owner's waiting future posts, earliest
  /// first. An older server ignores `upcoming` and returns the full scheduled
  /// list, so callers must still filter by status and time. No `limit` on
  /// purpose: an older server would apply it to the newest-created posts.
  Future<List<ScheduledPostResult>> listUpcomingScheduledPosts() async {
    final response = await _getJson('/posts?scheduled=true&upcoming=true');
    final posts = response['posts'];

    if (posts is! List<dynamic>) {
      throw const ApiException(
          'Scheduled posts response is missing posts data');
    }

    return posts
        .map((post) =>
            ScheduledPostResult.fromJson(post as Map<String, Object?>))
        .toList();
  }

  /// Reads one authenticated owner's post without downloading their history.
  /// A generic route 404 (for example before the API is deployed) is not absence.
  Future<PostSummaryResult?> getPostById(String postId,
      {bool includeMedia = false}) async {
    if (postId.trim().isEmpty) throw const ApiException('Post id is required');
    Map<String, Object?> response;
    try {
      response = await _getJson('/posts/${Uri.encodeComponent(postId)}'
          '${includeMedia ? '?includeMedia=true' : ''}');
    } on ApiException catch (error) {
      if (error.statusCode == 404 && error.code == 'POST_NOT_FOUND') return null;
      rethrow;
    }
    final post = response['post'];
    if (response['status'] != 'ok' ||
        post is! Map<String, Object?> ||
        post['id'] != postId) {
      throw const ApiException('Post response does not match the requested post');
    }
    return PostSummaryResult.fromJson(post);
  }

  /// Lists all of the authenticated owner's activity without preview limits.
  static const calendarPostPageSize = 100;
  static const calendarPostMaxPages = 20;

  /// Reads one Calendar page from `GET /posts?pageSize=...`. An older API that
  /// ignores paging returns the full history without `nextCursor`.
  Future<CalendarPostPage> listCalendarPostsPage({
    String? cursor,
    DateTime? activeSince,
  }) async {
    final query = Uri(queryParameters: {
      'pageSize': '$calendarPostPageSize',
      if (activeSince != null)
        'activeSince': activeSince.toUtc().toIso8601String(),
      if (cursor != null) 'cursor': cursor,
    }).query;
    final response = await _getJson('/posts?$query');
    final posts = response['posts'];
    final nextCursor = response['nextCursor'];

    if (posts is! List<dynamic>) {
      throw const ApiException('Calendar posts response is missing posts data');
    }
    if (nextCursor != null && (nextCursor is! String || nextCursor.isEmpty)) {
      throw const ApiException('Calendar posts response has an invalid cursor');
    }

    return CalendarPostPage(
      posts: posts
          .map((post) =>
              CalendarPostResult.fromJson(post as Map<String, Object?>))
          .toList(),
      nextCursor: nextCursor as String?,
    );
  }

  /// Loads Calendar activity one bounded page at a time, newest created first,
  /// until the last page or [maxPages]. With [activeSince] the API returns only
  /// posts created, scheduled or published at or after it, which covers posts
  /// rescheduled far beyond their creation date.
  Future<List<CalendarPostResult>> listCalendarPosts({
    DateTime? activeSince,
    int maxPages = calendarPostMaxPages,
  }) async {
    final posts = <CalendarPostResult>[];
    final seenIds = <String>{};
    String? cursor;
    for (var page = 0; page < maxPages; page += 1) {
      final result =
          await listCalendarPostsPage(cursor: cursor, activeSince: activeSince);
      for (final post in result.posts) {
        if (seenIds.add(post.id)) posts.add(post);
      }
      cursor = result.nextCursor;
      if (cursor == null) break;
    }
    return posts;
  }

  /// Lists the user's posts (any state), newest first, with up to 50 previews.
  /// Used by the Home dashboard's latest-post list.
  /// The newest [limit] posts (0 for all). With [waitingReminders] the answer
  /// also names the reminder posts that wait for the member.
  Future<List<PostSummaryResult>> listRecentPosts(
      {int limit = 3, bool waitingReminders = false}) async {
    final previewLimit = limit.clamp(1, 50);
    final response = await _getJson(limit > 0
        ? '/posts?includeMedia=true&limit=$previewLimit'
            '${waitingReminders ? '&waitingReminders=true' : ''}'
        : '/posts');
    final posts = response['posts'];

    if (posts is! List<dynamic>) {
      throw const ApiException('Posts response is missing posts data');
    }

    final parsed = posts
        .map((post) => PostSummaryResult.fromJson(post as Map<String, Object?>))
        .toList()
      ..sort((left, right) => right.createdAt.compareTo(left.createdAt));
    final newest = limit > 0 && parsed.length > previewLimit
        ? parsed.sublist(0, previewLimit)
        : parsed;
    if (!waitingReminders) return newest;

    final waiting = response['waitingReminderPosts'];
    return RecentPostList(newest,
        waitingReminderPosts: waiting is List
            ? [
                for (final post in waiting)
                  if (post is Map<String, Object?>)
                    PostSummaryResult.fromJson(post),
              ]
            : null);
  }

  Future<CaptionResult> generateCaption(List<String> keywords) async {
    final response = await _postJson(
      '/captions/generate',
      GenerateCaptionRequest(keywords: keywords).toJson(),
    );

    return CaptionResult.fromJson(response);
  }

  Future<CaptionQuotaResult> fetchAiCaptionQuota() async {
    final response = await _getJson('/captions/quota');
    return CaptionQuotaResult.fromJson(response);
  }

  Future<RealClipCaptionResult> generateCaptionFromClip(
    GenerateRealClipCaptionRequest request,
  ) async {
    final response = await _requestJson(
      'POST',
      '/captions/generate-from-clip',
      body: {
        ...request.toJson(),
        'appLanguage': request.appLanguage ??
            PostDeeLanguageController.instance.locale?.languageCode ?? 'en',
      },
      // The caption time limit counts from the tap, so the caller passes only
      // what is left. Closing the request at that point lets the server refund.
      timeout: request.clientTimeout,
      cancelSignal: request.cancelSignal,
    );

    return RealClipCaptionResult.fromJson(response);
  }

  /// Asks the server to stop the generation named [clientRequestId]. Unlike a
  /// closed connection, a cancel the server confirms keeps the price of the
  /// generation's mode. [requestSent] is false when the paid request never
  /// left the phone; the server then charges [expectedCredits] for
  /// [captionTier] only if that is the mode's real price.
  Future<CaptionGenerationCancelResult> cancelCaptionGeneration(
    String clientRequestId, {
    required bool requestSent,
    required String captionTier,
    required int expectedCredits,
  }) async {
    final response = await _requestJson(
      'POST',
      '/captions/generate-from-clip/cancel',
      body: {
        'clientRequestId': clientRequestId,
        'requestSent': requestSent,
        'captionTier': captionTier,
        'expectedCredits': expectedCredits,
        'pricingModel': captionPricingPerGeneration,
      },
      timeout: captionCancelRequestTimeout,
    );
    return CaptionGenerationCancelResult.fromJson(response);
  }

  Future<List<TextTemplateResult>> listTemplates() async {
    final response = await _getJson('/templates');
    final templates = response['templates'];

    if (templates is! List<dynamic>) {
      throw const ApiException('Templates response is missing templates data');
    }

    return templates
        .map((template) =>
            TextTemplateResult.fromJson(template as Map<String, Object?>))
        .toList();
  }

  Future<TextTemplateResult> createTemplate({
    required String title,
    required String body,
  }) async {
    final response = await _postJson(
      '/templates',
      CreateTemplateRequest(title: title, body: body).toJson(),
    );
    final template = response['template'];

    if (template is! Map<String, Object?>) {
      throw const ApiException('Template response is missing template data');
    }

    return TextTemplateResult.fromJson(template);
  }

  Future<void> deleteTemplate(String templateId) async {
    await _deleteJson('/templates/${Uri.encodeComponent(templateId)}');
  }

  /// The member's saved channel presets, oldest first (API 2026-11-14+).
  /// An older API answers 404, which callers treat as "not available".
  Future<ChannelPresetListResult> listChannelPresets() async {
    final response = await _getJson('/channel-presets');
    final presets = response['presets'];
    if (presets is! List<dynamic>) {
      throw const ApiException(
          'Channel presets response is missing presets data');
    }
    final limit = response['limit'];
    return ChannelPresetListResult(
      presets: List.unmodifiable(
          presets.map(ChannelPresetResult.tryParse).whereType<ChannelPresetResult>()),
      // Same as channelPresetDefaultLimit: 3 on every plan since 2026-11-15.
      limit: limit is int && limit > 0 ? limit : 3,
    );
  }

  Future<ChannelPresetResult> createChannelPreset({
    required String name,
    required List<ChannelPresetChannel> channels,
  }) async {
    final response = await _postJson('/channel-presets', {
      'name': name,
      'channels': [for (final channel in channels) channel.toJson()],
    });
    return _readChannelPreset(response);
  }

  Future<ChannelPresetResult> updateChannelPreset(
    String presetId, {
    required String name,
    required List<ChannelPresetChannel> channels,
  }) async {
    final response = await _putJson(
        '/channel-presets/${Uri.encodeComponent(presetId)}', {
      'name': name,
      'channels': [for (final channel in channels) channel.toJson()],
    });
    return _readChannelPreset(response);
  }

  Future<void> deleteChannelPreset(String presetId) async {
    await _deleteJson('/channel-presets/${Uri.encodeComponent(presetId)}');
  }

  /// The account copy of the AI caption writing style, one slot per account
  /// set and caption language (API 2026-11-22+). An older API answers 404,
  /// which the style store treats as "keep it on this phone".
  Future<CaptionStyleMemoryResult> loadCaptionStyleMemory() async =>
      _readCaptionStyleMemory(await _getJson('/caption-style-memory'));

  Future<CaptionStyleMemoryResult> saveCaptionStyleSlot(
      CaptionStyleSlot slot, CaptionWritingStyle style) async {
    final response = await _putJson(
        '/caption-style-memory/slots/${slot.accountSet}/'
        '${Uri.encodeComponent(slot.captionLanguage)}',
        style.toStoredJson());
    return _readCaptionStyleMemory(response);
  }

  Future<CaptionStyleMemoryResult> saveCaptionStyleSettings(
      {required bool rememberEdits}) async {
    final response = await _putJson(
        '/caption-style-memory/settings', {'rememberEdits': rememberEdits});
    return _readCaptionStyleMemory(response);
  }

  /// Uploads this phone's older copy once. The server keeps it only when the
  /// account has no copy yet, and answers with whatever the account holds.
  Future<CaptionStyleMemoryResult> importCaptionStyleMemory(
      CaptionStyleSlot slot, CaptionWritingStyleProfile profile) async {
    final response = await _postJson('/caption-style-memory/import', {
      'rememberEdits': profile.rememberEdits,
      'slot': {
        'accountSet': slot.accountSet,
        'captionLanguage': slot.captionLanguage,
        ...profile.style.toStoredJson(),
      },
    });
    return _readCaptionStyleMemory(response);
  }

  CaptionStyleMemoryResult _readCaptionStyleMemory(
      Map<String, Object?> response) {
    final memory = CaptionStyleMemoryResult.tryParse(response['memory']);
    if (memory == null) {
      throw const ApiException(
          'Caption style response is missing memory data');
    }
    return memory;
  }

  ChannelPresetResult _readChannelPreset(Map<String, Object?> response) {
    final preset = ChannelPresetResult.tryParse(response['preset']);
    if (preset == null) {
      throw const ApiException(
          'Channel preset response is missing preset data');
    }
    return preset;
  }

  /// Post stats (paid plans); see api_client/api_post_stats.dart.
  /// [accountSet] null reads every account set together.
  Future<PostStatsSummaryResult> loadPostStatsSummary(
          [PostStatsRange range = PostStatsRange.sevenDays,
          int? accountSet]) async =>
      PostStatsSummaryResult.fromJson(await _getJson(
          '/post-stats/summary?${_postStatsQuery(range, accountSet)}'));

  Future<PostStatsPostsResult> loadPostStatsPosts(
          [PostStatsRange range = PostStatsRange.sevenDays,
          int? accountSet]) async =>
      PostStatsPostsResult.fromJson(await _getJson(
          '/post-stats/posts?${_postStatsQuery(range, accountSet)}'));

  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    final response = await _getJson('/billing/subscription');
    final subscription = response['subscription'];

    if (subscription is! Map<String, Object?>) {
      throw const ApiException(
          'Subscription response is missing subscription data');
    }

    return SubscriptionStatusResult.fromJson(subscription);
  }

  Future<AddonCatalogResult> loadAddonCatalog() async =>
      AddonCatalogResult.fromJson(await _getJson('/billing/addons'));

  /// The member's extra account sets: what counts, what is paid for, the
  /// quantities on sale and the store subscription PostDee last read.
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      ExtraAccountSetsStatus.fromJson(
          await _getJson('/billing/extra-account-sets'));

  /// Asks the server to read the member's extra account sets from the store
  /// again (after a purchase), then answers like [loadExtraAccountSets].
  Future<ExtraAccountSetsStatus> refreshExtraAccountSets() async =>
      ExtraAccountSetsStatus.fromJson(
          await _postJson('/billing/extra-account-sets/refresh', const {}));

  Future<AddonConfirmationResult> confirmAddonPurchase(
    String productId, String transactionId, {String transactionIdKind = 'STORE'}
  ) async {
    if (transactionIdKind != 'STORE' && transactionIdKind != 'REVENUECAT') {
      throw const ApiException('Unsupported add-on transaction identifier namespace');
    }
    return AddonConfirmationResult.fromJson(await _postJson('/billing/addons/confirm',
      {'productId': productId, 'transactionId': transactionId, 'transactionIdKind': transactionIdKind}));
  }

  Future<String> resyncRevenueCatSubscription() async {
    return _resyncRevenueCatPlan(purchasedOnly: false);
  }

  Future<String> resyncRevenueCatPurchasedSubscription() async {
    return _resyncRevenueCatPlan(purchasedOnly: true);
  }

  Future<String> _resyncRevenueCatPlan({required bool purchasedOnly}) async {
    final response = await _postJson('/billing/revenuecat/resync', const {});
    final plan = purchasedOnly && response.containsKey('purchasedPlan')
        ? response['purchasedPlan']
        : !purchasedOnly && response.containsKey('effectivePlan')
            ? response['effectivePlan']
            : response['plan'];

    if (plan is! String || plan.trim().isEmpty) {
      throw const ApiException(
        'RevenueCat resync response is missing the subscription plan',
      );
    }

    return plan.trim().toUpperCase();
  }

  Future<StoreSubscriptionVerificationResult> verifyStoreSubscription(
    VerifyStorePurchaseRequest request,
  ) async {
    final response = await _postJson(
      '/billing/store/verify',
      request.toJson(),
    );

    return StoreSubscriptionVerificationResult.fromJson(response);
  }

  /// Sends [videoFile] to the storage target described by [upload].
  ///
  /// The phone app's entry point; it is [uploadVideoSource] reading the file
  /// through a [FileUploadSource], so both share one implementation.
  Future<void> uploadVideoFile(
    UploadResult upload,
    File videoFile, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) =>
      uploadVideoSource(upload, FileUploadSource(videoFile),
          isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry);

  /// Sends [source]'s bytes to the storage target described by [upload].
  /// A multipart upload reads [source] one part range at a time.
  ///
  /// [isCancelled] is read before each multipart part (and before a legacy
  /// single request starts), before a failed part is tried again, and every
  /// [uploadCancelPollInterval] while a request is on its way. When it returns
  /// true the request on its way is closed at once, no further part or retry
  /// starts, and the upload stops with [UploadCancelledException] (a multipart
  /// upload is aborted on the server first). Once every part is sent, the
  /// completion request runs to its end as before.
  ///
  /// [onProgress] counts the bytes written to the request as the file is
  /// read, so a slow connection shows real movement; a failed part's bytes
  /// are taken back before [onRetry] announces its next attempt. A source
  /// that yields a whole range at once (a browser Blob slice) still moves
  /// [onProgress] part by part, as each part's end is reported once stored.
  /// Neither callback can stop or fail the upload.
  Future<void> uploadVideoSource(
    UploadResult upload,
    UploadSource source, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) async {
    if (upload.uploadProtocol == _multipartUploadProtocol) {
      await _uploadMultipartVideoSource(upload, source,
          isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry);
      return;
    }

    if (isCancelled?.call() ?? false) throw const UploadCancelledException();
    final cancelWatch =
        isCancelled == null ? null : _UploadCancelWatch(isCancelled);
    try {
      await _uploadLegacyVideoSource(upload, source,
          onProgress: onProgress, cancelSignal: cancelWatch?.signal);
    } on ApiRequestCancelledException {
      throw const UploadCancelledException();
    } finally {
      cancelWatch?.stop();
    }
  }

  /// [source]'s bytes from [start] to [end]; each chunk's size goes to
  /// [sent] as the chunk is handed to the request.
  Stream<List<int>> _countedSourceStream(
    UploadSource source, {
    required int start,
    required int end,
    required void Function(int chunkBytes) sent,
  }) =>
      source.openRange(start, end).map((chunk) {
        sent(chunk.length);
        return chunk;
      });

  void _reportUploadProgress(
      UploadProgressCallback? onProgress, int sentBytes, int totalBytes) {
    if (onProgress == null) return;
    try {
      onProgress(sentBytes, totalBytes);
    } catch (_) {/* A progress display must never stop an upload. */}
  }

  Future<void> _uploadMultipartVideoSource(
    UploadResult upload,
    UploadSource source, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) async {
    // Also fired when one part fails, so the parts beside it stop at once.
    final cancelWatch = _UploadCancelWatch(isCancelled);
    try {
      final partSizeBytes = upload.partSizeBytes;
      final partCount = upload.partCount;
      final fileSizeBytes = await source.length();
      final sessionExpiresAt = upload.sessionExpiresAt?.toUtc();

      if (sessionExpiresAt != null &&
          !sessionExpiresAt.isAfter(
            DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
          )) {
        throw const ApiException(
          'Upload session has expired',
          statusCode: HttpStatus.conflict,
          code: 'UPLOAD_SESSION_EXPIRED',
        );
      }

      if (partSizeBytes == null ||
          partSizeBytes <= 0 ||
          partCount == null ||
          partCount <= 0 ||
          fileSizeBytes <= 0) {
        throw const ApiException('Multipart upload metadata is invalid');
      }

      final expectedPartCount =
          (fileSizeBytes + partSizeBytes - 1) ~/ partSizeBytes;
      if (expectedPartCount != partCount) {
        throw ApiException(
          'Multipart upload expected $partCount parts but the file requires '
          '$expectedPartCount',
        );
      }

      final progress = _MultipartProgress((sentBytes) =>
          _reportUploadProgress(onProgress, sentBytes, fileSizeBytes))
        ..start();
      // Several parts travel at once ([multipartPartConcurrency]). A cancel
      // or a failed part stops them all, and the catch below aborts the
      // server-side upload.
      final completedParts = await _sendMultipartParts(
        partCount: partCount,
        watch: cancelWatch,
        isCancelled: () => isCancelled?.call() ?? false,
        send: (partNumber) async {
          final start = (partNumber - 1) * partSizeBytes;
          final proposedEnd = start + partSizeBytes;
          final end =
              proposedEnd < fileSizeBytes ? proposedEnd : fileSizeBytes;
          final part = await _uploadMultipartPartWithRetry(
            upload: upload,
            source: source,
            partNumber: partNumber,
            start: start,
            end: end,
            onPartBytes: onProgress == null
                ? null
                : (partBytes) => progress.part(partNumber, partBytes),
            onRetry: onRetry,
            cancelWatch: cancelWatch,
          );
          // The part is stored, so its end always shows even when the bytes
          // were never counted on their way.
          if (onProgress != null) progress.stored(partNumber, end - start);
          return part;
        },
      );

      // Every part is sent: completion is not interrupted by a late cancel.
      cancelWatch.stop();
      await _completeMultipartUpload(upload, completedParts);
    } on _MultipartCompletionStillInProgress catch (pendingCompletion) {
      Error.throwWithStackTrace(
        pendingCompletion.originalError,
        pendingCompletion.originalStackTrace,
      );
    } catch (_) {
      await _abortMultipartUpload(upload.id);
      rethrow;
    } finally {
      cancelWatch.stop();
    }
  }

  Future<_CompletedMultipartPart> _uploadMultipartPartWithRetry({
    required UploadResult upload,
    required UploadSource source,
    required int partNumber,
    required int start,
    required int end,
    void Function(int partBytes)? onPartBytes,
    UploadRetryCallback? onRetry,
    _UploadCancelWatch? cancelWatch,
  }) async {
    for (var attempt = 0; attempt < _multipartPartMaxAttempts; attempt += 1) {
      if (attempt > 0) {
        // A cancel during the failed attempt starts no retry.
        if (cancelWatch?.check() ?? false) {
          throw const UploadCancelledException();
        }
        // The failed attempt's bytes are sent again, so they no longer count.
        onPartBytes?.call(0);
        if (onRetry != null) {
          try {
            onRetry(partNumber, attempt + 1, _multipartPartMaxAttempts);
          } catch (_) {/* A progress display must never stop an upload. */}
        }
      }
      try {
        final part = await _createMultipartPart(upload.id, partNumber,
            cancelSignal: cancelWatch?.signal);
        final expectedSizeBytes = end - start;

        if (part.partNumber != partNumber ||
            part.sizeBytes != expectedSizeBytes) {
          throw ApiException(
            'Multipart part $partNumber has unexpected metadata',
          );
        }

        final etag = await _putMultipartPart(
          part: part,
          source: source,
          start: start,
          end: end,
          onPartBytes: onPartBytes,
          cancelSignal: cancelWatch?.signal,
        );

        return _CompletedMultipartPart(
          partNumber: partNumber,
          etag: etag,
        );
      } catch (error) {
        // Closed by Cancel, or failed after Cancel: stop without a retry.
        if (error is ApiRequestCancelledException ||
            (cancelWatch?.check() ?? false)) {
          throw const UploadCancelledException();
        }
        final canRetry = _isRetryableMultipartFailure(error);
        final hasAttemptRemaining = attempt + 1 < _multipartPartMaxAttempts;
        if (!canRetry || !hasAttemptRemaining) {
          rethrow;
        }
      }
    }

    throw ApiException('Multipart part $partNumber could not be uploaded');
  }

  Future<_MultipartUploadPart> _createMultipartPart(
    String uploadId,
    int partNumber, {
    Future<void>? cancelSignal,
  }) async {
    final response = await _requestJson(
      'POST',
      '${_managedUploadPath(uploadId)}/parts/$partNumber',
      body: const <String, Object?>{},
      cancelSignal: cancelSignal,
    );
    final rawPart = response['part'];

    if (rawPart is! Map<String, Object?>) {
      throw const ApiException('Upload part response is missing part data');
    }

    final part = _MultipartUploadPart.fromJson(rawPart);
    final uploadUri = Uri.tryParse(part.uploadUrl);
    if (part.partNumber <= 0 ||
        part.sizeBytes <= 0 ||
        uploadUri == null ||
        !uploadUri.hasScheme ||
        part.uploadMethod.toUpperCase() != 'PUT') {
      throw const ApiException('Upload part response is invalid');
    }

    return part;
  }

  Future<String> _putMultipartPart({
    required _MultipartUploadPart part,
    required UploadSource source,
    required int start,
    required int end,
    void Function(int partBytes)? onPartBytes,
    Future<void>? cancelSignal,
  }) async {
    final expiresAt = part.uploadExpiresAt?.toUtc();
    if (expiresAt != null &&
        !expiresAt.isAfter(
          DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
        )) {
      throw const ApiException(
        'Upload part URL has expired',
        statusCode: HttpStatus.forbidden,
        code: _uploadUrlExpiredCode,
      );
    }

    // Parts in flight share the uplink; a browser body cannot be watched, so
    // there each part's answer window covers its share of the bytes.
    final answer = _uploadBodyIsBuffered
        ? uploadRequestTimeout * multipartPartConcurrency
        : uploadRequestTimeout;
    return _withUploadDeadline(answer, (scope, deadline) async {
      final request = await scope.open(_httpClient.openUrl(
        part.uploadMethod.toUpperCase(),
        Uri.parse(part.uploadUrl),
      ));
      for (final header in part.uploadHeaders.entries) {
        request.headers.set(header.key, header.value);
      }

      request
        ..contentLength = end - start
        ..bufferOutput = false;
      var partBytes = 0;
      await request.addStream(_countedSourceStream(source,
          start: start, end: end, sent: (chunkBytes) {
        deadline.moved();
        partBytes += chunkBytes;
        onPartBytes?.call(partBytes);
      }));
      deadline.bodySent();
      scope.checkActive();

      final response = await request.close();
      final etag = response.headers.value(HttpHeaders.etagHeader)?.trim();
      final responseBody = await scope.readBody(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final isExpired = _isExpiredUploadResponse(
          response.statusCode,
          responseBody,
        );
        throw ApiException(
          isExpired
              ? 'Upload part URL has expired'
              : (responseBody.isEmpty
                  ? 'Multipart part upload failed'
                  : responseBody),
          statusCode: response.statusCode,
          code: isExpired ? _uploadUrlExpiredCode : null,
        );
      }

      if (etag == null || etag.isEmpty) {
        throw const ApiException('Multipart part response is missing ETag');
      }

      return etag;
    }, cancelSignal: cancelSignal);
  }

  Future<void> _completeMultipartUpload(
    UploadResult upload,
    List<_CompletedMultipartPart> completedParts,
  ) async {
    try {
      final response = await _postJson(
        '${_managedUploadPath(upload.id)}/complete',
        {
          'parts': [
            for (final part in completedParts) part.toJson(),
          ],
        },
      );
      final completedUpload = _readMultipartUploadResponse(
        response,
        'Complete upload response is missing upload data',
      );

      if (completedUpload.id != upload.id) {
        throw const ApiException('Complete upload response has the wrong id');
      }
    } catch (error, stackTrace) {
      if (!_shouldResolveMultipartCompletion(error)) {
        rethrow;
      }

      final resolution = await _resolveMultipartCompletion(
        upload.id,
        completionAlreadyInProgress: _isMultipartCompletionInProgress(error),
      );
      if (resolution == _MultipartCompletionResolution.completed) {
        return;
      }
      if (resolution == _MultipartCompletionResolution.stillCompleting) {
        throw _MultipartCompletionStillInProgress(
          originalError: error,
          originalStackTrace: stackTrace,
        );
      }

      rethrow;
    }
  }

  Future<_MultipartCompletionResolution> _resolveMultipartCompletion(
    String uploadId, {
    required bool completionAlreadyInProgress,
  }) async {
    var lastResolution = completionAlreadyInProgress
        ? _MultipartCompletionResolution.stillCompleting
        : _MultipartCompletionResolution.notCompleted;

    for (var attempt = 0;
        attempt <= _multipartCompletionPollDelays.length;
        attempt += 1) {
      Map<String, Object?>? response;
      try {
        response = await _getJson(_managedUploadPath(uploadId));
      } catch (_) {
        if (lastResolution != _MultipartCompletionResolution.stillCompleting) {
          return _MultipartCompletionResolution.notCompleted;
        }
      }

      if (response != null) {
        final sessionStatus = response['sessionStatus'];
        if (sessionStatus == 'COMPLETED') {
          try {
            final completedUpload = _readMultipartUploadResponse(
              response,
              'Upload status response is missing upload data',
            );
            return completedUpload.id == uploadId
                ? _MultipartCompletionResolution.completed
                : lastResolution;
          } catch (_) {
            return lastResolution;
          }
        }
        if (sessionStatus != 'COMPLETING') {
          return lastResolution;
        }

        lastResolution = _MultipartCompletionResolution.stillCompleting;
      }

      if (attempt < _multipartCompletionPollDelays.length) {
        await _multipartCompletionPollDelay(
          _multipartCompletionPollDelays[attempt],
        );
      }
    }

    return lastResolution;
  }

  UploadResult _readMultipartUploadResponse(
    Map<String, Object?> response,
    String missingMessage,
  ) {
    final rawUpload = response['upload'];
    if (rawUpload is! Map<String, Object?>) {
      throw ApiException(missingMessage);
    }

    return UploadResult.fromJson(rawUpload);
  }

  Future<void> _abortMultipartUpload(String uploadId) async {
    try {
      await _deleteJson(_managedUploadPath(uploadId));
    } catch (_) {
      // Best effort only: preserve the upload error that triggered the abort.
    }
  }

  String _managedUploadPath(String uploadId) =>
      '/uploads/${Uri.encodeComponent(uploadId)}';

  bool _isRetryableMultipartFailure(Object error) {
    if (error is ApiException) {
      final statusCode = error.statusCode;
      return error.code == _uploadUrlExpiredCode ||
          statusCode == HttpStatus.requestTimeout ||
          statusCode == HttpStatus.tooManyRequests ||
          (statusCode != null && statusCode >= 500 && statusCode < 600);
    }

    return error is SocketException ||
        error is HttpException ||
        error is HandshakeException;
  }

  bool _isMultipartCompletionInProgress(Object error) =>
      error is ApiException &&
      error.statusCode == HttpStatus.conflict &&
      error.code == _uploadCompletionInProgressCode;

  bool _shouldResolveMultipartCompletion(Object error) =>
      _isRetryableMultipartFailure(error) ||
      _isMultipartCompletionInProgress(error);

  bool _isExpiredUploadResponse(int statusCode, String responseBody) {
    final normalizedBody = responseBody.toLowerCase();
    return (statusCode == HttpStatus.badRequest ||
            statusCode == HttpStatus.forbidden) &&
        (normalizedBody.contains('expiredrequest') ||
            normalizedBody.contains('requestexpired') ||
            normalizedBody.contains('request has expired') ||
            normalizedBody.contains('expiredtoken'));
  }

  Future<void> _uploadLegacyVideoSource(
    UploadResult upload,
    UploadSource source, {
    UploadProgressCallback? onProgress,
    Future<void>? cancelSignal,
  }) async {
    if (upload.uploadUrl == null) {
      return;
    }

    if (upload.uploadMethod != null && upload.uploadMethod != 'PUT') {
      throw ApiException('Unsupported upload method: ${upload.uploadMethod}');
    }

    final expiresAt = upload.uploadExpiresAt?.toUtc();
    if (expiresAt != null &&
        !expiresAt.isAfter(
          DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
        )) {
      throw const ApiException(
        'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง',
        statusCode: HttpStatus.forbidden,
        code: _uploadUrlExpiredCode,
      );
    }

    await _withUploadDeadline(uploadRequestTimeout, (scope, deadline) async {
      final request =
          await scope.open(_httpClient.putUrl(Uri.parse(upload.uploadUrl!)));

      for (final header in upload.uploadHeaders.entries) {
        request.headers.set(header.key, header.value);
      }

      final totalBytes = await source.length();
      request.contentLength = totalBytes;
      scope.checkActive();
      var sentBytes = 0;
      _reportUploadProgress(onProgress, 0, totalBytes);
      // A legacy signed URL takes the whole source in one request.
      await request.addStream(_countedSourceStream(source,
          start: 0, end: totalBytes, sent: (chunkBytes) {
        deadline.moved();
        sentBytes += chunkBytes;
        _reportUploadProgress(onProgress, sentBytes, totalBytes);
      }));
      deadline.bodySent();
      scope.checkActive();

      final response = await request.close();
      final responseBody = await scope.readBody(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final isExpired = _isExpiredUploadResponse(
          response.statusCode,
          responseBody,
        );

        throw ApiException(
          isExpired
              ? 'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง'
              : (responseBody.isEmpty ? 'Video upload failed' : responseBody),
          statusCode: response.statusCode,
          code: isExpired ? _uploadUrlExpiredCode : null,
        );
      }
    }, cancelSignal: cancelSignal);
  }

  Future<Map<String, Object?>> _postJson(
          String path, Map<String, Object?> body) =>
      _requestJson('POST', path, body: body);

  Future<Map<String, Object?>> _getJson(String path) =>
      _requestJson('GET', path);

  Future<Map<String, Object?>> _patchJson(
          String path, Map<String, Object?> body) =>
      _requestJson('PATCH', path, body: body);

  Future<Map<String, Object?>> _putJson(
          String path, Map<String, Object?> body) =>
      _requestJson('PUT', path, body: body);

  Future<Map<String, Object?>> _deleteJson(String path) =>
      _requestJson('DELETE', path);

  /// [timeout] can only shorten the usual deadline; [ownTimeout] replaces it
  /// for a request whose server work is known to take longer.
  Future<Map<String, Object?>> _requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    Duration? timeout,
    Duration? ownTimeout,
    Future<void>? cancelSignal,
  }) async {
    Future<Map<String, Object?>> once() => _requestJsonOnce(method, path,
        body: body,
        timeout: timeout,
        ownTimeout: ownTimeout,
        cancelSignal: cancelSignal);
    final retryDelay = coldStartReadRetryDelay;
    if (retryDelay == null ||
        timeout != null ||
        ownTimeout != null ||
        cancelSignal != null ||
        !_isColdStartRetryableRead(method, path)) {
      return once();
    }
    try {
      return await once();
    } catch (error) {
      if (!_isColdStartFailure(error)) rethrow;
      // A changed sign-in never sends the second try.
      _sessionBinding?.ensureCurrent();
      await Future<void>.delayed(retryDelay);
      _sessionBinding?.ensureCurrent();
      return once();
    }
  }

  // Plain reads only: uploads, AI work and billing or store calls never
  // repeat by themselves.
  static bool _isColdStartRetryableRead(String method, String path) {
    if (method != 'GET') return false;
    final resource = path.split('?').first.split('/').elementAtOrNull(1);
    return !const {
      'uploads',
      'billing',
      'subscriptions',
      'analytics',
    }.contains(resource);
  }

  // No answer came: the deadline passed or the connection failed. A status
  // from the server (4xx or 5xx) is an answer and is never retried here.
  static bool _isColdStartFailure(Object error) =>
      (error is ApiException && error.code == apiRequestTimeoutCode) ||
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException;

  Future<Map<String, Object?>> _requestJsonOnce(
    String method,
    String path, {
    Map<String, Object?>? body,
    Duration? timeout,
    Duration? ownTimeout,
    Future<void>? cancelSignal,
  }) {
    final isAiOperation = method == 'POST' &&
        const {
          '/captions/generate',
          '/captions/generate-from-clip',
        }.contains(path);
    final defaultTimeout = isAiOperation ? aiRequestTimeout : requestTimeout;
    final effectiveTimeout = ownTimeout != null && ownTimeout > Duration.zero
        ? ownTimeout
        : timeout != null && timeout > Duration.zero && timeout < defaultTimeout
            ? timeout
            : defaultTimeout;
    return _withRequestDeadline(effectiveTimeout, (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final request =
          await scope.open(_httpClient.openUrl(method, _baseUri.resolve(path)));
      _sessionBinding?.ensureCurrent();
      if (body != null) request.headers.contentType = ContentType.json;

      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.headers.set(postDeePlatformsHeader, postDeeListedPlatforms);
      if (path == '/link-in-bio' || path == '/link-in-bio/publish') {
        request.headers.set('X-PostDee-Profile-Catalog',
            profileTemplateCatalogVersion.toString());
      }
      if (body != null) request.write(jsonEncode(body));
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      return _readJsonResponse(request, scope,
          operation: _monitoringOperation(method, path));
    }, cancelSignal: cancelSignal);
  }

  Future<Map<String, Object?>> _readJsonResponse(
      HttpClientRequest request, _ApiRequestScope scope,
      {required String operation}) async {
    final response = await request.close();
    if (response.statusCode >= 500 && response.statusCode < 600) {
      unawaited(Future<void>.sync(() => _reportServerError(
          operation: operation, statusCode: response.statusCode))
          .catchError((Object _) {}));
    }
    final responseBody = await scope.readBody(response);
    Object? decoded;

    try {
      decoded =
          responseBody.isEmpty ? <String, Object?>{} : jsonDecode(responseBody);
    } on FormatException {
      throw ApiException(
        response.statusCode < 200 || response.statusCode >= 300
            ? 'Request failed'
            : 'Unexpected API response',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, Object?>) {
      throw ApiException('Unexpected API response',
          statusCode: response.statusCode);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (decoded['code'] == 'PLATFORM_CAPTION_INVALID') {
        final message = switch (decoded['reason']) {
          'YOUTUBE_DESCRIPTION_TOO_LONG' =>
            'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์',
          'YOUTUBE_DESCRIPTION_INVALID_CHARACTERS' =>
            'คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์',
          'INSTAGRAM_CAPTION_TOO_LONG' =>
            'แคปชั่น Instagram ต้องไม่เกิน 2,200 ตัวอักษร',
          'FACEBOOK_CAPTION_TOO_LONG' =>
            'แคปชั่น Facebook ต้องไม่เกิน 63,206 ตัวอักษร',
          'THREADS_CAPTION_TOO_LONG' =>
            'แคปชั่น Threads ต้องไม่เกิน 500 ตัวอักษร',
          _ => 'ตรวจสอบแคปชั่นให้ตรงกับข้อจำกัดของช่องทางก่อนโพสต์',
        };
        throw ApiException(message, statusCode: response.statusCode,
            code: 'PLATFORM_CAPTION_INVALID');
      }
      throw ApiException(
        decoded['message'] as String? ?? 'Request failed',
        statusCode: response.statusCode,
        code: decoded['code'] as String?,
        postId:
            decoded['postId'] is String ? decoded['postId'] as String : null,
        transferAvailable: decoded['transferAvailable'] == true,
        facebookPages: decoded['code'] == socialFacebookPageChoiceRequiredCode
            ? SocialFacebookPageOption.listFromJson(decoded['pages'])
            : const [],
        retryAfterSeconds: decoded['code'] == socialConnectionPendingCode
            ? _readRetryAfterSeconds(decoded['retryAfterSeconds'])
            : null,
        platformDailyLimit: decoded['code'] == platformDailyLimitReachedCode
            ? PlatformDailyLimitDetails.fromJson(decoded)
            : null,
        alreadyLinkedPlace: decoded['code'] == 'SOCIAL_ACCOUNT_ALREADY_LINKED'
            ? SocialAccountLinkedPlace.fromJson(decoded)
            : null,
        freeWelcomeStatus: FreeWelcomeStatus.read(decoded['freeWelcomeStatus']),
        maxScheduleAheadDays: decoded['code'] == 'SCHEDULE_LIMIT_EXCEEDED'
            ? readMaxScheduleAheadDays(decoded['maxScheduleAheadDays'])
            : null,
      );
    }

    return decoded;
  }

  // Never report the path itself: it may contain owner IDs or query values.
  String _monitoringOperation(String method, String path) {
    final resource = path.split('?').first.split('/').elementAtOrNull(1);
    if (method == 'POST' && resource == 'posts') return 'publish';
    return switch (resource) {
      'posts' || 'scheduled-posts' => 'calendar',
      'uploads' => 'publish',
      'captions' => 'caption',
      'subscriptions' || 'billing' => 'billing',
      'link-in-bio' || 'profile' => 'profile',
      'social' => 'social',
      _ => 'api',
    };
  }
}
