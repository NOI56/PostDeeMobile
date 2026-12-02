/// A clip file name that is only a number, such as "1000001709.mp4". The
/// Android photo picker hands out media ids as names, so the seller never
/// chose or saw it; showing it adds noise, not information.
final _numberOnlyClipName = RegExp(
  r'^\d+\.(mp4|mov|m4v|3gp|3gpp|webm|mkv|avi)$',
  caseSensitive: false,
);

/// Whether [name] tells the seller something about the clip and is worth
/// showing next to it.
bool isMeaningfulClipName(String? name) {
  final trimmed = name?.trim() ?? '';
  return trimmed.isNotEmpty && !_numberOnlyClipName.hasMatch(trimmed);
}
