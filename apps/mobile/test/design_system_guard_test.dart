import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps the app's visual language from drifting apart again.
///
/// Screens must take sizes, corner radii and wording from the shared tokens
/// in `AppTheme` and the glossary below. The two ceilings only ratchet down:
/// lower them when a screen is migrated, never raise them.
///
/// Excluded files draw public storefront art, platform look-alike previews,
/// or retired AI editing code, which intentionally use their own values.
final _excluded = RegExp(
  r'(ai_editing/|link_in_bio_(cartoon|premium|3d)_|'
  r'link_in_bio_(decorated_preview|template_preview|preview|platform_logo|motion|composition)|'
  r'cover_editor_screen|cover_image|publish_post_preview|'
  r'post_video_preview_screen|postdee_publishing_motion|profile_.*generated)',
);

const _maxRawFontSizes = 11;
const _maxRawRadii = 8;

Map<String, String> _chromeSources() {
  final root = Directory('lib/features');
  final sources = <String, String>{};
  for (final entity in root.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (_excluded.hasMatch(path)) continue;
    sources[path] = entity.readAsStringSync();
  }
  return sources;
}

int _count(Map<String, String> sources, RegExp pattern) => sources.values
    .fold(0, (total, source) => total + pattern.allMatches(source).length);

List<String> _filesMatching(Map<String, String> sources, RegExp pattern) =>
    sources.entries
        .where((entry) => pattern.hasMatch(entry.value))
        .map((entry) => entry.key)
        .toList();

void main() {
  final sources = _chromeSources();

  test('screens use the type scale instead of new raw font sizes', () {
    final count = _count(sources, RegExp(r'fontSize:\s*\d'));
    expect(count, lessThanOrEqualTo(_maxRawFontSizes),
        reason: 'Use AppTheme.font* sizes or the AppTheme text styles.');
  });

  test('screens use the radius scale instead of new raw corner radii', () {
    final count =
        _count(sources, RegExp(r'\b(?:BorderRadius|Radius)\.circular\(\d'));
    expect(count, lessThanOrEqualTo(_maxRawRadii),
        reason: 'Use AppTheme.radiusSm/radiusMd/radiusLg or pillRadius.');
  });

  test('font weights stay within the bundled Anuphan weights', () {
    expect(_filesMatching(sources, RegExp(r'FontWeight\.w[89]00')), isEmpty,
        reason: 'Anuphan ships 400 to 700; heavier weights only fake bold.');
  });

  test('styles that replace the theme text keep the app font', () {
    // ButtonStyle.textStyle and DefaultTextStyle(style: ...) replace the
    // theme text style instead of merging with it, so a bare TextStyle there
    // drops Anuphan and the label falls back to the system font.
    expect(
      _filesMatching(
        sources,
        RegExp(r'textStyle:\s*(?:const\s+)?'
            r'(?:WidgetStatePropertyAll(?:<TextStyle>)?\(\s*)?TextStyle\('),
      ),
      isEmpty,
      reason: 'Use AppTheme.uiFont(...) for button text styles.',
    );
    expect(
      _filesMatching(
        sources,
        RegExp(r'DefaultTextStyle\(\s*style:\s*(?:const\s+)?TextStyle\('),
      ),
      isEmpty,
      reason: 'Use AppTheme.uiFont(...) or DefaultTextStyle.merge.',
    );
  });

  test('filled buttons with white labels use the action green', () {
    expect(
      _filesMatching(
        sources,
        RegExp(r'FilledButton\.styleFrom\(\s*backgroundColor:\s*'
            r'AppTheme\.accent\b'),
      ),
      isEmpty,
      reason: 'White labels need AppTheme.actionBackground for contrast; '
          'the lighter accent green is for icons and marks.',
    );
  });

  test('the sparkle "AI" icon is not used as decoration', () {
    expect(_filesMatching(sources, RegExp(r'Icons\.auto_awesome')), isEmpty);
  });

  test('one spelling per word in the Thai glossary', () {
    // แคปชั่น (not แคปชัน), ฉบับร่าง (not แบบร่าง) for the noun.
    expect(_filesMatching(sources, RegExp('แคปชัน')), isEmpty);
    expect(_filesMatching(sources, RegExp('(?<!รูป)(?<!รุ่น)แบบร่าง')),
        isEmpty);
    expect(_filesMatching(sources, RegExp("'หน้าแรก'")), isEmpty);
  });
}
