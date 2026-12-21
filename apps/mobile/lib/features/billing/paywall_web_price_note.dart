import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';

/// The website's plans page cannot sell plans ([PostDeeLayout.canBuyPlans]
/// is off), so every card says to see the price in the mobile app. This
/// quiet line, under the "subscribe in the mobile app" notice, says why
/// (competitor study 2026-12-22): the store shows the price in the member's
/// own currency. It names no amount, because the price differs by country.
class PaywallWebPriceNote extends StatelessWidget {
  const PaywallWebPriceNote({super.key});

  @override
  Widget build(BuildContext context) {
    if (PostDeeLayout.canBuyPlans) return const SizedBox.shrink();
    return PostDeeBalancedWrap(
      child: Text(
        keepWordsTogether(postDeeText(
            context,
            'ราคาจะแสดงเป็นเงินของประเทศคุณใน Google Play หรือ App Store ตอนสมัคร',
            "Prices appear in your country's currency on Google Play or the App Store when you subscribe.")),
        key: const ValueKey('paywall-web-price-note'),
        style: AppTheme.labelText,
      ),
    );
  }
}
