import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, per signed-in account on this device, whether the parts of a
/// split clip set start with "EP 1", "EP 2"... (owner decision 2026-12-11).
///
/// EP is on until the seller deletes it from every part of a set; then the
/// next set's parts start with their opening line only. Typing EP back into
/// every part turns it on again. This is its own small memory, not the
/// caption style examples: those only show the AI how the seller writes,
/// while EP is put in by the app and must reliably stay out once removed.
abstract interface class CaptionEpisodeMemoryStore {
  /// True when the parts should start with EP; true when nothing is saved.
  Future<bool> load(String ownerUserId);

  Future<void> remember(String ownerUserId, bool addEpisodes);
}

class SharedPreferencesCaptionEpisodeMemoryStore
    implements CaptionEpisodeMemoryStore {
  const SharedPreferencesCaptionEpisodeMemoryStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.caption_episodes.v1.${Uri.encodeComponent(owner)}';

  Future<SharedPreferences> _preferences() =>
      (_loadPreferences ?? SharedPreferences.getInstance)();

  @override
  Future<bool> load(String ownerUserId) async {
    if (ownerUserId.isEmpty) return true;
    final value = (await _preferences()).get(_key(ownerUserId));
    return value is bool ? value : true;
  }

  @override
  Future<void> remember(String ownerUserId, bool addEpisodes) async {
    if (ownerUserId.isEmpty) return;
    await (await _preferences()).setBool(_key(ownerUserId), addEpisodes);
  }

  /// Called only after account DELETE succeeds, with the owner captured
  /// before the request.
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) return;
    await (await _preferences()).remove(_key(capturedOwnerUserId));
  }
}

/// Test-only replacement for the default store. Release builds ignore it.
CaptionEpisodeMemoryStore? debugCaptionEpisodeMemoryStoreOverride;

CaptionEpisodeMemoryStore resolveCaptionEpisodeMemoryStore() {
  CaptionEpisodeMemoryStore? override;
  assert(() {
    override = debugCaptionEpisodeMemoryStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesCaptionEpisodeMemoryStore();
}

/// "EP 2", "ep.2", "EP2" at the start of a text; not a word such as "EPIC".
final _episodeStart = RegExp(r'^\s*ep\s*\.?\s*\d', caseSensitive: false);

bool startsWithClipPartEpisode(String text) => _episodeStart.hasMatch(text);

/// What the seller's part texts teach, when a set reaches review: false
/// when EP is gone from every part, true when every part starts with EP,
/// and null (nothing to learn) for anything else or fewer than two parts.
bool? learnedClipPartEpisodes(Iterable<String> partTexts) {
  final texts = partTexts.where((text) => text.trim().isNotEmpty).toList();
  if (texts.length < 2) return null;
  final withEpisode = texts.where(startsWithClipPartEpisode).length;
  if (withEpisode == 0) return false;
  if (withEpisode == texts.length) return true;
  return null;
}
