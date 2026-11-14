# Yearly billing for Starter, Pro and Business (2026-11-14)

Baseline: `origin/main` `a97c61d0`. Branch `claude/yearly-plans`.

## Owner decisions (2026-11-14)

- Every paid plan (Starter, Pro, Business) gets a yearly option next to the monthly one.
  Basic stays free.
- Yearly discount: about 17%, "two months free": the yearly reference price is 10 × the
  monthly reference price. Thailand reference prices: Starter 1,990 THB/year, Pro
  2,990 THB/year, Business 3,990 THB/year (monthly 199 / 299 / 399). Real prices in every
  country come from App Store / Google Play product metadata; the app computes the saving from
  those store prices, never from hard-coded amounts. Apple price points may land slightly away
  from these numbers.
- Switching between monthly and yearly of the same plan, and moving to a lower plan, takes
  effect when the current paid period ends. Moving to a higher plan takes effect immediately
  (the store charges the prorated difference). This is the same on Android and iPhone.
- The plans page opens on the monthly tab; a member whose current subscription is yearly sees
  the yearly tab first.

## Why the existing code needs more than a new product id

- Quotas need no change. Included post units and AI captions are counted per UTC calendar month
  (`monthKey`, `readMonthlyAddonWindow`, `readUtcMonthBounds`), not per billing period, so a
  yearly member gets a fresh allowance every month. Add-on credits never expire.
- The API maps products to plans by exact id and only knows the monthly ids. A yearly product
  would fall through to the entitlement fallback, which the webhook code warns can relabel an
  old receipt. Google Play ids configured in RevenueCat after February 2023 also arrive as
  `<subscription_id>:<base_plan_id>`.
- On Android only the Business upgrade passes `StoreProductChangeInfo`. Starter/Pro checkouts
  use a plain purchase, so a paid member who buys another product starts a second,
  parallel subscription. Monthly ↔ yearly switching needs the replacement path for every paid
  product. iOS replaces products automatically when all six products share one subscription
  group.

## Design

### Product identifiers

| Plan | Monthly (existing) | Yearly (new) | Entitlement |
| --- | --- | --- | --- |
| Starter | `postdee_starter_monthly` | `postdee_starter_yearly` | `starter` |
| Pro | `postdee_pro_monthly` | `postdee_pro_yearly` | `pro` |
| Business | `postdee_business_monthly` | `postdee_business_yearly` | `business` |

API config (optional; the defaults above apply when unset, so Staging needs no new value when
the store products use these ids): `REVENUECAT_STARTER_YEARLY_PRODUCT_ID`,
`REVENUECAT_PRO_YEARLY_PRODUCT_ID`, `REVENUECAT_BUSINESS_YEARLY_PRODUCT_ID`. Mobile build
defines: `STORE_STARTER_YEARLY_PRODUCT_ID`, `STORE_PRO_YEARLY_PRODUCT_ID`,
`STORE_BUSINESS_YEARLY_PRODUCT_ID`. The legacy direct-store path (`BILLING_PROVIDER=store`,
`POST /billing/store/verify`, refused in production) stays monthly-only.

### API

- `subscriptionProductCatalog.ts` maps a RevenueCat product id (monthly or yearly, with or
  without a Google Play `:<base_plan_id>` suffix) to `{ plan, period }`.
- Webhook `planForRevenueCatEvent` and `selectRevenueCatPaidEntitlement` (restore, transfer,
  reconciliation) use it. Product id still wins over entitlement ids.
- Plan-change reconciliation. When a RevenueCat subscriber client is configured
  (`REVENUECAT_REST_API_V1_KEY`), these events resolve the member's strongest active
  entitlement from a fresh subscriber snapshot instead of trusting the event's product:
  `PRODUCT_CHANGE`, `EXPIRATION`, and any event whose plan differs from the member's current
  purchased paid plan. This keeps an old monthly product's late event from cancelling or
  relabelling the yearly product that replaced it. The existing Business rules (reconcile, or
  `502` retry when no client is configured) are unchanged; without a client the Starter/Pro
  behaviour is unchanged.
- `GET /billing/subscription` is unchanged. The server does not store the billing period.

### Mobile

- `StoreSubscriptionService.startSubscription(productId)` handles all six products. With the
  RevenueCat change-capable gateway it:
  1. checks the server's purchased plan and the SDK's single active subscription agree (same
     store, purchased, one of the two products of that plan), otherwise asks for restore;
  2. fresh purchase when there is no paid subscription;
  3. higher plan → immediate (Android `chargeProratedPrice`), same plan other period or lower
     plan → next renewal (Android `deferred`); iOS buys the product and the subscription group
     applies the same timing;
  4. never retries a refused change as a new purchase.
  The old Starter/Pro/Business entry points delegate to it; gateways without the capability
  keep their old behaviour (yearly is hidden for them).
- Paywall: Monthly / Yearly switch, shown only when yearly products load from the store. The
  yearly card shows the store's yearly price as the main price, then a smaller line with the
  store's per-month average and "save N%" computed from the two store prices (same currency
  only). The billed yearly amount stays the most prominent price (Google Play subscriptions
  policy; App Store guideline 3.1.2). Renewal and change-timing notes sit under the plans.

### Deployment order

1. API (accepts yearly ids; harmless before the products exist).
2. Mobile build (switch stays hidden until yearly products load from the store).
3. Owner creates the yearly products in Google Play Console and App Store Connect, attaches
   them to the same RevenueCat entitlements and adds them to the offering.
4. Sandbox purchase tests on a real device: fresh yearly, monthly → yearly, yearly → monthly,
   upgrade, downgrade, cancel, restore, refund.

Rollback: hide the products in the stores; the API mapping can stay.
