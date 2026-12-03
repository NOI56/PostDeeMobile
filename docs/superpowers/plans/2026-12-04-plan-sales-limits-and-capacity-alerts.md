# Plan sales limits and capacity alerts (plan, 2026-12-04)

Status: being built. The owner asked for the plan ("วางแผนเลย", 2026-12-04), then
approved building it with the defaults below and without the optional waitlist
("เริ่มไล่ทำเลย"). Delivery differs from the PR list below:

- One API pull request carries pull requests 1-3 together: the sales rules, the
  alerts and the admin page, with their docs. That saves one local CI run and
  one Staging deploy while GitHub Actions cannot start.
- A second pull request carries the app (pull request 4).

Two details changed while building:

- Free-plan posts are those whose `Post.publishProvider` is null. The code
  never writes `POSTPEER`.
- Member-facing routes treat every plan as open when the settings cannot be
  read.

## Why

- The posting providers do not give unlimited posting in practice. YouTube
  uploads count against a Google Cloud project's quota. PostProxy's shared
  Google project serves all of its customers together. PostProxy did not
  give the number. It said the limit is "much higher" than 100 and that
  500-1,000 YouTube Shorts a day from PostDee alone is fine (2026-11-28).
  When the quota runs out, the post fails. PostDee already shows a clear
  message and refunds the unit (PR #348).
- Free members post through PostPeer. PostPeer counts YouTube uploads and
  credits for PostDee's whole PostPeer account, not per member. Its pricing
  page (read 2026-11-24) gives 5 YouTube uploads a day and 20 credits a month
  on the free tier, and 50 a day with the Growth pack.
- Heavy members matter more than the member count. Business has no monthly
  post limit. Each connected account may post 15 times per platform per day,
  so one Business member with 10 account sets can send 150 YouTube Shorts a
  day.
- Google Play cannot cap the number of subscribers. Play Console can only
  deactivate a base plan, which stops new purchases of that product for
  everyone at once. People who already subscribe keep renewing. That is
  useful as an emergency stop, not as a limit.

Owner decisions (2026-12-04):

- Limit sales from PostDee's own admin console.
- Alert when posting volume gets near a provider limit. Cover every channel,
  not only YouTube ("ควรมีแอปอื่นด้วยไหมนอกจาก YouTube ... น่าจะมีนะ").

## Current state (main 1ff3052c)

- Plans (`subscriptionEntitlements.ts`): Basic 3 post units a month, Starter
  120, Pro 250, Business unlimited (`null`). Every plan is capped at 15 posts
  per connected account per platform per rolling 24 hours
  (`platformDailyPostLimits.ts`, `409 PLATFORM_DAILY_LIMIT_REACHED`).
- Paying members are counted like the admin revenue page does
  (`adminRevenueStore.ts`): a `Subscription` row with `status = ACTIVE`,
  `plan <> BASIC`, and `currentPeriodEnd` null or in the future. Admin
  trials live in `AdminTrialAccess` and are not in that count.
- There is already a sales gate for Business only.
  `businessPlanAvailable = BILLING_BUSINESS_ENABLED && revenuecat && key`
  (`billingRoutes.ts`). It is returned on `GET /billing/subscription` and
  checked by `POST /billing/purchase-readiness` (`409
  BUSINESS_PLAN_UNAVAILABLE`). Installed apps hide the Business card and
  refuse a Business purchase when it is false (`paywall_screen.dart`
  `_showsBusinessPlan`, `_canPurchaseBusinessFor`). A member who already pays
  for Business can still switch its billing period.
- Installed apps call `POST /billing/purchase-readiness` before every store
  purchase. For Starter, Pro and extra account sets the request carries
  **no plan** (`prepareSubscriptionPurchase` sends only
  `purchaseConfirmationProtocol: 2`). Business sends `plan: 'BUSINESS'`. Any
  other error is rethrown, and the paywall shows its generic
  "สมัครไม่สำเร็จ ลองใหม่อีกครั้ง".
- Extra account sets have their own gate. `GET /billing/extra-account-sets`
  answers `eligible` and `ineligibleReason`
  (`DISABLED | BASIC_PLAN | TRIAL_ONLY | AT_MAXIMUM`). `extraAccountSetsAvailable`
  appears on the subscription answer.
- The app sends no version header, and there is no "update required"
  mechanism.
- Admin console:
  - Owner-saved settings are stored like `AdminCostSetting`: one `global` row
    with JSON `settings`, `version` (optimistic check), `updatedBy` and
    `updatedAt`.
  - Admin actions are written to `AdminActionLog`.
  - Pages are added as `AdminApiExtension` plus `web/admin-<name>.js`
    (`docs/ADMIN_CONSOLE.md`, "Adding a page").
  - The health page ("ตรวจสุขภาพระบบ", `adminHealth.ts`) already shows
    published and failed deliveries per platform for 24 hours and 7 days,
    plus a sample of failure reasons. It already recognises the YouTube
    upload-limit failure message.
- Team push: `createPublishingPausedTeamNotifier` (`supportTeamNotifier.ts`)
  pushes to every owner and viewer UID on their PostDee app, in their
  language, at most once an hour per reason. That limit is kept in memory
  only, so it starts over on every deploy.
- The free-plan cost guard (PostPeer credit balance and YouTube uploads
  today) was planned in `2026-12-01-free-plan-postpeer.md` but is not built.
  No code reads PostPeer usage.
- `paywall_screen.dart` has 2,529 lines against the 3,000-line default
  ceiling (`file_size_budget_test.dart`). New mobile code goes in new files.

## Design

### 1. Settings (one row, owner-edited)

- New table `AdminCapacitySetting`, shaped like `AdminCostSetting`: `id`
  (`global`), `settings` Json, `version`, `updatedBy`, `updatedAt`. No row
  means the defaults below. It holds no member data.
- `settings` has two parts. `sales` holds each paid plan and extra account
  sets. `alerts` holds the thresholds.
- Only owners may save. Viewers see the page read-only. Every save is
  written to `AdminActionLog`:
  - kinds `CAPACITY_SALES_SAVED` and `CAPACITY_ALERTS_SAVED`;
  - detail lists the fields that changed with their old and new values.
- Sales are global, not per country, because the provider limits are global.
- No new environment variables.

### 2. Sales rules

For each of `STARTER`, `PRO` and `BUSINESS`, the owner picks one mode:

- **Open**: sold as today. This is the default.
- **Closed**: no new members.
- **Capped at N**: new members are accepted while paying members of that
  plan number fewer than N.

Extra account sets have only **Open** (default) and **Closed**. Each member
is already limited to 10 sets.

Who a closed or full plan stops:

- A member moving **into** that plan from Basic, from an admin trial only, or
  from a lower paid plan.

Who it never stops:

- A member who already pays for that plan: renewals, a period switch and
  restores.
- A move to a lower plan.
- A purchase the store has already charged. A purchase that arrives by
  webhook or restore is always honored, even past the cap. It is never
  cancelled or refunded by this feature.
- Members who already bought extra sets keep them and renew.

The cap is soft. The check runs just before the store's payment sheet
opens, so two people buying at the same moment can both get through. The
count may therefore end slightly above N. The admin page shows that
overshoot.

Counting:

- Use the revenue page's rule: `Subscription` rows that are ACTIVE, not
  BASIC, and not past their period end. Admin trials are not counted. The
  page shows them separately.
- Cache the counts and the settings for up to 60 seconds. Clear the cache
  in the process when an owner saves.

### 3. API contract (additive; installed apps keep working)

- `GET /billing/subscription` gets a new field, `planSales`. It is worked
  out for the member who asks, so a member who already pays for Pro sees
  Pro as open:

  ```json
  "planSales": {
    "STARTER": { "open": true,  "reason": null },
    "PRO":     { "open": false, "reason": "FULL" },
    "BUSINESS":{ "open": false, "reason": "CLOSED" },
    "EXTRA_ACCOUNT_SETS": { "open": true, "reason": null }
  }
  ```

  `reason` is `null`, `CLOSED` or `FULL`. Caps and counts are never sent to
  members.
- `businessPlanAvailable` becomes the existing environment gate **and**
  `planSales.BUSINESS.open`. Installed apps already hide the Business card
  and refuse the purchase when it is false. Business limits therefore work
  on every installed build from day one. A member who already pays for
  Business is unaffected (see above).
- `POST /billing/purchase-readiness` accepts two new optional body fields:
  - `plan`: `STARTER | PRO | BUSINESS | EXTRA_ACCOUNT_SETS`;
  - `salesProtocol: 1`, sent by new app builds.

  Answers:
  - When the requested plan is not open for this member, the answer is
    `409 PLAN_SALES_CLOSED` or `409 PLAN_SALES_FULL`, with `plan`.
  - Business keeps `BUSINESS_PLAN_UNAVAILABLE` for builds that do not send
    `salesProtocol`.
- Requests from older builds carry no `plan` for Starter, Pro and extra
  sets. The server then decides this way:
  - A member who pays for nothing (Basic or trial only) can only be buying
    Starter or Pro. When **both** are closed or full, answer
    `409 PLAN_SALES_CLOSED`. The old app shows its generic
    "could not subscribe" message.
  - Otherwise, allow the purchase.
  - Known gap on old builds:
    - a free member can still buy whichever of Starter and Pro is full
      while the other one is open;
    - a paying member can still move up into a full plan.

    The emergency stop for old builds is deactivating the base plan in
    Google Play. The gap closes as members update.
- `GET /billing/extra-account-sets`: closed adds `ineligibleReason:
  'SALES_CLOSED'` (`eligible: false`, `extraAccountSetsAvailable: false`).
  Old builds already treat `eligible: false` as "cannot buy".
- Admin routes, through the extension point:
  - `POST /admin/api/capacity/report`: settings, paying members and trials
    per plan, mode and cap, the overshoot, posts per channel in the last 24
    hours split by provider, alert levels and when each alert was last sent.
    Read by owners and viewers.
  - `PUT /admin/api/capacity/settings`: owners only. It takes a `version`
    and answers 409 on a stale version, like the cost settings.
- `API.md` documents every new field and code in its reference sections.

### 4. Capacity alerts (every channel)

A background check runs every 15 minutes, together with the other sweeps.
It reads rolling 24-hour numbers per channel and per publishing provider
(`Post.publishProvider`: paid members go through PostProxy, free members
through PostPeer). It reuses the health store queries where it can.

| Check | Watch level (push) | Problem level (push) | Why |
| --- | --- | --- | --- |
| YouTube Shorts through PostProxy, posts in 24 h | 300 | 800 | Start the Google quota request at 300; 500-1,000 is the most PostProxy confirmed |
| YouTube Shorts through PostPeer (free plan), posts in 24 h | 80 % of the daily cap the owner types (default 5) | 100 % | The cap is shared by every free member |
| PostPeer credits used this calendar month (UTC) | 80 % of the monthly credits the owner types (default 20) | 100 % | Free members stop posting when credits run out |
| TikTok, Instagram Reels, Facebook Reels, Threads, posts in 24 h | 1,000 each | 3,000 each | Growth notice. Their limits are per account (TikTok about 15, Instagram 50, Facebook Page 30, Threads 250 a day), and the 15-a-day rule already covers those |
| Failures per channel in 24 h | at least 10 failed and at least 10 % of attempts | at least 30 and at least 25 % | Catches limits we do not know about |
| A limit-type failure on any channel | first one in 24 h | none | Quota, rate limit, "limit reached" or HTTP 429 in the stored failure detail. YouTube's matcher exists (`postProxyPublishing.ts`); add one for the other channels |
| A capped plan | 90 % of its cap | full | Time to raise the cap or keep it |

- Every number above can be changed on the admin page. Owners save them.
- A push goes to every owner and viewer, the same people who get the
  "publishing paused" push. It uses a new type `team_capacity_alert` and
  text in every app language (th, en, vi, tl, ja), and names no provider.
- At most one push per check and level every 12 hours. A rise from watch to
  problem pushes at once.
- When each alert was last sent is stored in a small table
  (`AdminCapacityAlert`: `checkId`, `level`, `lastSentAt`, `lastValue`), so
  a deploy does not cause a repeat push.
- The same checks show on the health page as WATCH or PROBLEM rows, so they
  are visible without the push.
- Reading PostPeer's own usage endpoint is optional. If its response shape
  is confirmed, show the provider's balance beside PostDee's own count. Our
  own count of free-plan posts is the source for the alert.

### 5. Admin page "ความจุและการขาย" (capacity and sales)

- A new extension page, readable by owners and viewers. Only owners can
  edit.
- Plan rows (Starter, Pro, Business, extra account sets) show:
  - the mode (open, closed or capped) and the cap;
  - paying members now, admin trials, and the overshoot.
- Channel rows show:
  - posts in 24 hours by provider against the watch and problem levels, as
    a bar;
  - the alert level and when it was last sent.
- The free-provider fields: the daily YouTube cap and the monthly credits.
  The page explains that the owner copies these from the provider's plan.
- Saving asks for confirmation when it closes or caps a plan ("new members
  will not be able to buy Pro; current members are not affected").
- A link to the health page, and a note that Google Play's "deactivate base
  plan" is the emergency stop for app versions older than this feature.

### 6. App

- Parse `planSales` in `api_billing.dart`. An answer without it means
  everything is open.
- Send `plan` and `salesProtocol: 1` on every purchase-readiness call:
  Starter, Pro, Business and extra sets, including plan changes.
- Paywall:
  - A plan that is not open keeps its card and benefits.
  - Its button becomes a disabled "เต็มชั่วคราว" label with one line telling
    the member that the other plans can still be bought, when any are
    open.
  - When a `PLAN_SALES_*` 409 arrives at tap time (the race), show the same
    message and reload the subscription.
  - The website's plan page shows the same label.
  - The code goes in a new file beside `paywall_screen.dart`, for example
    `paywall_plan_sales.dart`.
- Extra account sets sheet: closed shows the same kind of label instead of
  the buy button.
- Copy:
  - every message in th, en, vi and tl, plus ja for
    `japanese_ui_copy_test.dart`;
  - no provider names and no fixed currency;
  - styled with the `postdee-ui-design` rules.

### 7. Optional: "tell me when it opens"

- A button on a closed or full plan stores the member's interest:
  `PlanSalesWaitlist` with `userId`, `plan` and `createdAt`. It cascades on
  account deletion.
- The admin page shows the count per plan. When the owner reopens a plan, a
  button pushes "Pro is open again" once to everyone waiting, then clears
  the list.
- This keeps new account data, so the privacy policy (th and en) has to
  mention it. Build it only if the owner says yes.

## Defaults (nothing changes for customers on deploy)

- Every plan and extra account sets: **Open**, no cap.
- Alert levels: the table above. PostPeer YouTube cap 5 a day and 20
  credits a month, until the owner types the plan actually bought.

## Work, in pull requests

1. **API sales (high effort)**
   - migration for `AdminCapacitySetting`;
   - `modules/billing/planSales.ts` (rules and counts) and its store;
   - `planSales`, the `businessPlanAvailable` change, the purchase-readiness
     codes and the extra-sets reason;
   - admin settings routes and action log.

   Tests first:
   - each mode per plan;
   - a paying member is never blocked;
   - moving down is allowed;
   - the old-build rule;
   - a webhook past the cap is honored;
   - a stale version gets 409;
   - viewers cannot save.

   Docs: `API.md`.
2. **API alerts (high effort)**
   - migration for `AdminCapacityAlert`;
   - the 15-minute check;
   - the limit-type failure matcher for every channel;
   - the team push (`team_capacity_alert`, five languages);
   - health page rows;
   - the report route.

   Tests: thresholds, the 12-hour repeat rule, the jump from watch to
   problem, and surviving a restart.
3. **Admin page (high effort)**: `web/admin-capacity.js`, browser-harness
   tests, and `docs/ADMIN_CONSOLE.md`.
4. **App (high effort)**:
   - `planSales` parsing;
   - the readiness body;
   - the paywall and extra-sets states;
   - copy in five languages;
   - widget tests.

   Then the full `flutter analyze` and `flutter test`.
5. **Docs (medium effort)**:
   - `ARCHITECTURE.md` and `ROADMAP.md` reference sections, plus history
     records;
   - check whether `docs/TERMS_OF_SERVICE.md` (and `.en.md`) needs a
     sentence saying new sales of a plan may pause. Change both languages
     together if so.
6. **Optional waitlist**, only on the owner's yes.

Pull requests 1-3 can land and reach Staging before the app work. The
Business limit and the alerts work as soon as the API is deployed.

## Rollout and rollback

- Staging (standing authorization):
  - Set Starter's cap to its current paying count and check that a free
    test member is refused while a paying one can renew. Then set Starter
    back to open.
  - Set low alert levels and check that the push reaches an admin phone.
- App: a Staging APK checked on a device (paywall label, the race message,
  the extra sets sheet).
- Production API deploy and the Play upload need the owner's yes. With the
  defaults, nothing changes for customers until an owner sets a cap.
- Rollback:
  - Set every plan to open on the page. It takes effect at once.
  - A code rollback is a redeploy. Both migrations only add tables.

## Risks and limits

- Older installed builds follow the Business limit and the
  "both Starter and Pro closed" rule only. Google Play's base-plan switch
  remains the emergency stop for them.
- The cap is soft, by a few purchases at most.
- PostProxy's real YouTube limit is unknown. The 300 and 800 levels are
  signals, not the limit. The real fix is PostDee's own Google Cloud project
  with a quota increase:
  - Google's review takes about a month.
  - It is free.
  - PostProxy says members do not reconnect.
  - Do not switch over before the increase is approved: a new project
    starts at about 100 uploads a day.
- The PostPeer numbers depend on the plan bought there. The owner types
  them.

## Questions for the owner (yes/no)

1. Start with everything open and set caps later, when an alert says so?
2. Use the alert levels in the table (YouTube 300 and 800, other channels
   1,000 and 3,000, failure spikes)?
3. Build the optional "tell me when it opens" list now?
