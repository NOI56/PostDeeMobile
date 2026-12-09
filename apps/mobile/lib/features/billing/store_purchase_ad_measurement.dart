import 'dart:async';

import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

import '../../core/monitoring/postdee_ad_measurement.dart';

/// Records a finished store purchase for TikTok ad measurement, which does
/// nothing unless a store build turned it on. Google Play products arrive as
/// `product:basePlan`; only the product part is sent.
void logStorePurchaseForAds(
  purchases.StoreProduct product, {
  PostDeeAdMeasurement? measurement,
}) {
  unawaited((measurement ?? PostDeeAdMeasurement.instance).logPurchase(
    productId: product.identifier.split(':').first,
    price: product.price,
    currencyCode: product.currencyCode,
  ));
}
