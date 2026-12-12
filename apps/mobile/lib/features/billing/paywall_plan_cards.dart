part of 'paywall_screen.dart';

// The plan cards of the plans page: what each plan lists and in which order
// (owner, 2026-12-09). Every paid card has the same rows in the same order,
// so the cards compare row by row: post credits, AI caption credits,
// schedule-ahead days, store links, the plan's perks, then extra accounts.

class _PlanFeature {
  const _PlanFeature(this.text, {this.included = true, this.detail});

  final String text;

  /// A quieter line under [text], already in the reader's language (what an
  /// extra account holds, under "buy up to N").
  final String? detail;

  /// Limitations render with a gray dash — never a green check, per the
  /// design handoff.
  final bool included;
}

class _PlanOption {
  const _PlanOption({
    required this.id,
    required this.name,
    required this.price,
    required this.features,
    this.subtitle,
    this.priceDetail,
    this.subscribeLabel = '',
    this.isCurrent = false,
    this.isRecommended = false,
    this.salesClosed = false,
  });

  final String id;
  final String name;

  /// One quiet line under [name] saying who the plan is for (the website's
  /// `plan.*.who`), as Thai app copy translated by [_PaywallText].
  final String? subtitle;

  /// The amount the store bills, always the most prominent price.
  final String price;

  /// Smaller secondary line under a yearly price (per-month average and
  /// saving), never more prominent than [price].
  final String? priceDetail;
  final String subscribeLabel;
  final List<_PlanFeature> features;
  final bool isCurrent;
  final bool isRecommended;

  /// Not taking new members now (paused or full): the card keeps its
  /// benefits and shows [PlanSalesClosedLabel] instead of its button.
  final bool salesClosed;
}

/// Monthly post credits, monthly AI caption credits and store links of each
/// paid plan (2026-12-09). Schedule-ahead days come from
/// [postScheduleDaysByPlan].
const _paidPlanCardNumbers = <String, ({int posts, int captions, int links})>{
  'STARTER': (posts: 120, captions: 50, links: 7),
  'PRO': (posts: 250, captions: 120, links: 20),
  'BUSINESS': (posts: 700, captions: 220, links: 50),
};

/// Store links on the free Basic plan.
const _basicPlanLinks = 2;

/// The daily limit shown once under the cards; it applies to every plan.
const _dailyPostLimitNote =
    'ทุกแพ็กเกจ แต่ละบัญชีโซเชียลโพสต์ได้วันละไม่เกิน 15 โพสต์ต่อช่องทาง';

/// The explanation of a post credit above (phone) or below (website) the
/// plans.
const _postCreditExplainer =
    '1 เครดิตโพสต์ = 1 คลิปลง 1 ช่องทาง เช่น คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต';

// English for the fixed Thai lines above and on the cards; spread into
// `_englishPaywallMessages`.
const _englishPlanCardMessages = <String, String>{
  'ลองใช้ก่อน': 'Try it out',
  'ร้านที่เริ่มลงคลิปทุกวัน': 'Shops posting every day',
  'ร้านที่ลงหลายคลิปต่อวัน': 'Shops posting several clips a day',
  'ร้านที่ลงคลิปเยอะทุกวัน': 'Shops posting a lot every day',
  'ตั้งเวลาไม่ได้': 'No scheduling',
  'สถิติโพสต์: ยอดวิว ไลก์ คอมเมนต์ และแชร์':
      'Post stats: views, likes, comments and shares',
  'ธีมลิงก์ร้าน 3D การ์ตูน และพรีเมียม':
      'Store link themes: 3D, Cartoon and Premium',
  'ทุกอย่างใน Starter': 'Everything in Starter',
  'ทุกอย่างใน Pro': 'Everything in Pro',
  _dailyPostLimitNote:
      'On every plan, each social account can post up to 15 times a day per channel.',
  _postCreditExplainer:
      '1 post credit = 1 clip to 1 channel. One clip to 3 channels uses 3 credits.',
};

extension _PaywallPlanCards on _PaywallScreenState {
  List<_PlanOption> get _plans {
    final period = _effectivePeriod;
    final yearly = period == SubscriptionBillingPeriod.yearly;
    _PlanOption paid(
      String id,
      String name,
      String monthlyProductId, {
      required String subtitle,
      required List<_PlanFeature> perks,
      bool isRecommended = false,
    }) =>
        _PlanOption(
          id: id,
          name: name,
          subtitle: subtitle,
          price: yearly ? _yearlyPrice(id) : _price(monthlyProductId),
          priceDetail: yearly ? _yearlyPriceDetail(id) : null,
          subscribeLabel: _subscribeLabel(id, name, period),
          isCurrent: _isCurrentOffer(id, period),
          isRecommended: isRecommended,
          salesClosed: !_planSaleOpen(id),
          features: [
            ..._paidPlanRows(id.toUpperCase()),
            ...perks,
            if (_extraAccountsFeature(id.toUpperCase()) case final feature?)
              feature,
          ],
        );

    return [
      _PlanOption(
        id: 'basic',
        name: 'Basic',
        subtitle: 'ลองใช้ก่อน',
        price: _paywallText(context, 'ฟรี', 'Free'),
        isCurrent: _isCurrentOffer('basic', period),
        features: [
          // One-time welcome credits (2026-12-07); the server's offer, or
          // the default one from an older server.
          _PlanFeature(freeWelcomePlanFeatureText(
              postDeeLanguageCode(context), _subscription?.freeWelcome)),
          // Only while the free plan posts through its own service.
          if (freePlanPlatformsList(_subscription, _platformLabel)
              case final platforms?)
            _PlanFeature(_paywallText(context, 'โพสต์ได้เฉพาะ $platforms',
                'Posts to $platforms only')),
          _storeLinksFeature(_basicPlanLinks),
          const _PlanFeature('ตั้งเวลาไม่ได้', included: false),
        ],
      ),
      paid(
        'starter',
        'Starter',
        _service.starterProductId,
        subtitle: 'ร้านที่เริ่มลงคลิปทุกวัน',
        perks: [
          if (paidPlanExtraPlatformsList(_subscription, _platformLabel)
              case final platforms?)
            _PlanFeature(_paywallText(context,
                'โพสต์ได้ทุกช่องทาง รวม $platforms',
                'Posts to every channel, including $platforms')),
          if (_subscription?.postStats.enabled == true)
            const _PlanFeature('สถิติโพสต์: ยอดวิว ไลก์ คอมเมนต์ และแชร์'),
          const _PlanFeature('ธีมลิงก์ร้าน 3D การ์ตูน และพรีเมียม'),
        ],
      ),
      paid(
        'pro',
        'Pro',
        _service.productId,
        subtitle: 'ร้านที่ลงหลายคลิปต่อวัน',
        isRecommended: true,
        perks: const [_PlanFeature('ทุกอย่างใน Starter')],
      ),
      if (_showsBusinessPlan)
        paid(
          'business',
          'Business',
          _service.businessProductId,
          subtitle: 'ร้านที่ลงคลิปเยอะทุกวัน',
          perks: const [_PlanFeature('ทุกอย่างใน Pro')],
        ),
    ];
  }

  /// The rows every paid card starts with, in this order: post credits, AI
  /// caption credits, schedule-ahead days and store links.
  List<_PlanFeature> _paidPlanRows(String plan) {
    final numbers = _paidPlanCardNumbers[plan]!;
    final days = postScheduleDaysByPlan[plan]!;
    return [
      _PlanFeature(_paywallText(context, 'เครดิตโพสต์ ${numbers.posts} ต่อเดือน',
          '${numbers.posts} post credits a month')),
      _PlanFeature(_paywallText(
          context,
          'เครดิตแคปชั่น AI ${numbers.captions} ต่อเดือน',
          '${numbers.captions} AI caption credits a month')),
      _PlanFeature(_paywallText(context, 'ตั้งเวลาล่วงหน้าได้ $days วัน',
          'Schedule up to $days days ahead')),
      _storeLinksFeature(numbers.links),
    ];
  }

  _PlanFeature _storeLinksFeature(int links) => _PlanFeature(_paywallText(
      context, 'ลิงก์ร้าน $links ลิงก์', 'Store link: $links links'));

  /// How many more accounts [plan] can buy, from the server's
  /// `extraAccountSetsByPlan` (2026-12-09+): "buy up to N" for a plan that
  /// can, a greyed "cannot buy" line for one that cannot. Null without the
  /// field (older servers, or extra accounts switched off), so the cards
  /// stay as before.
  _PlanFeature? _extraAccountsFeature(String plan) {
    final most = _subscription?.extraAccountSetsByPlan?[plan];
    if (most == null) return null;
    if (most <= 0) {
      return _PlanFeature(
          _paywallText(context, 'ซื้อบัญชีเพิ่มไม่ได้', 'Cannot buy more accounts'),
          included: false);
    }
    return _PlanFeature(
        most == 1
            ? _paywallText(
                context, 'ซื้อบัญชีเพิ่มได้ 1 บัญชี', 'Buy up to 1 more account')
            : _paywallText(context, 'ซื้อบัญชีเพิ่มได้ $most บัญชี',
                'Buy up to $most more accounts'),
        detail: _extraAccountHolds);
  }

  /// What an extra account holds, so a new member sees the separate
  /// calendar and stats before buying (owner, 2026-12-13). Post stats are
  /// named only while the server has them on, as the Starter card does.
  String get _extraAccountHolds => _subscription?.postStats.enabled == true
      ? _paywallText(
          context,
          'แต่ละบัญชีมีช่องทาง ปฏิทินโพสต์ และสถิติโพสต์ของตัวเอง',
          'Each account has its own channels, post calendar and post stats')
      : accountSetHoldsText(context);
}
