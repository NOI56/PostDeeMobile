/// The latest AI caption answer of a single post, kept with its draft
/// (2026-12-10). AI may answer with up to three captions and applies none
/// until the seller picks one, so without this a phone that closed the app
/// in the background lost captions that were already paid for. Restoring
/// the draft offers them again ("ดูผล AI ที่สร้างไว้") without another
/// charge.
///
/// Optional in the draft manifest (`aiCaptionResult`), so the manifest
/// version stays: drafts saved before it read as having none, and builds
/// before it ignore the key.
class PublishDraftAiCaptionResult {
  const PublishDraftAiCaptionResult({
    required this.choices,
    required this.creditsUsed,
    required this.inputFit,
    this.platformCaptions = const {},
    this.seoKeywords = const [],
    this.youtubeTitle,
  });

  /// The shared captions to choose from, in the order AI gave them.
  final List<String> choices;

  /// Each channel's caption of a per-channel answer, by platform API value.
  final Map<String, String> platformCaptions;
  final List<String> seoKeywords;

  /// The separate YouTube title AI wrote, when it wrote a usable one.
  final String? youtubeTitle;

  /// Credits the answer used, as its preview says.
  final int creditsUsed;

  /// What the answer was made for: the clip's size and the caption inputs
  /// (AI guidance, output language, per-channel mode and its channels). The
  /// restored answer is offered only while the post still matches it.
  final String inputFit;

  static const _maxItems = 20;

  Map<String, Object?> toJson() => {
        'choices': choices,
        if (platformCaptions.isNotEmpty)
          'platformCaptions': {
            for (final key in platformCaptions.keys.toList()..sort())
              key: platformCaptions[key],
          },
        if (seoKeywords.isNotEmpty) 'seoKeywords': seoKeywords,
        if (youtubeTitle != null) 'youtubeTitle': youtubeTitle,
        'creditsUsed': creditsUsed,
        'inputFit': inputFit,
      };

  /// The answer in [json], or null when it is absent or damaged, so a bad
  /// value never hides the draft itself.
  static PublishDraftAiCaptionResult? fromJson(Object? json) {
    if (json is! Map) return null;
    final choices = _strings(json['choices']);
    final captionsJson = json['platformCaptions'] ?? const <String, Object?>{};
    final keywords = _strings(json['seoKeywords'] ?? const <Object?>[]);
    final title = json['youtubeTitle'];
    final credits = json['creditsUsed'];
    final fit = json['inputFit'];
    if (choices == null ||
        keywords == null ||
        captionsJson is! Map ||
        captionsJson.length > _maxItems ||
        (title != null && title is! String) ||
        credits is! int ||
        credits < 0 ||
        fit is! String ||
        fit.isEmpty) {
      return null;
    }
    final captions = <String, String>{};
    for (final entry in captionsJson.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! String) return null;
      captions[key] = value;
    }
    if (choices.isEmpty && captions.isEmpty) return null;
    return PublishDraftAiCaptionResult(
      choices: List.unmodifiable(choices),
      platformCaptions: Map.unmodifiable(captions),
      seoKeywords: List.unmodifiable(keywords),
      youtubeTitle: title as String?,
      creditsUsed: credits,
      inputFit: fit,
    );
  }

  static List<String>? _strings(Object? value) {
    if (value is! List ||
        value.length > _maxItems ||
        value.any((item) => item is! String)) {
      return null;
    }
    return value.cast<String>();
  }
}
