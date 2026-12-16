# ROADMAP history

Dated delivery records that used to sit at the top of the root
[ROADMAP.md](../../ROADMAP.md), newest first. They were moved here on
2026-11-13 so the roadmap describes only the current product plan.

- This is a history log, not the current plan. For the current plan read the
  root ROADMAP and [AGENTS.md](../../AGENTS.md). The "Retired Features" table
  in `AGENTS.md` wins over anything recorded here.
- The record text is unchanged. Words such as "below" may refer to sections
  that are still in the root ROADMAP, and paths written in backticks are
  relative to the repository root. Only link targets were re-based to this
  folder so the links still open.
- Add each new dated delivery record at the top, directly under this note, in
  the existing style: `## <Feature> (<YYYY-MM-DD>, <status>)`.

## Reminder channels (2026-12-16, local candidate)

- Owner request 2026-12-16 ("ทำระบบ IG กับเฟซ") after trying a competitor's
  "notify me" publishing. Plan:
  `docs/superpowers/plans/2026-12-16-reminder-channels.md`.
- Built: the API (PR #718: name-only reminder channels on Instagram and
  Facebook, a REMINDER provider that never calls a posting service, one push
  at the post time, the member's answer within 7 days, unit-free on Pro and
  Business, refund only when PostDee could not send the reminder) and the app
  (account type sheet, name sheet, Connections, create-post split, finish
  screen with the Android hand-off, Home card, statuses, seven languages).
- Off until the owner turns on `REMINDER_CHANNELS` (off on Staging and
  Production). Remaining: Staging deploy with the switch off, the owner's OK to
  switch Staging on and to send a real push, a Staging build on a real
  Android phone, then Production API, a Play build and the owner's OK to
  switch Production on. Not verified: the real hand-off into Instagram and
  Facebook (Feed/Reels chooser, groups, Facebook Lite), a real push, iPhone.

## Scissors on split parts removed (2026-12-11, local candidate)

- Owner decision the same day, after seeing them in Staging test build 12324
  (main a61584a9): a part can already be trimmed while the clip is split
  ("ปรับ" on the split screen), so the scissors on each part in
  "คลิปที่แบ่งไว้" are not needed. They are removed; the list of parts stays.
  No Google Play build had them.

## Scissors on each split part (2026-12-11, local candidate)

- Owner request: on a split set's clip step, put scissors on each part in
  "คลิปที่แบ่งไว้" (like the preview's scissors) so a seller can edit a part
  or add clips to it after the split, and make the new file at once when
  they finish.
- The editor opens on the part's own file, kept to its channels' lengths;
  its new file replaces only that part. A chosen cover of that part has to
  be chosen again. Phones only; no device check yet.

## Plans in fourteen island countries without SMS (2026-12-10, app + legal drafts + store settings, build 2021 candidate)

- Owner decision 2026-12-10 ("เปิดเลย"): Google Play sells the twelve monthly
  products in Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada (USD, the same prices as Cambodia; 50 sale
  countries in all). Their fake-SMS fraud risk is high, so they stay out of
  the phone list and the Firebase SMS policy (36 countries) and get no free
  welcome credits.
- The phone screen names the free credits as not offered there and opens the
  plans page instead of refusing the number; the Terms, the Privacy Policy and
  the in-app summaries name the 14 (no version change).
- Remaining: add the 14 to the Production track with build 2021, then
  Production API and website deploys for the legal pages (owner approval).

## Thirteen Latin-American countries; Spanish and Portuguese for everyone (2026-12-09, app + website + legal drafts + store settings, build 2021 candidate)

The owner said "do it all" to opening Mexico, Colombia, Chile, the Dominican
Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay,
Ecuador, Nicaragua and Brazil.

- **Language:** Latin-American Spanish and Brazilian Portuguese, translated
  on 2026-12-03 and until now offered only on Staging, are selectable in
  every build and on every website host. The translations are AI-made and not yet
  reviewed by native speakers; iOS localizations were not added (no iOS
  store release yet).
- **Phone verification:** the thirteen countries join the list (36 in all).
  The Dominican Republic shares `+1` and is recognised by its area codes
  809, 829 and 849. Portuguese-language phones start on Brazil and
  Spanish-language ones on Mexico when the device region is not open.
- **Legal:** the country sentence of the Terms and the Privacy Policy (Thai
  and English), the in-app summaries in seven languages and the generated
  API pages name the thirteen; no version change. Lawyer questions M1-M8
  were added to `docs/LEGAL_REVIEW_QUESTIONS.md`.
- **Store and SMS settings (2026-12-09 and 2026-12-10):** the Production
  Firebase SMS region policy allows the 36 countries, and the `monthly` base
  plans of all twelve Play subscriptions are on sale there with prices (plans Thai price + 50 baht, extra
  account sets Thai price + 20 baht, converted by Google). Draft `es-419`
  and `pt-BR` store listings are in `docs/PLAY_STORE_LISTING.md`.
- **Waiting for the owner:** app build 2021 (the first store build with all
  of this), adding the thirteen countries to the Play Production track
  (a saved, unsent draft with build 2020 and 23 countries), and the
  Production API and website deploys that publish the new country list.
  Until build 2021 ships nobody in those countries can verify a phone.
- **Still open:** native review of Spanish and Portuguese, the data-protection
  and consumer-law check for the new countries, and the SMS-pumping watch
  (budget alert in place, reCAPTCHA SMS defense not yet on).

## Schedule-ahead days and a clearer plans page (2026-12-09, local candidate)

- Owner decision: Starter schedules up to 10 days ahead (was 14), Pro 15 days
  (was 30), Business 30 days. Terms of Service 1.4 states it.
- The owner found the plan cards confusing. The plans page now lists the same
  facts in the same order on every paid card, says who each plan is for, and
  shows the daily 15-post rule once for every plan instead of under Business
  only.

## Business 700 posts a month and extra account sets per plan (2026-12-09, owner decision, local candidate)

The owner set Business to 700 post credits a month (it was unlimited since
2026-11-24, 400 before) and capped buying extra account sets per plan: Pro 1
more set (2 in total), Business up to 5 more (6 in total), Starter and Basic
none (every paid plan could buy up to 9 before). AI captions stay 220 a month
for Business, the daily per-platform limit stays for every plan, leftover
add-on credits are usable by Business too, and add-on packs stay retired. Sets
bought above the new cap stay connected but locked; the store keeps charging
until the member lowers or cancels the purchase. Products
`postdee_extra_sets_6_monthly` ... `postdee_extra_sets_9_monthly` are no longer
offered, are never repurposed and must not be deleted. The API adds the
`PLAN_LIMIT` reason and the `extraAccountSetsByPlan` / `maxBoughtSetsByPlan`
fields; the Terms of Service move to version 1.2 (effective 2026-12-09) in
Thai and English.

- No database migration and no new environment variable. Production needs an
  owner-approved API deploy; installed app builds already read the server's
  numbers for quotas, and a new app build is needed to show the new plan lines.

## Free plan welcome credits (2026-12-07, owner decision, local candidate)

The owner replaced the free plan's 3 post units a month with a one-time free
welcome grant after phone verification: 5 post units and 5 AI caption
credits, valid 30 days, one grant per phone number and per account, no
monthly refill. After it ends or is used up, a Basic member needs a paid plan
to post or use AI captions. Paid plans are unchanged. Open: lawyer questions
E7 and H13 in `docs/LEGAL_REVIEW_QUESTIONS.md`, and whether existing free
members need advance notice before this reaches Production.

## "ปรับ" on a split part opens the clip editor (2026-12-04, Mobile code)

The owner found the split screen's "ปรับตอน" (a still, a short strip and
frame buttons) hard to use and asked to use the clip editor as it is. "ปรับ"
on a part now opens the same editor as "ตัดคลิปให้พอดี", tool row included;
the part stays between the parts beside it, crop is greyed out, no clip can
be added, and Next needs one piece. Nothing is cut until the split is
confirmed.

## Seven more phone countries, Brunei and Timor-Leste closed, SMS fraud check SDK (2026-12-04, app + legal drafts, build 2014 candidate)

After a check of small English-speaking markets and their SMS-pumping risk,
the owner opened Hong Kong, the Bahamas, the Solomon Islands, Vanuatu,
Micronesia, Papua New Guinea and Belize ("โอเคตามนั้นเลย", 2026-12-03). The
next day the owner set a rule: no verification SMS where Google Play cannot
sell plans. A check of every planned country in the Play subscription setup
found only Brunei and Timor-Leste missing, so both were closed.

- The Production Firebase SMS policy allows the 23 countries (set in the
  console on 2026-12-03/04); the app's phone picker lists the same 23 from
  this change.
- The Terms and Privacy drafts, their generated API pages and the in-app
  summaries in seven languages name the seven countries; "other ASEAN member
  countries" stays, because the app is still a free download in Brunei and
  Timor-Leste (a lawyer question was added).
- reCAPTCHA SMS defense, approved in audit mode, needs the reCAPTCHA SDK in
  the Android app, which this change adds. The project setting comes after a
  build with the SDK is out, Staging first.
- A monthly SMS budget alert of 1,000 baht watches the cost. Fourteen more
  Pacific and Caribbean islands wait for about a week of fraud scores.
- Still open: Play prices for the seven countries and Laos.

## Plan sales limits and capacity alerts (2026-12-04, API + admin page + app, local candidate)

The posting providers are not truly unlimited. Uploads to YouTube share one
Google project quota, and PostPeer's YouTube cap is shared by every free
member. So the owner asked for a way to limit plan sales from the admin
console, and for alerts on every channel, not only YouTube ("วางแผนเลย",
then "เริ่มไล่ทำเลย"). They approved building it with every plan open by
default, the alert levels in the plan, and no waitlist.

- The admin page "ความจุและการขาย" sets each paid plan to open, closed or
  capped at N paying members, and extra account sets to open or closed. A
  member who already pays is never stopped, nor is a move down or a
  purchase the store already charged.
- Business follows the switch on every installed app. Older apps follow the
  Starter and Pro switches only when both are closed or full. Google Play's
  base-plan switch remains the emergency stop.
- The new app shows "เต็มชั่วคราว" in place of the subscribe button.
- Capacity alerts every 15 minutes are pushed to owners and viewers and
  shown on the health page:
  - YouTube on paid plans: watch at 300 posts, problem at 800;
  - the free plan's YouTube cap and monthly credits;
  - other channels: watch at 1,000 posts, problem at 3,000;
  - failure spikes;
  - limit-type failures;
  - capped plans near full.
- Plan: `docs/superpowers/plans/2026-12-04-plan-sales-limits-and-capacity-alerts.md`.

## Spanish and Portuguese on Staging (2026-12-03, Staging builds + Staging website)

The owner asked for Latin-American Spanish and Brazilian Portuguese
interfaces, to look at on Staging before deciding on a release.

- **Language:** `es` ("Español") and `pt` ("Português (Brasil)") are
  translated across the app, pushes, the public store page and the website
  front page, and selectable only in Staging builds and on
  `staging.postdee.link`.
- **Not changed:** no country opens; Production builds, the Production
  website and the Production API do not offer them yet.
- **Open:** native review, a small-phone check, iOS localizations at
  release, and the owner's decision on releasing them and on opening
  Latin-American countries or Brazil.

## Japanese for everyone and Japan opens (2026-12-03, Mobile code + website + store settings)

The owner asked why Japanese was missing from the app and the website (it had
been Staging-only since 2026-12-01) and decided to offer it in Production and
open Japan as a market ("เปิดในรุ่นจริง", "เริ่มทำให้เรียบร้อยเลย").

- **Language:** Japanese is selectable in every build, Production included.
  iOS declares `ja` with Japanese permission strings. The website front page
  has a Japanese version and picker entry.
- **Phone verification:** Japan (+81, `070`/`080`/`090` mobiles) joins the
  launch countries in the app and in the Production Firebase SMS region
  policy (18 countries). Japanese-language phones start on Japan.
- **Prices:** the owner kept one rule for every country outside Thailand:
  plans at the Thai price + 50 baht and extra account sets at the Thai price
  + 20 baht, converted by Google. Japan's Google Play prices were set that
  way (records in `docs/PRODUCTION.md`); other countries did not change.
- **Seller notice:** Japan's Act on Specified Commercial Transactions notice
  (特定商取引法に基づく表記) is a static page at
  `https://postdee.app/tokushoho`, linked from the paywall, Account and the
  website footer. It names the owner and gives the address and phone by email
  on request (owner's choice), which the lawyer still has to confirm.
- **Legal drafts:** Terms and Privacy (Thai and English) list Japan among the
  countries; the public pages on `postdee.link` change only after the next
  Production API deploy.
- **Not verified:** a real +81 OTP, native review of the Japanese text, a
  layout check on a small phone, a Japanese Play store listing, and the App
  Store (not set up yet).

## Clip editor picture on a black upright stage (2026-12-02, Mobile code)

The owner said a landscape clip looked like it floated on the editor page and
picked a black upright stage ("แบบ 1") over a light grey one: the picture now
sits on a phone-shaped black panel, like the clip card on the clip step. The
page itself stays in the app's theme.

## Clip editor scissors on the preview (2026-12-02, Mobile code)

The owner asked for a shortcut to the clip editor in the top-right corner of
the composer's full-screen preview, as a scissors icon, so a seller can cut
parts out of any clip, not only one too long for a channel. The scissors show
on "watch clip" and the review's "พรีวิว" wherever the editor works (phones,
not the website or clip sets). The editor opens with no channel limit; any
edit makes a new clip for every channel, as picking a new clip does, and
closing it changes nothing. The 2026-11-30 decision stands: picking a clip
does not open the editor and the clip step has no "ตัดต่อคลิป" button.

## Automatic watermark retired (2026-12-02, local candidate)

Owner decision 2026-12-02: the watermark is not needed, and nothing in the plans may mention it. Starter and Pro no longer list "auto watermark", the "Auto-Branding Watermark" idea is dropped, and the app no longer applies the PostDee logo to any post. See "Retired Features" in `AGENTS.md`.

## Threads as a fifth destination (2026-12-01, local candidate)

Owner decision 2026-12-01: add Threads (short videos, popular in Thailand, no extra PostProxy cost) for paid plans. Built through PostProxy; see `docs/superpowers/plans/2026-12-01-threads.md`.

## Post stats on Home (2026-12-01, local candidate)

Owner decision 2026-12-01: bring back views, likes, comments and shares as a paid-plan feature, on Home (design B) in place of the connected-channels card. Built behind `POST_STATS_SYNC`, default `off`; see `docs/superpowers/plans/2026-12-01-post-stats.md`.

## Free plan on PostPeer (2026-12-01, local candidate)

Owner decision 2026-12-01: free members post to TikTok and YouTube Shorts through PostPeer (billed per post), paid members through PostProxy (billed per group). Built behind `SOCIAL_FREE_PLAN_PUBLISHER`, default `off`; see `docs/superpowers/plans/2026-12-01-free-plan-postpeer.md`.

## Clip editor replaces "เลือกช่วงคลิป" (2026-11-30, Mobile code)

The owner asked that picking a clip no longer jump into the clip editor, that
the "ตัดต่อคลิป" button go, and that the editor take the place of the plain
"เลือกช่วงคลิป" trim screen. Asked where an edit should go, the owner chose
the mixed rule: dragging the edges to choose a part keeps today's per-channel
part (the other channels keep the whole clip); splitting apart, deleting a
middle piece, cropping or adding clips makes one new clip for every channel,
and the app asks before using it. The website and clip sets keep the plain
trimmer.

## Interface-language registry, step 0 for Japanese and Indonesian (2026-11-29, Mobile and API code, no visible change)

The owner chose Japanese first, then Indonesian (Indonesia waits for the
Komdigi answer on PSE registration). Before either, the app gained:

- one registry of interface languages;
- per-language tables with an English fallback;
- an API language list that a test keeps in step with the registry;
- `docs/ADDING_A_UI_LANGUAGE.md`, a step-by-step checklist.

The four existing languages read exactly as before. Record:
`apps/mobile/README.md`.

## UAE, Qatar, Kuwait and Sri Lanka join the launch countries (2026-11-29, Mobile code, legal drafts and console settings)

The owner added the United Arab Emirates, Qatar, Kuwait and Sri Lanka after a
second check of easy countries. Each passed the same test as Australia and New
Zealand: English works, Play sells subscriptions, all four platforms work, and
there is no local registration or representative for a small foreign provider.

The check also turned up:

- Sri Lanka's PDPA starts on 2027-01-01 and asks for a published data
  protection officer contact.
- Bahrain, Türkiye, Nigeria and Kenya need registration or a local
  representative, so they stay closed.

Changed:

- **Phone verification:** the app accepts +971, +974, +965 and +94 mobiles.
- **Legal text:** the Thai and English Terms and Privacy drafts, the generated
  API pages and the four-language in-app summaries name the countries.
- **Play:** the monthly subscriptions sell in the four countries, for 14
  countries in total.
- **Firebase:** the Production SMS policy allows all 17 app countries.

Record: `apps/mobile/README.md` and `docs/PRODUCTION.md`.

## Launch sells monthly billing only (2026-11-29, owner decision; legal text and docs)

The owner worried that a later change to posting quotas (for example YouTube
limits) or to the "unlimited" Business promise would upset members who had
paid a year in advance. Decision: sell only monthly billing at launch, for
all three paid plans, and review once there are 2–3 months of real usage.

- **Play:** the yearly products stay created but inactive. Do not delete them,
  because a product id can never be reused.
- **Code:** neither the app nor the API changed. The paywall hides the yearly
  switch while the store returns no yearly price.
- **Legal text:** Terms section 8–9 (Thai and English), the generated API
  pages and the four-language in-app summaries now say paid plans are billed
  monthly and there is no yearly billing at the moment.

Record: `docs/PRODUCTION.md`.

## Prices outside Thailand raised by 50 baht (2026-11-29, Production console settings)

The owner raised every subscription price outside Thailand by 50 baht and kept
Thai prices unchanged. In Play, each base plan's nine non-Thai countries now
take the Thai price plus 50 baht (monthly 249/349/449, yearly 2,040/3,040/4,040),
which Google converts to local currency.

- On a few yearly plans, Google's local price did not change, because 50 baht
  is a small step and Google rounds to standard price points.
- The yearly saving abroad grows to about 32%, against about 17% in Thailand.
  The paywall works out its saving percentage from store prices, so the app
  needs no change.
- Every base plan is still inactive.

Record: `docs/PRODUCTION.md`.

## Australia and New Zealand in Play subscriptions and the Firebase SMS policy (2026-11-28, Production console settings)

PR #366 was merged as main `a3dd88f0`. The owner then asked for the store and
Firebase steps.

- **Play subscriptions:** all six now include Australia and New Zealand, with
  AUD/NZD prices that Google converted from the Thai prices. That makes 10
  selling countries. Every base plan is still inactive.
- **Firebase Production SMS policy:** it turned out to allow Thailand only. It
  now allows exactly the 13 app countries.
- **Still open:** the Production track country list, which stays locked until
  production access (14 test days).

Record: `docs/PRODUCTION.md`.

## Australia and New Zealand join the launch countries (2026-11-28, Mobile code and legal drafts; store and Firebase steps open)

The owner added Australia and New Zealand to the launch countries, after a
check of which countries are easy to open. The check covered:

- Google Play subscription support;
- all four platforms working;
- no local registration or representative needed for a small provider;
- English is enough for users.

Changed:

- Phone verification accepts +61 and +64 mobiles.
- Thai and English Terms and Privacy drafts, the generated API pages and the
  four-language in-app summaries name both countries.
- The same research found that Google Play sells subscriptions in neither
  Brunei nor Timor-Leste, and that Indonesia needs PSE registration with
  Komdigi first.

Still open (owner):

- the Firebase SMS region policy;
- the Production track country list;
- subscription availability with AUD/NZD prices.

Record: `apps/mobile/README.md`.

## Phone verification limited to the launch countries (2026-11-15, Mobile code; Firebase policy not set)

The owner asked phone verification to match the countries PostDee opens in.
The app now offers a country picker with Thailand and the other ten ASEAN
member states and refuses `+` numbers from other countries. The "Some phone
examples/errors remain Thai-specific" gap is closed. Open: set the same list
in the Firebase SMS region policy (owner approval needed) and test phone
verification on a device. Record: `apps/mobile/README.md`.

## Account sets in the legal drafts and store notes (2026-11-15, owner decision "ทำเอกสารก่อน")

Before the real-account PostPeer check, the owner chose to write the documents
first. The Terms (section 4 and 8) and the Privacy Policy (data table and
retention) in Thai and English now describe account sets "บัญชี 1/2/3", one
set per post, the member's responsibility for repeated content across
accounts, and the downgrade lock. `docs/PLAY_STORE_LISTING.md` lists sets as
"in code, not yet for store copy" with ready wording, and its package table
notes the Paywall line that appears only while the API reports sets. The
in-app legal summaries get the same points (Thai, English, Vietnamese and
Filipino) in PR #175, a separate app change because that one needs CI.

## Account sets instead of accounts per platform (2026-11-14, owner decision)

On APK 12166 the owner saw the per-platform design ("add another account"
under each channel) and asked instead for numbered account sets, "account 1 /
account 2 / account 3", each with its own TikTok, YouTube, Instagram and
Facebook, chosen at the channel step like the separate-captions switch, so one
clip never goes to two accounts of one platform. Sets can be renamed (owner
chose renamable). Plan limits now count sets: Basic and Starter 1, Pro 2,
Business 3. Downgrade locks whole sets. Built on branch `claude/account-sets`
behind the same `SOCIAL_MULTI_ACCOUNT_ENABLED` switch.
## Saved channel sets: 3 per account, Meta AI labels, TikTok reminder (2026-11-15, owner decision; merged as main `c09afb4d` via PR #179, API Live on Staging)

The owner asked that only TikTok remain unsavable, with a message saying it
is TikTok's rule, and that 3 saved sets are enough. Instagram and Facebook AI
labels are now remembered; the set limit drops from 5 to 3 on every plan.

## YouTube AI answer remembered, certification tick removed (2026-11-15, owner decision; merged as main `982f6a5c` via PR #173, API Live on Staging)

The owner asked why saved channel sets cannot hold TikTok "who can view" and
the YouTube confirmations. TikTok's audience and interaction choices stay per
clip under TikTok's Content Sharing Guidelines (sets with "send as TikTok
draft" avoid the questions). The YouTube community-guidelines tick was
PostDee's own rule and is removed. The YouTube AI answer is reworded in plain
Thai and may now be remembered, because no YouTube rule forbids pre-filling it
while the member sees and can change it before posting.

## Saved channel sets (2026-11-14, owner decision; merged as main `36d02e3d` via PR #163, API Live on Staging)

The owner asked for saved channel setups ("บันทึก 1", "บันทึก 2") that fill the
channels step in one tap. Decisions: stored on the account so they survive a
phone change, and 5 per account on every plan. A set holds channels, the
account per channel and the reusable settings only; per-clip choices that the
platforms require (TikTok audience and interactions, YouTube title and
declarations, AI labels) are never stored. The first version covers the
single-clip channels step; clip sets are a possible follow-up.

## Yearly billing option (2026-11-14, owner decision; merged as main `e9b84b52` via PR #158, API Live on Staging)

The owner decided that Starter, Pro and Business each get a yearly option next
to the monthly one, at about 17% off ("two months free": yearly = 10 ×
monthly; Thailand reference 1,990 / 2,990 / 3,990 THB a year). Basic stays
free. Quotas stay monthly and add-on credits never expire. A higher plan starts
immediately; a monthly ↔ yearly switch or a lower plan starts when the paid
period ends, on Android and iPhone alike. The plans page opens on the monthly
tab unless the member's current subscription is yearly. The Terms of Service
draft (sections 8 and 9, both languages) and the in-app summaries say the same.
Still open: creating the store products and the real-device sandbox tests.
Delivery (pull request, commit, Staging deploy and APK) is recorded below.

Delivered: PR #158 merged as main `e9b84b52` (tree identical to PR head `0db6de59`, CI run 43583470745 green); API deploy `dep-dbs3hqrrjlhs73d2i5j0` Live on Staging 2026-11-14 10:34:35 UTC, no migration. No APK built yet; store products not created yet. Details in `docs/STAGING.md`.

## Several accounts per platform by plan (2026-11-14, owner decision, built behind a switch)

The owner asked whether more accounts per platform breaks any rule; no
platform, store or provider rule was found against it, provided TikTok's
nickname, manual privacy choice and consent rules are kept per account. The
owner then decided: Basic and Starter 1, Pro 2, Business 3; one post goes to
one chosen account per platform; no duplicate-clip check across posts (reusing
a clip is the member's own risk under the Terms' platform-action clause);
downgraded accounts are locked, never deleted, and a scheduled post on a locked
account is not sent. Built on branch `claude/multi-account-per-platform`
behind `SOCIAL_MULTI_ACCOUNT_ENABLED` (off).

## Legal drafts get English translations (2026-11-14, owner decision)

Second step of making the product match the legal drafts before any lawyer
review: the full Terms of Service and Privacy Policy now have English
translations for members outside Thailand, and both languages say that the
Thai text prevails unless the member's local law says otherwise. Still open on
the same list: account deletion is switched off on the server. Full Vietnamese
and Filipino texts are not planned until a lawyer says which countries need a
local-language version.

## Adults-only rule gets an in-app confirmation (2026-11-13, owner decision)

The owner has no lawyer yet and decided to postpone the legal review, keep the
Thailand and ASEAN launch plan, and first make the product match the legal
drafts. The first step is a one-time age self-declaration after sign-in, with no
date of birth. Still open on the same list: account deletion is switched off on
the server, and the Terms and Privacy Policy exist in Thai only.

## First additional interface languages (2026-11-13, merged as main 0cf48616)

The owner chose Vietnamese and Filipino/Tagalog before the other prepared
languages and authorized implementation after reviewing the plan. The remaining
Chinese, Indonesian, Malay and Japanese labels still do not enable those UI
languages. This does not approve a country launch or certify live multilingual
AI output. See the [work record](../superpowers/plans/2026-11-13-vietnamese-filipino-ui.md).

## TikTok Direct Post stays off until the audit (2026-11-13, owner decision)

The owner approved a server switch, `TIKTOK_DIRECT_POST_ENABLED`, that is off by
default and in Production. Members can still send a clip to TikTok as a draft.
Direct Post is opened by an environment-variable change, not an app release,
once the publishing provider's TikTok audit approval is recorded, one controlled
public Direct Post has passed, and the owner approves.

## Moving a linked social account (2026-11-12, owner decision)

When a social account is already saved under another PostDee member, the person
who just completed OAuth for it may move it to their own account after
confirming. The previous holder's scheduled posts for that platform are
cancelled, and the holder gets a push and a "moved" notice. This applies to
TikTok, YouTube Shorts, Instagram Reels and Facebook Page Reels. It was built as a
local candidate on branch `claude/social-account-transfer`.

Still to do:

- prove on Staging with real accounts that the new owner can publish after the
  previous holder's PostPeer integration is deleted
- an admin "release channel" action as the backup for members who lost access
  to the social account (`artifacts/codex-prompts/05-admin-release-channel.md`)

## Five pending Mobile groups delivered (2026-11-12)

The delivered integration includes PR #82's splitting performance, encoded parts
with a short side capped at 1080 pixels without upscaling, visible progress,
small UI polish, clear localized authentication/post-credit failures,
notification permission after acceptance and an explicit failed-destination
post-again flow. Ported onto verified main `aca9d6df`, it preserves the unified
four-step composer, part-specific text/schedules and durable submission recovery. Original
worktrees remain intact. [PR #84](https://github.com/NOI56/PostDeeMobile/pull/84)
has green exact-source CI: Mobile 5,829 passed / 13 skipped, API 4,196 passed /
82 skipped, with no failures. Guarded Staging APK 12141 is installed on Pixel_8;
Home, Calendar and the cancelled post-again path are verified natively. A 4K
fixture split produced verified H.264 1080×1920/30 fps parts with visible progress;
Clip/Caption navigation and Facebook's part editors remain in the same wizard.
QA-only drafts were removed, retaining the original login, 12 drafts and balances.
Native Review/real publishing and the post-acceptance notification prompt remain
unverified on this account with no connected channels. PR #84 is merged/pushed
to main at `41dbea29ee2b59fa24ce4effd6408d8937198122`; PR #82 is also marked merged
through its preserved ancestry. Runtime code matches the tested source and APK.
Track exact evidence and the low-space emulator cache limitation in
[the integration record](../superpowers/plans/2026-11-12-pending-mobile-integration.md)
and [Staging evidence](../STAGING.md). No backend deployment or migration is
required; Live Staging's API code is unchanged.

## Unified caption and split wizard (2026-11-12)

Owner-approved scope: one normal create-post wizard for normal/split clips;
top caption-generation button plus a settings gear; one per-channel caption
switch and a generation target chooser; channel categories for normal and split clips with
each channel's part editors or single unsplit editor; independent schedules
within Review. The November 12 follow-up keeps all four steps in the same uploader,
including returning to Clip. Category order, schedule controls, review summaries
and action-bar layout are shared. Remove shared-caption counter lists while
retaining length errors. Existing per-part text and explicit blanks are preserved.
AI pricing is per generation,
Standard 1 / Smart 2 credits regardless of 1–4 selected channels. Preserve old
draft text and durable submission recovery. Implementation/verification is
tracked in [the plan](../superpowers/plans/2026-11-11-unified-caption-wizard.md).
PR #81 delivered normal-video categories. The shared-layout follow-up is PR #83;
full Mobile/API checks pass and Staging APK 12140 is installed on Pixel_8. Native
checks confirm Clip/Caption navigation in the same uploader, retained caption text,
the removed main-caption counter list and Facebook's three parts in its category.
All eight temporarily offloaded videos were restored; 84 app JSON hashes matched
before opening the app. Existing sign-in and 12 drafts remain available. Native
Review scheduling remains untested on this account with no connected channels;
widget tests cover that flow. Exact source, CI and delivery evidence are recorded
in [docs/STAGING.md](../STAGING.md).

Build roadmap for PostDee.

## Current status snapshot (2026-11-05)

Dated headings below record each item's original scope. This snapshot
reconciles older "local candidate" and sales-off statements; exact source,
CI, hosted deploy and installed-app evidence remains in `docs/STAGING.md` and
the linked work records. A source integration is not an app-store release.

- Product direction: serve many countries, starting with Thailand. See
  "Multi-Country Direction" in `AGENTS.md` and "Global Readiness Plan" below.
- Delivered runtime source: `66dd84d0`, integrated from verified `origin/main`
  `c5a418ae` (PR #64). Staging deploy `dep-dbm6vn88v5cc73dooom0` went Live
  2026-11-05 19:02:16 Thai time; exact-source CI passed before delivery.
  This includes scheduled-caption edits (#58), premium storefront (#59),
  caption output choice (#60), clip-duration guidance (#61), 109 searchable
  caption languages (#62), duplicate connect-button removal (#63), and saved
  UI language/localized storefront/store-price copy (#64), plus earlier themes,
  membership, packages, support and publishing systems.
- The delivered integration is based on that baseline and adds local clip
  splitting, grouped review, shared captions, individual schedules, source-range
  editing and the premium category label/padding adjustment. Emulator APK 12113
  matches the combined `66dd84d0` source; guarded update retained all 144 private
  files unchanged before launch, and the 16 drafts/shared-caption flow opened.
  Earlier APK 12112 evidence remains historical. Full CI passed 5,561 Mobile
  and 4,040 API tests; hosted storefront regression passed 12/12 after deploy.
  No API endpoint, schema, migration, entitlement or environment change is added.
  Local preparation consumes no post units/AI credits; actual generation and
  submission retain the existing checks. AI video editing stays retired.
- Business and replacement top-ups are enabled on Staging for RevenueCat Test
  Store acceptance, with sandbox purchase/retained-credit evidence recorded.
  Code defaults and Production remain unchanged; refund, interrupted recovery,
  quota-enforcement and real-store billing acceptance are still incomplete.
- Multi-country API/source support is not approval to launch in every market.
  Broader publishing E2E, physical-device/iOS, country-specific stores and legal
  readiness retain their release gates. Production remains outside this delivery.

## AI caption Standard / Smart modes, visual evidence and time limits (2026-11-08, local candidate)

- **Modes:** sellers choose Standard (Gemini 2.5 Flash-Lite, 1 credit per
  channel) or Smart (Gemini 3.5 Flash-Lite, 2 credits per channel). The app
  remembers the last mode per account and always shows the price first.
- **Backup:** both modes share Gemini 3.1 Flash-Lite as a hedged backup. Smart
  stays 2 credits per channel even when the backup answers (owner decision); the
  backup reads the same preview video and frames, and the app says which AI
  wrote the caption.
- **Visual evidence:** every paid plan, Starter included, now sends up to 10
  still frames at 480p (one near the start). Smart large clips also send a
  480p, 1-fps preview video with audio, and Smart never silently drops it.
- **Time limits:** Standard answers within 30 s of the tap and Smart within
  60 s; otherwise the seller sees "try again" and no credits are used.
- **Rollout:** the API is backward compatible (no tier means Standard). Smart is
  enabled only on Staging (`AI_CAPTION_SMART_ENABLED`); Production stays off
  until the owner approves. No schema change.
- **Cost (3-minute clip, paid Gemini prices):** Standard about 0.14 THB and
  Smart about 0.60 THB per generation. Business worst case at 220 credits:
  about 31 THB/month all-Standard or 66 THB/month all-Smart.
- **Not yet verified:** phone-side preparation time on a real mid-range
  Android, Thai on-screen text legibility at 480p, and the share of real
  captions inside each limit on Staging. Details: API.md "Caption tiers, visual
  evidence and time limits" and docs/superpowers/plans/2026-11-08-caption-ai-modes.md.

## Part captions without a switch (2026-11-10, later)

- Owner removed the per-part switch: part choices are always visible, typing in
  a part gives it its own caption (pencil on its chip), "Use main caption"
  resets it. Supersedes the switch section below.

## Per-part caption switch for split clips (2026-11-10)

- Owner request: after splitting, stay on the normal Caption step, drop the
  source video card, and offer one switch for separate per-part captions.
- Off by default: one main caption (and one AI credit) for every part. On:
  every editable part starts from the main caption and is editable at once;
  Main caption / Full clip / Part N choices appear. Off again asks before
  discarding per-part edits.
- Deferred: AI generation per part (costs one credit per part) and an automatic
  "Part 1/3" suffix.

## Existing-uploader caption scopes (2026-11-06, Staging APK 12118)

- Use the actual parent uploader's Caption step, rather than another caption
  page inside group review. Keep normal single-post navigation unchanged.
- Select All, a real full-length delivery member or a numbered part. Derive
  destination labels from that member's immutable planned channel set; never
  turn the source backup into a post or assign every channel to every clip.
- Keep shared text, per-clip and per-platform overrides, including deliberate
  blanks. Start the entire AI section collapsed; generation remains explicit.
- Keep the existing group journal, owner/context/receipt guards, per-clip times,
  consent, recovery and final submission pipeline. Group review is the later
  review/timing/confirmation stage, not the owner of the main caption page.
- Final runtime `37b182ef` fixes the footer destination count and passes a fresh
  complete Mobile suite: 5,607 passed / 13 opt-in skips, zero failures, 12m23s;
  full analysis reports no issues (18.2s). Guarded APK 12118 is installed with
  UID 10197/internal storage retained and all 171 current private files unchanged.
- Current backup coverage and install comparison both confirm the original 57
  JSON manifests and 48 media files unchanged. Verified APK 12117 native
  split/save/reopen/override/clean checks remain historical exact-source evidence;
  fresh native acceptance for 12118 is tracked separately in the
  [work record](../superpowers/plans/2026-11-04-clip-splitting.md).
- No API/schema/entitlement/provider/environment migration, new main merge,
  push or hosted deploy; no real AI/store purchase/social publish is claimed.
  Prior APK 12116 evidence verifies the preceding route.

## Prior main-style group caption route (2026-11-05, Staging APK 12116)

- Replace the prepared group's separate caption-page chrome with the familiar
  create-post header/progress and a compact split summary. Reuse the actual
  shared-caption editor and retain it through the range sheet and Next/Back.
- Keep the read-only ranges sheet compact. Preserve explicit access to each
  clip's caption/AI, cover, channel settings and shared-caption restoration,
  followed by per-clip posting times and final confirmation.
- Keep the existing group journal, owner/busy/receipt guards, quotas and
  publishing pipeline. The normal uploader's step order is unchanged.
- No API/schema/entitlement/environment/migration change. Mobile checks and
  emulator acceptance pass on Staging APK 12116; source remains local. See the
  [work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## Select source ranges per split part (2026-11-05)

- Offer start/end editing and preview for every split part, including exact
  duration-limit cases; preserve other parts and full-video destinations.
- Apply shared-parts changes consistently, disclose omitted ranges and provide
  an explicit return to automatic ranges. Validate source bounds, order,
  non-overlap and existing channel duration limits before preparation.
- Preserve originals, shared-caption-first review, per-clip schedules, quota
  rules and publishing recovery. No API/schema/environment change.
- Verification is recorded in the
  [work record](../superpowers/plans/2026-11-04-clip-splitting.md).
- Source `46a5fccb`: analysis clean, 5,539 Mobile tests passed / 10 optional
  skips; guarded Staging APK 12112 installed with existing data preserved.
  Native custom ranges encoded to verified 70 / 75 second files and opened
  shared captions directly. No live AI, posting, merge, push or hosted deploy.

## Clip member editor rendering fix (2026-11-05, Staging APK 12111)

- Fix the missing Material/Scaffold boundary on separately opened caption/AI
  and channel editors; retain the embedded shared-caption layout.
- Reproduce through real group navigation in Thai/light and English/dark tests,
  including usable text input and no automatic provider calls. Keep existing
  source, override, session, consent and recovery protections.
- See the [hotfix verification](../superpowers/plans/2026-11-04-clip-splitting.md).

## Posting usability follow-up (2026-11-05, Staging APK 12110 checked)

- Preserve caption-first split sets and independently selected clip times.
- Explain AI credits before generation, retain the latest valid result for
  explicit reuse, and show usable monthly plus add-on balances truthfully.
- Distinguish local draft saves, platform draft transfers and publishing;
  identify per-platform episodes and open actual post status after acceptance.
- Surface preparation requirements, scheduling access and YouTube visibility;
  prevent review shortcuts from bypassing existing checks.
- Project current group captions into Home/Drafts without modifying backups or
  saved submission identities. No API/schema/entitlement/deployment change.
- See [verification and limits](../superpowers/plans/2026-11-04-clip-splitting.md).
- Source `3e52737a`: full Mobile suite 5,518 passed / 10 optional skips, analysis
  clean, and guarded x86_64 emulator APK 12110 smoke checks passed. No live AI,
  real-account publishing, push, merge or hosted deploy was performed.

## Full documented caption language list (2026-11-04, local candidate)

- Expand output choices from 17 to the 109 languages named in Google's general-use
  text-language list, with Automatic retained as the default.
- Use a shared generated catalog for API/Mobile parity and a searchable picker
  with Thai/English/native names, codes and supported legacy aliases.
- Preserve drafts, account/generation guards, platform captions, quota/refunds
  and the clip-duration work already integrated on `main`.
- Validate multi-script output sanely; do not claim untested speech coverage or
  per-language accuracy. API before Mobile, no migration/model change. Keep the
  candidate isolated for review. [Work record](../superpowers/plans/2026-11-04-expanded-caption-languages.md).

## Shared-caption-first clip sets (2026-11-05, Staging APK 12109 checked)

- Retain the owner's selected inline card and save the original before preparing
  parts. The grouped-review work now uses verified `main` `8a340638`, preserving
  the earlier split utility, 109-language picker and connection-screen update.
- Offer balanced intervals for affected channels or matching parts for all
  selected channels. Group identical ranges, retain minimum/maximum durations,
  require a verified limit for TikTok Direct Post, and cap each plan at 64
  distinct output files.
- Encode locally with scoped cancellation, verify every output and save new
  owner-bound drafts. Preserve Facebook Publish/Page draft and AI declarations;
  require new clip-specific posting confirmations.
- Open the shared caption expanded with the existing AI panel inline after
  splitting or reopening. Manual AI reads the full original source; its backup
  remains untouched. Compact member rows retain individual caption/AI, cover and
  channel actions. Shared changes preserve overrides/accepted/unknown intents;
  restoring shared inheritance requires confirmation. Persist guidance/language
  in optional local journal context, retaining existing AI credits/style/undo.
- Set each date/time independently, with no interval rule, then
  explicitly confirm the final set. Drafts keeps one reopenable group row while
  retaining the original and independent member submission identities.
- Persist each accepted post in the owner-bound group journal before deleting
  its member draft. Partial completion resumes only the remaining items; accepted
  posts are never rolled back or resubmitted. Unknown outcomes recover the same
  request first; expired unknown schedules never create a new post.
- Keep existing per-clip readiness, consent, entitlement and per-channel quota
  accounting. Preparation creates no posts and uses no quota. No API, database,
  environment, entitlement or hosted deployment change is required; retired AI
  editing stays retired.
- Variant 2 source `54b222638` builds on `cffe7191` and verified `main` `8a340638`.
  Final analysis, full Mobile suite and guarded APK 12109 build/install passed.
  Fresh native split → direct shared-caption page, override preservation,
  language-only Back saving and restart/reopen passed. UID/storage, all 22 older
  JSON files and the new source backup were retained. No live AI/spend/publishing.
  Detailed evidence is in the work record. APK 12108 grouped
  review and APK 12104/12105 splitting evidence remain prior-version records.
  Live AI, native paid pickers, real publishing, iOS and physical phones remain
  unverified. No API/provider/credit-rule change or merge/push/deploy.
  See the [work record](../superpowers/plans/2026-11-04-clip-splitting.md).

## AI caption output language (2026-11-04, local candidate)

- Add Automatic and explicit output-language choices to the existing AI caption
  panel, retaining the choice in local drafts and keeping app UI language separate.
- Validate and pass the preference through writing, response context and audit
  for shared/per-channel captions and their metadata; retain source evidence,
  platform validation, quota refunds and cleanup.
- Keep existing clients compatible. Deliver API before Mobile; no database
  migration. Real multilingual clip quality checks, merge and deployment remain
  outside this candidate. [Work record](../superpowers/plans/2026-11-04-caption-output-language.md).

## Clip duration information (2026-11-04, local candidate)

- Show seconds and measured-duration compatibility on the clip-selection step,
  using the same Mobile rules as preflight.
- Distinguish TikTok inbox transfer from account-limited Direct Post, with
  loading, unknown and retry states and auth/connection-bound advisory reads.
- Preserve final media checks, Direct consent, saved drafts, quotas and posting
  behavior. No migration or environment change is needed. Native device checks,
  public branch/PR publication and deployment are not included in this local
  candidate.

## Package Test Store activation (2026-11-04, Staging)

- Created Business and three consumables in RevenueCat Test Store, attached only
  Business to its subscription entitlement, and applied owner-approved Staging
  overrides. The initial 02:37 Thai-time activation used API `2893dabd`;
  code defaults and Production stay unchanged.
- API regression: 109 passed. Mobile: 224 passed / 2 optional previews skipped.
  Native APK 12101 passed Business cancellation/retry, Small/Medium/Large and
  repeat Small purchases; server-read credits reached 360/200. Refunds,
  interrupted recovery, quota enforcement and real-store billing remain unverified.
  Test Store Starter/Pro-to-Business upgrades remain unsupported by the guard.
- Later APK 12103/Staging API `927a3020` paywall reopening passed, retaining the
  uploader draft and 550/300 credits after a distinct additional Large purchase.
  Delayed sandbox renewal was confirmed successful; current Basic followed final
  expiry. No new full-suite run or grace policy change is claimed.
- See the [delivery record](../STAGING.md#package-test-store-activation-2026-11-04);
  older dated preparation and delivery records remain historical.

## Edit scheduled captions (2026-11-03, local candidate)

- Add a Thai/English caption editor from queued scheduled-post details, with
  shared/per-channel text, YouTube title, existing validation and unsaved-change
  confirmation. Close editing at 60 seconds before publication.
- Recognize a saved YouTube title matching the composer's caption-derived
  suggestion as automatic, so it follows the edited effective YouTube caption.
  Preserve distinct custom titles; document the identical-custom-title ambiguity.
- Use owner-scoped atomic version checks in memory and Prisma; report conflicts
  instead of overwriting another edit or a publish claim. Do not charge quota or
  AI credits, alter destinations/settings or change the existing calendar time edit.
- Publish authoritative caption/settings after claim in BullMQ and memory modes,
  preserving consent, retry/recovery, Facebook Reels and delivery outcomes.
- API before Mobile; no migration, merge, deploy or device installation. Real
  Staging publication with edited text and a guarded app update remain subject
  to the owner's later instruction. See the
  [work record](../superpowers/plans/2026-11-03-edit-scheduled-caption.md).

## Premium storefront category (2026-11-03, local candidate)

- Replace the first Luxury / Premium candidate (the classic `luxury-*` set
  with no artwork) with a new `premium` category: twenty original drawn
  designs on five premium layouts, beside Simple, 3D and Cartoon.
- Catalog 5 appends them; the first 140 entries and every saved classic
  design stay unchanged. Existing purchased-membership access applies.
- Deliver API before Mobile, then review on a device. See the
  [premium plan](../superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Admin trials unlock store themes (2026-11-12)

- Owner decision: an active admin trial of Starter, Pro or Business now unlocks
  every non-Simple store theme, the same as a purchased plan. Credit top-ups and
  development plan headers still never qualify.
- When the trial expires or is revoked, the public page and Mobile preview fall
  back to Simple while the saved design stays intact, exactly as after a paid
  plan expires. Deliver API before Mobile; no migration or env change.

## Simple free, other store themes for members (2026-11-03, local candidate)

- Keep Simple free; require active purchased Starter/Pro/Business membership
  for every other theme category, independently of top-ups or trial-only access.
  (Changed 2026-11-12: active admin trials now qualify; see above.)
- Enforce selection/publication on the API and present consistent Thai/English
  membership controls in Mobile, including loading/error/account-change states.
- Preserve authored themes and content across expiry. Use a temporary Simple
  rendering and restore the saved design when paid membership returns.
- Deliver API before compatible Mobile; no migration, deployment, installation,
  merge or remote publication is included in the local implementation.
  [Work record](../superpowers/plans/2026-11-03-profile-theme-membership.md).

## Combined main and Staging delivery (2026-11-03, Staging Live)

- PR #50 posting-readiness UX and PR #56 Business are merged and pushed. Staging
  is Live at `bd096ea3`; package/top-up and catalog-4 3D/Cartoon capabilities
  from `6c7ff068` are preserved. All 30 migrations applied before APK 12096.
- Local API 3,569 passed / 75 opt-in skipped; Mobile 5,010 passed / 9 optional
  skipped; affected PostgreSQL 22/22 and exact-source API/Mobile CI passed.
- APK 12096 is installed with the same UID/storage and starts natively, but
  slow emulator startup and native purchase/publishing acceptance remain open.
- Sales code defaults remain off; no environment values or Production changes.
  Actual Dashboard sales-switch values could not be read. Store setup and sales
  activation remain pending; the old Gemini transport experiment stays separate.
- See [delivery evidence](../STAGING.md#ux-การโพสต์และแพ็กเกจ-business--3-พฤศจิกายน-2026).

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

- Add an owner-approved Cartoon category of twenty original drawn designs (two
  approved sets of ten) on seven cartoon layouts, distinct from Minimal and 3D
  and from the planned "by store type" category. No package gate.
- Copyright: drawings are code-generated originals with no characters, brands,
  text or fonts; guarded by tests. Catalog 4 negotiation keeps older apps on
  templates they know. Deliver after PR #51, API before Mobile; no migration.
  Device and published-page checks are recorded in the [cartoon plan](../superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Fourth main subscription (2026-11-02, local candidate)

- Add provisional Business at THB 399/month reference: 400 post units/month,
  220 AI caption credits/month and capacity for 50 profile links. Keep calendar
  resets, per-channel accounting, existing plans and top-up receipts unchanged.
- Add authoritative entitlements, enum migration, provider/lifecycle mappings,
  capacity enforcement, admin schemas and Thai/English Mobile presentation.
- Keep `BILLING_BUSINESS_ENABLED=false`. Deliver migration/API before a
  compatible Mobile build; old clients cannot fully represent the new plan.
- The owner now authorizes including Business in the combined main/push/Staging
  delivery, superseding the earlier `5fa8965` bundle that excluded it. Execution
  and deployment readback remain pending. Store product/entitlement creation,
  native sandbox purchases and sale activation retain separate gates.
  [Work record](../superpowers/plans/2026-11-02-business-monthly-plan.md).

## Package categories and credit packs (2026-11-02, consolidated draft)

- Consolidate the package categories from PR #52 and billing from PR #53 with
  relevant PR #50 paywall guards. Keep its unrelated work and all PR #51 work out
  of this change; preserve the existing branches and open PRs.

- Prepare approved Small 40 post / 25 caption credits (THB 49 reference), Medium
  90 / 50 (THB 99) and Large 190 / 100 (THB 199), using distinct consumable SKUs.
- Preserve all historical 100/50 grants, paid balances, pending receipt recovery,
  Starter/Pro eligibility and non-expiry. Use actual store checkout quotes.
- Add immutable grant snapshots, a backward-compatible product catalog, per-SKU
  confirmation/webhook fulfillment and Mobile selection with a shared payment lock.
- Keep new-tier sales disabled. Migration/API on all instances precedes Mobile,
  store/sandbox verification and separately authorized activation. Do not revert
  to count-based grant readers after new-sized purchases exist.
- Prepare one consolidated draft for review. Live product setup, production
  migration, activation, PR approval/merge and deployment remain separate actions.
  [Work record](../superpowers/plans/2026-11-02-packages-consolidated.md).

## Second 3D storefront set (2026-11-02, local candidate)

- Add ten more 3D designs that differ from the first set in material, lighting,
  colour and layout; 3D becomes 20 designs. No package gate.
- Catalog 3 negotiation keeps catalog 2 and older apps on templates they know.
  Deliver API before Mobile; no migration. Real published-page and device
  checks are recorded in the [second-set plan](../superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Caption quality and recovery (2026-11-01, main / Staging API delivered)

- Read actual clip evidence before writing; preserve negative meaning and stop
  when no usable evidence exists, with no caption credit charged for fallback.
- Bound media/AI work and recover reservations on timeout/disconnect; validate
  generated text before accepting it as publishable output.
- Offer shared-caption choices and undo; preserve manual text on fallback.
- Prepare a bounded visual proxy for large clips without extractable audio.
- Keep per-channel costs, purchased credits, owner isolation, saved drafts,
  writing styles, publishing settings and retired features unchanged.
- Staging API is Live at `604ecad7` after exact-commit CI, with no migration or
  environment change. Production is unchanged. The Staging APK is on the test
  emulator; English live quality awaits the same key's daily quota reset and
  silent visual/native proxy/R2 end-to-end checks remain pending. See the [work
  record](../superpowers/plans/2026-11-01-caption-quality-reliability.md) and
  [delivery evidence](../STAGING.md). Future rollout remains API first, then Mobile.

## Preserved-work integration (2026-11-01, delivered / native acceptance pending)

- Bring the preserved Thai storefront-readability and publishing-contrast fixes
  onto the current 3D-capable baseline; do not replace newer templates or flows.
- Add PR #49's safe push-error categories and independent permission-prompt
  budget without changing delivery retries, token cleanup or owner isolation.
- Integrate conditional native-app-first OAuth with trusted browser fallback
  and cancellation across account/screen changes. Opening an app never confirms
  a connection; retain authoritative nonce completion and verify native routing.
- No entitlement, schema, dependency or environment change. Delivery and
  remaining acceptance limits are in the
  [work record](../superpowers/plans/2026-11-01-pending-work-integration.md).
- These groups are integrated on main; Staging API is Live at `449b4657`.
  Mobile APK installation and native acceptance remain pending.

## 3D storefront category (2026-11-01, local candidate)

- Add ten 3D designs as a separate category beside the twenty visible minimal
  templates; preserve all 100 existing catalog entries and saved selections.
- Keep package rights at Basic 2 / Starter 7 / Pro 20 active links. Published
  shop links remain open to every visitor without login; owner editing stays private.
- Use shared catalog version 2, native previews and matching public CSS with
  bundled artwork. Keep real shop content and customization separate from art.
- Preserve older apps with response-only appearance fallback and explicit
  `X-PostDee-Profile-Catalog: 2` negotiation. Deliver API before Mobile; no migration.
- Finish full suites, artwork parity and native/browser visual checks before
  delivery. No merge, push or deployment is authorized for this new feature yet.
  See the [implementation and verification checklist](../superpowers/plans/2026-11-01-3d-storefront-templates.md).

## System failure recovery (2026-11-01, Mobile candidate)

- Report explicit push-registration errors and allow the next bell tap to retry;
  preserve background startup, token rotation and account isolation.
- Use safe Thai/English recovery messages for channel load/connect/refresh and
  failed publishing when returning to the saved draft; preserve idempotent retry.
- Report non-dead-token FCM failures through a sanitized Sentry operation,
  retaining the existing push result and dead-token cleanup behavior.
- Follow-up: tag each report with an allowlisted Firebase error code
  (`push_error`, else `other`), and stop counting the user's time on the
  first-time permission prompt against the bell's 10-second budget.
- Custom Sentry error alerts and a Staging `/ready` monitor are configured.
  A native test email reached the owner. Staging's missing FCM send permission
  was approved and granted; foreground delivery was then confirmed on build
  12090. A real outage/recovery drill remains separate. No schema migration.
- See the [verification record](../superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01).

## Historical work reconciliation (2026-10-30, local implementation)

- Compare preserved worktrees and backups against verified main `59ad8f00`;
  retain all historical files and port only active behavior still missing.
- Close the caption admission gaps: legacy transcription uses the existing
  concurrency budget; Gemini reserves credits before downloading; a busy
  pre-provider rejection releases its account-deletion operation ticket.
- Preserve per-channel/add-on accounting, fallback refunds, media ceilings,
  owner fences, English UI and the retired-feature boundaries.
- Complete the preserved Android launcher intent: `-OpenOnly`, exact Pixel_8
  selection and identity rechecks after a long build; retain UID/storage guards.
- Record delivered duplicates, outstanding tooling/UX candidates and verification
  in `docs/superpowers/plans/2026-10-30-pending-work-reconciliation.md`.


## Retired Features (2026-11-01)

These features are out of the active product. They are not planned work or
launch requirements, and sections below that still describe them are history.
The canonical table, with what code remains and why, is in `AGENTS.md` under
"Retired Features"; it wins when an older section disagrees.

- AI video editing / auto editing, including the editor, subtitle burn-in,
  music and sound effects, beat sync, and editing minutes/top-ups. The
  navigation entry was replaced by Store link on 2026-10-05, and since
  2026-10-24 every `/ai-edits/*` request answers `410 AI_EDITING_RETIRED`
  unless the `AI_EDITING_ENABLED=true` rollback switch is set.
- Groq as a transcription or planning provider.
- AI Clip Review (`/clip-reviews`).
- Social post analytics, including the dashboard, post-detail/publish-result
  actions, onboarding promises and Pro package benefit. Authenticated
  `GET /analytics/summary` returns `410 ANALYTICS_RETIRED`; the legacy
  `canUseAnalytics` field remains `false` for every plan. Historical metric
  data and account cleanup remain, as do publishing/delivery records and
  Firebase app telemetry. No new metric provider is planned.
- Home monthly views/likes cards and their analytics request.

The analytics retirement needs no schema migration or environment change.
Roll out the Mobile removal before or together with API retirement. Older
clients can receive the explicit retired response until upgraded; this local
candidate does not claim a hosted deployment or app-store release.

## Support chat with an AI helper (2026-10-28, phase 1 local candidate)

Goal: when the app has a problem, customers can ask in the app and get a
grounded answer, with an administrator able to step in.

1. **Service status notices (built, local candidate).** Owners publish, update
   and close notices in the admin console's "สถานะระบบ" tab; open notices show
   as a banner at the top of Mobile Home. See the
   [phase 1 plan](../superpowers/plans/2026-10-28-service-status-notices.md).
2. **Support chat room (built, local candidate).** Mobile "แชทกับทีมงาน"
   under Account help shows known service notices, polls every 5 seconds while
   open and retries failed sends safely; the admin console's "แชทช่วยเหลือ"
   inbox lets owners and viewers reply and close; a reply sends a generic push;
   conversations cascade-delete with the account. See the
   [phase 2 plan](../superpowers/plans/2026-10-28-support-chat-room.md).
   Follow-ups: tapping the reply push should open the chat (today it opens the
   app), and the privacy policy should mention stored support messages.
3. **Dot, the AI support helper (built, local candidate).** Answers most
   chats from open notices, recent Sentry errors by area, plan facts and the
   member's own recent publish results; flags the chat for a person on money
   topics, unexplained account problems or on request, and keeps helping;
   never acts on the account; labeled as AI; 20 replies per member per day;
   switched per thread and globally (off by default). The admin status tab
   shows Sentry signals and can draft a notice from one. Before launch: update the privacy
   policy (chat text goes to OpenAI) and test answer quality on Staging. See
   the [Dot plan](../superpowers/plans/2026-10-28-support-bot-dot.md).
4. **Automatic signals (partly done).** Sentry signals and draft-a-notice are
   built with phase 3. The 2026-10-29 admin alert candidate adds a web badge
   counting all `WAITING_TEAM` conversations (visible-tab polling every 30
   seconds) and one generic Firebase push per conversation that starts waiting
   for the team, to owner/viewer Mobile devices. Handoff-only requests affect the badge but
   send no extra push. Existing Firebase push configuration and an opted-in
   signed-in admin device are required; no new migration or Mobile build.
   Local checks do not establish real device delivery or production readiness.
   Still later: publish-failure-rate signals from the database.

## Shop-link limits by plan (2026-10-26, API on Staging)

- Basic/free allows 2 links, Starter 199 THB/month 7, and Pro 299 THB/month 20.
  Resolve access through the existing effective-plan rules, including active
  valid trials; expired paid access falls back to Basic unless another valid
  entitlement applies.
- New draft additions count every stored link, including disabled links.
  Preserve over-limit legacy drafts for viewing, editing, ordering, deletion
  and disabling; allow additions again only when the total is below the plan
  limit. Keep the 20-link hard storage/input ceiling.
- Do not change an already published page on downgrade. Its next explicit
  publish/update must send only an enabled subset within the current limit.
- Add `subscription.maxProfileLinks` to the existing billing snapshot and
  enforce `403 LINK_IN_BIO_LINK_LIMIT_EXCEEDED` on the server before changing
  the published snapshot. Mobile verifies fresh entitlement before opening Add,
  confirming an addition and publishing. Verification failures block these new
  operations while preserving local edits to existing content.
- Deploy API before Mobile. Old Mobile safely receives the new limit error;
  a missing field from an older API uses the client 2/7/20 mapping only after a
  successful fresh subscription read. No production header override, schema
  migration, dependency or provider is added. API commit `f4f39922` is live on
  Staging; Mobile build 12060 is installed on the test Emulator. Store and
  Production release remain separate. See the
  [scope and release checks](../superpowers/plans/2026-10-26-shop-link-plan-limits.md).

## Account deletion PostPeer profile cleanup (2026-10-25, source candidate)

- 2026-10-26 Staging acceptance: PR #36 merged and deployed; with deletion
  temporarily enabled, a disposable account was deleted through `DELETE /account`
  and another through the admin console, both removed from Firebase, with no
  error logs. Staging was restored to deletion off. PostPeer and real R2 object
  cleanup were not exercised; see `docs/STAGING.md`.

- The durable PostgreSQL owner drain and deletion authorization are already
  Live on Staging since 2026-10-14; docs that still called the coordinator
  process-local are corrected.
- After every PostPeer integration disconnects, `DELETE /account` now deletes
  the emptied PostPeer profile (`404` is idempotent) so a connect page left
  open in a browser cannot attach an account after deletion, then drops the
  local mapping so retries skip the deleted profile. A failed profile delete
  keeps all data and returns the existing retryable
  `503 ACCOUNT_SOCIAL_CLEANUP_FAILED`.
- The Production Blueprint now uses strict `UPLOAD_PROTOCOL_MODE=multipart`
  (only the owner has installed builds), closing late legacy signed-PUT
  uploads after deletion; Staging keeps `dual` until changed in its Dashboard.
- 2026-10-26: public `GET /account-deletion` page for the Play listing (in-app
  steps, email request answered within 30 days, data deleted/kept) and the
  support contact moves to `postdee.support@gmail.com` in Mobile and legal
  drafts.
- 2026-10-26: owner-only admin console **ลบบัญชีนี้** action for verified email
  requests runs the same `DELETE /account` saga (no member re-sign-in), with
  typed email confirmation, an email-free reason, protected admin UIDs, a
  retryable request id and a retained `AdminAccountDeletion` record shown in a
  new **ประวัติการลบบัญชี** page. Additive migration
  `20261026010000_admin_account_deletions` must run before this API; the action
  stays closed while `FIREBASE_AUTH_DELETE_ENABLED=false`.
- No schema, migration, flag, response field or Mobile change; API-only deploy.
  `FIREBASE_AUTH_DELETE_ENABLED` stays `false` until a disposable Staging
  account passes real Firebase/R2/PostPeer cleanup, the Production service
  account is confirmed and a public deletion page with a monitored contact
  exists. See the
  [profile cleanup plan](../superpowers/plans/2026-10-25-account-deletion-postpeer-profile.md).

## Post quota on the clip step (2026-10-25, follow-up candidate)

- Show a compact strip immediately in the uploader's clip-selection step, even
  before a clip is selected: effective plan badge, monthly remaining/limit in
  `เครดิต`, used post
  units and a thin progress bar. Show a small paid purchased-credit line only
  when nonempty; explain Basic's phone-verification gate.
- Reuse `GET /billing/subscription` fields through a dedicated background
  post-quota loader, separate from imperative subscription preflight calls.
  Load on composer entry with an empty or handed-in clip; refresh for
  selection/reselection, resume, auth
  changes, successful in-composer subscription resync and post acceptance/failure
  or recovery while the composer stays open. Billing/phone changes are observed
  on those refreshes. Guard owner/session/request/clip scope and show loading/retry
  unless all monthly limit/used/remaining fields are valid, without inventing zero.
- Preserve post-unit limits, add-on consumption, phone/publish gates, the
  wizard and all caption-credit work. Selection does not spend quota, start AI,
  publish or initiate payment. No new API, backend, schema, migration, price,
  provider or flag change. The UI needs an updated Mobile build and installation;
  a Render API deployment does not update the installed screen. Record actual
  checks/delivery separately in the
  [post-quota strip plan](../superpowers/plans/2026-10-25-post-quota-strip.md).

## AI caption credits per selected channel (2026-10-25, implementation candidate)

- Charge 1/2/3/4 credits for 1/2/3/4 selected AI caption channels. Keep one
  provider operation and show `สร้างแคปชั่น · N เครดิต` on the existing action.
  Shared-caption and legacy keyword requests remain one credit.
- Reserve the whole request atomically, monthly credits before retained add-on
  credits. Insufficient total balance must not partially debit or call AI.
  Refund the entire batch for fallback/failed/incomplete generation; successful
  generation remains charged if its preview is dismissed.
- Derive cost on the API and confirm the displayed cost with `expectedCredits`.
  Reject old/mismatched multi-platform requests with `409
  AI_CAPTION_COST_CONFIRMATION_REQUIRED` before charge or provider work. Return
  `requestedCredits`, `chargedCredits` and existing `charged` quota metadata;
  insufficient quota includes actual remaining balance and required cost.
- Coordinate API/Mobile rollout: older multi-platform apps require an update,
  and newer Mobile against the older API can overquote its one-credit charge.
  No plan allowance/price, add-on pack, schema, migration, provider or flag
  change. This record does not establish deployment or real-provider/device
  acceptance; track validation in the
  [credit-per-channel plan](../superpowers/plans/2026-10-25-caption-credit-per-channel.md).

## Compact AI caption quota strip (2026-10-25, visibility follow-up candidate)

- Show the approved small strip above the AI action in both shared/advanced
  modes for every validated plan: actual plan badge, monthly remainder/limit,
  used credits and a thin remaining bar. Basic shows zero monthly allowance,
  retained historical usage and a small Starter/Pro eligibility hint, without
  unlocking AI or presenting its retained bank as spendable.
- Read actual authenticated quota through `GET /captions/quota` on composer
  entry/resume; update from generation independently of caption edits or
  advanced-preview acceptance. Retry failed reads and refresh after failures
  or pending refund recounts without inventing a zero balance.
- Preserve nonexpiring add-on credits: show a short credit line only when a
  paid bank remains, and disable AI when known paid total availability cannot cover
  the selected request cost.
  Keep the existing wizard, selection/preview/undo, trial/owner guards and
  manual editing/posting behavior. No package-rule, flag or schema change.
- Deliver the additive API before the Mobile build; older API `404` responses
  show unavailable/retry. This entry does not establish a deployment or real
  provider/device acceptance. The visibility follow-up needs an updated Mobile
  build/install; API deployment alone does not update this UI. Credits remain
  the display unit and per-channel caption cost is unchanged. Track checks and delivery in the
  [quota-strip plan](../superpowers/plans/2026-10-25-caption-quota-strip.md).

## Per-channel clip-duration alerts (2026-10-25, local candidate)

- Warn after video pick/prefill/draft restore and show a duration error beside
  each connected channel. Disable incompatible unselected rows while allowing
  selected incompatible rows to be unchecked; never trim or silently deselect.
- Block Next/final confirmation while a selected channel has a duration error.
  Select all adds compatible channels without removing existing selections.
- Use Facebook Page Reels 3–90 seconds, YouTube Shorts at most 180 seconds,
  Instagram Reels 3–900 seconds, TikTok Inbox at most 600 seconds and TikTok
  Direct at most min(600 seconds, fresh connected creator limit).
- Unknown source duration is not a pass. Preserve actual outgoing-file checks,
  TikTok preparation/consent, cached receipts, accepted recovery, owner scope,
  quotas and already accepted schedules. No backend/schema/flag change.
- Mobile tests, analysis and Staging APK12052 build/package/signature checks pass;
  installation, runtime and provider E2E remain unverified.
  Source review dated 2026-10-25 is not real-account publishing evidence. See the
  [contract and source record](../superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate).

## Facebook Page Reels only (2026-10-24)

- Retain `FACEBOOK_REELS` and always send PostPeer `platform: 'facebook'` with
  `platformSpecificData.contentType: 'reel'`; never fall back to a Page feed video.
- Preserve `PUBLISH|PAGE_DRAFT`, optional `isAiGenerated`, per-platform captions,
  immutable target snapshots, existing TikTok Direct and billing safeguards.
- Remove feed-specific Facebook media limits; the 2026-10-25 local candidate
  separately adds the documented 3–90-second API Reel duration guard. Keep
  actual-media verification and provider validation. Signed thumbnails
  remain best effort, with Reel display and real-account publish/draft E2E pending.
- No new client fields, environment variables or migrations. Updated publishers
  also route existing queued/scheduled Facebook jobs to Page Reels.

## Preview from final post review (2026-10-24, local candidate)

- Replace clip/caption edit links with one `พรีวิว` button below the thumbnail;
  keep channel editing and existing wizard Back navigation.
- Preview the actual local clip in approximate views for selected destinations
  only, with their effective caption/account identity and resolved YouTube title.
  Preserve chosen-cover capability and watermark notes.
- Keep post metadata bound to its captured owner session while preserving plain
  local playback and owned temporary-network playback. Preview performs no AI,
  upload, FFmpeg rendering, publication or quota mutation.
- Add the approved TikTok-style bottom gradient, real caption/identity,
  decorative heart/comment/save/share rail with no counts, bounded caption
  expansion and safe narrow/large-text/landscape fallback. Label clip audio
  without inventing song details.
- Add playback-only volume 0–100%, committing slider changes on release, with
  mute/restore and retention across tabs/retry. Preserve owner/lifecycle/timeout
  guards; change neither system volume nor export audio.
- Preserve refreshed main `6afe4d6` (runtime `342470f`) and its Facebook routing/media behavior;
  use generic Facebook in this preview without claiming verified publication.
- Full Mobile rerun passes **2,867 tests / 6 skipped**. Analyzer, **150** Staging,
  **187** API/typecheck and **10** real-font visual checks pass. APK **12049**
  builds with eight source/environment checks passing and is installed with
  unchanged UID/storage. After manual sign-in, native play/pause/seek and volume
  100% → 36% → mute → 36% → 62% pass on an existing 45-second draft; Back preserves
  its clip, empty caption, zero destinations and one draft. An initial transient
  pause error recovered on explicit resume/pause; its cause is unconfirmed.
  Current Home shows Free with only YouTube connected, so latest TikTok/Instagram
  native tabs and the earlier Pro demo draft's restoration remain unverified.
  Older 12048 TikTok native evidence and final visual tests retain their separate
  scope. No draft save/field edit/AI/upload/post/purchase occurred in this follow-up.
  Scope is 14 files; the bounded Sentry fixture changes tests only and
  process telemetry suppression changes no SDK/OS/production monitoring.
  No main/push/cloud deployment of this preview feature has occurred.
  No API/schema/dependency/configuration change is needed. Prior verification
  history and final results are in the
  [post-preview plan](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Immersive post-preview follow-up (2026-10-24, local APK 12051)

- Follow the supplied full-screen reference: remove the bottom seek/replay/time/
  volume panel only from post preview, keep the actual video at its natural
  aspect ratio without cropping, and overlay caption/identity and decorative
  heart/comment/save/share icons. No social counts or account are fabricated.
- Tap the canvas to play/pause. Put playback-only volume behind the top speaker
  button; preserve mute/restoration, command/lifecycle and ownership safeguards.
  Plain local and authenticated network clip viewing retains its prior controls.
- Keep selected-platform chips, effective captions and YouTube titles. An empty
  destination selection still shows the shared caption and generic social rail.
  Move explanatory notes into an inline information panel that pauses playback
  and is removed together with the owner-bound preview.
- Preserve refreshed baseline `8872f0e` and its nine incoming API-security/docs
  commits. The refresh introduces no Mobile/schema change, and all ten candidate
  Mobile runtime/test hashes remain unchanged.
- Before the cosmetic follow-up, 12050 Mobile passes **2,880 tests / 6 skipped**, analysis has no issues
  and joint preview checks pass **76**. Fresh-baseline API static/build checks
  and **206 tests across 11 files** pass; this scope is distinct from 12049's 187.
  Final **163** Staging and **15** exact-color visual checks also pass. APK
  **12050** builds with eight complete-source and package/Firebase checks
  matching. Installed 12050 retains account/storage/draft. Native immersive tap
  play/pause, absent bottom controls and inline volume 100% → 34% → mute → 34%
  pass on the existing zero-target draft. An initial startup ANR recovered with
  one app-only restart; its cause is unconfirmed. Connected TikTok tab acceptance
  remains unverified. Final cosmetic **12051** adjusts Staging status-bar contrast,
  passes **44** player/**165** Staging checks and analysis, and builds with eight
  source/package/Firebase checks matching. Installation preserves UID/storage;
  native play/pause/replay, volume, information, Back and readable status icons
  pass. Its cold start reaches Home without an app restart. The actual clip is
  landscape/letterboxed and has zero destinations; native iOS and connected
  TikTok tabs remain unverified. The subsequent user instruction authorizes
  `main/push` for the verified UI without a backend deployment.
  Prior 12049 results are historical
  and do not establish acceptance of this candidate. No API/schema/dependency/
  configuration/backend change or publication is introduced. Track results in
  the [post-preview record](../superpowers/plans/2026-10-24-publish-post-preview.md).

## Looping wheel time picker (2026-10-24)

- Share one 24-hour Flutter wheel picker between Create Post and Calendar
  rescheduling. Loop hours/minutes independently without altering the date.
- Preserve the initial existing time, uploader 18:30 fallback, Cancel semantics,
  device-local display and UTC request serialization.
- Keep future-time/Starter 14-day/Pro 30-day rolling limits, monthly quota,
  auth/owner checks and queue safeguards unchanged. No API or migration change.
- Full Mobile tests (2,819 passed / 6 skipped), analyzer, 93 Staging-configured
  checks, real-font light/dark rendering and exact-source APK 12046 pass.
  The user subsequently authorized main/push. Native installation/acceptance
  and backend deployment are not part of that Git delivery. Record results in the
  [wheel-picker plan](../superpowers/plans/2026-10-24-wheel-time-picker.md).

## Social linking security Batch 2 (2026-10-23, review candidate)

- Gate newly discovered integrations behind one-use owner/platform/profile
  attempts, with 10-minute expiry, hashed nonces and pre-connect ID baselines.
  Leftover same-platform integrations are deleted before the baseline, so an
  abandoned attempt cannot block that account from reconnecting.
- Enforce account ownership uniqueness atomically in memory and Prisma, return
  safe 409 conflicts and show actionable Thai guidance in Mobile.
- Preserve saved-account metadata refresh and protect newer links from stale
  provider responses. Keep account deletion and disconnect cleanup scoped.
- Add read-only duplicate preflight and a transactional migration that aborts
  on duplicates without modifying user data. Real target duplicate counts
  remain unverified; network access/suspension settings were not changed.
- Deliver Batch 2 as a separate PR only. Before any separately authorized
  rollout: resolve duplicates, apply migration/API, then update Mobile; old
  clients cannot finish new links. Validate PostPeer shared-URL consent/browser
  binding, stable external IDs and reconnect ID reuse before claiming full
  initiating-human binding. No provider/dashboard change, deployment or app
  installation is part of this task. Track exact checks in the
  [Batch 2 record](../superpowers/plans/2026-10-23-social-linking-security-batch2.md).

## Compact caption AI controls (2026-10-23, Staging delivered)

- Replace the advanced target chips with a uniform two-by-two grid under
  `ให้ AI ช่วยเขียน` and `เลือกช่องทางที่ต้องการ`.
- Put the full existing writing profile and clip guidance behind `สไตล์`.
  Remove select-all/clear and the standalone cost row. Show the cost on the
  single action, now `สร้างแคปชั่น · N เครดิต` under the 2026-10-25 contract,
  disabled when no channel is selected.
- Preserve four manual editors, draft targets, selected-only AI preview/apply/
  undo. The original fixed one-credit rule is superseded by the 2026-10-25
  per-channel contract. The original presentation release introduced no API,
  contract, quota, schema or backend change.
- Follow-up source `4a1c0f9` is merged/pushed to main; Staging APK 12045 is
  installed with account, UID and internal storage retained. Selected targets
  show only a green border and unobscured logos. Analyzer, 35 Staging checks,
  semantics and light/dark rendering pass. Native zero/two-target checks pass;
  all-four native interaction was stopped after independent screen changes.
  Earlier compact-panel full-suite/style-cancel evidence is recorded separately.
  No live AI request, profile save or publication was made.
  The original UI used the then-current API without a backend redeploy; the
  later pricing change requires coordinated delivery. Track results in the
  [compact-panel plan](../superpowers/plans/2026-10-23-caption-ai-compact-panel.md).

## Select AI caption channels (2026-10-23, Staging Live)

- Keep four advanced manual caption editors and start AI targets empty. Let
  users explicitly choose 1–4 supported channels before generation, independently
  of the destinations they later publish to.
- Request only the chosen channels. Preview, apply and undo only those variants,
  retaining unselected caption text and guarding against stale results.
- Remember targets in the current local draft across mode switches and reopening;
  exclude them from reusable channel/account preferences and post/recovery API
  settings. Historical drafts without target metadata remain readable.
- The original fixed one-credit rule for a set is superseded by the
  2026-10-25 per-channel contract. Preserve fallback refunds and plan/owner/media
  checks. The selection release's API already supported subsets; that work
  needed no backend runtime or deployment change, schema or migration.
- Checks pass 2,787 Mobile tests, 2,504 API tests, static/schema checks and
  28 Staging-configured widget smoke tests. Staging APK 12043 builds and package
  configuration checks pass. Feature `dab94fb` is on `main`/GitHub with passing
  Backend/Mobile CI and an exact-source Live Staging synchronization deployment.
  APK **12043** is installed, preserving account/data. Emulator smoke passes
  default-empty/disabled generation, one-target mode retention and two-target
  local-draft restoration after a cold restart. The created test draft was
  removed, restoring the original empty draft list. No real AI, credit spend,
  purchase or post occurred. iOS no-codesign CI also passes; provider quality
  and real publication remain unverified. Record actual results in the
  [selection plan](../superpowers/plans/2026-10-23-caption-target-selection.md).

## Four-platform advanced captions (2026-10-23, Staging Live)

- Add optional advanced caption settings in Create Post: hide the shared editor,
  show four manual platform fields, and offer an explicit AI request for all
  four with preview/apply before replacing text and undo to pre-AI text.
  Preserve shared and advanced edits across toggles, drafts and
  stale/account-switched asynchronous results.
- Store optional per-post captions inside the existing platform-settings JSON;
  validate and deliver each selected destination's effective text. Retain old
  clients, immutable recovery, existing disclosure/visibility/target settings and
  platform-specific limits. Facebook now targets Page Reels under the contract above.
  Preserve YouTube's explicit empty description (`caption: ""`, including
  trimmed whitespace) without falling back to shared text, while retaining
  title/settings requirements and rejecting empty overrides for the other three.
- Generate platform-adapted variants from the selected clip in one provider
  operation; the 2026-10-25 contract atomically reserves one credit per selected
  channel. Keep writing style and grounded evidence rules.
  Incomplete/malformed output is a labeled local fallback and
  uses the existing quota refund path. No new provider, credential or migration.
- Keep per-post captions out of reusable channel defaults. Derive an automatic
  YouTube title from its effective description and preserve explicit titles.
- Released to `main` and Staging: caption commit `6b06c63` plus startup owner
  conflict fix `a391bc4`; API-first installation of APK 12042 preserves data.
  Final CI passes 2,500 API and 2,767 Mobile tests. The unchanged Mobile tree
  also passes iOS compilation without signing. Existing plan/quota reads pass
  from the installed client; actual AI output and real publication remain
  untested for this feature. Results and remaining acceptance are in the
  [implementation plan](../superpowers/plans/2026-10-23-platform-captions.md).

## Sentry error reporting (2026-10-23, candidate verified)

- Add opt-in, errors-only monitoring to Flutter, the API/in-process publisher
  and the optional standalone worker. SDK pins are `sentry_flutter: 9.30.1`
  and `@sentry/node: 11.8.0`; retain the existing iOS CocoaPods build path.
- Keep `SENTRY_DSN` empty by default and deployment environments explicit.
  Staging must report as `staging` even though its Node runtime uses
  `NODE_ENV=production`; `SENTRY_RELEASE` is an optional safe build label.
- Allowlist outbound error/stack/operation/status fields; exclude customer
  content, identities, credentials and provider payloads. Retain bounded Mobile
  OS/manufacturer/model and Dart/Flutter runtime metadata without device IDs,
  device names, users or arbitrary context maps. Keep tracing,
  performance data, logs, Replay, screenshots, view hierarchies and attachments
  disabled. No API contract, schema, migration, billing or publish behavior change.
- Capture Dart/Flutter errors and safe handled API 5xx failures, plus server,
  scheduler, publishing and optional worker errors. Disable Flutter's native
  SDK/crash handling until a separate native-envelope privacy boundary is
  verified: Sentry-native crashes/ANRs remain out of scope. Preserve existing
  native Crashlytics collection whenever Firebase monitoring is available.
- Sentry owns only Dart error hooks after successful initialization; retain
  Crashlytics Dart hooks as fallback and Firebase Analytics/Auth/FCM in both paths.
- Full API regression/typecheck/build/schema checks and final-3 Mobile
  tests/analysis/build pass. APK12041 passes exact-source/native startup checks,
  retains QA Pixel_8 UID/data and reports a generic API 500 event with matching
  release/environment. Native Crashlytics collection reads enabled. A local
  API synthetic error reaches its own project. Both latest dashboard events
  lack geography after IP storage prevention and the `$user.**` scrub rule.
  No real post, purchase or native crash was triggered. Live entitlement and
  full publishing/checkout acceptance were not verified. The 2026-10-23
  `main/push/deploy` request authorizes main integration, GitHub push and Staging
  API activation. Feature `b486ca3` and lockfile-only fix `35512aa` are on
  `main`/GitHub. The first Staging build failed at `npm ci` and kept the old live
  API. After the lock fix, an initial cloud event exposed an empty-stack warning.
  The minimal API sanitizer fix `12e0589` is on `main`; its unchanged API tree
  is served by current Staging source `a0540a3`, with
  health/readiness 200, 22 migrations/none pending and no monitoring-init failure.
  Its 2,422-test API suite/static checks pass; the repeated isolated cloud event
  matches source/release/environment and shows no processing error. Prior
  Backend/Mobile CI and unsigned iOS compilation pass; current CI `39893356044`
  also passes Backend and Flutter Mobile with the Mobile tree unchanged.
  The separately authorized drain-first drill proves an actual same-process
  uncaught fatal, exact Sentry Fatal/Unhandled event, exit 1 and Render restart.
  Temporary instrumentation is removed; the clean deployment is healthy with
  all global publish counts zero. An observed roughly 33-second 502 interval
  is recorded. A crash during active publishing was not tested.
  Forced Express-main-process HTTP-error and iOS/native-crash runtime acceptance
  remain separate gates. Track
  actual results in the
  [work record](../superpowers/plans/2026-10-22-sentry-monitoring.md).

## Calendar selected covers (2026-10-21)

- Show each saved selected cover in a 9:16 thumbnail beside the compact post
  details, with a one-line caption and ellipsis plus a readable placeholder for
  missing or unavailable images. Full captions remain in post details.
- Preserve complete calendar history, date/platform filters, status refresh,
  pending activity and existing post/queue actions. Load selected-day covers
  through the existing exact-owner read with bounded concurrent requests.
- Recover a saved legacy frame when no cover image was stored, defaulting to
  the first frame when no frame choice was recorded. Preserve
  chosen images for new posts on all four supported destinations while retaining
  historical upload receipts and their retry identity.
- Keep HTTPS fetching in Dart and stream bounded video ranges through a private
  loopback proxy to the existing extractor, whose native package lacks TLS.
- No backend, schema or dependency change. The earlier installed APK12035
  exposed a legacy-data gap, and an installed APK12036 component check exposed
  unsupported native HTTPS. The expanded fix passes 2,725 Mobile tests (six
  optional skips), clean analysis and build. APK12039 is installed and native
  Calendar cover/one-line-caption acceptance passes, as tracked in the
  [work record](../superpowers/plans/2026-10-21-calendar-post-covers.md);
  the user authorized main integration and GitHub push on 2026-10-21. No API
  deployment or migration is required, and no manual cloud deployment, real
  post or purchase was performed for this release.

## Usability review follow-up (2026-10-21)

- Address the seven priority themes from the 100 synthetic scenarios: detail
  status freshness, visible validation, safe result/recovery navigation, readable
  text and small-screen onboarding, explicit disconnect confirmation, consistent
  quota units/reset time, and searchable history with channel/date context.
- Retain read-only recovery and independent per-channel outcomes. Reviewing a
  failure does not automatically resend or copy a successful channel into a new
  publish request. Existing channels, defaults, explicit consent and purchased
  credit accounting stay intact.
- New API contracts are additive: authenticated owned `GET /posts/:id` and an
  optional monthly reset timestamp. API first, Mobile second; no migration or
  new purchase/provider integration. Add-on sales stay disabled.
- Native store/provider acceptance, physical-device performance, full translation,
  notification history across sessions/devices and server-side history pagination
  remain separate work. Preserve the approved icon-only center action pending
  actual-user feedback. Local verification/delivery is recorded in the
  [work record](../superpowers/plans/2026-10-21-ux-review-fixes.md).

## Staging dependency/runtime release (2026-10-20, delivered)

- Start from verified remote `main` `c2777a8f93048d88efb596fddbaa7244dc0f3595`
  in a separate managed worktree; preserve the dirty older checkout.
- Select only Firebase Admin 14.5.0/Morgan 1.12.1 dependency fixes, the scoped
  Prisma 6.19.3/deepmerge-ts 8.0.2 override, modular FCM sender with 13 regression
  cases, and Staging configuration/tests/docs. No new schema or migration;
  retain current Mobile, admin/trial access, CI and ElevenLabs/Gemini providers.
- Reconcile local infrastructure fields to the observed Starter/main/manual
  web service and Basic 256 MB/1 GB PostgreSQL 18 database. Source `0a43e7b`
  is Live on Staging deploy `dep-dbbmva3bc2fs73bnpemg`; its original delivery
  preceded main integration.
  Candidate checks pass on Node 22.23.3/
  npm 10.9.9: predeploy 2,305 API tests pass with `--maxWorkers=2`, 18 database integration tests skip;
  typecheck/build/Prisma/catalog checks, clean install and dependency tree pass,
  and the production audit including optional dependencies reports zero findings.
- Predeploy Dashboard/shell checks confirm Staging DB/Firebase/R2 identity and
  credential presence, 20 matching applied migrations, `SELECT 1`, and empty
  publish backlog. Live Social is `postpeer`, differing from the Blueprint's
  `disabled`: preserve Dashboard values and deploy only the reviewed SHA without
  a Blueprint sync or a merge into production's `main` branch. New-instance SHA
  and Node 22.23.3 are confirmed; startup has 20 migrations/none pending,
  health/ready return 200 and no-token checks return 401. Node 26.12.0 is the
  predeploy snapshot. Provider/device E2E remains open; Production stays
  user-suspended. Documentation follow-up does not change the deployed API SHA.
  See [Staging delivery](../STAGING.md).
- Local DB follow-up on the same runtime source uses a fresh loopback-only
  PostgreSQL 18.1 fixture with all 20 existing migrations. All 18 DB tests pass
  under both UTC and Asia/Bangkok sessions; the full API suite with the fixture
  enabled passes 138 files/2,323 tests with no skips. All 18 application tables
  are empty after cleanup and the fixture server is stopped. No runtime code,
  schema or deployment changes; provider/device acceptance remains open.
- The user subsequently authorized main/push. Runtime `0a43e7b`, delivery docs
  `39f96f9` and DB follow-up `ad788aa` are fast-forwarded into `main` from
  `c2777a8`. Only documentation changes afterward; verified API/Mobile inputs
  remain unchanged. A `[skip render]` integration commit preserves the observed
  Production user-suspended and Staging manual-deploy state; no new API deploy.

## Publishing progress motion (2026-10-20, locally verified and Staging APK installed)

- Local Home follow-up: improve visibility of sending feedback using Calendar's
  badge → inset rail → actual channel result order, retaining shared motion and
  status/poll/navigation behavior. See the
  [Home work record](../superpowers/plans/2026-10-20-home-publishing-feedback.md).
- Implemented the selected smooth full-screen progress treatment while retaining
  real stage percentages, outcome labels, publishing/retry and navigation guards.
- Lifecycle/reduced-motion behavior, narrow/enlarged-text layouts and truthful
  outcomes pass 51 focused cases and the full Mobile suite (2,488 passed / three
  optional skips). The final opt-in render passes separately with five pending
  screen captures. Analysis is clean; Staging x86_64 APK12028 is built and its
  package/environment verified. Guarded native update to 12028 passes, preserving
  the signed-in Home, existing draft, quota, connected channels and history.
- Source is integrated into `main` on 2026-10-20 for the authorized main/push
  delivery. No API/configuration/schema/dependency changes or migration;
  no real provider publishing was used and no API deployment is required.
- [Work record](../superpowers/plans/2026-10-20-publish-progress-smooth-motion.md).

## Remembered channel settings (2026-10-20, YouTube native restart verified)

- Remember allowlisted choices locally per owner, endpoint and connected channel.
- Preserve explicit Save/Cancel, same-clip draft precedence and fresh content
  declarations. TikTok privacy and interactions remain manually selected.
- Integrated follow-up: preserve TikTok music/policy checkmarks while editing viewers,
  interactions or AI in the open sheet; keep disclosure/account/content
  invalidation. Add sequence regressions for all four platforms; see the
  [consent work record](../superpowers/plans/2026-10-20-platform-settings-consent.md).
  Source is in `main` for the authorized main/push delivery; APK12029 is locally
  verified but not installed. No API deployment or migration is needed.
- Guard delayed reads/writes against account, channel and form changes; clear
  owner defaults after successful account deletion. No server migration.
- Local full Mobile verification passes: 2,480 tests, two optional skips and clean
  analysis. Staging APK12027 is built and installed. Native YouTube Save and
  force-stop/restart restore the reusable choices in a fresh post, while
  clip-specific declarations stay unanswered. Cancel/reopen and final Home
  preservation also pass. Meta coverage remains automated fixtures. Integrated
  into `main` with smooth progress on 2026-10-20; no API deployment is required.
  Evidence and delivery limits:
  [work record](../superpowers/plans/2026-10-18-remember-platform-defaults.md).

## Publishing activity (2026-10-18, Android Staging delivered)

- Implement selected variant 3 in Home, Calendar and detail: one motion clock
  per post drives the sending badge, indeterminate rail and sending channel
  icons, with real per-channel results and no fabricated percentage.
- Refresh Home's existing recent-post read every 30 seconds only for loaded
  `PUBLISHING` posts, while resumed, active, on the current route and owned by
  the current signed-in user. Preserve Calendar's existing visible
  `QUEUED`/`PUBLISHING` polling. Detail was a snapshot in that release; the
  2026-10-21 usability candidate adds a single-post GET and detail refresh.
- Preserve reduced-motion/ticker/lifecycle guards and delivery-outcome truth.
  No API, schema, dependency, flag, entitlement or migration changes. Targeted
  tests pass 145/145; full Flutter passes 2,437 with two optional previews
  skipped, and analysis has no issues. Release CI repeats the suite, tests 17
  configuration/receipt guards and builds APK 12026 with the existing Test Store
  settings. APK inspection, local signing, guarded update and native
  Home/Calendar/detail/Account smoke checks pass with retained user data.
  The compatible Staging API is Live. Native active-sending/FPS and new provider
  publication remain outside these read-only checks; see the
  [implementation plan](../superpowers/plans/2026-10-18-publishing-motion.md).

## YouTube title from shared caption (2026-10-18, local implementation)

- Write one caption and preview the YouTube title automatically: first sentence
  of the first nonempty line, `<`/`>` removed, maximum 100 Unicode code points.
  Keep the full caption as the description with existing guards unchanged.
- Offer `ปรับชื่อเฉพาะ YouTube` for an explicit title; preserve it across caption
  edits and provide `ใช้ชื่อจากแคปชัน` to reset. Keep automatic/custom choice in
  existing local drafts and resolve the nested API title before review/send.
- Allow a blank caption only for YouTube-only intent with a valid explicit
  `platformSettings.YOUTUBE_SHORTS.title` and every required YouTube declaration,
  including create, accepted replay and read-only recovery. Other destinations
  still require a caption. Preserve readiness, quota, scheduling and target checks.
- Local automated verification passes; [results and delivery limits](../superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
  include APK12025 build/install with retained data and basic Home launch.
  Entitlement loading, exact updated API deployment and provider publication
  remain unverified. No new migration, API field or service configuration is
  needed; blank descriptions require the updated API. Earlier records remain historical.

## Unified channel settings (2026-10-18, Staging delivered)

- Use one compact/scrollable settings shell for four platforms with account
  identity, grouped fields, Cancel/Save, keyboard support and validation reasons.
- Keep TikTok Inbox short and independent of Direct capability loading; fetch
  fresh capabilities for Direct, reject stale results and preserve manual consent.
- Keep YouTube title, audience, realistic synthetic-media and certification
  choices explicit; show Instagram feed/cover and Facebook Page Reels/draft intent.
- Add optional IG/FB AI-media disclosure through draft, review, immutable intent,
  API validation and PostPeer mapping, preserving absent legacy declarations.
- API regression suite passes 127 files / 2,207 tests with typecheck/build/Prisma.
  Mobile **2,371 tests** pass (two optional previews skipped), analysis and the
  Staging APK12024 build pass; the new five-sheet preview runs separately. Evidence:
  [the work record](../superpowers/plans/2026-10-18-unified-platform-settings.md).
- Source `866f0e3` is merged/pushed to main and Live on Staging deploy
  `dep-dba2oieq1p3s73a3g6qg`. Exact-source Backend/Flutter CI `39089186176`
  and unsigned iOS `39089186129` pass; health/readiness return HTTP 200.
  Staging's API contains its memory-queue publisher, with no separate worker.
  Android **12024** is installed after a verified full AVD backup, adding a
  separate 16 GiB private volume and recovering the existing data. A guarded
  same-volume reinstall and cold boot preserve version/UID/storage. Native Home,
  the same two drafts, local video playback and a read-only TikTok Inbox check
  pass. Other new native platform dialogs/publication are not claimed. Other
  environments must release API/all workers before Mobile; no migration, plan or service
  environment change is needed.
  Connected-account publication and iOS device delivery remain separate checks.
- Guard future Android updates against silently selecting another storage
  location. The launcher verifies the current mounted volume/UID/version, pins
  that volume, preserves the build number and fails without uninstalling or
  clearing data. Staging `run` rejects adopted Android storage; use the guarded
  launcher followed by `flutter attach` instead. This separate installer/tool
  follow-up has local validation; the earlier CI and Staging deployment cover
  source `866f0e3`. The user authorized its separate tool/document push.
- Follow up separately on a restored old draft's connection warning despite
  TikTok/YouTube being connected. Source inspection suggests initial connection
  loading leaves an earlier validation message stale; add a targeted regression
  before changing the Dart flow. This storage update does not claim publishing.

## Administrator console and trial access (2026-10-18)

- Delivered follow-up: consistent read snapshots, batched all-account usage reports
  with UTC date ranges, whole-cohort totals, explicit quota/delivery/AI-reservation
  definitions and safe manual/visible-page refresh. Preserve owner/viewer and
  trial/paid-access boundaries. Actual local PostgreSQL concurrency/load and
  responsive browser flows pass. Source `fc457b2` is merged/pushed to main and
  Live on Staging deploy `dep-dba64iqjnfac73egt8i0` at 13:10:11 Bangkok;
  exact-source API/Flutter CI `39102818467`, health/readiness, source assets,
  fresh owner login and all-account report reads pass. No trial/customer writes,
  Mobile update, new migration or flag change were needed. See the
  [usage accuracy work record](../superpowers/plans/2026-10-18-admin-usage-accuracy.md).

- Implement seven Thai admin views, member/monthly-usage inspection, safe post
  failure summaries, trial-period reports/CSV and audit history.
- Separate paid RevenueCat entitlements from local expiring Starter/Pro trials;
  support grant/extend/revoke with 7/14/30-day presets and preserve usage.
- Restrict mutations to recently authenticated allowlisted Firebase owners;
  viewer roles are read-only. Use atomic versioned/idempotent grant-and-audit writes
  behind target account deletion fences. Keep all flags disabled by default.
- Local implementation and fixture/database/browser verification are recorded in
  [the implementation plan](../superpowers/plans/2026-10-18-admin-console-and-trial-access.md).
  Source `50fba5e` is Live on Staging with both earlier migrations and healthy HTTP checks;
  the read-only Firebase credential is installed and both flags are enabled in
  its API/memory-queue process. Owner identity, Web app and sign-in domain are configured.
- Manual Google owner sign-in and all seven live read-only views now pass, with
  member search/details, post status/platform/date filters, trial review/cancel
  and 390px responsive checks. Still verify authorized real trial grant/extend/
  revoke, nonempty CSV, live ordinary-user denial and Mobile trial refresh.
  No real customer trials were granted. Report estimates require
  operator-supplied rates; conversion
  attribution and invoicing are outside this version.
- Update Mobile billing to confirm purchased access independently of trials and
  gate legacy purchase preparation during a trial upgrade before customer rollout.
- Admin UX follow-ups are pushed to main and Live in `dep-dba5im61egvs739eoteg`:
  Thai overview/per-channel results distinguish draft delivery and unknown
  publication outcome; neutral member details precede explicit trial actions;
  empty Trials/Reports/Audit explain next steps and disabled CSV. Owner/Viewer,
  local grant/extend/revoke, report CSV and 390px layouts were verified with
  memory fixtures; these do not replace the remaining live acceptance checks.
  API/Flutter CI `39100690775`, release asset hashes and existing-owner overview/
  post reads pass. Fresh owner login into the new UI remains unverified.

## Channel publishing preflight (2026-10-15, Staging delivered)

- Add consistent YouTube/Instagram/Facebook caption guards to Mobile, new API
  requests and the provider publisher; retain TikTok and accepted replay behavior.
- Add read-only owner-bound channel readiness with reconnect/permission guidance,
  explicit evidence only, unverified unknown capabilities and API-404 compatibility.
- Probe the actual outgoing file before upload; preserve original media, local
  drafts, optional receipt metadata and unknown request identity across retries.
- Expose account revisions for every connected platform and recover accepted
  original submissions through an owner-scoped read-only lookup before new
  preflight guards, without creating or enqueueing another post.
- Keep YouTube title suggestion editable and blank-only; display every selected
  YouTube declaration, Instagram feed choice and YouTube Terms notice at review.
  Facebook now targets Page Reels; real-account Reel E2E remains pending.
- Backend **2,163 tests**, Mobile **2,351 tests** (one optional preview skipped),
  typecheck/build, schema/helper checks, analysis and the exact Staging APK build
  pass. Diagnostic runtime evidence and remaining external checks are in the
  [verification record](../superpowers/plans/2026-10-15-platform-publish-preflight.md).
- Source `2e86634` is merged/pushed to main and Live on Staging deploy
  `dep-db8focbrjlhs73bs5s90`. Exact-source Backend/Flutter CI `38766556966` and
  unsigned iOS `38766556987` pass. API shipped before the data-preserving Android
  **12023** update; login and both drafts remain, authenticated readiness reads
  and refreshed Home pass. No new database migration is required.
- TikTok/YouTube remain connected with unconfirmed publishing capabilities;
  Instagram/Facebook are disconnected. Real publication, iOS device checks and
  Production rollout remain unverified and outside this delivery.

## TikTok Direct Post (2026-10-15, Staging delivered)

- Implement account-bound creator-info, explicit privacy and interaction choices,
  commercial/AI disclosure and consent. Keep Inbox available and preserve all
  existing draft/private delivery and idempotency behavior.
- Recheck account revision/current capabilities before accepting new posts and
  again at worker execution. Do not change privacy or fall back to Inbox silently.
- Require selected-platform final Direct proof; bounded status GET must never
  resend an accepted CREATE. `LIVE` means published to the selected audience.
- Delivered source `5681602` to main and Staging deploy `dep-db8ep7brjlhs73e46qc0`,
  then updated Android to 12022 without clearing data. Exact-head Backend/Flutter
  CI `38757735457` passes; iOS CI `38757735448` passes its unsigned build and
  artifact checks. No iOS device test or installation is claimed.
- Read-only account-bound creator options and the actual logged-in settings UI
  pass. Provider audit/public approval and a real Direct publication remain
  unverified; no upload, publication, historical repair or Production change was
  made. Other environments need API-first rollout with no new schema migration.
- Record exact targeted/full verification and release evidence in
  [the implementation record](../superpowers/plans/2026-10-15-tiktok-direct-post.md).

## TikTok Inbox CREATE confirmation (2026-10-15, Staging delivered)

- Correct the later 13:48 local FAILED result whose canonical provider GET
  proves an Inbox handoff. The documented CREATE summary reproduces rejection
  before GET; its use in the real incident is inferred because that raw CREATE
  response was not captured.
- Implement narrow bounded GET confirmation for requested INBOX_DRAFT using a
  genuine CREATE post ID when the successful selected summary lacks status/ID.
  Keep strict selected-platform Inbox evidence, failure/pending
  precedence and provider-ID binding; never resend the POST or infer success
  from parent status or a messages URL alone.
- Regression-first tests reproduce 21 failures; all 102 corrected publisher tests
  pass and independent review finds no blocker. Full API verification passes
  119 files / 1,981 tests, typecheck/build, Prisma checks and two compiled smokes.
- Source `e191ed7` is on main and Live on Staging deploy
  `dep-db8dr449v7es738gr9vg` at 14:07:09 UTC; CI `38747979249` passes Backend
  and Mobile (2,252 tests/analysis). Health/readiness pass twice, with 18 migrations
  and the empty-backlog guard verified. The separate two-row repair/readback and
  APK12021 Calendar/detail confirm `ส่งเป็นร่างแล้ว` at 14:13 UTC. All five
  unresolved markers are preserved; no provider resend or new APK is included.
  User-side TikTok Inbox/public posting remains unverified.
  Preserve the completed earlier repair, native APK12021, phone-gate UX,
  schema, quotas, flags and Production. Plan:
  `docs/superpowers/plans/2026-10-15-tiktok-inbox-create-confirmation.md`.

## TikTok Inbox result mapping (2026-10-15, Staging delivered)

- Recognize the observed completed TikTok Inbox receipt as the existing DRAFT
  delivery outcome, retaining the genuine provider post ID and all failure,
  pending, target, mode and duplicate-publication guards.
- Keep Direct Post blocked for new requests and reject Inbox receipts as proof
  of private/live publication. Public posting still requires the user to finish
  the TikTok Inbox flow. Do not resend to repair a status discrepancy.
- All 1,947 API tests, typecheck/build, Prisma checks and compiled worker smoke
  pass. Source `7a55fe8` is merged/pushed to main; exact-head CI `38741265826`
  passes Backend API (119 files / 1,947 tests) and Mobile (2,252 tests/analysis).
- Staging deploy `dep-db8d6gss728c7391ajp0` is Live at 13:23:04 UTC with
  health/readiness HTTP200, 18 migrations/no pending and the empty-backlog guard
  retained. No environment/configuration, Production or new APK change is made.
  The separately guarded one-time historical repair changes only the matched
  parent/TikTok receipt; Calendar and detail show `ส่งเป็นร่างแล้ว` without error.
  All five unresolved operation markers are preserved; no provider resend or
  queue replay is performed. User-side TikTok Inbox/public posting remains open.
- No schema, package, API shape or mobile rebuild is required. Historical FAILED
  rows need separate owner/intent/provider proof before any receipt correction.
  Receipt: `docs/superpowers/plans/2026-10-15-tiktok-inbox-delivery-status.md`.

## TikTok native completion with background engines (2026-10-15)

- Correct the real-app FFprobe timeout caused by a background FlutterEngine
  replacing the plugin's global completion-event owner. Await each session's
  native MethodChannel result while exposing its cancellation ID immediately.
- Keep bounded cancellation, H.264/AAC CFR30 and actual decoded-prefix checks,
  draft/request/receipt safety, Firebase messaging, and Calendar activity intact.
- Normalize only the upload copy into TikTok's 360–4096-pixel dimension range;
  the actual 180x320 QA source needs 360x640 output. Use the local v2 receipt
  policy and existing explicit legacy-recovery guard, retaining source media.
- All 2,252 Mobile tests and analysis pass, including nine native-adapter
  regressions. Six native two-engine cases, a cold start, scoped cancellation,
  and the exact Staging APK startup/configuration checks also pass.
- Staging APK 12021 is installed on the user emulator without losing its account
  or draft. TikTok remains selected at review. Public publication is unverified.
  The earlier account check showed Free with 0/3 remaining and an unverified
  phone; existing free-plan rules require phone verification. The native source is included in
  the main/CI/Staging delivery above; the installed APK12021 stays unchanged.
  Push CI skips APK building/uploading. No native-fix migration or configuration
  change is required. Receipt:
  `docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## TikTok frame rate and complete Calendar activity (2026-10-15)

- Include immediate, scheduled, and partially published owner activity in
  Calendar, using real local activity dates and retaining queue-only actions.
- Prepare TikTok-selected video as validated H.264/AAC constant 30 FPS before
  upload, checking actual decoded frames in a bounded prefix; preserve source
  media, ownership, request IDs, and upload-retry safety.
- Keep legacy incompatible upload receipts intact until the user explicitly
  starts a new attempt. Translate the known frame-rate rejection without
  exposing raw provider errors.
- Source `0f2941b` is merged and pushed to main; exact-head CI `38725833299`
  passes Backend and Mobile (1,914 API / 2,226 Flutter tests). Staging deployment
  `dep-db8bdj2vcj2c738t2ke0` is Live with health/readiness HTTP200, 18 existing
  migrations/no pending, and the empty-backlog activation guard retained. Full
  verification/native codec acceptance, APK delivery, and remaining limits are
  recorded in `docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md`.
  No social retry or Production change is included.

## Main integration (2026-10-13, completed)

- Fast-forward verified main `c4e52201` to exact feature head
  `be7732f6a14f9f91e6eda4a39179b30c385427ab` and push normally, following the
  user's authorization and CI `38386971185` success (Backend/Mobile, 2,058 tests,
  analysis8.9 s). Preserve local generated/QA files and exclude old dirty copies.
- Runtime matches Staging Live `7b0c51d` and installed8016. No new runtime patch,
  build/migration, config change or Production deployment; Staging auto-deploy is
  disabled and Production API/database remain user-suspended with no new deploy.
  Earlier Oct12 “no main merge” receipts are historical. Plan:
  `docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile motion smoothness audit (2026-10-12, Staging delivered)

- Check main tabs, composer, video/results and account overlays for interrupted
  motion, stale actions, hidden tickers and lifecycle/disposal behavior.
- Keep controls/data stable, settle finite feedback without stale replay, stop
  background thumbnail decoding and preserve requested public-preview effects.
- Final source passes 2,058 Flutter tests and analysis (No issues, 8.6 s).
  Exact Staging x64 4016/8016 build/install and safe native navigation/preview
  background-resume/composer-return checks pass with data retained. Debug emulator
  samples do not prove a speedup or certify physical-device 60/120 FPS; physical
  profile-mode measurements with populated content remain unverified. No business API,
  schema/config/dependency change or new migration. Combined source
  `7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
  `origin/codex/audit-system-fixes`; CI `38249605630` passed both jobs/2,058 Mobile
  tests and analysis14.2 s, with CI APK build/upload skipped. Render
  `dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7; 16 existing migrations/
  no pending and health/readiness HTTP200. Installed8016 and disabled publishing/
  memory queue remain; post-Live safe navigation preserves data. No main merge
  or second source deployment for the docs-only receipt. Keep initial8015 separate. Plan:
  `docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom navigation motion (2026-10-12, Staging delivered)

- Add a finite selected-icon halo/lift/scale/color and native press feedback to
  the four ordinary dock tabs. Retain the running dot, center Create post,
  84 dp controls, localized semantics and existing navigation/state guards.
- Settle motion for reduced motion, background state and parent `TickerMode`
  without replay or new API/persistence/business triggers. No schema/config/
  dependency or migration change. Initial dock-only source passed 1,979 Flutter
  tests and analysis, including 13 new navigation cases. Exact Staging x64 APK
  4015/8015 was installed then; native feedback/composer return preserved data.
  Motion/accessibility guards use fixtures. Combined source `7b0c51d` passes CI
  `38249605630` and is Live through `dep-db6d96vavr4c73b21o2g` with current8016/
  2,058-test audit receipt retained. Keep the initial8015 history separate. Plan:
  `docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account UI motion (2026-10-12, Staging delivered)

- Add Account-only finite content/sheet entrances and press feedback, preserving
  native gestures/semantics/hit targets. Respect reduced motion, lifecycle,
  parent `TickerMode` and the Account tab's existing active state.
- Preserve profile ownership/generation, email/phone verification, billing,
  settings, legal pages, deletion confirmation and sign out. No new request,
  persistence trigger, package rule, API/schema/config/dependency or migration.
- Final source passes 1,966 Flutter tests and analysis, including 29 new Account
  cases. Exact Staging x64 APK 4014/8014 is built/installed with the account
  retained; native read/browse/dismiss/tab-return checks pass with unchanged
  settings/account and retained scroll position. Mutation/business actions use
  controlled fixtures. Combined source `904a3f89c3601a1fac28eedfaf8781434b19bd49`
  is pushed to `origin/codex/audit-system-fixes`; exact-source CI `38205149761`
  passed both jobs/1,966 Mobile tests. Render `dep-db66eh8473hc73dabfcg` is Live
  at 11:53:11 GMT+7; 16 existing migrations/no pending and health/readiness HTTP
  200. Installed 8014 and disabled publishing/memory queue stay unchanged;
  post-Live safe navigation preserves account/shop data. No main merge. Keep the prior
  Shop 1,937/8013 delivery separate. Plan:
  `docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link UI motion (2026-10-12, Staging delivered)

- Add brief press, current-only section entrance and drag-proxy feedback to the
  existing mobile manager/theme controls. Respect reduced motion, lifecycle,
  `TickerMode` and hidden tabs without keeping outgoing forms/actions mounted.
- Preserve serialized owner-scoped local autosave, explicit publication,
  confirmed-URL actions, all 100 templates and legacy/media/font/link settings.
  No public-page motion, API/schema/config/dependency or migration changes.
- The earlier Shop-only source passed 1,937 Flutter tests and analysis, including 22 new motion
  cases. At that Shop release, exact Staging x64 APK 4013/8013 was installed with retained account/shop
  data. Native read/click/browse/cancel/navigation checks pass; mutation/Save/
  Apply/publication paths are controlled fixtures. Combined source `904a3f8`
  passed CI `38205149761` and is Live via `dep-db66eh8473hc73dabfcg` with installed
  8014 retained; post-Live Shop has its two original links/confirmed URL. See
  `docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Guided create-post revision (2026-10-12, Staging delivered)

- Implemented the approved “ทีละขั้น” direction in the existing clip → caption →
  destinations → review/time/send flow. Keep explicit local drafts and one
  publish confirmation; make the AI action visible with optional controls
  collapsed, verified account names and a concise step/channel-count footer.
  Keep date/time in the shared review and schedule panel.
- Show only known clip metadata. Preserve cover editing, caption-style learning,
  SEO/fallback handling, owner isolation, account identity and all package,
  scheduling, submission/retry and truthful delivery-result guards.
  Reject stale owner/request connection results and hide identities while the
  current lookup is loading, failed or belongs to another owner.
- Reuse Home press feedback, short selection transitions and current-only step
  entrance. Stop motion for reduced motion, disabled `TickerMode` and background
  state. No endpoint, schema, provider, dependency or environment change or
  migration is required.
- Implement focused inline validation for missing caption, an AI waiting
  indicator/full-response reveal tied to the existing operation and a temporary
  check only after verified explicit local Save. Preserve manual-edit/owner/clip
  guards, fallback/review and existing save triggers. The final rapid-save guard
  rejects busy callbacks before clearing feedback generation. Save/guard tests
  pass 86/86, the final full suite passes 1,915/1,915 and analysis passes. Final
  feedback includes 10 new tests. At that composer release, APK 4012/8012 was installed with the same account;
  native blank-caption error/focus/keyboard is verified and the clean empty
  caption step was left open. The 187/187, 1,914/1,914 and
  native 8011 validation receipts precede this guard; AI/save outcomes are fixtures.
- The preceding connector source added three thin lines and pending-step
  outlines, and passed all 1,905 Flutter tests and analysis. At that release
  Staging APK 4010/8010 was installed with the same signer and retained session.
  Native clip/caption checks showed connectors/outlines and correct active
  selection without invented completion. The preceding 8009 four-step checks
  remain a separate receipt. Positive identity/metadata/schedule/AI and narrow/
  large-text cases use widget fixtures. The earlier user-selected form was left
  untouched by the agent; installation followed the user's return to Calendar.
  Authorized source `430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
  `origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed both
  jobs. No remote APK build was requested; local 8012 was unchanged in that delivery. Render
  specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35 GMT+7;
  16 existing migrations have none pending and health/readiness return HTTP 200.
  Social publishing stays disabled, the queue remains memory and main is not
  merged. Keep receipts separate from Calendar/Home in
  `docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.

## Calendar compact revision (2026-10-12, Staging delivered)

- Implemented the approved compact list with week/month switch, Today, real
  per-day counts, all/four-platform filters and concise time/status rows. Initial
  week view keeps the existing upcoming-day selection if today has no post.
- Pass the selected local day into the existing composer without automatic
  saving/publishing or changed scheduling limits. Preserve terminal detail,
  partial/unknown outcomes and queued-post reschedule/cancel behavior.
- Keep confirmed content/selection during refresh, expose errors/retry and
  preserve owner/mutation guards plus visible-only polling. Run the relevant
  regression/full suite, analysis, exact-environment build and native QA.
- Share the composer's injected local clock with relative-date labels, preserving
  `DateTime.now` as the default and the original scheduling assertions.
- Authorized feature SHA `3368f4d` is pushed; exact-source CI `38187776818`
  passes 1,883 Flutter tests, analysis and Backend checks. Local Staging APK
  4007/8007 installs with retained data/session; post-deploy native smoke is a
  Home cold launch. Full native Calendar/date-handoff/Free-guard checks are the preceding
  8006 receipt. Positive queue/partial/mutations remain fixtures because the real
  account has no posts. Exact-source Render deploy `dep-db62jdvlot8c738l37q0`
  is Live at 07:30:34 GMT+7 on 2026-10-12; 16 existing migrations have none
  pending and health/ready return HTTP 200. Social publishing remains disabled
  on Staging. No backend/API/schema/
  provider/configuration change or new migration; Home delivery remains separate.
  Plan: `docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar motion follow-up (2026-10-12, Staging delivered)

- Reuse Home press feedback and initial-loading skeletons. Animate day/view/
  platform selection over 160 ms, week/month height over 220 ms and only the
  current owner/day/filter section's fade/eight-pixel entrance over 180 ms.
- Preserve loaded content during silent refresh, current owner guards, date
  handoff, queue actions and all scheduling/package rules. Stop effects for
  reduced motion, inactive tabs and background state. Add no API, migration,
  environment setting or dependency.
- Authorized source `df8df1d` is pushed; exact-source CI `38189859822` passes
  1,891 Flutter tests, analysis and Backend checks. Render deploy
  `dep-db6327ajnfac73c7vr90` is Live at 08:02:20 GMT+7; 16 existing migrations
  have none pending and health/readiness return HTTP 200. At that Calendar
  release, locally verified Staging APK 4008/8008 was installed with its account;
  post-Live native refresh preserved the selected date/filter and account state.
  The later guided revision updates the local APK. Record this
  follow-up's checks and delivery separately from the preceding release in
  `docs/superpowers/plans/2026-10-11-calendar-ux.md`.

## Home next-action revision (2026-10-11, Staging delivered)

- Prioritize the latest explicitly saved owner/device-local draft or a clear
  create-post action. Keep the existing full-screen composer and navigation.
- Make subscription status compact; show real supported-channel connections,
  the earliest future queued post, recent delivery outcomes and server-confirmed
  store-link publication. Keep load errors distinct from empty/Free/disconnected
  states and expose retry.
- Preserve account isolation, subscription refresh, owner-only media previews,
  partial/unknown publishing outcomes, calendar state and all existing package
  gates. This is not a new statistics feature or API/provider integration.
- Base-revision local verification passes: 1,825 Flutter tests, clean analysis, 1,781 API
  tests/109 files, API build and Prisma validation/helper type-check. The
  exact-source Staging x86_64 APK is installed at version code 8003 without
  clearing account/draft data; native create/resume, Connections, empty Calendar
  and published-shop navigation pass. Positive future queue and partial/unknown
  outcomes use automated fixtures, not new customer posts.
- Implement the subsequently selected “พร้อมภาพปก” variant: full-width saved
  cover, or a muted paused local first frame with a five-second limit and static
  fallback; dispose decoders while hidden/backgrounded/replaced. Add a derived
  next-required-step hint, accessible press/loading feedback, and coordinated
  six-source pull-to-refresh retaining current content and known empty results.
  No playback, thumbnail write, FFmpeg job or media upload is added.
  Match the accepted 120 logical-pixel cropped cover, wrap metadata/stack actions
  for large text and preserve the notification button's semantic tap action.
  No persisted exact wizard-step field exists. Respect reduced motion and
  verify Thai large-text/narrow layouts. The preceding counts/version 8003 cover
  the base revision; the final follow-up suite passes all 1,863 tests in 2m54s.
  The current follow-up emulator has no draft; positive draft/cover cases use
  fixtures without creating customer data. Intermediate version 8004 native
  empty-Home/pull/press/navigation checks pass. Frozen-source version 8005 is
  built/installed with clean analysis and final native bell/pull/create-and-close
  checks passing. The final receipts are recorded in the implementation plan.
- No route/schema migration, credential, dependency or environment change is
  required. Local verification above is the pre-delivery receipt. Feature
  `ce89a0e464517f87f5902dd8ab32c764f2e67a72` is pushed to the existing branch;
  exact-source CI `38125004499` passes and Render deploy
  `dep-db5kk4h42hec739a7gg0` is Live. Post-Live health/readiness and native
  version 8005 pull refresh pass with the same session/Free 0/3/connections 0/4.
  CI intentionally skips APK build/upload; the verified local Staging debug/Test
  Store APK stays installed. All 16 existing migrations have none pending;
  main and Production remain unchanged. Acceptance and fidelity ledger:
  `docs/superpowers/plans/2026-10-11-home-ux.md`.

## System audit fixes (2026-10-09, Staging API delivered)

- Fix correctness before adding new screens: media-aware draft replay and saved
  upload receipts; account-scoped push registration/history; bounded startup
  restoration that cannot replace a newer session.
- Refresh Home/account quota after navigation, show stale-load failures and list
  all post statuses. Keep Calendar on the current month. Remove disabled EP UI.
- Autosave local shop edits with clear state; keep publishing explicit. Align
  mobile category rhythm/outline contrast with HTML, pause hidden animations and
  pin device-draft images before saving. Preserve legacy image references.
- Read store prices, bound purchase/restore waiting without duplicate purchases,
  identify AI fallback/refund its exact reservation, preserve text typed during
  template saving, and finish login legal/self-service and notification links.
- Staging API `9f0b729` is Live; all 16 migrations are applied with none pending,
  including the additive Post/Image migrations. CI `37897827978` passed Backend
  API and Flutter Mobile. Other environments still need API-first rollout. No paid
  provider, social publishing, Production activation, purchase or OTP test is
  authorized by the local fix itself. Native E2E remains a separate release gate.
- Current implementation and verification are tracked in
  `docs/superpowers/plans/2026-10-09-system-audit-fixes.md`. The exact split x64 APK
  is installed with the account preserved; injected-URI warm return passed.
  Real provider/browser return, cold callback, authenticated live route checks
  and direct `/ready` checks remain unverified.

## AI caption aspect-ratio fix (2026-10-09, Staging API delivered)

AI caption uploads use `purpose: "ai-caption-video"` for `.mp4` / `video/mp4`
clips at any aspect ratio, within the existing size limit. Known dimensions
are retained, including the observed `1080x2400` (9:20) clip; omit both when
unknown or supply both as positive finite integers. Generic uploads and mobile
posting retain 9:16 validation. Starter/Pro access, ownership and caption quota
stay unchanged. Staging API `9f0b729` includes this purpose; other environments
must deploy API before mobile. No migration is required for this purpose, and
the older API still rejects known non-9:16 dimensions.

Generation uploads the clip and optional Pro frames to configured
storage/providers and may consume mobile data. This fix has not performed real
remote user uploads, provider generation or paid state changes. Real provider
and production generation verification remains a separate release gate.

## Caption quality follow-up (2026-10-09, limited provider probes)

Ground the primary caption's opening hook in speech and visible clip evidence,
including silent clips, without invented claims or tutorial steps. Normalize
topical hashtags and SEO keywords, deduplicate up to five each, and leave
missing/invalid metadata empty instead of adding unrelated generic defaults.
Hooks remain separate. Thai is the prompt default unless actual speech or
dominant meaningful whole-clip text clearly establishes another language;
brands, account names, dates and numbers do not override it. Captions use creator
voice rather than an analysis summary, in one or two short sentences. Silent
menu navigation previews only visible menus/data without inferred business
setup, store creation or promotional benefits. Visible buttons, plan or
link labels do not establish actions or integrations. Real-clip temperature
decreases from 0.8 to 0.4; prompt instructions cannot guarantee factual accuracy.

Mobile excludes the literal `SEO:` paragraph from publish text, shows search
keywords in a collapsed current-screen area, and deduplicates tags already in
the caption. Replacing a clip retains all caption/guidance and requests review
of nonempty text; applied fallback AI also needs review. Optional local
`captionNeedsReview` defaults to false in manifest version 3 and persists until
`ตรวจแล้ว` or an applied non-fallback AI result. Text edits do not clear it.

Historical `AUDIO_ONLY` / `AUDIO_WITH_FRAMES` enums remain compatible: both
Gemini modes send the whole MP4 when it fits the 15,000,000-byte clip budget,
while Pro adds up to three selected frames. Since the 2026-10-27 transport
follow-up, a larger clip uses extracted M4A and the additive `audioS3Key` field;
release its API support before the Mobile build. The extracted audio must fit
the same cap, which is not a guarantee that the total provider request with
frames/base64 overhead will fit. Models, retries, quotas, SDK and four-platform
posting stay unchanged; no migration is required. The release plan is in
`docs/superpowers/plans/2026-10-27-security-staging-delivery.md`.
Limited direct-provider probes improved the final primary
caption but still returned wrong silent-language metadata; this is not a general
quality benchmark or deployed API/quota verification. The local Staging APK is
installed; authenticated caption UI smoke remains pending at the user's choice.
This patch is not pushed/deployed; the earlier Staging receipt does not cover it.

## AI caption entitlement reconciliation (implemented, automated checks pass)

Only a successful initial subscription GET denying AI access with RevenueCat
enabled performs one existing authenticated server resync per Generate
action, followed by a fresh GET. Ignore the resync reply's plan and retain the
paid gate, Pro frames and owner/source guards. Paid users, disabled RevenueCat
and failed initial reads add no resync. Failure shows a Thai rights-verification
error with manual retry. This does not purchase, call SDK Restore, grant free
access or change package/quota/API/schema rules. Automated checks pass, including
1,744 Flutter tests and clean analysis. The exact-source Staging APK is built
and installed; native Free/denied gating and button usability pass. Live HTTP
sequencing and active-paid reconciliation/generation remain unverified.
No push/deployment occurred in this task.

Subsequent authorized delivery (2026-10-09) pushed audit source `c8e463d`;
exact-source CI `37918977276` passed both jobs and Render deploy
`dep-db4ccku0tbcc73dtlasg` is Live. The installed `24266aa` APK has the same
runtime. No API/schema/environment change, `main` merge or Production delivery
was made. Active-paid AI and live HTTP sequencing remain unverified; see the
chronological audit receipt.

## Caption style and remembered edits (2026-10-09, verification in progress)

Add optional `writingStyle` with tone, length and emoji presets, plus up to
three trimmed examples of 500 UTF-16 code units each. Legacy requests omit it;
invalid supplied styles are rejected. Manual presets outrank style examples,
which never establish clip facts or change language priority. Prompt compliance
is not guaranteed; labeled local fallback does not apply manual style.

Remember selected settings and eligible human edits per account on the device.
The visible remember switch defaults on; off excludes examples from requests
and learning. Clear memory keeps manual presets; account deletion clears that
owner's profile. Learn only edited accepted non-fallback AI on caption Next to
platforms, same owner/source and review cleared; not jump/save/cancel/unchanged
AI/fallback. Examples travel with explicit generation, without cloud sync or
social-history import. Deploy API before Mobile because old servers ignore the
field. Automated checks and the local `089dcb52` APK build pass. Staging API
source `7d568458` is Live; the new APK remains uninstalled to preserve the open
form. Native, real paid AI/style-quality and live HTTP verification remain
pending; prices, rights, quota, model/provider, schema and environment remain
unchanged. Exact-source CI and deployment are recorded in the audit follow-up.

## Android social-connect return (Staging API delivered)

New Android connect links can request the fixed `android` or `android-staging`
return target. The native warm return keeps the original screen and triggers
an authenticated connection refresh; a deep link alone never proves success.
Cold starts use the normal authentication gate and may lack the previous
in-memory screen. Browser Open App confirmation, X/manual refresh and iOS's
legacy external-browser flow remain supported. The fixed-target API is Live on
Staging at `9f0b729`; other environments must deploy API before mobile. Generate
a new link to use the return target; links already open retain their prior flow.
No new permission, provider OAuth app, schema or environment setting is required.
An injected VIEW URI returned to the original Connections screen with its 1/4
state retained on the installed Staging APK; the production URI had no handler
in that Staging-only installation. Real provider/browser handoff, Open App
confirmation and cold callback remain unverified.
## Security integration into current main (2026-10-13)

- Selectively port security fixes from the old audited worktree onto verified
  `main` `f5dea16` (advanced from initial `c4e5220` during preparation), preserving the current Store link/customization, full-screen
  composer, scheduling/idempotency and billing pending-confirmation behavior.
- Add final User/Post/Subscription owner write fences, legacy owner checks,
  session-bound auth/native/HTTP operations, purchase-readiness protocol 1 and
  push recipient UID. Keep legacy GET bootstrap for this additive rollout;
  retire incompatible mobile builds before considering read-only GET.
- Current status: selective source integration/review complete in the local
  branch; API 1,816 tests/build/schema and Flutter 2,171 tests/analyze pass.
  Runtime `9244f16` is on main and Staging Live; APK8017 retained-data Emulator
  smoke passes. Real purchase/OTP/publishing and background push acceptance
  remain separate gates. Previous
  audit cases and old CI/device smoke do not validate this delivery branch.
  Preserve Production feature flags and infrastructure; Staging/Emulator are
  the first delivery stage. Exact evidence belongs in
  `docs/superpowers/plans/2026-10-13-security-main-delivery.md`.

## Shared owner operation drain (2026-10-14, delivered to Staging)

- Continue local `1b5a403` on `codex/staging-regression-and-test-types`, based
  on verified remote main `f07ee30`. Add durable operation tickets and an
  owner-exclusive deletion claim. Seal before shared drain, refresh provider
  cleanup scope after drain, and hold work through HTTP handler/finally,
  managed uploads, queue admission and worker provider/results/notification.
- Keep crashes, unknown provider outcomes and release failures as private
  unresolved blockers. No TTL cleanup or automatic claim takeover exists.
  Known completed work releases its exact ticket; all-process synthetic tests
  pass 10/10 on PostgreSQL 18.1 with 18 actual migrations and two Node processes.
  HTTP/worker lifetimes run concurrently while explicit queue/store FIFO remains.
  Full API tests pass 1,909/1,909 in 119 files; typecheck, production build,
  Prisma schema/helper validation and independent review pass locally.
  Exact-source feature CI `38514367627` also passes 1,909 API/2,189 Mobile cases,
  typecheck/build/analyze/schema checks; exact-source main CI `38514981824`
  also passes.
- Source `7576ee3` is pushed on main and Live on Staging at 12:09:57 Asia/Bangkok
  through `dep-db7gsd3bc2fs73f64600`. Migration
  `20261014020000_track_owner_operations` is applied on `postdee_staging`, with
  all 18 complete before the upgraded API starts. Account/R2 part-recovery-abort
  smoke passes and the retained app's session/shop draft stay intact. Activation
  in another environment still requires migration/Prisma generation, every
  API/worker upgrade and quiescing/draining older binaries. Hosted flags and
  account creation remain untouched; Production stays user-suspended.
- Preserve `FIREBASE_AUTH_DELETE_ENABLED=false`, `SOCIAL_PUBLISHER=disabled`
  and the single-instance Staging memory queue. Actual Redis/BullMQ, provider/
  Firebase, complete upload/abort, OAuth and legacy signed-PUT cancellation or
  expiry remain acceptance gates. The prepared disposable-account procedure
  has not been executed. Plan:
  [`2026-10-14-shared-owner-operation-drain.md`](../superpowers/plans/2026-10-14-shared-owner-operation-drain.md).

## Staging regression and test typing (2026-10-14, delivered to Staging)

- Start from verified main `f07ee30` on
  `codex/staging-regression-and-test-types`. Repair the 142 existing fixture
  typing errors and add `npm run typecheck` to CI after Prisma generation.
  Targeted tests pass 474/474; full API tests pass 1,871/1,871 in 116 files,
  with typecheck, production build and Prisma schema validation passing.
  Runtime, schema, dependencies and mobile source are unchanged in typing-only
  commit `1b5a403`, now included in the `7576ee3` main/Staging delivery above.
  No new APK installation or feature activation has occurred.
- The existing Staging app preserves its session and complete original shop
  draft through restart and a temporary edit/restore. Native synthetic clip,
  manual caption and zero-destination guard checks pass. Authenticated Staging
  R2 part transfer/recovery/abort pass; no upload completion, AI or social post.
- Actual local PostgreSQL 18.1 with 17 migrations and two independent Node
  processes passes seven checks. Late User/Post/Subscription writes and new
  remote admission reject `DELETING`/`DELETED` owners. An IPC simulation also
  demonstrated already-admitted remote work finishing after deletion in another
  process. The later shared-operation implementation addresses this callback
  lifetime gap; real Redis/provider draining remains unverified. Keep deletion
  disabled until the remaining rollout and cleanup acceptance gates pass.
- The user has no disposable Staging deletion account. Prepare its creation
  procedure only, using a separate test device/emulator and synthetic data;
  later account creation, deletion and flag changes require authorization.
  Plan and precise evidence:
  [`2026-10-14-staging-regression-and-typecheck.md`](../superpowers/plans/2026-10-14-staging-regression-and-typecheck.md).

## Account deletion retry authorization (2026-10-14, delivered to Staging)

- Start from verified main `1bf125c`; turn the SDK-fixture missing-identity
  failure into a regression test. The fixture is not confirmation that the
  same condition is reachable through real Firebase.
- Authorize the first deletion only from an extant Firebase identity with a
  finite `auth_time` within five minutes (future skew at most 60 seconds).
  Persist server time and `DELETING` atomically under the same UID in
  `ManagedUploadOwner`, separate from the cascading `User` row.
- Allow an older-token or missing-identity retry only when that UID has valid
  authorization and status `DELETING`/`DELETED`. Mock cleanup and generic
  lifecycle begin/finish calls must not create authorization. Absent storage
  methods or read/write failures must stop cleanup with
  `503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before marking the owner
  locally. Recheck proof under the owner lock before cleanup.
- Migrate `20261014003000_authorize_account_deletion` and regenerate Prisma
  before the API rollout. Do not backfill existing `NULL` tombstones: a legacy
  missing-identity account without proof needs verified operator recovery.
  Readiness response fields and the mobile flow remain compatible.
- Local verification passed 1,871 API cases, production API build,
  Prisma generation/schema/helper checks, 159 mobile compatibility cases and
  Flutter analyze. Disposable PostgreSQL execution passed 16 checks and real
  migration deployment. Main `3481f3f` is Live on Staging at
  `dep-db785nvavr4c73a1cm80`, with migration 17 applied and health/readiness ok.
  Exact-source CI `38452410378` passed API 1,871 and full Mobile 2,189 cases,
  build/analyze/schema; the CI compatibility follow-up adds an await during
  logo normalization. No new APK was installed. At that delivery, full
  test-inclusive TypeScript retained main's 142 existing fixture errors with no
  new errors; the separate local follow-up above repairs them. Keep Production
  deletion disabled; durable multi-process draining and real provider/device
  cleanup acceptance remain separate gates. Plan:
  `docs/superpowers/plans/2026-10-14-account-deletion-authorization.md`.

## Pending-work integration (2026-10-08)

- Mobile cleanup is integrated and pushed to `main` at `b1f793c`; app-source CI
  `37749129032` passed at `aafd076`. Preserve the dock/running dot, full-screen
  four-step composer, existing login and all hundred profile templates.
- Source integration `36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` is committed,
  pushed and fast-forwarded to remote `main`; local/origin main agree. Its
  exact-source CI `37754460435` passed Backend API and Flutter Mobile. It includes owner-scoped Home
  previews through opt-in bounded signed URLs,
  database/queue `/ready`, 30-second graceful shutdown, trusted-proxy/IPv6
  rate-limit keys and recovery only from complete saved terminal results.
  Preserve main's route-level Prisma user preparation after validation/quota
  gates. Normalize case/trailing slashes when guarding mutating social/billing
  reads, and hold the same barrier through `GET`/`HEAD` upload-status
  reconciliation until response completion. No generic duplicate upsert is
  introduced.
- The integration adds a Staging-only build strip and portable Windows main launcher. Keep
  production off by default and retain current auth/Test Store validation.
- No schema/dependency/provider activation, subscription or infrastructure
  change is included. The memory scheduler and deletion/mutation locks remain
  single-process. Readiness is not provider E2E or separate-worker health.
- Current evidence and delivery gates are recorded in
  `docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md`. Staging
  API source `9baa18c` (same runtime as `36dbacc`) is Live on 2026-10-08 deploy
  `dep-db3m2g59fdbs73ecbib0`; DB/queue readiness, authenticated empty-owner
  contracts and separate R2 image/video/range/cleanup checks pass. Nonempty
  native Home and two-authorized-owner isolation remain unverified, alongside
  provider crash/Redis/multi-instance/Production gates.
- The reconciled scaling roadmap is future work only. Shared owner coordination,
  shared rate limits and real failure/load evidence must precede horizontal
  scaling; no paid services or worker deployment are enabled by this plan.
  AI editing remains inactive compatibility code, Groq is not selectable, and
  new cross-platform statistics ingestion remains deferred.

## Current Product Decision (2026-10-05)

- Replace the AI video editing/Subtitle Studio entry with Profile link in the
  bottom navigation and the primary Home shortcut. The 2026-10-06 navigation
  revision places Calendar second and Store link fourth. Keep uploader AI
  captions, publishing, calendar, templates, and existing analytics.
- The 2026-10-07 create-post revision combines the selected Pinterest 1 + 2
  direction into a full-screen four-step composer: clip, caption, connected
  destinations, and review/time/send. Use a small poster with a full-screen
  local player, manually requested AI, secondary template/tool controls,
  explicit local Save draft and a changed-form exit prompt. Keep one final
  confirmation, editable inline review, real target-account/settings gates,
  per-user draft ownership and the existing submission request ID on retries.
  Closing returns to the previous shell tab; Calendar opens the same composer.
  Use a current-step counter, destination-specific Next labels and check marks
  for ready previous steps so first-time users can follow the bottom actions.
  This adds no API/schema/provider/pricing/entitlement change or migration.
  Verification is tracked in the dated addendum to
  `docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md`.
- Provide one public profile page per authenticated account on every package,
  with explicitly enabled links limited to Basic 2 / Starter 7 / Pro 20 for
  each next publish (2026-10-26 candidate); keep 20 as the compatibility ceiling
  and preserve previously published snapshots. Host `/p/<slug>` on the existing
  API domain; persist with Prisma and include profile cleanup in account deletion.
- Offer equal customization on every package: seven editable theme presets,
  colors and fonts per section and optional per-link overrides, logo/cover,
  solid/gradient/image backgrounds, categories and link order, and one featured
  promotion. Preview before publishing; keep product cards/prices for later.
  Use existing private media storage, not a new paid customization provider.
- The selected 2026-10-07 themes add pink pastel, cottage garden and lavender
  storefront link cards alongside the four original presets. Offer optional
  background/entrance/featured motion and heart/flower/sparkle decorations in
  a collapsed group, with reduced-motion support.
  Preserve colors/fonts, owned images, 100 normalized logos, safe contacts,
  local drafts, explicit publication, rights and the 20-link limit. Cards use
  existing links; product prices, free-position dragging and animated uploads
  remain outside this scope. API theme/effects support must precede Mobile;
  no provider, dependency, flag or migration is added. Local/remote validation
  and the completed 2026-10-07 Staging release are recorded in
  `docs/superpowers/plans/2026-10-07-profile-themes-motion.md`.
- Mobile decoration picker (2026-10-26 candidate): offer only the twenty
  minimal (`เรียบง่าย`) templates, hiding the other four category controls and
  legacy-theme chooser. Keep all 100 catalog IDs and seven legacy theme IDs
  supported for saved appearances, drafts, rendering and the existing API.
  Opening the picker does not convert drafts; use preview → explicit apply.
  Preserve private content/images, per-link overrides and explicit publishing.
  This Mobile-only restriction adds no API, migration, flag or entitlement
  change. The original category release removed visitor and preview pause
  buttons while retaining owner effects toggles and
  OS reduced motion. Its shared catalog and nullable `templateId` were additive,
  with no migration or paid service; API preceded Mobile. Original Staging
  delivery completed on 2026-10-07 at runtime commit `fc087c4`, after exact-commit CI
  passed 1,469 API and 1,422 Flutter tests. See
  `docs/superpowers/plans/2026-10-07-profile-template-categories.md`.
- Composition catalog revision, accepted on 2026-10-07: keep all fifteen
  A1–E3 sample directions and expand to twenty distinct short-page compositions
  in each of the five categories. Replace the earlier five-header/four-button
  model; retain all hundred template IDs, appearance version 1, seven legacy
  themes, content/images, custom colors/fonts, safe contacts and explicit
  publishing. Reuse the actual native composition renderer for chooser
  thumbnails and owner-draft previews; public HTML resolves the same catalog.
  Bundle eight ImageGen raster decorations locally in API/Mobile and expose
  only a read-only PNG filename allowlist at `/profile-decorations/:file`,
  with one-day caching and nosniff. No runtime Pinterest calls, multi-section
  store website, database migration, credentials, provider or dependencies.
  The hundred brand marks remain untouched. Local implementation/QA is complete:
  1,555 API tests, 1,499 Flutter tests, analysis, builds/schema checks, hundred-page
  320px browser matrix and twenty native structures pass. The exact Staging debug
  APK above describes local acceptance before integration. Initial integrated `9c7fa74`
  preserves the latest grouped Account UI and four-step composer; exact-source
  CI `37623591224` passes 1,555 API / 1,556 Flutter tests. Staging API deployment
  `dep-db342ek9v7es73astung` became Live with successful read-only runtime fixtures.
  The matching Android APK was built by passing opt-in Actions run `37627939566`
  from exact `9c7fa74`, locally re-signed and installed on emulator-5556. Its
  installed bytes match; account/draft/Flutter preferences are unchanged after
  native QA of all fifteen base previews, Account and the four-step composer.
  A follow-up corrects cropped uploaded logos with centered `contain` in every
  new composition, retaining frames and cover/background cropping; its own
  corrected source `ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0` passes CI
  `37633935019` (104 API files / 1,556 tests, Flutter analyze / 1,559 tests and
  APK build). It is Live on `dep-db35c71srm7s73e5sf1g` with compiled fixtures
  confirming 100 contain-fit logos, retained IDs, cover cropping and eight PNGs.
  The matching verified/re-signed APK is installed in place on emulator-5556;
  stored account/draft/preferences match immediately after installation. The
  `9c7fa74` APK receipt is historical. CI avoids the Windows Flutter-tool startup
  hang; public browser/owned-image, iOS and physical-device checks remain unverified.
  The prior `fc087c4` receipt verifies the initial release only. See the current
  delivery receipt in the same plan for evidence and visual adaptations.
- Separate local draft saving from publishing. Show a shareable URL only after
  the API confirms publication. Support updating and unpublishing; changing a
  published slug invalidates the old URL.
- Open the internal link manager for every profile state: shop identity,
  separate Store information/Appearance/Preview actions, Add link above the
  editable list, visibility switches and drag ordering. Keep move up/down,
  featured-promotion and delete actions, with separate information, theme and
  review views. Expose Save draft in the footer and publish explicitly from
  review; confirmed publication returns to the manager. Preserve the 20-link
  total draft limit, all customization and the existing API/media boundaries.
  The public page is unchanged. All 1,132 Flutter tests, analysis and the Staging
  debug build pass, with native Android emulator flow/visual checks complete.
  Evidence and remaining limits are in
  `docs/superpowers/plans/2026-10-06-link-manager-ui.md`.
- Use original full-color YouTube, Shopee, Lazada, LINE, TikTok, Instagram,
  Facebook, Messenger, WhatsApp and Google Maps marks in mobile link cards,
  previews and public pages. Share identical
  bundled PNGs in transparent 40 x 40 slots. Use explicit source bounds for all
  ten to center visible artwork and fit its longest side to 40 with aspect
  ratio preserved; provide vector website/email/telephone icons and retain
  manual generic-link and brand overrides. Public `/profile-platforms/:file`
  serves only the ten known files from the page origin. The earlier background
  correction replaces YouTube's opaque canvas with its official transparent PNG,
  removes added white fills and versions its public URL with `?v=2`; the other
  six files retain their original artwork. The size-normalization follow-up
  changes only display geometry, retaining all seven PNG bytes and public URLs;
  no colored/white artwork is cropped. This follow-up adds no
  migration, provider call or package rule; existing published pages use the
  marks after API/assets deployment. Verification and delivery status are in
  `docs/superpowers/plans/2026-10-06-profile-platform-logos.md`.
- Recognize the three added contact brands from trusted URL domains/paths;
  suggest names for empty Messenger, WhatsApp, Google Maps, email and telephone
  links while preserving custom titles and the hostname fallback. Accept a
  single ASCII `mailto:` address without query/fragment/percent encoding or
  multiple recipients, and `tel:` with optional `+` followed by 7–15 digits.
  Let the mobile field accept a plain email or phone number and normalize the
  contact scheme before saving/publishing; the API accepts explicit schemes.
  Keep credential-free HTTP(S) and reject other schemes/malformed contacts.
  Deploy API/assets before Mobile because older APIs reject new icon values
  and contact schemes. These are outbound links, with no new paid API,
  integration, dependency, schema or migration; existing seven asset files,
  draft/publication behavior, 20-link limit and package rights remain unchanged.
  Verification and release details are appended to the platform-logo plan.
- Expand the profile-link catalogue to 100 brand logos: retain all ten existing
  asset bytes and add 90 curated regional/global destinations. This is a
  selection, not a world popularity ranking. Use one shared catalogue to
  generate API/Mobile names, recognition rules and artwork metadata, with a
  generator check for 100 IDs, hashes, matching PNG copies and source bounds.
  Replace a long logo dropdown with one searchable picker for names, aliases
  and countries, keeping automatic names only for titles the user left empty.
  Keep manual overrides, safe contacts, original colors/proportions, 40 x 40
  visible-bound slots, local/public page parity and the existing 20-link limit.
  The public route allowlists 100 PNGs; the icon contract has 100 brand IDs plus
  `auto|link|website|email|phone`. API/assets must ship before Mobile because
  older APIs reject the new IDs. Add no paid service, API integration,
  dependency, environment flag, schema, migration or package-rule change.
  Verification/release status is recorded in
  `docs/superpowers/plans/2026-10-07-global-profile-platform-logos.md`;
  dated totals for earlier releases do not cover this expansion.
- Remove editing-minute benefits, quota cards, and top-up promotion from the
  active product. Legacy editing code/API contracts remain for compatibility and
  shared media helpers; historical editing milestones below are not active TODOs.
  Since 2026-10-24 (security Batch 3) the API answers every `/ai-edits/*`
  request with `410 AI_EDITING_RETIRED` unless the `AI_EDITING_ENABLED=true`
  rollback switch is set, so direct callers can no longer spend editing
  provider work. See
  `docs/superpowers/plans/2026-10-24-ai-editing-retirement-security-batch3.md`.
- Staging now includes customization migration
  `20261005193000_customize_link_in_bio_profile`, the generated client/API and
  bundled fonts at `9195211f16519fd58c9cc01d6949dd8486190d01`. Real gallery logo
  upload and authenticated image reload after an app restart passed. Public
  appearance/image access and unpublishing remain unverified for customization.
  The user deferred live browser and R2 lifecycle checks because saved browser
  permissions block the Staging and Cloudflare domains. The
  direct read returned `403 AccessDenied`. This is Staging evidence, not
  Production acceptance.
  No new social statistics API, custom domain, click tracking, or scheduled-link
  auto-update is required by this first profile-page version.

- Shop-logo positioning (2026-10-13): choose the visible part of a gallery image
  with drag, zoom and reset in the circular preview, then explicitly confirm.
  Cancel preserves existing media and draft settings; changing account closes
  the owned crop dialog. Uses the existing image upload and publication flow.
  Verification and main delivery:
  `docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.

