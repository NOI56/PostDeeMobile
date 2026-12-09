import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Phone verification in a country where Google Play sells PostDee plans but
/// no verification SMS is sent (`phoneSaleOnlyCountryPrefixes`, owner
/// decision 2026-12-10): the free credits are not offered there, and the
/// button opens the plans page so the seller is not left at a dead end.
class PhoneSaleOnlyNotice extends StatelessWidget {
  const PhoneSaleOnlyNotice({
    super.key,
    required this.message,
    required this.plansLabel,
    required this.onOpenPlans,
  });

  final String message;
  final String plansLabel;

  /// Null while a code is being sent.
  final VoidCallback? onOpenPlans;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('phone-verification-sale-only'),
      padding: const EdgeInsets.all(AppTheme.spaceMd),
      decoration: BoxDecoration(
        color: AppTheme.mint,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(
            child: Text(
              message,
              style: TextStyle(
                fontSize: AppTheme.fontBody,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PostDeePressFeedback(
              child: OutlinedButton(
                key: const ValueKey('phone-verification-see-plans'),
                onPressed: onOpenPlans,
                child: PostDeeBalancedWrap(child: Text(plansLabel)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
