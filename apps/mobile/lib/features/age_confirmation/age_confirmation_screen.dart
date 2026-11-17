import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/theme/app_theme.dart';
import '../legal/legal_document_screen.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_system_bars.dart';
import 'age_confirmation_localizations.dart';

/// One-time age self-declaration shown after sign-in and before onboarding.
/// It has no close button and is the shell's root, so the system back button
/// leaves the app as usual instead of skipping it.
class AgeConfirmationScreen extends StatefulWidget {
  const AgeConfirmationScreen({
    super.key,
    required this.onConfirmed,
    required this.onUnderAge,
    this.onLocaleChanged,
  });

  /// The member confirmed; the caller lets them through immediately.
  final VoidCallback onConfirmed;

  /// Called after the member acknowledged the under-age message; the caller
  /// signs out. Nothing is recorded for this choice.
  final VoidCallback onUnderAge;

  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<AgeConfirmationScreen> createState() => _AgeConfirmationScreenState();
}

class _AgeConfirmationScreenState extends State<AgeConfirmationScreen> {
  bool _busy = false;

  void _confirm() {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onConfirmed();
  }

  Future<void> _declineAge() async {
    if (_busy) return;
    setState(() => _busy = true);
    await showPostDeeStatusSheet(
      context,
      data: PostDeeStatusSheetData(
        icon: Icons.no_accounts_outlined,
        iconColor: AppTheme.accentCyanInk,
        iconTint: AppTheme.mint,
        title: AgeConfirmationCopy.underAgeTitle(context),
        body: AgeConfirmationCopy.underAgeMessage(context),
        primaryLabel: AgeConfirmationCopy.underAgeAcknowledge(context),
        secondaryLabel: null,
      ),
    );
    // The message said they will be signed out, so any way of closing it
    // (button, barrier or back) signs out.
    if (!mounted) return;
    widget.onUnderAge();
  }

  void _openLegal(LegalDocument document) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LegalDocumentScreen(document: document),
    ));
  }

  Widget _buildLanguageMenu(BuildContext context) {
    final current = Locale(postDeeLanguageCode(context));
    final labelStyle = AppTheme.uiFont(
      fontSize: AppTheme.fontLabel,
      fontWeight: FontWeight.w600,
      color: AppTheme.textMuted,
    );
    return PostDeePressFeedback(child: PopupMenuButton<Locale>(
      key: const ValueKey('age-confirmation-language'),
      tooltip: AgeConfirmationCopy.changeLanguage(context),
      initialValue: normalizePostDeeUiLocale(current),
      onSelected: widget.onLocaleChanged,
      itemBuilder: (_) => [
        for (final locale in postDeeUiLocales)
          PopupMenuItem(
              value: locale, child: Text(postDeeLanguageName(locale))),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTheme.buttonMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceMd),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.language, size: 20, color: AppTheme.textMuted),
            const SizedBox(width: AppTheme.spaceSm),
            Flexible(
                child: Text(postDeeLanguageName(current), style: labelStyle)),
            const SizedBox(width: AppTheme.spaceXs),
            Icon(Icons.expand_more, size: 18, color: AppTheme.textMuted),
          ]),
        ),
      ),
    ));
  }

  Widget _legalLink(String label, Key key, LegalDocument document) =>
      TextButton(
        key: key,
        onPressed: () => _openLegal(document),
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.accentCyanInk,
          textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontLabel,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      );

  @override
  Widget build(BuildContext context) {
    return PostDeeSystemBars(child: Scaffold(
      key: const ValueKey('age-confirmation-screen'),
      // A Scaffold lets its body be shorter than the screen and this scroll
      // view is only as tall as its content, so the gradient is given the
      // whole screen instead of stopping under the last button.
      body: SizedBox.expand(
          child: DecoratedBox(
        key: const ValueKey('age-confirmation-background'),
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceXl, AppTheme.spaceMd, AppTheme.spaceXl, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.onLocaleChanged != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _buildLanguageMenu(context),
                  ),
                const SizedBox(height: AppTheme.spaceXl),
                ExcludeSemantics(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: AppTheme.mint,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusLg),
                      ),
                      child: Icon(Icons.verified_user_outlined,
                          size: 28, color: AppTheme.accentCyanInk),
                    ),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceLg),
                Semantics(
                  header: true,
                  child: Text(
                      keepWordsTogether(AgeConfirmationCopy.title(context)),
                      style: AppTheme.screenTitle),
                ),
                const SizedBox(height: AppTheme.spaceMd),
                Text(
                  keepWordsTogether(AgeConfirmationCopy.body(context)),
                  style: AppTheme.bodyText.copyWith(height: 1.55),
                ),
                const SizedBox(height: AppTheme.spaceMd),
                PostDeeNotice(
                  subtle: true,
                  icon: Icons.info_outline,
                  message: AgeConfirmationCopy.note(context),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                Wrap(
                  spacing: AppTheme.spaceSm,
                  children: [
                    _legalLink(
                      AgeConfirmationCopy.terms(context),
                      const ValueKey('age-confirmation-terms'),
                      PostDeeLegalDocuments.termsOfService,
                    ),
                    _legalLink(
                      AgeConfirmationCopy.privacy(context),
                      const ValueKey('age-confirmation-privacy'),
                      PostDeeLegalDocuments.privacyPolicy,
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.spaceXl),
                PostDeePressFeedback(child: FilledButton(
                  key: const ValueKey('age-confirmation-confirm'),
                  onPressed: _busy ? null : _confirm,
                  child: Text(AgeConfirmationCopy.confirm(context),
                      textAlign: TextAlign.center),
                )),
                const SizedBox(height: AppTheme.spaceMd),
                PostDeePressFeedback(child: OutlinedButton(
                  key: const ValueKey('age-confirmation-under-age'),
                  onPressed: _busy ? null : _declineAge,
                  child: Text(AgeConfirmationCopy.underAge(context),
                      textAlign: TextAlign.center),
                )),
              ],
            ),
          ),
        ),
      )),
    ));
  }
}
