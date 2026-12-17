import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'social_account_choice_sheet.dart';
import 'social_platform.dart';
import 'social_platform_kinds.dart';
import 'social_platform_logo.dart';
import 'threads_availability.dart';

/// The channels an account set ("บัญชี") holds, in the app's order.
const List<SocialPlatform> accountSetPickerPlatforms = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
];

/// The channels [set] lists: Threads only when the API listed it there,
/// since the API leaves it out where it cannot post (API.md, "Threads").
List<SocialPlatform> accountSetPlatforms(SocialAccountSet set) {
  final listedOut = threadsListedOut(
      set.connections.map((connection) => connection.platform));
  return [
    for (final platform in accountSetPickerPlatforms)
      if (platform != SocialPlatform.threads || !listedOut) platform,
  ];
}

/// Whether [set] has [platform] connected: the platform itself or, since
/// 2026-12-17, one of its reminder kinds. Counts are by brand.
bool accountSetHasBrand(SocialAccountSet set, SocialPlatform platform) =>
    kindsOf(platform).any(
        (kind) => set.connectionFor(kind.apiValue)?.connected ?? false);

/// Channels of [set] with a connected account.
int accountSetConnectedCount(SocialAccountSet set) => accountSetPickerPlatforms
    .where((platform) => accountSetHasBrand(set, platform))
    .length;

/// "เชื่อมต่อแล้ว 2/4 ช่องทาง" for [set].
String accountSetConnectedText(BuildContext context, SocialAccountSet set) {
  final count = accountSetConnectedCount(set);
  final total = accountSetPlatforms(set).length;
  return postDeeText(context, 'เชื่อมต่อแล้ว $count/$total ช่องทาง',
      'Connected $count/$total channels');
}

/// "เชื่อมต่อแล้ว TikTok, YouTube" for [set], or "ยังไม่ได้เชื่อมช่องทาง": what
/// the channel logos say to a screen reader.
String accountSetChannelsLabel(BuildContext context, SocialAccountSet set) {
  final names = [
    for (final platform in accountSetPickerPlatforms)
      if (accountSetHasBrand(set, platform)) platform.label,
  ];
  if (names.isEmpty) {
    return postDeeText(
        context, 'ยังไม่ได้เชื่อมช่องทาง', 'No channels connected yet');
  }
  final list = names.join(', ');
  return postDeeText(context, 'เชื่อมต่อแล้ว $list', 'Channels connected: $list');
}

/// The last row of the account sheet: buying more accounts, managing the
/// purchase at the maximum, or the plans for a plan that cannot buy.
class AccountSetSheetFooter {
  const AccountSetSheetFooter({
    required this.label,
    required this.key,
    this.enabled = true,
    this.detail,
  });

  final String label;
  final Key key;

  /// A quieter line under [label], such as what a bought account holds.
  final String? detail;

  /// False shows the row without letting it be tapped.
  final bool enabled;
}

/// What the member picked in the account sheet: a set or the footer row. The
/// caller runs the footer's action after the sheet has closed, so a second
/// sheet never opens on top of this one.
class AccountSetPickerChoice {
  const AccountSetPickerChoice.set(int this.setNumber) : footer = false;
  const AccountSetPickerChoice.footer()
      : setNumber = null,
        footer = true;

  final int? setNumber;
  final bool footer;
}

/// What a bought account holds, under the account sheet's buy row on
/// Connect channels and the Calendar (owner, 2026-12-13).
String accountSetHoldsText(BuildContext context) => postDeeText(
    context,
    'แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง',
    'Each account has its own channels and post calendar');

/// The website cannot sell extra accounts: where to buy them instead.
String extraAccountSetsBuyInAppText(BuildContext context) => postDeeText(
    context,
    'ซื้อชุดบัญชีเพิ่มได้ในแอปมือถือ ชุดที่ซื้อไว้ใช้บนเว็บนี้ได้เลย',
    'Buy extra account sets in the mobile app. Sets you buy there work on this website too.');

/// Whether the member's plan in use may hold more accounts but was not
/// paid for (an admin trial of Pro or Business): the member buys a plan
/// before buying accounts (owner, 2026-12-13). A trial of Starter, whose
/// plan holds no extra accounts, is not one.
bool extraAccountsNeedPaidPlan(ExtraAccountSetsStatus? status) =>
    status != null &&
    status.ineligibleReason == ExtraAccountSetsIneligibleReason.trialOnly &&
    status.maxBoughtSets > 0;

/// The account sheet's last row for [extraAccountsNeedPaidPlan].
String accountSetPlanFirstText(BuildContext context) => postDeeText(
    context,
    'ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้',
    'Buy a plan first to buy more accounts');

/// The quieter line under [accountSetPlanFirstText].
String accountSetUnpaidPlanText(BuildContext context) => postDeeText(
    context,
    'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้',
    'A plan you have not paid for cannot buy more accounts');

/// The website cannot sell plans: where to buy them instead.
String plansBuyInAppText(BuildContext context) => postDeeText(
    context,
    'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย',
    'Subscribe or change your plan in the mobile app. Your plan works on this website too.');

/// "ทุกบัญชี": every account set together (post stats).
String allAccountSetsText(BuildContext context) =>
    postDeeText(context, 'ทุกบัญชี', 'All accounts');

/// Opens "เลือกบัญชี": one row per set in [sets] with its number, name, the
/// four channels (full colour when connected, faded when not), a lock for a
/// set beyond the plan, and the selected row tinted. Row keys are
/// `'$keyPrefix-<number>'`; lock icons `'$keyPrefix-locked-<number>'`.
///
/// [canChoose] greys out sets that cannot be picked here (for a post, a set
/// with no channel connected); [subtitle] can say why. Returns null when the
/// sheet is closed.
Future<AccountSetPickerChoice?> showAccountSetPickerSheet({
  required BuildContext context,
  required List<SocialAccountSet> sets,
  required int? selectedSetNumber,
  required String keyPrefix,
  bool Function(SocialAccountSet set)? canChoose,
  String? subtitle,
  AccountSetSheetFooter? footer,
}) =>
    showPostDeeSheet<AccountSetPickerChoice>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: ValueKey('$keyPrefix-sheet'),
          padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                title: postDeeText(sheetContext, 'เลือกบัญชี', 'Choose account'),
                subtitle: subtitle == null ? null : keepWordsTogether(subtitle),
                titleMaxLines: null,
                subtitleMaxLines: null,
                closeKey: ValueKey('$keyPrefix-sheet-close'),
              ),
              for (final set in sets)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, 0,
                      AppTheme.spaceLg, AppTheme.spaceSm),
                  child: _AccountSetSheetRow(
                    key: ValueKey('$keyPrefix-${set.setNumber}'),
                    set: set,
                    lockKey: ValueKey('$keyPrefix-locked-${set.setNumber}'),
                    selected: set.setNumber == selectedSetNumber,
                    onTap: canChoose == null || canChoose(set)
                        ? () => Navigator.of(sheetContext)
                            .pop(AccountSetPickerChoice.set(set.setNumber))
                        : null,
                  ),
                ),
              if (footer != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceLg),
                  child: _AccountSetSheetFooterRow(
                    footer: footer,
                    onTap: footer.enabled
                        ? () => Navigator.of(sheetContext)
                            .pop(const AccountSetPickerChoice.footer())
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

/// The set's number in a small mint square, shared by the selector and the
/// sheet so both read the same.
class AccountSetNumberBadge extends StatelessWidget {
  const AccountSetNumberBadge({super.key, required this.setNumber});

  final int setNumber;

  @override
  Widget build(BuildContext context) => _AccountBadgeBox(
        child: PostDeeOneLine(
          child: Text('$setNumber',
              style:
                  AppTheme.bodyStrong.copyWith(color: AppTheme.accentCyanInk)),
        ),
      );
}

class _AccountBadgeBox extends StatelessWidget {
  const _AccountBadgeBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.textScalerOf(context).scale(36).clamp(36.0, 48.0);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppTheme.spaceXs),
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: child,
      ),
    );
  }
}

/// The four channels of [set] as small logos: full colour when connected,
/// faded when not.
class AccountSetChannelIcons extends StatelessWidget {
  const AccountSetChannelIcons({super.key, required this.set, this.keyPrefix});

  final SocialAccountSet set;

  /// Logo keys are `'<prefix>-on-<PLATFORM>'` / `'<prefix>-off-<PLATFORM>'`;
  /// defaults to `account-set-<number>-channel`.
  final String? keyPrefix;

  static const _faded = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 0.3, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final prefix = keyPrefix ?? 'account-set-${set.setNumber}-channel';
    return ExcludeSemantics(
        child: Wrap(
          spacing: AppTheme.spaceXs,
          runSpacing: AppTheme.spaceXs,
          children: [
            for (final platform in accountSetPlatforms(set))
              if (accountSetHasBrand(set, platform))
                SocialPlatformLogo(
                    key: ValueKey('$prefix-on-${platform.apiValue}'),
                    platform: platform,
                    size: 18,
                    flat: true)
              else
                ColorFiltered(
                  key: ValueKey('$prefix-off-${platform.apiValue}'),
                  colorFilter: _faded,
                  child: SocialPlatformLogo(
                      platform: platform, size: 18, flat: true),
                ),
          ],
        ),
      );
  }
}

/// The selector that opens the account sheet: number badge, the set's
/// name, "เชื่อมต่อแล้ว X/4 ช่องทาง" (or, with [showChannelIcons], the four
/// channel logos) and a trailing "เปลี่ยน ▾". It draws no card of its own, so
/// it can sit inside a card (Create post) or be framed by the caller (Connect
/// channels). Null [onTap] disables it.
class AccountSetSelectorTile extends StatelessWidget {
  const AccountSetSelectorTile({
    super.key,
    required this.set,
    required this.onTap,
    this.lockKey,
    this.padding = const EdgeInsets.all(AppTheme.spaceMd),
    this.showChannelIcons = false,
    this.channelKeyPrefix,
  });

  final SocialAccountSet set;
  final VoidCallback? onTap;

  /// Shows the channel logos instead of the connected count, where the
  /// screen already shows the count elsewhere (Connect channels).
  final bool showChannelIcons;

  /// Key prefix for the logos; see [AccountSetChannelIcons.keyPrefix].
  final String? channelKeyPrefix;

  /// Key of the lock shown while [set] is beyond the plan.
  final Key? lockKey;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final name = socialAccountSetLabel(context, set);
    final connected = showChannelIcons
        ? accountSetChannelsLabel(context, set)
        : keepWordsTogether(accountSetConnectedText(context, set));
    final overPlan = postDeeText(context, 'ล็อกอยู่', 'Locked');
    return _AccountSelectorFrame(
      badge: AccountSetNumberBadge(setNumber: set.setNumber),
      semanticsLabel: '$name, $connected${set.locked ? ', $overPlan' : ''}',
      onTap: onTap,
      padding: padding,
      texts: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Flexible(
              child: PostDeeBalancedWrap(child: Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.bodyStrong)),
            ),
            if (set.locked) ...[
              const SizedBox(width: AppTheme.spaceXs),
              Icon(Icons.lock_outline_rounded,
                  key: lockKey,
                  size: 16,
                  color: AppTheme.textSecondary,
                  semanticLabel: overPlan),
            ],
          ]),
          if (showChannelIcons) ...[
            const SizedBox(height: 2),
            AccountSetChannelIcons(set: set, keyPrefix: channelKeyPrefix),
          ] else
            PostDeeBalancedWrap(child: Text(connected, style: AppTheme.captionText)),
        ],
      ),
    );
  }
}

/// The selector's layout: badge, texts and a trailing "เปลี่ยน ▾".
class _AccountSelectorFrame extends StatelessWidget {
  const _AccountSelectorFrame({
    required this.badge,
    required this.texts,
    required this.semanticsLabel,
    required this.onTap,
    required this.padding,
  });

  final Widget badge;
  final Widget texts;
  final String semanticsLabel;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final changeLabel = postDeeText(context, 'เปลี่ยน', 'Change');
    final enabled = onTap != null;
    final ink = enabled ? AppTheme.accentCyanInk : AppTheme.textMuted;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final change = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(changeLabel,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: AppTheme.labelText
                  .copyWith(color: ink, fontWeight: FontWeight.w600)),
        ),
        Icon(Icons.expand_more_rounded, size: 20, color: ink),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      hint: changeLabel,
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: padding,
              child: LayoutBuilder(builder: (context, constraints) {
                // A narrow phone or large text puts "change" under the name
                // so the name keeps its width.
                final stacked = largeText || constraints.maxWidth < 240;
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        badge,
                        const SizedBox(width: AppTheme.spaceMd),
                        Expanded(child: texts),
                      ]),
                      Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: change),
                    ],
                  );
                }
                return Row(children: [
                  badge,
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(child: texts),
                  const SizedBox(width: AppTheme.spaceSm),
                  change,
                ]);
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountSetSheetRow extends StatelessWidget {
  const _AccountSetSheetRow({
    super.key,
    required this.set,
    required this.lockKey,
    required this.selected,
    required this.onTap,
  });

  final SocialAccountSet set;
  final Key lockKey;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = socialAccountSetLabel(context, set);
    final overPlan = postDeeText(context, 'ล็อกอยู่', 'Locked');
    final connected = accountSetChannelsLabel(context, set);
    return _AccountSheetRow(
      badge: AccountSetNumberBadge(setNumber: set.setNumber),
      name: name,
      details: AccountSetChannelIcons(set: set),
      semanticsLabel: '$name, $connected${set.locked ? ', $overPlan' : ''}',
      selected: selected,
      onTap: onTap,
      lock: set.locked
          ? Icon(Icons.lock_outline_rounded,
              key: lockKey,
              size: 18,
              color: AppTheme.textSecondary,
              semanticLabel: overPlan)
          : null,
    );
  }
}

/// One row of the account sheet: badge, name, [details] under it, an
/// optional [lock] and a check while [selected].
class _AccountSheetRow extends StatelessWidget {
  const _AccountSheetRow({
    required this.badge,
    required this.name,
    required this.details,
    required this.semanticsLabel,
    required this.selected,
    required this.onTap,
    this.lock,
  });

  final Widget badge;
  final String name;
  final Widget details;
  final String semanticsLabel;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? lock;

  @override
  Widget build(BuildContext context) {
    final lock = this.lock;
    final dimmed = onTap == null && !selected;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: semanticsLabel,
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          color: selected ? AppTheme.mint : AppTheme.glass,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            side: BorderSide(
                color: selected ? AppTheme.selectedOutline : AppTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
                child: Opacity(
                  opacity: dimmed ? 0.5 : 1,
                  child: Row(children: [
                    badge,
                    const SizedBox(width: AppTheme.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PostDeeBalancedWrap(child: Text(name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.bodyStrong)),
                          const SizedBox(height: 2),
                          details,
                        ],
                      ),
                    ),
                    if (lock != null) ...[
                      const SizedBox(width: AppTheme.spaceSm),
                      lock,
                    ],
                    if (selected) ...[
                      const SizedBox(width: AppTheme.spaceSm),
                      Icon(Icons.check_circle,
                          size: 20, color: AppTheme.accentCyanInk),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountSetSheetFooterRow extends StatelessWidget {
  const _AccountSetSheetFooterRow({required this.footer, required this.onTap});

  final AccountSetSheetFooter footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = onTap == null ? AppTheme.textMuted : AppTheme.accentCyanInk;
    final detail = footer.detail;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: detail == null ? footer.label : '${footer.label}, $detail',
      excludeSemantics: true,
      child: PostDeePressFeedback(
        child: Material(
          key: footer.key,
          color: AppTheme.glass,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            side: BorderSide(color: AppTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PostDeeBalancedWrap(child: Text(keepWordsTogether(footer.label),
                            style: AppTheme.bodyStrong.copyWith(color: ink))),
                        if (detail != null) ...[
                          const SizedBox(height: 2),
                          PostDeeBalancedWrap(
                              child: Text(keepWordsTogether(detail),
                                  style: AppTheme.captionText)),
                        ],
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
