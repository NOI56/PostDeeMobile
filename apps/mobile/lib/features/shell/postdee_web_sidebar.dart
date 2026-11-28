import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// The wide web shell's navigation: the wordmark, the create action and the
/// four tabs of the phone's bottom nav, in a column on the left.
///
/// Only the web build at desktop widths shows it; phones and tablets keep
/// the bottom nav.
class PostDeeWebSidebar extends StatelessWidget {
  const PostDeeWebSidebar({
    super.key,
    required this.currentIndex,
    required this.onHome,
    required this.onCalendar,
    required this.onCreate,
    required this.onLinkInBio,
    required this.onProfile,
    required this.l10n,
  });

  static const width = 232.0;
  static const _rowHeight = 48.0;
  static const _logoHeight = 32.0;
  static const _iconSize = 22.0;

  final int currentIndex;
  final VoidCallback onHome;
  final VoidCallback onCalendar;
  final VoidCallback onCreate;
  final VoidCallback onLinkInBio;
  final VoidCallback onProfile;
  final PostDeeLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    // The wordmark's lettering is dark ink in one file and white in the
    // other; the app's own mode decides, as it does for every other colour.
    final logo = AppTheme.isLightMode
        ? 'assets/images/brand/postdee_logo.png'
        : 'assets/images/brand/postdee_logo_dark.png';
    return DecoratedBox(
      key: const ValueKey('web-sidebar'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        border: Border(right: BorderSide(color: AppTheme.border)),
      ),
      child: SizedBox(
        width: width,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLg,
            AppTheme.spaceXl,
            AppTheme.spaceLg,
            AppTheme.spaceXl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Image.asset(
                    logo,
                    key: const ValueKey('web-sidebar-logo'),
                    height: _logoHeight,
                    semanticLabel: 'PostDee',
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spaceXl),
              SizedBox(
                height: AppTheme.buttonMinHeight,
                child: PostDeePressFeedback(
                  child: FilledButton.icon(
                    key: const ValueKey('web-nav-create'),
                    onPressed: onCreate,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.actionBackground,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: PostDeeOneLine(child: Text(l10n.createPostTab)),
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spaceLg),
              _WebNavRow(
                key: const ValueKey('web-nav-home'),
                label: l10n.navigationHome,
                icon: Icons.home_outlined,
                selected: currentIndex == 0,
                onPressed: onHome,
              ),
              const SizedBox(height: AppTheme.spaceXs),
              _WebNavRow(
                key: const ValueKey('web-nav-calendar'),
                label: l10n.captionTab,
                icon: Icons.calendar_today_outlined,
                selected: currentIndex == 3,
                onPressed: onCalendar,
              ),
              const SizedBox(height: AppTheme.spaceXs),
              _WebNavRow(
                key: const ValueKey('web-nav-store-link'),
                label: l10n.navigationStoreLink,
                icon: Icons.link_outlined,
                selected: currentIndex == 1,
                onPressed: onLinkInBio,
              ),
              const SizedBox(height: AppTheme.spaceXs),
              _WebNavRow(
                key: const ValueKey('web-nav-account'),
                label: l10n.navigationAccount,
                icon: Icons.person_outline_rounded,
                selected: currentIndex == 5,
                onPressed: onProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    const radius = BorderRadius.all(Radius.circular(AppTheme.radiusMd));
    return Semantics(
      container: true,
      label: label,
      button: true,
      selected: selected,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: PostDeePressFeedback(
          child: Material(
            color: selected ? AppTheme.sel : Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              child: SizedBox(
                height: PostDeeWebSidebar._rowHeight,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
                  child: Row(
                    children: [
                      Icon(icon, size: PostDeeWebSidebar._iconSize, color: ink),
                      const SizedBox(width: AppTheme.spaceMd),
                      Expanded(
                        child: PostDeeOneLine(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            label,
                            style: AppTheme.bodyText.copyWith(
                              color: ink,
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
