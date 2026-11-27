# Paid extra account sets

Date: 2026-11-23. Baseline: `origin/main` d3f7cf4b. Branch: `claude/extra-account-sets`.
Step 5 of `docs/superpowers/plans/2026-11-22-postproxy-switch.md`.

## Owner decisions

> Update 2026-11-24 (owner): every plan now includes exactly 1 set (BASIC,
> STARTER, PRO and BUSINESS 1), so buying is the only way to get more sets;
> the 10-set cap and the prices below are unchanged. The connections body lists
> sets 1..limit plus any set that still holds an account (no empty locked
> placeholders). Members over the new limit keep their sets connected but
> locked.

> Update 2026-11-27 (owner): Connect channels shows the account selector card
> whenever the connections answer carries the extra-sets fields, not only with
> two or more sets or while the member may buy. A member with one account on
> Basic or a trial therefore sees the card, and the "เลือกบัญชี" sheet ends with
> "สมัครแพ็กเกจเพื่อซื้อบัญชีเพิ่ม", which opens the plans. That row also shows
> when the billing answer has not arrived or failed, because a member below the
> most accounts who cannot buy is on Basic or a trial. Without the extra-sets
> fields (selling off, or multi-account off as on Production) one account still
> shows no card. The composer's "โพสต์ลงบัญชีไหน" still needs two usable
> accounts.

- A member on a paid plan can buy extra account sets as a monthly add-on: the first bought set 99 THB, the second 89 THB, each later set 79 THB. At most 10 sets in total (sets included in the plan plus bought sets). Plans keep their included sets (BASIC 1, STARTER 1, PRO 2, BUSINESS 3). BASIC cannot buy.
- Store side: one auto-renewing subscription group with 9 monthly products, one per bought quantity: 1 set 99, 2 sets 188, 3 sets 267, 4 sets 346, 5 sets 425, 6 sets 504, 7 sets 583, 8 sets 662, 9 sets 741 THB. The member moves up and down inside the group.
- Cleanup rule 4 ("bought set not renewed: delete its PostProxy group at period end", with a warning 3 days before) applies to bought sets.

Defaults chosen here (owner said "go ahead"; change them if the owner says otherwise):

- A member on a trial only (no bought plan) cannot buy sets (`TRIAL_ONLY`); trial plans still count bought sets.
- A member who pays for sets they cannot use (on BASIC, after the plan ended, or above the 10-set cap after an upgrade) sees a notice with a link to manage the store subscription. The server cannot cancel store subscriptions.
- Selling is behind a new switch `SOCIAL_EXTRA_SETS_ENABLED` (default `false`), which takes effect only with `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, RevenueCat billing and `REVENUECAT_REST_API_V1_KEY`. Production keeps it off until the real store products exist (no Play service credentials and no iOS app in RevenueCat yet). Turning it on for Staging is an owner-approved env change.

## What exists today (read before changing)

- Set limit by plan only: `apps/api/src/modules/subscriptions/subscriptionEntitlements.ts:32-58`; hard cap `maxSocialAccountSets = 3` in `socialConnections/socialConnectionStore.ts:32-36`; ranking/locking at 267-292.
- The limit is read in: `app.ts:1354-1358` (`readMemberSocialAccountLimit` → `socialConnectionRoutes.ts:293`, TikTok options, `publishingReadinessRoutes.ts:164`), `posts/postRoutes.ts:1348`, `postProxy/postProxyPublishing.ts:518`, `postProxy/postProxyScheduleGuard.ts:135`, `workers/platformPublisherFactory.ts:99`, `postProxy/postProxyGroupCleanup.ts:323-329` (`readKeptSets`), `billing/billingRoutes.ts:344`.
- `socialConnectionRoutes.ts:345-373` lists every set 1..cap when multi-account is on; raising the cap to 10 naively would show 10 chips on old builds.
- Existing add-ons are one-time top-ups (`addonProductCatalog.ts`, `addonRoutes.ts`, `MonthlyAddonPurchase`). Extra sets are subscriptions and follow the plan pattern instead: re-read the member from RevenueCat on every event.
- Plans: `subscriptionProductCatalog.ts`, `revenueCatSubscriptionPolicy.ts`, webhook `revenueCatWebhookRoutes.ts:383-418`, restore `revenueCatRestoreRoutes.ts`, transfer `revenueCatTransfer.ts`, per-user event marker `User.lastRevenueCatEvent*`.

## Breakage to fix first (A1)

Once an `extra_account_sets` entitlement exists, today's code breaks:

- Plan webhook (`revenueCatWebhookRoutes.ts:400-404`): plan expiry while extra sets stay active → 502 "Remaining entitlement is not mapped" on every retry.
- Restore (`revenueCatRestoreRoutes.ts:110-117`) → 409 `REVENUECAT_ENTITLEMENT_NOT_MAPPED`; transfer (`revenueCatTransfer.ts:134-141`) → 502.
- Mobile `_activeStoreSubscription` (`store_subscription_service.dart:2122-2167`) expects exactly one active subscription, so plan changes fail while an extra-sets subscription is active.
- Extra-sets events must not share `User.lastRevenueCatEvent*`.

Every plan path filters the extra-sets entitlement and products out before its "not mapped" checks. No test purchase before A1 is deployed.

## Data and RevenueCat

- Product ids `postdee_extra_sets_<n>_monthly`, n = 1..9, in an append-only catalog `apps/api/src/modules/billing/extraAccountSetCatalog.ts` (id → bought sets; the THB reference price is for docs only and never sent to the app). Play base-plan suffixes (`:monthly`) are matched with `readSubscriptionProductBaseId`.
- Entitlement `extra_account_sets` (env `REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID`, default that value); `env.ts` rejects collisions with plan or add-on ids and entitlements.
- Migration `20261124090000_extra_account_sets`, table (one row per member, kept after the add-on ends):

```
ExtraAccountSetSubscription {
  userId String @id  (User, onDelete: Cascade)
  productId String; boughtSets Int; status String   // ACTIVE | BILLING_ISSUE | EXPIRED
  periodEnd DateTime?                                // access end including grace
  willRenew Boolean @default(true)
  store String; environment String
  lapsedFromSets Int?; lapsedAt DateTime?            // last decrease, for rule 4
  lastEventId String?; lastEventTimestampMs BigInt?  // own marker
  createdAt DateTime @default(now()); updatedAt DateTime @updatedAt
}
```

- Memory and Prisma stores, same interface: `read(userId)`, `applySnapshot({ userId, eventId, eventTimestampMs, active })` (owner transaction, compares the event marker; writes the lapse fields when the quantity drops, clears them when it is back), `deleteAllForUser` (memory).
- `revenueCatSubscriberClient.ts` snapshot gains optional `subscriptions` per product: expiry including grace, `willRenew`, billing issue seen, refunded, store, sandbox. Two active extra-sets products (possible on the Test Store): take the higher quantity and log it.

## Webhook, restore, transfer

- Recognise extra-sets events by catalog product id, catalog `new_product_id`, or the entitlement. Route them right after `TRANSFER`, before the add-on and plan branches.
- Every event type: event id/timestamp missing → 400; wrong environment/store → 202 with the existing ignore codes; take the owner lock; member gone → 202 `REVENUECAT_USER_NOT_FOUND`; re-read the member from RevenueCat (a read older than the event → 502 `REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED`, retried by RevenueCat); `applySnapshot`; then `onSubscriptionChanged` so the schedule guard locks waiting posts.
- Covers INITIAL_PURCHASE, RENEWAL, PRODUCT_CHANGE, CANCELLATION (renewal off or refund), UNCANCELLATION, BILLING_ISSUE (still counts during grace), EXPIRATION, REFUND_REVERSED.
- Transfer reconciles extra sets for each owner from the loaded snapshots. `POST /billing/revenuecat/resync` also reconciles extra sets.

## Limit formula (`subscriptions/socialAccountSetLimit.ts`)

- included = plan table (multi-account off → 1)
- paid = `boughtSets` when status ≠ EXPIRED and `periodEnd` is in the future, else 0
- bought = 0 when the extra-sets switch is off, the plan is missing, or the plan is BASIC; else min(paid, 10 − included)
- limit = included + bought; max = 10 when the switch is on, else 3
- Listed/valid set numbers: 1..max(3, limit), plus any set that still holds a connection. With the switch off this is exactly today's 1..3.
- Wire it into all call sites listed above; responses with the switch off must stay byte-for-byte as today (tests).

## API contract (additive; old builds unchanged while the switch is off)

`GET /social-connections` (and every route returning the same body) adds, only while extra sets are on:

```json
{ "accountSetLimit": 4, "accountSetMax": 10, "accountSetIncluded": 2, "accountSetBought": 2,
  "extraSetsPurchasable": true,
  "accountSets": ["sets 1..max(3,limit) plus sets holding connections"],
  "cleanupWarnings": [{ "setNumber": 4, "reason": "extra_set_ended", "deleteAfter": "ISO" }] }
```

`GET /billing/subscription` adds (only while on): `socialAccountSets` (now including counted bought sets), `socialAccountSetsIncluded`, `socialAccountSetsBought`, `socialAccountSetsMax`, `extraAccountSetsAvailable`. `socialAccountSetsByPlan` is unchanged.

New `GET /billing/extra-account-sets`:

```json
{ "status": "ok", "enabled": true, "eligible": true,
  "ineligibleReason": null,
  "entitlementId": "extra_account_sets",
  "productIds": ["postdee_extra_sets_1_monthly", "…", "postdee_extra_sets_9_monthly"],
  "includedSets": 2, "boughtSets": 2, "paidSets": 2, "accountSetLimit": 4, "maxSets": 10, "maxBoughtSets": 8,
  "subscription": { "productId": "postdee_extra_sets_2_monthly", "boughtSets": 2, "status": "ACTIVE",
                    "periodEnd": "ISO", "willRenew": true, "store": "TEST_STORE" },
  "products": [{ "productId": "postdee_extra_sets_1_monthly", "boughtSets": 1, "totalSets": 3, "current": false }] }
```

`ineligibleReason`: `DISABLED | BASIC_PLAN | TRIAL_ONLY | AT_MAXIMUM`. No prices are sent; `products` is empty when the member cannot buy; `subscription` is null when none.

New `POST /billing/extra-account-sets/refresh`: re-reads RevenueCat, writes, returns the same body; uses the resync rate limit. Errors 501 `EXTRA_ACCOUNT_SETS_NOT_CONFIGURED`, 502 `EXTRA_ACCOUNT_SETS_REFRESH_FAILED`, 409 `ACCOUNT_DELETION_IN_PROGRESS`.

`POST /billing/revenuecat/resync` adds `"extraAccountSets": { boughtSets, paidSets, status, periodEnd, willRenew } | null`.

Unchanged: `SOCIAL_ACCOUNT_SET_LOCKED` (409 with `accountSetLimit`), `SOCIAL_ACCOUNT_SETS_INVALID`, `SOCIAL_ACCOUNT_SET_INVALID` (its message cap follows `max`).

## Cleanup rule 4

`readKeptSets` keeps included + bought. New reason `EXTRA_SET_ENDED` (app code `extra_set_ended`): when bought sets drop (lapse or lower quantity), the sets above the new limit are deleted at the add-on's period end (or `lapsedAt`), with the 3-day warning; push copy in th/en/vi/tl in `notifications/postProxyGroupCleanupNotifier.ts`. A deferred lower quantity is seen only at renewal, so deletion comes at least the minimum warning age later.

## Mobile

- `core/config/app_config.dart`: entitlement id and the 9 product ids.
- `store_subscription_service.dart`: `_activeStoreSubscription` ignores the extra-sets entitlement and products; new gateway methods read the active extra-sets product (error if more than one) and buy with change info (Play and Android Test Store: a higher quantity charges the prorated price now, a lower one waits for renewal; iOS uses the subscription group).
- New `features/billing/store_extra_account_sets_service.dart`: buy → `POST /billing/extra-account-sets/refresh` → poll until the new count shows; on timeout show "purchase received, check again" and never buy again.
- New `features/platforms/extra_account_sets_sheet.dart`: options from the API's `products`; prices only from the store's price string, per month; an option without a store price is disabled; never hard-code amounts; the current quantity is marked; a lower quantity says it starts at renewal; link to store management and the auto-renew terms.
- `connections_screen.dart`: an "Add a set" chip when `extraSetsPurchasable`; the locked-set notice offers "Add a set" next to plans and "use instead"; a summary line ("4 sets: 2 in plan + 2 extra"); notices for billing problem, ending on a date, paying while BASIC, paying above the cap; cleanup reason `extra_set_ended` (exhaustive switch at 1619-1646).
- `core/network/postdee_api_client.dart`: models, `loadExtraAccountSets`, `refreshExtraAccountSets`, new optional fields, new cleanup reason.
- Copy: Thai and English inline through `_text`; Vietnamese and Filipino in `core/localization/postdee_copy_common.dart` next to the set copy (781-808). Customer text names no providers (no "PostProxy", "RevenueCat").
- Add `PostProxy` to the banned-name test in `apps/mobile/test/legal_document_screen_test.dart:61`.

## RevenueCat Test Store setup (Staging only)

Project `proj4685f495`, app `appb671aadef7`:

- 9 monthly subscription products `postdee_extra_sets_1_monthly` … `postdee_extra_sets_9_monthly`, named "PostDee Extra Account Sets ×N", Test Store prices 99/188/267/346/425/504/583/662/741 THB.
- Entitlement `extra_account_sets` with only those 9 products.
- Offering `extra_account_sets` (not current; `default` stays current), packages `extra_sets_1` … `extra_sets_9`.
- The app reads prices with `getProducts` using the ids from the API, like plans on the Test Store.

## Delivery order

1. API (A1 plan-path fixes first, then the feature) with the switch off. Deploy to Staging.
2. RevenueCat Test Store products, entitlement and offering.
3. Mobile build.
4. Owner approves `SOCIAL_EXTRA_SETS_ENABLED=true` on Staging; test purchases on Pixel_8 with the Test Store.
5. Real store products (Google Play, App Store) when the app is uploaded to the stores; same ids.

## Open risks

- Test Store quantity changes are unverified (it may keep two subscriptions side by side). The server takes the higher quantity and the app refuses to buy while two are active.
- PostPeer mode: 10 sets means up to 10 accounts per platform in one PostPeer profile; only 2 were checked. Keep selling off unless `SOCIAL_PUBLISHER=postproxy`.
