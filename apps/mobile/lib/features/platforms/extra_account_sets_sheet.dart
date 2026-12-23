import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_plan_sales.dart';
import '../billing/paywall_screen.dart' show localizePaywallMessage;
import '../billing/store_extra_account_sets_service.dart';
import '../billing/store_subscription_service.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_skeleton.dart';
import '../shared/postdee_toast.dart';

/// Opens a store's own page, for example its subscription management.
typedef StoreManagementLauncher = Future<bool> Function(Uri uri);

/// The device store's subscription management page. iPhone copy and links
/// name only Apple's store.
Uri storeSubscriptionManagementUri([TargetPlatform? platform]) =>
    Uri.parse((platform ?? defaultTargetPlatform) == TargetPlatform.iOS
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions');

/// Opens the device store's subscription management, and says so when it
/// cannot. Returns whether it opened. The website has no store of its own
/// and a visitor's device does not say where they paid, so it opens the
/// store the server names in [boughtIn] (`APP_STORE`), else Google Play,
/// where the app is sold.
Future<bool> openStoreSubscriptionManagement(BuildContext context,
    {StoreManagementLauncher? launch, String? boughtIn}) async {
  final uri = storeSubscriptionManagementUri(!PostDeeLayout.isWeb
      ? Theme.of(context).platform
      : boughtIn == 'APP_STORE' || boughtIn == 'MAC_APP_STORE'
          ? TargetPlatform.iOS
          : TargetPlatform.android);
  var opened = false;
  try {
    opened = await (launch?.call(uri) ??
        launchUrl(uri, mode: LaunchMode.externalApplication));
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
        Text(postDeeText(
            context,
            'เปิดหน้าจัดการแพ็กเกจที่สมัครไม่ได้ กรุณาเปิดจากการตั้งค่าร้านค้าแอป',
            'Could not open subscription management. Open it from your app store settings.')),
        icon: Icons.open_in_new_rounded,
        tone: PostDeeToastTone.error));
  }
  return opened;
}

/// "4 บัญชี: มากับแพ็กเกจ 1 + ซื้อเพิ่ม 3", the member's accounts now.
String extraAccountSetsSummaryText(
        BuildContext context, int total, int included, int bought) =>
    postDeeText(
        context,
        '$total บัญชี: มากับแพ็กเกจ $included + ซื้อเพิ่ม $bought',
        '$total accounts: $included with your plan + $bought extra');

/// [template], a store price such as "฿99.00", "THB 99.00" or "Rp 15.000",
/// with its number replaced by [amount] in the same style. Null when
/// [template] holds no number or [amount] is not above zero. Used only for
/// the per-account lines; the amount to pay is always the store's own text.
@visibleForTesting
String? formatStorePriceLike(String template, double amount) {
  if (!(amount > 0)) return null;
  final match =
      RegExp(r'\d(?:[\d.,\u00A0\u202F ]*\d)?').firstMatch(template);
  if (match == null) return null;
  final number = match.group(0)!;
  final decimal = RegExp(r'([.,])(\d{1,2})$').firstMatch(number);
  final decimals = decimal?.group(2)!.length ?? 0;
  final whole = decimal == null ? number : number.substring(0, decimal.start);
  final group = RegExp(r'[.,\u00A0\u202F ]').firstMatch(whole)?.group(0);
  final fixed = amount.toStringAsFixed(decimals).split('.');
  var digits = fixed.first;
  if (group != null) {
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) buffer.write(group);
      buffer.write(digits[index]);
    }
    digits = buffer.toString();
  }
  final formatted =
      decimals == 0 ? digits : '$digits${decimal!.group(1)}${fixed.last}';
  return template.replaceRange(match.start, match.end, formatted);
}

/// Lets the member buy, raise or lower their extra account sets. Returns
/// the confirmed or scheduled purchase, or null when nothing changed.
Future<ExtraAccountSetsPurchaseResult?> showExtraAccountSetsSheet({
  required BuildContext context,
  required StoreExtraAccountSetsService service,
  StoreManagementLauncher? launchStoreManagement,
}) =>
    showPostDeeSheet<ExtraAccountSetsPurchaseResult>(
      context: context,
      builder: (_) => ExtraAccountSetsSheet(
          service: service, launchStoreManagement: launchStoreManagement),
    );

class ExtraAccountSetsSheet extends StatefulWidget {
  const ExtraAccountSetsSheet({
    super.key,
    required this.service,
    this.launchStoreManagement,
  });

  final StoreExtraAccountSetsService service;
  final StoreManagementLauncher? launchStoreManagement;

  @override
  State<ExtraAccountSetsSheet> createState() => _ExtraAccountSetsSheetState();
}

class _ExtraAccountSetsSheetState extends State<ExtraAccountSetsSheet> {
  ExtraAccountSetsOffer? _offer;
  Object? _loadError;
  bool _loading = true;
  bool _busy = false;
  int? _selected;
  String? _message;
  // A store/PostDee difference offers a check instead of a new purchase.
  bool _offerCheck = false;
  // More than one subscription in the store points to the store.
  bool _offerManage = false;
  // A purchase started from this sheet is still running; its progress shows
  // under the button instead of the unfinished-purchase notice.
  bool _purchasing = false;
  _PurchaseProgress _progress = _PurchaseProgress.openingPayment;
  bool _slowConfirmation = false;
  Timer? _slowTimer;

  /// How long confirming may run before the do-not-buy-again note shows.
  static const slowConfirmationDelay = Duration(seconds: 10);

  StoreExtraAccountSetsService get _service => widget.service;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  /// Follows the service's stage of the running purchase.
  void _onPurchaseStage(StoreSubscriptionStage stage) {
    if (!mounted || !_purchasing) return;
    setState(() {
      _progress = stage == StoreSubscriptionStage.confirmingScheduledChange
          ? _PurchaseProgress.confirmingChange
          : _PurchaseProgress.confirmingPayment;
      _slowConfirmation = false;
    });
    _slowTimer?.cancel();
    _slowTimer = Timer(slowConfirmationDelay, () {
      if (mounted && _purchasing) setState(() => _slowConfirmation = true);
    });
  }

  void _endPurchaseProgress() {
    _slowTimer?.cancel();
    _slowTimer = null;
    _purchasing = false;
    _slowConfirmation = false;
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _loading = _offer == null;
      _busy = _offer != null;
      _loadError = null;
    });
    try {
      final offer = await _service.loadOffer(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _offer = offer;
        _loading = false;
        _busy = false;
        _selected = _defaultSelection(offer, _selected);
      });
    } on AuthSessionChangedException {
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _busy = false;
        if (_offer == null) {
          _loadError = error;
        } else {
          _message = _errorText(error);
        }
      });
    }
  }

  /// Keeps a still-buyable choice; otherwise the next quantity up with a
  /// price, so the button names a real option.
  static int? _defaultSelection(ExtraAccountSetsOffer offer, int? previous) {
    bool buyable(ExtraAccountSetsProduct product) =>
        !product.current && offer.priceFor(product) != null;
    final products = offer.status.canBuy
        ? offer.status.products
        : const <ExtraAccountSetsProduct>[];
    if (previous != null &&
        products.any((p) => p.boughtSets == previous && buyable(p))) {
      return previous;
    }
    final current = offer.status.currentProduct?.boughtSets ?? 0;
    for (final product in products) {
      if (product.boughtSets > current && buyable(product)) {
        return product.boughtSets;
      }
    }
    return null;
  }

  Future<void> _buy() async {
    final boughtSets = _selected;
    if (boughtSets == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _offerCheck = false;
      _offerManage = false;
      _purchasing = true;
      _progress = _PurchaseProgress.openingPayment;
      _slowConfirmation = false;
    });
    try {
      final result =
          await _service.purchase(boughtSets, onStage: _onPurchaseStage);
      _endPurchaseProgress();
      if (mounted) Navigator.of(context).pop(result);
      return;
    } on StoreSubscriptionPurchaseCancelledException {
      // The member closed the store's sheet; nothing to say.
      _endPurchaseProgress();
    } on AuthSessionChangedException {
      _endPurchaseProgress();
      if (mounted) Navigator.of(context).pop();
      return;
    } catch (error) {
      _endPurchaseProgress();
      if (!mounted) return;
      if (_showFailure(error)) {
        // What is on sale changed; show it as it is now.
        await _load();
        return;
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _checkAgain() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _offerCheck = false;
      _offerManage = false;
    });
    if (!_service.hasPendingPurchase) {
      // A difference between the store and PostDee: read the store again.
      await _load(refresh: true);
      return;
    }
    try {
      final result = await _service.retryPendingConfirmation();
      if (mounted) Navigator.of(context).pop(result);
      return;
    } on AuthSessionChangedException {
      if (mounted) Navigator.of(context).pop();
      return;
    } catch (error) {
      if (!mounted) return;
      if (_showFailure(error)) {
        await _load();
        return;
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Shows why the action stopped. Returns true when the options should be
  /// read again because what is on sale changed.
  bool _showFailure(Object error) {
    final failure =
        error is StoreExtraAccountSetsException ? error.failure : null;
    setState(() {
      // The pending notice already says this; one notice per situation.
      _message = failure == ExtraAccountSetsFailure.confirmationPending
          ? null
          : _errorText(error);
      _offerCheck = failure == ExtraAccountSetsFailure.storeMismatch;
      _offerManage = failure == ExtraAccountSetsFailure.multipleInStore;
    });
    return failure == ExtraAccountSetsFailure.notAvailable ||
        failure == ExtraAccountSetsFailure.salesClosed ||
        failure == ExtraAccountSetsFailure.alreadyCurrent ||
        failure == ExtraAccountSetsFailure.priceMissing;
  }

  String _errorText(Object error) {
    if (error is StoreExtraAccountSetsException) {
      return _failureText(error.failure);
    }
    if (error is StoreSubscriptionException) {
      return localizePaywallMessage(context, error.message);
    }
    return apiErrorMessage(error,
        languageCode: postDeeLanguageCode(context),
        fallbackMessage: _text('โหลดข้อมูลบัญชีไม่สำเร็จ กรุณาลองใหม่',
            'Could not load accounts. Please try again.'));
  }

  String _failureText(ExtraAccountSetsFailure failure) => switch (failure) {
        ExtraAccountSetsFailure.notAvailable => _text(
            'ตัวเลือกนี้ซื้อไม่ได้แล้ว กรุณาเลือกใหม่',
            'This option is no longer available. Please choose again.'),
        ExtraAccountSetsFailure.alreadyCurrent => _text(
            'คุณใช้จำนวนบัญชีนี้อยู่แล้ว',
            'You already have this number of accounts.'),
        ExtraAccountSetsFailure.storeUnavailable => _text(
            'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
            'App store purchases are unavailable on this device. Check your app store settings.'),
        ExtraAccountSetsFailure.priceMissing => _text(
            'ยังโหลดราคาไม่ได้ กรุณาลองใหม่',
            'Could not load the price. Please try again.'),
        ExtraAccountSetsFailure.storeMismatch => _text(
            'PostDee ยังไม่ได้รับข้อมูลการซื้อล่าสุด กด "ตรวจสอบอีกครั้ง" ก่อนซื้อ',
            'PostDee has not received your latest purchase details yet. Tap "Check again" before buying.'),
        ExtraAccountSetsFailure.multipleInStore => _text(
            'คุณกำลังจ่ายค่าบัญชีที่ซื้อเพิ่มมากกว่า 1 รายการ กรุณายกเลิกรายการที่ไม่ใช้ในร้านค้าแอปก่อน',
            'You are paying for more than one extra-accounts subscription. Cancel the one you do not use in the app store first.'),
        ExtraAccountSetsFailure.busy => _text(
            'กำลังเริ่มการซื้อ กรุณารอสักครู่',
            'A purchase is starting. Please wait.'),
        ExtraAccountSetsFailure.confirmationPending => _pendingText,
        ExtraAccountSetsFailure.notConfigured => _unavailableText,
        ExtraAccountSetsFailure.accountDeletion => _text(
            'บัญชี PostDee นี้กำลังถูกลบ จึงซื้อเพิ่มไม่ได้',
            'This PostDee account is being deleted, so nothing can be bought.'),
        ExtraAccountSetsFailure.salesClosed =>
          extraAccountSetsPausedMessage(context),
      };

  String get _pendingText => _text(
      'ร้านค้าแอปรับการซื้อแล้ว แต่ PostDee ยังยืนยันไม่เสร็จ กรุณาตรวจสอบอีกครั้งโดยไม่ต้องซื้อซ้ำ',
      'The app store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.');

  String get _unavailableText => _text(
      'ยังซื้อบัญชีเพิ่มไม่ได้ตอนนี้ กรุณาลองใหม่ภายหลัง',
      'More accounts cannot be bought right now. Please try again later.');

  String _ineligibleText(ExtraAccountSetsStatus status) =>
      switch (status.ineligibleReason) {
        ExtraAccountSetsIneligibleReason.basicPlan => _text(
            'แพ็กเกจ Basic ซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน',
            'The Basic plan cannot buy more accounts. Subscribe to Pro or higher first.'),
        ExtraAccountSetsIneligibleReason.trialOnly => _text(
            'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน',
            'A plan you have not paid for cannot buy more accounts. Subscribe to Pro or higher first.'),
        // Starter (2026-12-09+): only Pro and Business can buy accounts.
        ExtraAccountSetsIneligibleReason.planLimit => _text(
            'แพ็กเกจ Starter ซื้อบัญชีเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปก่อน',
            'The Starter plan cannot buy more accounts. Upgrade to Pro or higher first.'),
        ExtraAccountSetsIneligibleReason.atMaximum => _text(
            'ครบจำนวนสูงสุด ${status.maxSets} บัญชีแล้ว',
            'You have the maximum: ${status.maxSets} accounts.'),
        _ => _unavailableText,
      };

  Future<void> _manage() => openStoreSubscriptionManagement(context,
      launch: widget.launchStoreManagement);

  /// The quantity the stepper shows: the chosen one, else the current one,
  /// else the fewest on sale.
  ExtraAccountSetsProduct? _shownProduct(ExtraAccountSetsStatus status) {
    final products = status.products;
    if (products.isEmpty) return null;
    final selected = _selected;
    return (selected == null ? null : status.productFor(selected)) ??
        status.currentProduct ??
        products.first;
  }

  /// Moves the stepper by [delta] quantities on sale.
  void _step(ExtraAccountSetsStatus status, int delta) {
    final shown = _shownProduct(status);
    if (shown == null) return;
    final products = status.products;
    final index = products.indexOf(shown) + delta;
    if (index < 0 || index >= products.length) return;
    setState(() {
      _selected = products[index].boughtSets;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('extra-account-sets-sheet'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _text('ซื้อบัญชีเพิ่ม (รายเดือน)', 'Buy more accounts (monthly)'),
              subtitle: keepWordsTogether(_text(
                  'แต่ละบัญชีมีช่องทาง TikTok, YouTube, Instagram, Facebook และ Threads ได้อย่างละ 1 ช่องทาง',
                  'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.')),
              titleMaxLines: null,
              subtitleMaxLines: null,
              closeKey: const ValueKey('extra-account-sets-close'),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: _loading
                  ? _buildLoading()
                  : offer == null
                      ? _buildLoadError()
                      : _buildOffer(offer),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() => PostDeeSkeletonRegion(
        label: _text('กำลังโหลดข้อมูลบัญชี', 'Loading accounts'),
        child: _GroupCard(children: [
          for (var index = 0; index < 3; index++)
            Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostDeeSkeletonLine(style: AppTheme.bodyStrong, width: 140),
                  const SizedBox(height: AppTheme.spaceXs),
                  PostDeeSkeletonLine(style: AppTheme.captionText, width: 96),
                ],
              ),
            ),
        ]),
      );

  Widget _buildLoadError() => PostDeeNotice(
        key: const ValueKey('extra-account-sets-load-error'),
        message: keepWordsTogether(_errorText(_loadError ?? '')),
        actionLabel: _text('ลองใหม่', 'Try again'),
        onAction: _load,
      );

  /// "จำนวนที่ซื้อเพิ่ม [−] N [+]" with the notes for the shown quantity.
  Widget _buildStepper(ExtraAccountSetsOffer offer,
      ExtraAccountSetsProduct shown, bool pending) {
    final status = offer.status;
    final products = status.products;
    final index = products.indexOf(shown);
    final locked = _busy || pending;
    final current = status.currentProduct;
    // At the maximum the quantity paid for now may be above every listed
    // one (a plan with a lower cap); a listed one is then still a decrease.
    final paidQuantity = current?.boughtSets ??
        (status.lowerOnly
            ? status.subscription?.boughtSets ?? status.paidSets
            : null);
    final label = Text(
      keepWordsTogether(_text('จำนวนที่ซื้อเพิ่ม', 'Extra accounts to buy')),
      style: AppTheme.bodyStrong,
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PostDeePressFeedback(
          child: IconButton.outlined(
            key: const ValueKey('extra-account-sets-decrease'),
            onPressed: locked || index <= 0 ? null : () => _step(status, -1),
            icon: const Icon(Icons.remove_rounded),
            tooltip: _text('ลดจำนวน', 'Fewer accounts'),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48),
          child: PostDeeBalancedWrap(child: Text(
            '${shown.boughtSets}',
            key: const ValueKey('extra-account-sets-quantity'),
            textAlign: TextAlign.center,
            style: AppTheme.sectionTitle,
            semanticsLabel: _text('ซื้อเพิ่ม ${shown.boughtSets} บัญชี',
                '${shown.boughtSets} extra accounts'),
          )),
        ),
        PostDeePressFeedback(
          child: IconButton.outlined(
            key: const ValueKey('extra-account-sets-increase'),
            onPressed: locked || index >= products.length - 1
                ? null
                : () => _step(status, 1),
            icon: const Icon(Icons.add_rounded),
            tooltip: _text('เพิ่มจำนวน', 'More accounts'),
          ),
        ),
      ],
    );
    final notes = <Widget>[
      if (shown.current)
        PostDeeBalancedWrap(child: Text(_text('ใช้อยู่', 'Current'),
            key: const ValueKey('extra-account-sets-current'),
            style: AppTheme.captionText.copyWith(
                color: AppTheme.accentCyanInk, fontWeight: FontWeight.w600))),
      if (paidQuantity != null && shown.boughtSets < paidQuantity)
        PostDeeBalancedWrap(child: Text(_text('เริ่มในรอบบิลถัดไป', 'Starts at your next renewal'),
            key: const ValueKey('extra-account-sets-next-renewal'),
            style:
                AppTheme.captionText.copyWith(color: AppTheme.textSecondary))),
      // Only lowering is possible at the maximum, so it stays in view.
      if (status.lowerOnly ||
          (index == products.length - 1 && shown.totalSets >= status.maxSets))
        PostDeeBalancedWrap(child: Text(
            keepWordsTogether(_text('ครบจำนวนสูงสุด ${status.maxSets} บัญชีแล้ว',
                'You have the maximum: ${status.maxSets} accounts.')),
            key: const ValueKey('extra-account-sets-at-max'),
            style:
                AppTheme.captionText.copyWith(color: AppTheme.textSecondary))),
    ];
    return Padding(
      key: const ValueKey('extra-account-sets-stepper'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: LayoutBuilder(builder: (context, constraints) {
        // Large text or a narrow phone puts the buttons under the label.
        final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4 ||
            constraints.maxWidth < 280;
        final head = stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label,
                  const SizedBox(height: AppTheme.spaceSm),
                  Align(alignment: Alignment.center, child: controls),
                ],
              )
            : Row(children: [
                Expanded(child: label),
                const SizedBox(width: AppTheme.spaceSm),
                controls,
              ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            head,
            if (notes.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spaceXs),
              ...notes,
            ],
          ],
        );
      }),
    );
  }

  /// The store's number for [boughtSets], when every quantity up to it has
  /// one in the same currency as the first.
  List<double>? _storeAmounts(ExtraAccountSetsOffer offer, int boughtSets) {
    final amounts = <double>[];
    String? currency;
    for (var n = 1; n <= boughtSets; n++) {
      final product = offer.status.productFor(n);
      final quote = product == null ? null : offer.quotes[product.productId];
      final amount = quote?.amount;
      if (quote == null || amount == null) return null;
      currency ??= quote.currencyCode;
      if (quote.currencyCode != currency) return null;
      amounts.add(amount);
    }
    return amounts;
  }

  /// One line per account: the plan's own, then each bought one at the
  /// store's price difference, accounts from the third bought one on grouped
  /// as "k × price" when they cost the same. Amounts are left out when the
  /// store did not give them.
  List<Widget> _breakdownRows(
      ExtraAccountSetsOffer offer, ExtraAccountSetsProduct shown) {
    final included = shown.totalSets - shown.boughtSets;
    final rows = <Widget>[
      _BreakdownRow(
        key: const ValueKey('extra-account-sets-breakdown-included'),
        label: included <= 1
            ? _text('บัญชีที่ 1 (มากับแพ็กเกจ)', 'Account 1 (with your plan)')
            : _text('บัญชีที่ 1–$included (มากับแพ็กเกจ)',
                'Accounts 1–$included (with your plan)'),
        value: '0',
      ),
    ];
    final amounts = _storeAmounts(offer, shown.boughtSets);
    final first = offer.status.productFor(1);
    final template = first == null ? null : offer.priceFor(first);
    // Each bought account's price: what its quantity adds to the one before.
    final steps = amounts == null
        ? null
        : [
            for (var j = 0; j < amounts.length; j++)
              amounts[j] - (j == 0 ? 0 : amounts[j - 1]),
          ];
    String? money(double amount) => template == null
        ? null
        : formatStorePriceLike(template, (amount * 100).round() / 100);
    String accountLabel(int number) =>
        _text('บัญชีที่ $number', 'Account $number');
    for (var j = 1; j <= shown.boughtSets && j <= 2; j++) {
      final number = included + j;
      rows.add(_BreakdownRow(
        key: ValueKey('extra-account-sets-breakdown-$number'),
        label: accountLabel(number),
        value: j == 1 && template != null
            ? template
            : steps == null
                ? null
                : money(steps[j - 1]),
      ));
    }
    if (shown.boughtSets >= 3) {
      final from = included + 3;
      final to = included + shown.boughtSets;
      final rest = steps?.sublist(2);
      final each = rest == null ? null : (rest.first * 100).round() / 100;
      final same = rest != null &&
          rest.every((step) => ((step * 100).round() / 100) == each);
      final count = to - from + 1;
      final eachText = same && each != null ? money(each) : null;
      final label = count == 1
          ? accountLabel(from)
          : eachText != null
              ? _text('บัญชีที่ $from–$to ($count × $eachText)',
                  'Accounts $from–$to ($count × $eachText)')
              : _text('บัญชีที่ $from–$to', 'Accounts $from–$to');
      rows.add(_BreakdownRow(
        key: ValueKey('extra-account-sets-breakdown-$from'),
        label: label,
        value: rest == null ? null : money(rest.fold(0.0, (a, b) => a + b)),
      ));
    }
    final price = offer.priceFor(shown);
    rows.add(_BreakdownRow(
      key: const ValueKey('extra-account-sets-total'),
      label: _text('รวม ${shown.totalSets} บัญชี',
          'Total ${shown.totalSets} accounts'),
      value: price == null
          ? _text('ยังโหลดราคาไม่ได้', 'Price not loaded')
          : _text('$price/เดือน', '$price/month'),
      strong: true,
      muted: price == null,
    ));
    return rows;
  }

  Widget _buildOffer(ExtraAccountSetsOffer offer) {
    final status = offer.status;
    // While this sheet's own purchase runs, its progress text speaks for it.
    final pending = _service.hasPendingPurchase && !_purchasing;
    final current = status.currentProduct;
    final shown = status.canBuy ? _shownProduct(status) : null;
    final canPress = !_busy &&
        !pending &&
        status.canBuy &&
        shown != null &&
        !shown.current &&
        offer.priceFor(shown) != null;
    final children = <Widget>[
      if (pending) ...[
        PostDeeNotice(
          key: const ValueKey('extra-account-sets-pending'),
          message: keepWordsTogether(_pendingText),
          icon: Icons.hourglass_top_rounded,
          color: AppTheme.warning,
        ),
        const SizedBox(height: AppTheme.spaceSm),
        PostDeePressFeedback(
          child: OutlinedButton(
            key: const ValueKey('extra-account-sets-check-again'),
            onPressed: _busy ? null : _checkAgain,
            child: PostDeeBalancedWrap(child: Text(_text('ตรวจสอบอีกครั้ง', 'Check again'))),
          ),
        ),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      if (status.boughtSets > 0 || status.paidSets > 0) ...[
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(extraAccountSetsSummaryText(context,
              status.accountSetLimit, status.includedSets, status.boughtSets)),
          key: const ValueKey('extra-account-sets-summary'),
          style: AppTheme.labelText,
        )),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      if (status.ineligibleReason ==
          ExtraAccountSetsIneligibleReason.salesClosed)
        // Paused for everyone: a label where the buy button would be.
        PlanSalesClosedLabel(
          key: const ValueKey('extra-account-sets-paused'),
          label: extraAccountSetsPausedLabel(context),
          buttonKey: const ValueKey('extra-account-sets-paused-label'),
        )
      else if (!status.canBuy || shown == null)
        PostDeeNotice(
          key: const ValueKey('extra-account-sets-ineligible'),
          message: keepWordsTogether(_ineligibleText(status)),
          icon: Icons.info_outline,
          subtle: true,
        )
      else ...[
        _GroupCard(children: [
          _buildStepper(offer, shown, pending),
          Padding(
            key: const ValueKey('extra-account-sets-breakdown'),
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, row) in _breakdownRows(offer, shown).indexed)
                  ...[
                    if (index > 0) const SizedBox(height: AppTheme.spaceSm),
                    row,
                  ],
              ],
            ),
          ),
        ]),
        if (!offer.storeAvailable) ...[
          const SizedBox(height: AppTheme.spaceMd),
          PostDeeNotice(
            key: const ValueKey('extra-account-sets-store-error'),
            message: keepWordsTogether(_text(
                'โหลดราคาไม่ได้ กรุณาลองใหม่',
                'Could not load prices. Please try again.')),
            icon: Icons.storefront_outlined,
            color: AppTheme.warning,
            actionLabel: _text('ลองใหม่', 'Try again'),
            onAction: _busy ? null : _load,
          ),
        ],
      ],
      if (_message != null) ...[
        const SizedBox(height: AppTheme.spaceMd),
        PostDeeNotice(
          key: const ValueKey('extra-account-sets-message'),
          message: keepWordsTogether(_message!),
          actionLabel: _offerCheck
              ? _text('ตรวจสอบอีกครั้ง', 'Check again')
              : _offerManage
                  ? _text('จัดการ', 'Manage')
                  : null,
          onAction: _offerCheck
              ? _checkAgain
              : _offerManage
                  ? _manage
                  : null,
        ),
      ],
      if (status.canBuy && shown != null) ...[
        const SizedBox(height: AppTheme.spaceLg),
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('extra-account-sets-buy'),
            onPressed: canPress ? () => _buyShown(shown) : null,
            child: _busy && !pending
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : PostDeeOneLine(
                    child: Text(current == null && !status.lowerOnly
                        ? _text('สมัคร', 'Subscribe')
                        : _text('เปลี่ยนจำนวนบัญชี',
                            'Change number of accounts')),
                  ),
          ),
        ),
        if (_purchasing) ...[
          const SizedBox(height: AppTheme.spaceSm),
          _buildPurchaseProgress(),
        ],
      ],
      const SizedBox(height: AppTheme.spaceMd),
      PostDeeBalancedWrap(child: Text(
        keepWordsTogether(_text(
            'ต่ออายุอัตโนมัติทุกเดือนจนกว่าคุณจะยกเลิก โดยยกเลิกได้ทุกเมื่อในร้านค้าแอป เพิ่มจำนวนมีผลทันทีและร้านค้าแอปคิดเฉพาะส่วนต่าง ลดจำนวนจะเริ่มในรอบบิลถัดไป',
            'Renews automatically every month until you cancel. Cancel any time in the app store. More accounts start now and the app store charges only the difference; fewer accounts start at your next renewal.')),
        key: const ValueKey('extra-account-sets-terms'),
        style: AppTheme.captionText,
      )),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('extra-account-sets-manage'),
          onPressed: _manage,
          child: PostDeeBalancedWrap(child: Text(_text(
              'จัดการในร้านค้าแอป', 'Manage in the app store'))),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// What the running purchase is doing, under the button, so the wait for
  /// PostDee's confirmation never looks stuck.
  Widget _buildPurchaseProgress() {
    final lines = [
      switch (_progress) {
        _PurchaseProgress.openingPayment =>
          _text('กำลังเปิดหน้าชำระเงิน...', 'Opening payment...'),
        _PurchaseProgress.confirmingPayment => _text(
            'ชำระเงินแล้ว กำลังยืนยันบัญชีที่ซื้อ...',
            'Payment received. Confirming your accounts...'),
        _PurchaseProgress.confirmingChange => _text(
            'กำลังยืนยันการเปลี่ยนจำนวนบัญชี...',
            'Confirming your account change...'),
      },
      if (_slowConfirmation)
        _text('อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ',
            "This can take a moment. Please don't buy again."),
    ];
    return Semantics(
      key: const ValueKey('extra-account-sets-progress'),
      liveRegion: true,
      child: Column(
        children: [
          for (final (index, line) in lines.indexed) ...[
            if (index > 0) const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(line),
              textAlign: TextAlign.center,
              style: AppTheme.captionText,
            )),
          ],
        ],
      ),
    );
  }

  /// Buys the quantity on the stepper.
  Future<void> _buyShown(ExtraAccountSetsProduct shown) {
    _selected = shown.boughtSets;
    return _buy();
  }
}

/// The step of a purchase started from the sheet.
enum _PurchaseProgress { openingPayment, confirmingPayment, confirmingChange }

/// The stepper and the price lines in one card with a hairline divider.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: AppTheme.spaceLg,
                  endIndent: AppTheme.spaceLg,
                  color: AppTheme.borderSoft,
                ),
              children[index],
            ],
          ],
        ),
      );
}

/// One line of the price breakdown: what it is, and its price when known.
class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.muted = false,
  });

  final String label;
  final String? value;
  final bool strong;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final style = strong ? AppTheme.bodyStrong : AppTheme.labelText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: PostDeeBalancedWrap(child: Text(keepWordsTogether(label), style: style)),
        ),
        if (value != null) ...[
          const SizedBox(width: AppTheme.spaceSm),
          Flexible(
            flex: 2,
            child: PostDeeBalancedWrap(child: Text(
              keepWordsTogether(value),
              textAlign: TextAlign.end,
              style: style.copyWith(color: muted ? AppTheme.textMuted : null),
            )),
          ),
        ],
      ],
    );
  }
}
