import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart' show localizePaywallMessage;
import '../billing/store_extra_account_sets_service.dart';
import '../billing/store_subscription_service.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_skeleton.dart';

/// Opens a store's own page, for example its subscription management.
typedef StoreManagementLauncher = Future<bool> Function(Uri uri);

/// The device store's subscription management page. iPhone copy and links
/// name only Apple's store.
Uri storeSubscriptionManagementUri([TargetPlatform? platform]) =>
    Uri.parse((platform ?? defaultTargetPlatform) == TargetPlatform.iOS
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions');

/// Opens the device store's subscription management, and says so when it
/// cannot. Returns whether it opened.
Future<bool> openStoreSubscriptionManagement(BuildContext context,
    {StoreManagementLauncher? launch}) async {
  final uri = storeSubscriptionManagementUri(Theme.of(context).platform);
  var opened = false;
  try {
    opened = await (launch?.call(uri) ??
        launchUrl(uri, mode: LaunchMode.externalApplication));
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(postDeeText(
            context,
            'เปิดหน้าจัดการการสมัครไม่ได้ กรุณาเปิดจากการตั้งค่าร้านค้า',
            'Could not open subscription management. Open it from your store settings.'))));
  }
  return opened;
}

/// "4 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 2", shared by Connect channels and the
/// sheet so both count sets the same way.
String extraAccountSetsSummaryText(
        BuildContext context, int total, int included, int bought) =>
    postDeeText(context, '$total ชุด: ในแพ็กเกจ $included + ซื้อเพิ่ม $bought',
        '$total sets: $included in plan + $bought extra');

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

  StoreExtraAccountSetsService get _service => widget.service;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  @override
  void initState() {
    super.initState();
    _load();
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
    });
    try {
      final result = await _service.purchase(boughtSets);
      if (mounted) Navigator.of(context).pop(result);
      return;
    } on StoreSubscriptionPurchaseCancelledException {
      // The member closed the store's sheet; nothing to say.
    } on AuthSessionChangedException {
      if (mounted) Navigator.of(context).pop();
      return;
    } catch (error) {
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
        fallbackMessage: _text('โหลดชุดบัญชีไม่สำเร็จ กรุณาลองใหม่',
            'Could not load account sets. Please try again.'));
  }

  String _failureText(ExtraAccountSetsFailure failure) => switch (failure) {
        ExtraAccountSetsFailure.notAvailable => _text(
            'ตัวเลือกนี้ซื้อไม่ได้แล้ว กรุณาเลือกใหม่',
            'This option is no longer available. Please choose again.'),
        ExtraAccountSetsFailure.alreadyCurrent => _text(
            'คุณใช้จำนวนชุดนี้อยู่แล้ว',
            'You already have this number of sets.'),
        ExtraAccountSetsFailure.storeUnavailable => _text(
            'อุปกรณ์นี้ยังซื้อผ่านร้านค้าไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้า',
            'Store purchases are unavailable on this device. Check your store settings.'),
        ExtraAccountSetsFailure.priceMissing => _text(
            'ยังโหลดราคาจากร้านค้าไม่ได้ กรุณาลองใหม่',
            'Could not load the store price. Please try again.'),
        ExtraAccountSetsFailure.storeMismatch => _text(
            'ข้อมูลในร้านค้ายังไม่ตรงกับ PostDee กรุณาตรวจสอบอีกครั้งก่อนซื้อ',
            'The store and PostDee do not match yet. Check again before buying.'),
        ExtraAccountSetsFailure.multipleInStore => _text(
            'มีการสมัครชุดบัญชีเพิ่มมากกว่า 1 รายการในร้านค้า กรุณายกเลิกรายการที่ไม่ใช้ในร้านค้าก่อน',
            'More than one extra set subscription is active in the store. Cancel the one you do not use in the store first.'),
        ExtraAccountSetsFailure.busy => _text(
            'กำลังเริ่มการซื้อ กรุณารอสักครู่',
            'A purchase is starting. Please wait.'),
        ExtraAccountSetsFailure.confirmationPending => _pendingText,
        ExtraAccountSetsFailure.notConfigured => _text(
            'ยังซื้อชุดเพิ่มไม่ได้ตอนนี้ กรุณาลองใหม่ภายหลัง',
            'Extra sets cannot be bought right now. Please try again later.'),
        ExtraAccountSetsFailure.accountDeletion => _text(
            'บัญชีนี้กำลังถูกลบ จึงซื้อเพิ่มไม่ได้',
            'This account is being deleted, so nothing can be bought.'),
      };

  String get _pendingText => _text(
      'ร้านค้ารับการซื้อแล้ว แต่ PostDee ยังยืนยันไม่เสร็จ กรุณาตรวจสอบอีกครั้งโดยไม่ต้องซื้อซ้ำ',
      'The store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.');

  String _ineligibleText(ExtraAccountSetsStatus status) =>
      switch (status.ineligibleReason) {
        ExtraAccountSetsIneligibleReason.basicPlan => _text(
            'แพ็กเกจ Basic ซื้อชุดเพิ่มไม่ได้ สมัครแพ็กเกจก่อนแล้วกลับมาเพิ่มชุด',
            'The Basic plan cannot add sets. Subscribe to a plan first, then add sets.'),
        ExtraAccountSetsIneligibleReason.trialOnly => _text(
            'ช่วงทดลองใช้ยังซื้อชุดเพิ่มไม่ได้ สมัครแพ็กเกจก่อนแล้วกลับมาเพิ่มชุด',
            'Sets cannot be added during a trial. Subscribe to a plan first, then add sets.'),
        ExtraAccountSetsIneligibleReason.atMaximum => _text(
            'คุณมีครบ ${status.maxSets} ชุดแล้ว',
            'You already have the most sets: ${status.maxSets}.'),
        _ => _text('ยังซื้อชุดเพิ่มไม่ได้ตอนนี้ กรุณาลองใหม่ภายหลัง',
            'Extra sets cannot be bought right now. Please try again later.'),
      };

  String _optionTitle(ExtraAccountSetsProduct product) => product.boughtSets == 1
      ? _text('ซื้อเพิ่ม 1 ชุด', '1 extra set')
      : _text('ซื้อเพิ่ม ${product.boughtSets} ชุด',
          '${product.boughtSets} extra sets');

  Future<void> _manage() => openStoreSubscriptionManagement(context,
      launch: widget.launchStoreManagement);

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
              title: _text('เพิ่มชุดบัญชี', 'Add account sets'),
              subtitle: keepWordsTogether(_text(
                  'แต่ละชุดเชื่อม TikTok, YouTube, Instagram และ Facebook ได้อย่างละ 1 บัญชี',
                  'Each set connects one TikTok, YouTube, Instagram and Facebook account.')),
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
        label: _text('กำลังโหลดชุดบัญชี', 'Loading account sets'),
        child: _OptionsCard(children: [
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

  Widget _buildOffer(ExtraAccountSetsOffer offer) {
    final status = offer.status;
    final pending = _service.hasPendingPurchase;
    final current = status.currentProduct;
    final selected = _selected;
    final selectedProduct = selected == null ? null : status.productFor(selected);
    final canPress = !_busy &&
        !pending &&
        status.canBuy &&
        selectedProduct != null &&
        !selectedProduct.current &&
        offer.priceFor(selectedProduct) != null;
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
            child: Text(_text('ตรวจสอบอีกครั้ง', 'Check again')),
          ),
        ),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      if (status.boughtSets > 0 || status.paidSets > 0) ...[
        Text(
          keepWordsTogether(extraAccountSetsSummaryText(context,
              status.accountSetLimit, status.includedSets, status.boughtSets)),
          key: const ValueKey('extra-account-sets-summary'),
          style: AppTheme.labelText,
        ),
        const SizedBox(height: AppTheme.spaceMd),
      ],
      if (!status.canBuy)
        PostDeeNotice(
          key: const ValueKey('extra-account-sets-ineligible'),
          message: keepWordsTogether(_ineligibleText(status)),
          icon: Icons.info_outline,
          subtle: true,
        )
      else ...[
        _OptionsCard(children: [
          for (final product in status.products)
            _OptionRow(
              key: ValueKey('extra-account-sets-option-${product.boughtSets}'),
              title: _optionTitle(product),
              total: _text('รวม ${product.totalSets} ชุด',
                  'Total ${product.totalSets} sets'),
              price: switch (offer.priceFor(product)) {
                final String price => _text('$price/เดือน', '$price/month'),
                null => _text('ยังไม่มีราคาในร้านค้า', 'No store price yet'),
              },
              hasPrice: offer.priceFor(product) != null,
              currentLabel:
                  product.current ? _text('ใช้อยู่', 'Current') : null,
              note: current != null &&
                      product.boughtSets < current.boughtSets
                  ? _text('เริ่มในรอบบิลถัดไป', 'Starts at your next renewal')
                  : null,
              selected: product.boughtSets == selected,
              onTap: _busy ||
                      pending ||
                      product.current ||
                      offer.priceFor(product) == null
                  ? null
                  : () => setState(() {
                        _selected = product.boughtSets;
                        _message = null;
                      }),
            ),
        ]),
        if (!offer.storeAvailable) ...[
          const SizedBox(height: AppTheme.spaceMd),
          PostDeeNotice(
            key: const ValueKey('extra-account-sets-store-error'),
            message: keepWordsTogether(_text(
                'โหลดราคาจากร้านค้าไม่ได้ กรุณาลองใหม่',
                'Could not load prices from the store. Please try again.')),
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
      if (status.canBuy) ...[
        const SizedBox(height: AppTheme.spaceLg),
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('extra-account-sets-buy'),
            onPressed: canPress ? _buy : null,
            child: _busy && !pending
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : PostDeeOneLine(
                    child: Text(current == null
                        ? _text('สมัคร', 'Subscribe')
                        : _text('เปลี่ยนจำนวนชุด', 'Change number of sets')),
                  ),
          ),
        ),
      ],
      const SizedBox(height: AppTheme.spaceMd),
      Text(
        keepWordsTogether(_text(
            'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก ยกเลิกได้ทุกเมื่อในร้านค้า เพิ่มจำนวนมีผลทันทีและร้านค้าคิดเฉพาะส่วนต่าง ลดจำนวนจะเริ่มในรอบบิลถัดไป',
            'Renews every month until you cancel. Cancel any time in the store. More sets start now and the store charges only the difference; fewer sets start at your next renewal.')),
        key: const ValueKey('extra-account-sets-terms'),
        style: AppTheme.captionText,
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('extra-account-sets-manage'),
          onPressed: _manage,
          child: Text(_text(
              'จัดการการสมัครในร้านค้า', 'Manage subscription in the store')),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// The quantities in one card with hairline dividers.
class _OptionsCard extends StatelessWidget {
  const _OptionsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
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

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.title,
    required this.total,
    required this.price,
    required this.hasPrice,
    required this.selected,
    required this.onTap,
    this.currentLabel,
    this.note,
  });

  final String title;
  final String total;
  final String price;
  final bool hasPrice;
  final bool selected;
  final VoidCallback? onTap;
  final String? currentLabel;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final current = currentLabel;
    final note = this.note;
    final dimmed = onTap == null && current == null;
    return Semantics(
      selected: selected,
      button: true,
      enabled: onTap != null,
      child: PostDeePressFeedback(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    current != null
                        ? Icons.check_circle_outline_rounded
                        : selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked_rounded,
                    color: selected || current != null
                        ? AppTheme.accentCyanInk
                        : AppTheme.textMuted,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppTheme.spaceSm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(title,
                              style: AppTheme.bodyStrong.copyWith(
                                  color: dimmed ? AppTheme.textMuted : null)),
                          if (current != null)
                            Text(current,
                                style: AppTheme.captionText.copyWith(
                                    color: AppTheme.accentCyanInk,
                                    fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(keepWordsTogether('$total · $price'),
                          style: AppTheme.labelText.copyWith(
                              color: hasPrice ? null : AppTheme.textMuted)),
                      if (note != null)
                        Text(note,
                            style: AppTheme.captionText
                                .copyWith(color: AppTheme.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
