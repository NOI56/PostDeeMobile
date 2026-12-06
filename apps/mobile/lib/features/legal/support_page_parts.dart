import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// The support address shown on Help and Security.
const postDeeSupportEmail = 'postdee.support@gmail.com';

/// Whether Help and Security read in Thai. Like [LegalDocumentScreen], the
/// pages fall back to Thai when the app localization delegate is missing.
bool supportPageUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
                ?.locale
                .languageCode ??
            'th') ==
        'th';

String supportPageText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// One Thai/English pair of copy on Help or Security.
class SupportText {
  const SupportText(this.thai, this.english);

  final String thai;
  final String english;

  String of(BuildContext context) =>
      supportPageText(context, thai, english);
}

/// Shell shared by Help and Security: a pushed screen with an [AppBar] and
/// the tinted page background, the same frame as [LegalDocumentScreen].
class SupportPageScaffold extends StatelessWidget {
  const SupportPageScaffold({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: ListView(
            padding: AppTheme.screenPadding,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// A small group label, drawn like the Account screen's group labels
/// ("บัญชีของฉัน", "ตั้งค่าและช่วยเหลือ").
class SupportSectionLabel extends StatelessWidget {
  const SupportSectionLabel(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
          left: 2, top: AppTheme.spaceXl, bottom: 10),
      child: Semantics(
        header: true,
        child: PostDeeBalancedWrap(child: Text(
          title,
          style: TextStyle(
            fontSize: AppTheme.fontCaption,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        )),
      ),
    );
  }
}

/// One flat card holding rows separated by hairline dividers.
class SupportGroupCard extends StatelessWidget {
  const SupportGroupCard({
    required this.rows,
    this.dividerIndent = 15,
    super.key,
  });

  final List<Widget> rows;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return PostDeeCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i += 1) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: dividerIndent,
                  color: AppTheme.borderSoft,
                ),
              // Each row is read on its own instead of merging into one
              // long label for the whole card.
              Semantics(container: true, child: rows[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// A quiet line of secondary text the seller can select and copy, used for
/// the support address.
class SupportQuietLine extends StatelessWidget {
  const SupportQuietLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      text,
      style: AppTheme.labelText,
    );
  }
}

/// The "แชทกับทีมงาน" button shared by Help and Security.
class SupportContactTeamButton extends StatelessWidget {
  const SupportContactTeamButton({
    required this.onPressed,
    super.key,
  });

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PostDeePressFeedback(child: FilledButton(
      onPressed: onPressed,
      child: PostDeeBalancedWrap(child: Text(
          supportPageText(context, 'แชทกับทีมงาน', 'Chat with the team'))),
    ));
  }
}
