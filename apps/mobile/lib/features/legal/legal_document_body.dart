import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';

/// The leading marker of a bullet line in a legal document body.
const legalBulletMarker = '- ';

/// One line of a [LegalBlock]: a plain paragraph line or a bullet, stored
/// without its [legalBulletMarker].
class LegalLine {
  const LegalLine(this.text, {this.bullet = false});

  final String text;
  final bool bullet;

  String get source => bullet ? '$legalBulletMarker$text' : text;
}

/// A block of a legal document body: the text between two blank lines.
/// A section has a [heading] and bullet [lines]; any other block has no
/// heading and keeps every line as it was.
class LegalBlock {
  const LegalBlock({this.heading, required this.lines});

  final String? heading;
  final List<LegalLine> lines;

  String get source => [
        if (heading != null) heading!,
        for (final line in lines) line.source,
      ].join('\n');
}

/// Splits a legal document [body] into blocks. Lossless:
/// [joinLegalBlocks] gives back exactly [body], whatever its shape.
List<LegalBlock> parseLegalBody(String body) {
  return [
    for (final block in body.split('\n\n')) _parseBlock(block.split('\n')),
  ];
}

/// The body that [parseLegalBody] read the [blocks] from.
String joinLegalBlocks(List<LegalBlock> blocks) =>
    blocks.map((block) => block.source).join('\n\n');

LegalBlock _parseBlock(List<String> lines) {
  bool isBullet(String line) => line.startsWith(legalBulletMarker);
  LegalLine read(String line) => isBullet(line)
      ? LegalLine(line.substring(legalBulletMarker.length), bullet: true)
      : LegalLine(line);
  if (lines.length > 1 &&
      !isBullet(lines.first) &&
      lines.skip(1).every(isBullet)) {
    return LegalBlock(
        heading: lines.first,
        lines: [for (final line in lines.skip(1)) read(line)]);
  }
  return LegalBlock(lines: [for (final line in lines) read(line)]);
}

/// A legal document body drawn as headings, paragraphs and bulleted lists
/// instead of one wall of text. The text itself is unchanged.
class LegalDocumentBody extends StatelessWidget {
  const LegalDocumentBody({super.key, required this.body});

  final String body;

  static const _lineHeight = 1.65;

  @override
  Widget build(BuildContext context) {
    final size = PostDeeLayout.isWeb ? AppTheme.fontBody : AppTheme.fontLabel;
    final textStyle = TextStyle(
      fontSize: size,
      height: _lineHeight,
      color: AppTheme.textSecondary,
    );
    final headingStyle = TextStyle(
      fontSize: AppTheme.fontBody,
      height: 1.4,
      fontWeight: FontWeight.w700,
      color: AppTheme.textPrimary,
    );
    final blocks = parseLegalBody(body);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, block) in blocks.indexed) ...[
          if (index > 0)
            SizedBox(
                height: block.heading != null
                    ? AppTheme.spaceXl
                    : AppTheme.spaceLg),
          if (block.heading != null) ...[
            Semantics(
              header: true,
              child: PostDeeBalancedWrap(child: Text(block.heading!, style: headingStyle)),
            ),
            const SizedBox(height: AppTheme.spaceSm),
          ],
          for (final (lineIndex, line) in block.lines.indexed) ...[
            if (lineIndex > 0) const SizedBox(height: AppTheme.spaceSm),
            if (line.bullet)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: AppTheme.spaceLg,
                    child: ExcludeSemantics(child: PostDeeBalancedWrap(child: Text('•', style: textStyle))),
                  ),
                  Expanded(child: PostDeeBalancedWrap(child: Text(line.text, style: textStyle))),
                ],
              )
            else
              PostDeeBalancedWrap(child: Text(line.text, style: textStyle)),
          ],
        ],
      ],
    );
  }
}
