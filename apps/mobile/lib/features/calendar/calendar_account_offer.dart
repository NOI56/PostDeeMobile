part of 'calendar_screen.dart';

// The calendar's account card for members who may hold more accounts
// (owner, 2026-12-13): who sees it with one account, what the "เลือกบัญชี"
// sheet's last row offers, and what that row does.

/// Reads what the member may buy (GET /billing/extra-account-sets).
typedef CalendarExtraAccountsLoader = Future<ExtraAccountSetsStatus> Function();

/// The account sets answer, and the buy status read with it when the sets
/// alone cannot tell whether the plan may hold more accounts.
typedef _CalendarAccountsAnswer = ({
  SocialConnectionList? sets,
  ExtraAccountSetsStatus? extras,
});

/// What the account sheet's last row offers.
enum _CalendarMoreAccounts {
  /// No row: the member's plan holds no more accounts, or they cannot get
  /// one now (sales closed, the most already bought).
  none,

  /// "ซื้อบัญชีเพิ่ม": the member may buy now.
  buy,

  /// "ซื้อแพ็กเกจก่อน…": Pro or Business not paid for (an admin trial).
  planFirst,
}

extension _CalendarAccountOffer on _CalendarScreenState {
  CalendarExtraAccountsLoader? get _extraAccountsLoader =>
      widget.loadExtraAccountSets ??
      (widget.loadSocialConnections == null && _connectionsLoader != null
          ? _apiClient.loadExtraAccountSets
          : null);

  /// The buy status, read only for one account that cannot buy, the one
  /// case the sets answer leaves open. Best effort: null shows no card.
  Future<ExtraAccountSetsStatus?> _readExtraAccountsFor(
      SocialConnectionList? sets) async {
    final loader = _extraAccountsLoader;
    if (loader == null ||
        sets == null ||
        !sets.extraSetsEnabled ||
        sets.extraSetsPurchasable ||
        sets.accountSets.length >= 2) {
      return null;
    }
    try {
      return await loader();
    } catch (_) {
      return null;
    }
  }

  _CalendarMoreAccounts get _moreAccountsOffer {
    final sets = _accountSets;
    if (sets == null || !sets.extraSetsEnabled) {
      return _CalendarMoreAccounts.none;
    }
    final web = !PostDeeLayout.canBuyPlans;
    if (sets.extraSetsPurchasable) {
      // The phone needs the shell's way to the purchase; the website says
      // where to buy.
      return widget.onBuyMoreAccounts != null || web
          ? _CalendarMoreAccounts.buy
          : _CalendarMoreAccounts.none;
    }
    return extraAccountsNeedPaidPlan(_extraAccountsStatus)
        ? _CalendarMoreAccounts.planFirst
        : _CalendarMoreAccounts.none;
  }

  /// Whether the account card shows: two or more accounts, or one account
  /// on a plan that may hold more (Pro and Business, paid for or not), so
  /// the member sees the calendar can show each account on its own, as
  /// Connect channels does. With one account the calendar still shows
  /// every post.
  bool get _showsAccountSetSelector {
    final entries = _calendarAccountSets;
    return entries.length >= 2 ||
        (entries.isNotEmpty &&
            _moreAccountsOffer != _CalendarMoreAccounts.none);
  }

  AccountSetSheetFooter? get _accountSheetFooter =>
      switch (_moreAccountsOffer) {
        _CalendarMoreAccounts.buy => AccountSetSheetFooter(
            key: const ValueKey('calendar-account-set-buy'),
            label: _text('ซื้อบัญชีเพิ่ม', 'Buy more accounts'),
            detail: accountSetHoldsText(context),
          ),
        _CalendarMoreAccounts.planFirst => AccountSetSheetFooter(
            key: const ValueKey('calendar-account-set-plan-first'),
            label: accountSetPlanFirstText(context),
            detail: accountSetUnpaidPlanText(context),
          ),
        _CalendarMoreAccounts.none => null,
      };

  /// The sheet's last row. The phone opens the purchase (Connect channels
  /// with its buy sheet) or the plans, and reads the accounts again once
  /// the member is back; the website, which sells nothing, says where to
  /// buy.
  Future<void> _runAccountSheetFooter(int generation, String? owner) async {
    final offer = _moreAccountsOffer;
    if (offer == _CalendarMoreAccounts.none) return;
    if (!PostDeeLayout.canBuyPlans) {
      ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
          Text(offer == _CalendarMoreAccounts.buy
              ? extraAccountSetsBuyInAppText(context)
              : plansBuyInAppText(context)),
          icon: Icons.workspace_premium_rounded,
          tone: PostDeeToastTone.info));
      return;
    }
    if (offer == _CalendarMoreAccounts.buy) {
      final open = widget.onBuyMoreAccounts;
      if (open == null) return;
      await open();
    } else {
      await (widget.onOpenPlans ?? _openPlansPage)();
    }
    if (!_loadStillOwned(generation, owner)) return;
    unawaited(_loadPosts(silent: true));
  }

  Future<void> _openPlansPage() => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const PaywallScreen()));
}
