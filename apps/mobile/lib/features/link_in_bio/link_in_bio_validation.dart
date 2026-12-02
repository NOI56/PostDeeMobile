import '../../core/models/link_in_bio_destination.dart';

export '../../core/models/link_in_bio_destination.dart'
    show isSafeLinkInBioDestination;

bool isValidLinkInBioSlug(String slug) =>
    slug.length >= 3 &&
    slug.length <= 40 &&
    RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug);

String normalizeBioLinkInput(String rawInput) {
  if (RegExp(r'[\x00-\x1f\x7f]').hasMatch(rawInput)) return rawInput;
  final value = rawInput.trim();
  if (isSafeLinkInBioDestination(value)) return value;
  for (final scheme in ['mailto', 'tel']) {
    final destination = '$scheme:$value';
    if (isSafeLinkInBioDestination(destination)) return destination;
  }
  return value;
}

String? linkInBioLinkError(String title, String url) {
  if (title.trim().isEmpty || title.length > 80) {
    return 'กรอกชื่อปุ่ม 1–80 ตัวอักษร';
  }
  if (!isSafeLinkInBioDestination(url)) {
    return 'ใส่ลิงก์ที่ขึ้นต้นด้วย https:// หรือ http:// อีเมล หรือเบอร์โทร (ตัวเลข 7–15 หลัก ไม่เว้นวรรคหรือขีด)';
  }
  return null;
}
