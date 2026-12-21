import '../../core/network/postdee_api_client.dart';
import 'web_composer_channel_sets.dart';

/// Everything the website's create-post page asks the PostDee API for.
///
/// The page talks to this small surface instead of [PostDeeApiClient], so
/// widget tests can answer with a fake and the shell can pass the loaders it
/// already has (the same ones Home and Calendar use).
abstract interface class WebComposerGateway {
  Future<List<SocialConnectionResult>> loadConnections();

  Future<SubscriptionStatusResult> loadSubscription();

  Future<CaptionQuotaResult> loadCaptionQuota();

  /// [connectionId] names the TikTok account of a non-primary account set;
  /// null reads the primary account.
  Future<TikTokPublishingOptionsResult> loadTikTokOptions(
      {String? connectionId});

  /// Creates an upload for [request] and sends [source] to it, one byte range
  /// at a time. Throws [UploadCancelledException] once [isCancelled] says so.
  Future<UploadResult> uploadVideo({
    required CreateUploadRequest request,
    required UploadSource source,
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  });

  Future<QueuedPostResult> createPost(CreatePostRequest request);

  Future<RealClipCaptionResult> generateCaption(
      GenerateRealClipCaptionRequest request);
}

/// The real gateway: [PostDeeApiClient], with any loader the caller already
/// holds used in its place. It also reads the account's saved channel sets.
class ApiWebComposerGateway
    implements WebComposerGateway, WebComposerChannelPresetSource {
  ApiWebComposerGateway({
    PostDeeApiClient? client,
    Future<List<SocialConnectionResult>> Function()? loadConnections,
    Future<SubscriptionStatusResult> Function()? loadSubscription,
    Future<UploadResult> Function(CreateUploadRequest request)? createUpload,
    Future<QueuedPostResult> Function(CreatePostRequest request)? createPost,
  })  : _client = client ?? PostDeeApiClient(),
        _loadConnections = loadConnections,
        _loadSubscription = loadSubscription,
        _createUpload = createUpload,
        _createPost = createPost;

  final PostDeeApiClient _client;
  final Future<List<SocialConnectionResult>> Function()? _loadConnections;
  final Future<SubscriptionStatusResult> Function()? _loadSubscription;
  final Future<UploadResult> Function(CreateUploadRequest request)?
      _createUpload;
  final Future<QueuedPostResult> Function(CreatePostRequest request)?
      _createPost;

  @override
  Future<List<SocialConnectionResult>> loadConnections() =>
      (_loadConnections ?? _client.listSocialConnections)();

  @override
  Future<SubscriptionStatusResult> loadSubscription() =>
      (_loadSubscription ?? _client.loadCurrentSubscription)();

  @override
  Future<CaptionQuotaResult> loadCaptionQuota() =>
      _client.fetchAiCaptionQuota();

  @override
  Future<TikTokPublishingOptionsResult> loadTikTokOptions(
          {String? connectionId}) =>
      _client.loadTikTokPublishingOptions(connectionId: connectionId);

  @override
  Future<UploadResult> uploadVideo({
    required CreateUploadRequest request,
    required UploadSource source,
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) =>
      createAndUploadSourceWithRetry(
        request: request,
        source: source,
        createUpload: _createUpload ?? _client.createUpload,
        uploadSource: (upload, source) => _client.uploadVideoSource(
            upload, source,
            isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry),
      );

  @override
  Future<QueuedPostResult> createPost(CreatePostRequest request) =>
      (_createPost ?? _client.createPost)(request);

  @override
  Future<RealClipCaptionResult> generateCaption(
          GenerateRealClipCaptionRequest request) =>
      _client.generateCaptionFromClip(request);

  @override
  Future<ChannelPresetListResult> loadChannelPresets() =>
      _client.listChannelPresets();
}
