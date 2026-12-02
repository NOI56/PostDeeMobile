/// Whether [url] may be a Store link button's destination: an http(s) web
/// address, one `mailto:` address, or one `tel:` number.
///
/// One rule for every side of the app: the editor's validator, the defaults
/// that pick a button's icon, and the API client reading a saved profile back.
/// It matches the server's `readLinkInBioUrl`
/// (`apps/api/src/modules/linkInBio/linkInBioDestinations.ts`), so a button
/// the server stored can always be read back (audit run-4, finding ส3).
bool isSafeLinkInBioDestination(String url) {
  if (url.isEmpty ||
      url.length > 2048 ||
      RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(url)) {
    return false;
  }
  if (RegExp(r'^mailto:', caseSensitive: false).hasMatch(url)) {
    final address = url.substring(7);
    final parts = address.split('@');
    return address.length <= 254 &&
        parts.length == 2 &&
        RegExp(r'^[a-zA-Z0-9._+-]{1,64}$').hasMatch(parts[0]) &&
        !parts[0].startsWith('.') &&
        !parts[0].endsWith('.') &&
        !parts[0].contains('..') &&
        RegExp(r'^(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$')
            .hasMatch(parts[1]);
  }
  if (RegExp(r'^tel:', caseSensitive: false).hasMatch(url)) {
    return RegExp(r'^tel:\+?[0-9]{7,15}$', caseSensitive: false).hasMatch(url);
  }
  final uri = Uri.tryParse(url);
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(url) &&
      uri != null &&
      uri.isAbsolute &&
      uri.hasAuthority &&
      uri.host.isNotEmpty &&
      const {'http', 'https'}.contains(uri.scheme.toLowerCase()) &&
      uri.userInfo.isEmpty;
}
