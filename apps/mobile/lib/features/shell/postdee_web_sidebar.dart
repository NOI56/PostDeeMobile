import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/language_controller.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_spring_motion.dart' show postDeeMotionAllowed;
import '../web/web_shell_scope.dart';
import '../profile/profile_avatar.dart';

/// The wide website's navigation: the wordmark, the create action, the
/// destinations, and at the bottom the language menu (competitor study
/// 2026-12-22) above the signed-in account with its plan.
///
/// Only the web build at desktop widths shows it; phones and tablets keep
/// the bottom nav.
class PostDeeWebSidebar extends StatelessWidget {
  const PostDeeWebSidebar({
    super.key,
    required this.selected,
    required this.onDestination,
    required this.onCreate,
    required this.displayName,
    required this.email,
    required this.subscription,
    required this.l10n,
  });

  static const width = PostDeeWebMetrics.sidebarWidth;

  final WebDestination selected;
  final ValueChanged<WebDestination> onDestination;
  final VoidCallback onCreate;
  final String? displayName;
  final String? email;

  /// The latest plan; null until one arrived, which shows the name alone.
  final SubscriptionStatusResult? subscription;
  final PostDeeLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    // The wordmark's lettering is dark ink in one file and white in the
    // other; the app's own mode decides, as it does for every other colour.
    final logo = AppTheme.isLightMode
        ? 'assets/images/brand/postdee_logo.png'
        : 'assets/images/brand/postdee_logo_dark.png';
    // The Account page's language picker uses the same controller, so a
    // choice here is saved the same way.
    final language = WebShellScope.maybeOf(context)?.languageController;
    final rows = <(WebDestination, String, String, IconData)>[
      (
        WebDestination.home,
        'web-nav-home',
        l10n.navigationHome,
        Icons.home_outlined
      ),
      (
        WebDestination.calendar,
        'web-nav-calendar',
        l10n.captionTab,
        Icons.calendar_today_outlined
      ),
      (
        WebDestination.posts,
        'web-nav-posts',
        postDeeText(context, 'โพสต์ทั้งหมด', 'All posts'),
        Icons.video_library_outlined
      ),
      (
        WebDestination.channels,
        'web-nav-channels',
        postDeeText(context, 'ช่องทาง', 'Channels'),
        Icons.hub_outlined
      ),
      (
        WebDestination.storeLink,
        'web-nav-store-link',
        l10n.navigationStoreLink,
        Icons.link_outlined
      ),
    ];
    return DecoratedBox(
      key: const ValueKey('web-sidebar'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border(right: BorderSide(color: AppTheme.border)),
      ),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg,
                  AppTheme.spaceXl,
                  AppTheme.spaceLg,
                  AppTheme.spaceLg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceSm),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Image.asset(
                          logo,
                          key: const ValueKey('web-sidebar-logo'),
                          height: PostDeeWebMetrics.sidebarWordmarkHeight,
                          semanticLabel: 'PostDee',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceXl),
                    SizedBox(
                      height: PostDeeWebMetrics.sidebarCreateHeight,
                      child: PostDeePressFeedback(
                        child: FilledButton.icon(
                          key: const ValueKey('web-nav-create'),
                          onPressed: onCreate,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.actionBackground,
                            minimumSize: const Size.fromHeight(
                                PostDeeWebMetrics.sidebarCreateHeight),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label:
                              PostDeeOneLine(child: Text(l10n.createPostTab)),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceLg),
                    for (final (destination, key, label, icon) in rows) ...[
                      _WebNavRow(
                        key: ValueKey(key),
                        label: label,
                        icon: icon,
                        selected: selected == destination,
                        onPressed: () => onDestination(destination),
                      ),
                      const SizedBox(height: AppTheme.spaceXs),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: AppTheme.border),
            Padding(
              padding: const EdgeInsets.all(AppTheme.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Its own row: beside the account it would cut the plan
                  // line short in Thai and English.
                  if (language != null) ...[
                    WebSidebarLanguageMenu(controller: language),
                    const SizedBox(height: AppTheme.spaceXs),
                  ],
                  _WebAccountRow(
                    key: const ValueKey('web-nav-account'),
                    accountLabel: l10n.navigationAccount,
                    name: _accountName(),
                    planLine: webSidebarPlanLine(context, subscription),
                    selected: selected == WebDestination.account,
                    onPressed: () => onDestination(WebDestination.account),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _accountName() {
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final mail = email?.trim() ?? '';
    if (mail.isNotEmpty) return mail;
    return l10n.navigationAccount;
  }
}

/// "Pro · 244 post credits left": the plan name and the one number Home's
/// plan line shows (the post credits the seller can spend now). Business
/// says it has no limit; a balance the line cannot state yet (no plan, an
/// unverified free phone, an unknown count) leaves the plan name alone.
String webSidebarPlanLine(
    BuildContext context, SubscriptionStatusResult? subscription) {
  if (subscription == null) return '';
  final plan = switch (subscription.plan.toUpperCase()) {
    'BUSINESS' => 'Business',
    'PRO' => 'Pro',
    'STARTER' => 'Starter',
    _ => 'Basic',
  };
  if (subscription.unlimitedPosts) {
    return '$plan · ${postDeeText(context, 'โพสต์ไม่จำกัด', 'Unlimited posts')}';
  }
  // Basic's one-time welcome credits: the balance while some are left,
  // otherwise only the plan name (Home's plan line says the rest).
  final welcome = subscription.basicFreeWelcome;
  if (welcome != null) {
    if (!welcome.isActive || welcome.remainingPostUnits == 0) return plan;
    final left = welcome.remainingPostUnits;
    return '$plan · ${postDeeText(context, 'เหลือ $left เครดิตโพสต์', '$left post credits left')}';
  }
  final remaining = subscription.remainingPostsThisMonth;
  if (remaining == null || subscription.requiresPhoneVerification) {
    return plan;
  }
  final available = subscription.isPaid
      ? subscription.availablePostUnits ?? remaining
      : remaining;
  return '$plan · ${postDeeText(context, 'เหลือ $available เครดิตโพสต์', '$available post credits left')}';
}

class _WebNavRow extends StatelessWidget {
  const _WebNavRow({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? AppTheme.accentCyanInk : AppTheme.textSecondary;
    const radius = BorderRadius.all(Radius.circular(AppTheme.radiusSm));
    return Semantics(
      container: true,
      label: label,
      button: true,
      selected: selected,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: PostDeePressFeedback(
          child: Material(
            color: selected ? AppTheme.mint : Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              hoverColor: AppTheme.sel,
              child: SizedBox(
                height: PostDeeWebMetrics.sidebarRowHeight,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
                  child: Row(
                    children: [
                      Icon(icon,
                          size: PostDeeWebMetrics.sidebarIconSize, color: ink),
                      const SizedBox(width: AppTheme.spaceMd),
                      Expanded(
                        child: PostDeeOneLine(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            label,
                            style: AppTheme.uiFont(
                              fontSize: AppTheme.fontButton,
                              color: selected
                                  ? AppTheme.accentCyanInk
                                  : AppTheme.textPrimary,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sidebar's quick way to change the interface language: the current
/// language with a globe, opening every selectable language with a check on
/// the current one. It calls the same [PostDeeLanguageController.setLocale]
/// as the Account page's language picker, so the choice is saved the same
/// way. The globe and the label line up with the account row's avatar and
/// name below it.
class WebSidebarLanguageMenu extends StatelessWidget {
  const WebSidebarLanguageMenu({super.key, required this.controller});

  final PostDeeLanguageController controller;

  @override
  Widget build(BuildContext context) {
    final current = controller.locale ?? Localizations.localeOf(context);
    final currentCode = postDeeCanonicalLanguageCode(current.languageCode);
    Locale? selected;
    for (final locale in postDeeUiLocales) {
      if (postDeeCanonicalLanguageCode(locale.languageCode) == currentCode) {
        selected = locale;
      }
    }
    final tooltip = postDeeText(context, 'เปลี่ยนภาษา', 'Change language');
    const radius = BorderRadius.all(Radius.circular(AppTheme.radiusSm));
    return PostDeePressFeedback(
      child: PopupMenuButton<Locale>(
        key: const ValueKey('web-sidebar-language'),
        tooltip: tooltip,
        initialValue: selected,
        color: AppTheme.glass,
        borderRadius: radius,
        popUpAnimationStyle:
            postDeeMotionAllowed(context) ? null : AnimationStyle.noAnimation,
        onSelected: controller.setLocale,
        itemBuilder: (context) => [
          for (final locale in postDeeUiLocales)
            CheckedPopupMenuItem(
              key: ValueKey('web-sidebar-language-${locale.languageCode}'),
              value: locale,
              checked: locale == selected,
              child: Text(postDeeLanguageName(locale), style: AppTheme.bodyText),
            ),
        ],
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppTheme.buttonMinHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
            child: Row(
              children: [
                SizedBox(
                  width: PostDeeWebMetrics.avatarSize,
                  child: Icon(Icons.language,
                      size: PostDeeWebMetrics.sidebarIconSize,
                      color: AppTheme.textSecondary),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                Expanded(
                  child: PostDeeOneLine(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      postDeeLanguageName(selected ?? current),
                      key: const ValueKey('web-sidebar-language-current'),
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontButton,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                Icon(Icons.expand_more_rounded,
                    size: 20, color: AppTheme.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The signed-in account at the foot of the sidebar; opens Account.
class _WebAccountRow extends StatelessWidget {
  const _WebAccountRow({
    super.key,
    required this.accountLabel,
    required this.name,
    required this.planLine,
    required this.selected,
    required this.onPressed,
  });

  final String accountLabel;
  final String name;
  final String planLine;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AppTheme.radiusSm));
    final initial = name.isEmpty ? '' : name.characters.first.toUpperCase();
    return Semantics(
      container: true,
      label: accountLabel,
      value: planLine.isEmpty ? name : '$name, $planLine',
      button: true,
      selected: selected,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: PostDeePressFeedback(
          child: Material(
            color: selected ? AppTheme.mint : Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              hoverColor: AppTheme.sel,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceSm),
                child: Row(
                  children: [
                    ProfileAvatar(
                      size: PostDeeWebMetrics.avatarSize,
                      fallback: DecoratedBox(
                        decoration: BoxDecoration(
                          // On a selected (mint) row the avatar takes the
                          // card colour so it does not melt into the fill.
                          color: selected ? AppTheme.glass : AppTheme.mint,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(
                          dimension: PostDeeWebMetrics.avatarSize,
                          child: Center(
                            child: PostDeeBalancedWrap(child: Text(
                              initial,
                              style: AppTheme.uiFont(
                                fontSize: AppTheme.fontButton,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.accentCyanInk,
                              ),
                            )),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceMd),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            key: const ValueKey('web-nav-account-name'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.uiFont(
                              fontSize: AppTheme.fontButton,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? AppTheme.accentCyanInk
                                  : AppTheme.textPrimary,
                            ),
                          ),
                          if (planLine.isNotEmpty)
                            Text(
                              planLine,
                              key: const ValueKey('web-nav-account-plan'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.captionText
                                  .copyWith(color: AppTheme.textSecondary),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
