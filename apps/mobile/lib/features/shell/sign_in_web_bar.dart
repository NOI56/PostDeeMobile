import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// The website's front page (`/`), which the sign-in page links back to.
/// Website only: the phone app's sign-in never shows these links.
abstract final class SignInWebFrontPage {
  /// Replaces the browser call in widget tests, so they never reach the
  /// plugin. Reset it to null in a tear-down.
  @visibleForTesting
  static Future<bool> Function(Uri uri)? debugOpenOverride;

  /// The root of the site the app was loaded from: `https://postdee.app/`
  /// for the app at `https://postdee.app/app/`.
  static Uri get uri => Uri.base.resolve('/');

  /// Opens the front page in the same browser tab.
  static Future<void> open() async {
    final override = debugOpenOverride;
    try {
      if (override != null) {
        await override(uri);
      } else {
        await launchUrl(uri, webOnlyWindowName: '_self');
      }
    } catch (_) {
      // A blocked navigation leaves the visitor on the sign-in page.
    }
  }

  static String label(BuildContext context) =>
      postDeeText(context, 'กลับหน้าแรก', 'Back to home page');
}

/// The website sign-in's top bar: a link back to the front page and the
/// language menu, right-aligned. Shown only when [PostDeeLayout.isWeb].
class SignInWebBar extends StatelessWidget {
  const SignInWebBar({super.key, this.onLocaleChanged});

  final ValueChanged<Locale>? onLocaleChanged;

  /// Space above the bar on the wide split page: the panel's padding less
  /// the extra height of a 48 dp control around the 32 dp wordmark, so the
  /// bar and the wordmark share a centre line.
  static const topInset = PostDeeWebMetrics.signInPanelPadding -
      (AppTheme.buttonMinHeight - PostDeeWebMetrics.sidebarWordmarkHeight) / 2;

  /// The wide sign-in panel's padding: [topInset] on top, so the wordmark's
  /// 48 dp link keeps the image where the plain image was.
  static const panelPadding = EdgeInsets.fromLTRB(
      PostDeeWebMetrics.signInPanelPadding,
      topInset,
      PostDeeWebMetrics.signInPanelPadding,
      PostDeeWebMetrics.signInPanelPadding);

  static TextStyle get _labelStyle => AppTheme.uiFont(
        fontSize: AppTheme.fontLabel,
        fontWeight: FontWeight.w600,
        color: AppTheme.textMuted,
      );

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      // Wraps onto a second line instead of overflowing a narrow column
      // with large text.
      child: Wrap(
        key: const ValueKey('sign-in-web-bar'),
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppTheme.spaceSm,
        children: [
          TextButton(
            key: const ValueKey('sign-in-home-link'),
            onPressed: () => unawaited(SignInWebFrontPage.open()),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.textMuted,
              textStyle: _labelStyle,
              minimumSize: const Size(
                  AppTheme.buttonMinHeight, AppTheme.buttonMinHeight),
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
            ),
            child: PostDeeBalancedWrap(child: Text(SignInWebFrontPage.label(context),
                textAlign: TextAlign.center)),
          ),
          if (onLocaleChanged != null) _languageMenu(context),
        ],
      ),
    );
  }

  /// The same menu as the age confirmation screen's.
  Widget _languageMenu(BuildContext context) {
    final current = Locale(postDeeLanguageCode(context));
    return PostDeePressFeedback(child: PopupMenuButton<Locale>(
      key: const ValueKey('sign-in-language'),
      tooltip: postDeeText(context, 'เปลี่ยนภาษา', 'Change language'),
      initialValue: normalizePostDeeUiLocale(current),
      onSelected: onLocaleChanged,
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
                child: PostDeeBalancedWrap(child: Text(postDeeLanguageName(current), style: _labelStyle))),
            const SizedBox(width: AppTheme.spaceXs),
            Icon(Icons.expand_more, size: 18, color: AppTheme.textMuted),
          ]),
        ),
      ),
    ));
  }
}

/// The website's sign-in body: [SignInWebBar] pinned to the top and [form]
/// (centred and scrollable) in the space below. On the wide [split] page
/// this is the right half, with the bar in line with the panel's wordmark;
/// on the narrow website it is the whole phone-width column.
class SignInWebBody extends StatelessWidget {
  const SignInWebBody({
    super.key,
    required this.form,
    this.split = false,
    this.onLocaleChanged,
  });

  final Widget form;
  final bool split;
  final ValueChanged<Locale>? onLocaleChanged;

  static const _splitPadding = EdgeInsets.fromLTRB(
      PostDeeWebMetrics.signInPanelPadding,
      SignInWebBar.topInset,
      PostDeeWebMetrics.signInPanelPadding,
      0);

  /// The controls carry 8 dp of their own padding, so 20 dp puts the
  /// chevron on the form's 28 dp edge.
  static const _narrowPadding = EdgeInsets.fromLTRB(20, AppTheme.spaceSm, 20, 0);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: split ? _splitPadding : _narrowPadding,
          child: SignInWebBar(onLocaleChanged: onLocaleChanged),
        ),
        Expanded(child: form),
      ],
    );
  }
}

/// The wide sign-in panel's wordmark as a link to the front page, with a
/// 48 dp tap target around the 32 dp image.
class SignInWebWordmark extends StatelessWidget {
  const SignInWebWordmark({super.key, required this.image});

  final Widget image;

  @override
  Widget build(BuildContext context) {
    final label = SignInWebFrontPage.label(context);
    void open() => unawaited(SignInWebFrontPage.open());
    return Semantics(
      link: true,
      label: label,
      onTap: open,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: TextButton(
          onPressed: open,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize:
                const Size(AppTheme.buttonMinHeight, AppTheme.buttonMinHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: image,
        ),
      ),
    );
  }
}
