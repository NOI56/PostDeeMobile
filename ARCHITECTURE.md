# ARCHITECTURE.md

## Social account ownership and transfer (2026-11-12, local candidate)

- **Ownership rule:** one social account still belongs to one PostDee member at
  a time.
- **Moving an account:** a member who completes OAuth for an account another
  member holds may move it to themselves after confirming in the app.
  `POST /social-connections/transfer` re-reads the attempt and the provider
  integrations, then calls `SocialConnectionStore.transferConnection`. That call
  locks both owners and, in one Serializable transaction, consumes the nonce,
  replaces the holder's connection with the caller's and inserts a
  `SocialConnectionTransfer` row.
- **Afterwards (best effort):** the route removes the previous holder's PostPeer
  integration. `createPendingPlatformPostCanceller` (posts module) removes or
  trims the holder's queued posts for that platform. `createSocialConnectionMovedNotifier`
  (notifications module) sends a localized push.
- **If a cleanup step fails:** publish-time target revalidation still stops the
  holder's old posts.
- **Notice:** the holder sees a 30-day `movedAway` notice on that platform's
  status.

See `API.md`, "Social account transfer".

## Mobile integration (2026-11-12)

Clip parts use accurate input seeking and a 1–6 Mbps source-based bitrate. Only
disposable encoded parts may move into the file draft store; full-length members
copy their retained source. Group membership updates replace the current manifest
without rewriting media, with the existing full-save fallback for legacy stores.
Encoded parts keep their aspect ratio and an even output size with a short side
at most 1080 pixels. Original files and full-length destinations are unchanged.
FFmpeg progress files provide display-only, monotonic duration-weighted progress;
verification must finish before a part counts as complete. Saving remains a
separate indeterminate phase. Progress listeners must not fail an encoding batch.

The integrated UI/error/repost ports retain the same uploader and owner-bound
services. Optional haptics or notification setup must not change publication
success. Fresh post-credit checks apply before new uploads, while existing upload
receipts retain their idempotent recovery path. Post-again creates a new explicit
intent, keeps editable captions/settings and requires fresh platform consent.
It refreshes the previous result before selecting only failed destinations;
an unconfirmed previous result requires an explicit warning. The new composer
has no old media, upload key, request identity or schedule. Selecting its first
local video retains seeded shared/channel text and explicit blanks. The shell
returns to its normal destination after completing that new intent; cancelling
returns to the original detail screen.

Home shows the spendable post-credit total while Account retains the monthly
and purchased breakdown. Uncaptioned draft cards use their local save time;
captions remain titles even if they resemble file names. Optional haptics honor
reduced motion, catch unsupported-platform errors and indicate acceptance only
for QUEUED/PUBLISHING/PUBLISHED/PARTIAL_PUBLISHED results. The notification
permission request is detached from publishing and remains owner/session-bound.
No new API shape, manifest version, dependency or database migration is introduced.
PR #84's combined source passes full Mobile/API CI. Guarded APK 12141 is installed
on Pixel_8. Native Calendar, cancelled post-again and local 4K splitting checks
pass; the split outputs are verified H.264 1080×1920 at 30 fps. Shared Clip/Caption
navigation and Facebook's part editors remain intact. The emulator's low-space
picker cache was reclaimed during the initial long planner check; restoring the
QA fixture and saving through the existing UI allowed the successful split check,
without a source change. Exact evidence, original-data hash comparisons, the
unverified native publishing/notification flows and completed merge status are in
`docs/STAGING.md`. Mobile CI and iOS pin Flutter 3.44.1 / Dart 3.12.1 to match the
validated workspace instead of following a moving stable channel.
See [the integration record](docs/superpowers/plans/2026-11-12-pending-mobile-integration.md).

## Unified composer and caption pricing (2026-11-12)

The uploader owns one caption toolbar, settings sheet and per-channel target
chooser for normal videos and prepared split sets. Split sets retain their
durable journal/media/receipt identities while selection is separate from the
immutable prepared destinations. Review and per-part scheduling stay inside the
four-step uploader. Existing member submission/recovery remains the delivery
pipeline; removing an extra screen must not remove its safeguards.

Prepared sets support steps 0–3 in the existing `UploaderScreen`; Back from
Caption returns to Clip instead of exiting. Clip shows the original and prepared
parts without replacing or splitting that original again. Per-part cover editing
remains in Review. Progress readiness reads prepared members rather than applying
the original video's duration to every destination. Normal and prepared captions
share the category dropdown and fixed platform order, without a shared-caption
counter list. Length validation remains unchanged. Embedded Review reuses
`PublishSchedulePanel`, `PublishReviewSummary` and the uploader action bar while
retaining per-part schedules, account/receipt locks and durable request identities.

The owner's follow-up restores the existing platform-first caption categories
inside both normal-video and prepared-set caption pages. A platform with multiple prepared clips shows
its part editors; an unsplit platform keeps the ordinary single editor.
Member overrides use the existing per-draft platform-caption maps, while shared
AI results remain defaults for members without an override. Legacy custom part
captions and explicit blanks survive switching modes and reopening. This does
not add a journal version, API field or database migration.

Normal videos retain all four caption values while rendering only the selected
editing category. Category navigation is UI-only; it does not change AI targets,
publishing destinations or form snapshots. Validation reveals the affected
category and leaves the shared draft optional in separate mode. PR #81 was the
previous category delivery. PR #83 adds the shared layout with full checks green.
APK 12140 is installed on Pixel_8; native checks confirm returning between Clip and
Caption in the same uploader, retained text and Facebook's three part editors in
one category. All eight temporarily offloaded videos were restored and 84 app JSON
hashes matched before opening the app; sign-in and 12 drafts remain available.
Native Review scheduling could not be entered with this account's zero connected
channels; widget tests cover it. The Staging API still uses the existing
`4fd447c8` deployment, with no contract or migration change in this follow-up.

Restricted or empty selections use local journal v2; all prepared destinations
remain v1-compatible. The new reader validates both versions. Do not downgrade
Mobile while selected-target v2 journals exist: an old parser rejects v2, but
legacy recovery can restore a v1 backup or expose members as ordinary drafts.

Caption cost is a server-authoritative per-generation tier price: Standard 1,
Smart 2. Optional pricing capability/request metadata lets new Mobile confirm
the exact price while the API accepts installed clients' exact historical
quotes and charges the lower new price. No schema migration is needed. Deploy
API before Mobile. See [the implementation plan](docs/superpowers/plans/2026-11-11-unified-caption-wizard.md).

Architecture overview for the PostDee mobile app and backend scaffold.

PostDee serves many countries, starting with Thailand; see "Product Goal"
below. Dated headings record their original scope. "Current status snapshot"
in `ROADMAP.md` and the exact delivery records in `docs/STAGING.md` reconcile
source integration, hosted API state, and installed Mobile artifacts.

## Parent-uploader caption scopes (2026-11-06, Staging APK 12118)

The current local follow-up keeps the prepared-set caption composer in the
existing parent `UploaderScreen` State, using its real `_currentStep == 1`
caption page, header and navigation. `uploader_clip_group_composer.dart`
coordinates the owner-bound journal, retained source and member drafts without
turning the backup into a single-post delivery. `ClipGroupReviewScreen` remains
the later per-member review, timing, consent and final-confirmation boundary;
its existing submission/checkpoint/recovery pipeline remains authoritative.

`ClipGroupCaptionSelector` derives All and available owned-member choices.
A full-length choice requires an owned source backup and measured source
duration; matching the final part endpoint alone is insufficient after manual
cuts. The backup itself is excluded. Platform labels come from each member's
immutable planned set, with All showing the union, not a Cartesian product of
clips and channels. Same-range members still share the planner's deduplicated
media; affected-channel mode may mix full-length and split delivery members.

Shared, per-clip and per-platform captions retain their distinct inheritance
and override state. Map presence distinguishes an explicit blank platform
override from fallback. Scope changes must preserve input and owner/context
validation; accepted or unresolved receipt intents remain locked. The whole AI
section starts collapsed and manual generation keeps its existing source,
language, cost, preview and undo boundaries. No implicit provider operation is
added by selecting a scope or opening the composer.

Existing draft/journal formats and server contracts remain in use; no database,
API, entitlement or environment migration is required. Final runtime `37b182ef`,
from verified `main e4004355`, also derives the footer destination count from
the real prepared-set targets. Full analysis is clean (18.2s); a fresh full
Mobile run passes 5,607 tests / 13 opt-in skips, zero failures, in 12m23s.
Exact-source APK 12118 is installed with unchanged UID/storage and all 171
current private files byte-identical before/after update, including unchanged
original 57 JSON manifests and 48 media files. Earlier `e7fa4a57` / APK 12117
native split/save/reopen and override proof remains attached to that source;
the fresh 12118 native acceptance boundary is recorded separately in the
[work record](docs/superpowers/plans/2026-11-04-clip-splitting.md).
Earlier APK 12116 checks below remain historical evidence for the preceding
group-owned caption route. No new main merge, push or API deploy occurred;
live AI, store purchase and social publishing are outside this verification.

## Prior group-owned caption route (2026-11-05, Staging APK 12116)

`ClipGroupReviewScreen` remains the owner of group state, the shared controller,
saving, navigation and submission. Familiar create-post chrome and a compact
split summary wrap the existing `UploaderScreen` shared-caption editor; this
does not turn a group into a standalone single-post form. Keep the same editor
alive through the read-only range sheet and Next/Back, including its manual
AI, style/language context and current input. Per-member caption/AI, cover,
channel and inheritance actions remain reachable through the explicit manager
and later review steps. Per-clip times still precede final confirmation.
Owner/busy/receipt/context validation and the journal/publishing pipeline remain
in place. The normal uploader order is unchanged. No API, schema, entitlement,
environment or migration change. Mobile checks and emulator acceptance pass on
Staging APK 12116; source remains local. Exact evidence is in the
[work record](docs/superpowers/plans/2026-11-04-clip-splitting.md).

## App-language delivery context (2026-11-05, local candidate)

App language (`th`/`en`) is request context, separate from caption output choice
and detected speech. A shared API normalizer strips regions, falls back to
English for unsupported values, and preserves absent values as legacy. Device
registration persists nullable language in both stores. A shared push helper
groups each owner's tokens by language and settles each delivery/cleanup
independently; legacy null tokens keep Thai. Existing data payloads and account
deletion cascade remain unchanged.

Mobile language changes refresh only an already registered token with a current
signed-in session binding, using the existing serialized synchronization and
late-session cleanup. Known publish/support-reply messages localize in both
directions; unknown stored text stays intact. Every clip-caption request carries
the current app language. It changes only Automatic's final fallback and default
prompt wording; explicit output language, evidence priority, grounding and
credit handling remain intact. Missing app language retains the old Thai prompt.

Migration `20261105010000_device_token_language` is additive with no backfill.
Apply migration/API before Mobile; no flags, environment or dependency changes.
Local validation and delivery limits are in the [work record](docs/superpowers/plans/2026-11-05-multi-country-push-caption-language.md).

## Explicit source ranges for split parts (2026-11-05)

`ClipSplitPlan.create(segmentOverrides: ...)` accepts optional per-channel
source intervals at normalized microsecond precision. The automatic part count
and channel duration rules remain authoritative; ranges must be ordered,
non-overlapping and inside the source. Gaps are intentional omissions. In
`sameParts`, one override applies to every selected channel and conflicting
overrides fail closed. Unchanged planning and legacy first-boundary inputs stay
compatible. The UI exposes this only for multi-part destinations, preserving
the full-video meaning for unsplit destinations and existing saved groups.
The same validated intervals drive preview, grouped-file deduplication, native
encoding and existing local group source-range fields. No local schema or API
change, and no source file rewrite. AI still reads the full retained original
when invoked from the shared-caption editor.

## Clip editor route boundary (2026-11-05)

`UploaderScreen` is body content, including when `fullScreen` enables its exit
handling. The shell and separately pushed clip-member routes must supply their
own themed `Scaffold` and `SafeArea`. The shared-caption editor is embedded in
`ClipGroupReviewScreen` and inherits its Material surface; do not wrap that
embedded instance in another Scaffold. The 12111 fix adds the shell only at
the member route boundary. No data or publishing contract changes.

## Posting usability follow-up (2026-11-05, Staging APK 12110 checked)

The Mobile composer reuses existing validation when opening review. AI result
reuse is ephemeral and bound to the current owner/media/writing context; reopening
valid choices does not call upload/generation or change quota rules. It requires
explicit Apply and retains manual-edit/undo/session protections.

Group list display metadata comes from validated owner-bound journals while
retaining the original `PublishDraft` payload for resume and recovery. Submission
activity is presentation-only. Accepted receipts stay separate from actual
delivery outcomes; per-item status opens the existing post-detail loader and its
platform-specific next steps. No persisted manifest, API or database migration.
Analysis, the complete Mobile suite and native emulator checks for `3e52737a`
are recorded in the [work record](docs/superpowers/plans/2026-11-04-clip-splitting.md).

## Shared caption language catalog (2026-11-04, local candidate)

`shared/caption-languages.json` snapshots the 109 documented general-use text
languages with localized labels, aliases and permissible script families.
`scripts/generate-caption-languages.mjs` emits static TypeScript and Dart data;
the generator's validation and CI `--check` prevent API/Mobile drift without
introducing a runtime network dependency or another catalog endpoint.

The provider resolves canonical output codes (including `mni-Mtei`) independently
of source-speech detection, sends a readable language name/code to writing and
audit, and checks obvious script mismatches using the catalog's writing systems.
Those guards do not identify languages sharing a script or certify model quality.
The Mobile picker searches labels/codes locally, preserves explicit choices in
drafts, and protects cancelled/obsolete selections and busy generation states.
Existing quota/refund, platform validation and clip-duration guidance are retained.
API precedes Mobile; no schema or environment change.

## Shared-caption-first clip sets (2026-11-05, Staging APK 12109 checked)

The uploader's approved inline card opens a pure duration plan and source-range
preview. `ClipSplitPlan` derives balanced ranges from the existing platform
duration rules, supports affected-channel and common-part modes, and groups
equal ranges into at most 64 file/draft jobs. An unknown TikTok Direct maximum
cannot be substituted with the inbox-transfer ceiling.

After confirmation, the uploader persists the original form as a local draft.
`FfmpegClipSegmenter` writes new H.264/CFR30 outputs, retains audio as AAC when
present, probes each result and scopes cancellation to its own native sessions.
It seeks on the input before decoding each part and picks a source-following
video bitrate capped at 6 Mbps (2026-11-11).
`ClipSplitDraftService` moves verified results into new owner-bound drafts
(full-length destinations copy the source), retains the source and rejects
changed source files or obsolete sessions. It tags the original through an
in-place manifest update instead of re-copying its video, falling back to a full
save for stores or manifests that cannot do that.
Reusable publishing choices, including Facebook Publish/Page draft and AI
disclosures, survive; per-media confirmations, upload receipts, covers and
scheduled times do not transfer to the new part intents.

`ClipGroupDraft` adds an owner-bound version-1 local journal alongside existing
drafts. Optional group ID/source-role fields keep draft manifest version 3 and
legacy reads compatible. Group writes share the owner's serialized store queue
and compare revisions; immutable membership preserves independent submission
IDs, source intervals and planned destinations. The original remains stored and
is hidden as a source only for a valid group. Manifest projection repairs missing
tags and leaves orphan/conflicting records visible as ordinary drafts.

`ClipGroupReviewScreen` opens with the shared caption expanded and the existing
AI panel directly inline. The user must explicitly start generation. Shared AI
resolves the full retained `group.sourceDraftId`, never a first part, and cannot
rewrite the original backup. Compact member rows retain caption overrides,
member AI editing and cover/channel actions; switching back to shared inheritance
requires confirmation. Shared edits skip custom/accepted intents and are locked
against unresolved receipts. Existing quota/style/undo/fallback behavior remains.

Optional `ClipGroupCaptionContext` stores guidance and canonical `auto`/109-code
language preferences in the version-1 journal. Old journals omit it and read as
null; unrelated copies preserve it. The existing journal byte cap applies, and
completed groups cannot rewrite context. Auth/session, group revision and source
identity guards discard stale asynchronous AI results before applying changes.

Schedules retain separately remembered desired dates/times. Switching to immediate
delivery clears effective child schedules while retaining desired times; there
is no interval rule. Child editors lock media/destination membership and bind
to the opening auth lifecycle. Group intent is checkpointed before member saves,
and the final set requires explicit confirmation.

`ClipGroupSubmission` serializes existing single-post operations. Fresh quota,
readiness, media and consent checks remain authoritative per clip. Accepted post
ID/status/effective schedule are persisted by revision before child deletion;
partial completion never rolls back an accepted post. Unknown results recover
the original intent first. Explicit Not Found can retry the same request ID and
receipt after fresh review; lookup errors and expired unknown schedules do not
issue a new POST.

Preparation failures roll back only untouched, unaccepted new groups/drafts and
report residual IDs. Source tag/untag writes preserve the latest source metadata.
Edited or accepted groups survive cleanup failure. Process termination can leave
partial local drafts; inspect Drafts before retrying. No cross-process batch
transaction, backend/schema/environment/entitlement change or retired AI-editor
restoration is introduced. Variant 2 source `54b222638` builds on `cffe7191` and
verified `main` `8a340638`; final analysis, full Mobile suite and guarded APK 12109
build/install passed. Native direct caption landing, custom/shared propagation,
context-only Back saving and force-stop/restart passed. All 22 older JSON files
and the new source manifest/video hashes stayed unchanged. The work record
separates current proof from APK 12108's earlier grouped review and APK 12104/12105 splitting
evidence remain historical. Live AI, native paid scheduling, real publishing,
iOS and physical phones remain unverified. No API/provider/credit-rule change,
migration, bootstrap change, merge or push is included. See the
[work record](docs/superpowers/plans/2026-11-04-clip-splitting.md).

## Caption language preference (2026-11-04, local candidate)

Caption requests add an optional validated output-language code. The media
evidence pass continues to transcribe/detect the source independently; the
caption-writing and grounding-audit passes share the resolved output preference.
Explicit translation does not replace the source transcript or weaken factual
grounding. Omitted/automatic requests retain the existing speech-first behavior.
The response context separates detected speech from selected output language.

Mobile keeps the choice in the uploader state and local draft, sends it for both
shared and per-platform generations, and protects pending results when inputs
change. Credit accounting, user scope, cleanup and existing fallback behavior
are retained. No persisted server model or migration is added; API precedes
Mobile. See the [work record](docs/superpowers/plans/2026-11-04-caption-output-language.md).

## Clip duration guidance (2026-11-04, local candidate)

`platformVideoDurationRule` supplies both the uploader guide and Mobile duration
validation. Missing measurements remain unknown; final outgoing-media preflight
and TikTok preparation/Direct revalidation retain their existing checks.
TikTok inbox transfers use the PostDee 600-second ceiling. Direct Post uses the
smaller of the creator maximum and that ceiling; advisory reads never provide
privacy choices or posting consent.

A separate read-only creator-limit cache is scoped to the auth lifecycle,
connection identity/revision and request generation. Connection refresh and
session changes clear it; late responses cannot populate another account.
Resume refreshes the advisory limit, failures offer retry, and content edits do
not invalidate account capabilities. The actual Direct Post flow still loads
and validates fresh provider options independently before sending. No database,
API contract, environment or server-side probing changes are introduced.

## Package Test Store activation (2026-11-04, Staging)

The initial activation configured RevenueCat Test Store and four Staging
overrides only; its 02:37 Thai-time API source was `2893dabd`, without schema or
migration changes (30 migrations). The APK tested in that round was 12101
(`322c02c0`), with billing/config/model code identical to the documentation
baseline `16fe7742`; this task did not reinstall.
Business uses its subscription entitlement; consumables use immutable receipt
grants and do not unlock membership. Closing sales must preserve receipt
recovery, Business-aware readers and grant snapshots. Production and code
defaults are unchanged. Native Business and all three top-ups, including repeat
Small, passed server-confirmed sandbox acceptance; refunds, interrupted recovery
and real-store replacement remain unverified. A later APK 12103 readback against
Staging API `927a3020` confirmed 550/300 retained credits after an additional
Large purchase and final subscription expiry. A delayed sandbox renewal webhook
had successfully extended Business earlier; no grace policy was added.
See the [delivery record](docs/STAGING.md#package-test-store-activation-2026-11-04).

## Scheduled-caption mutation and publish snapshot (2026-11-03, local candidate)

The additive caption route uses the same owner-operation and per-post mutation
guards as rescheduling. Both repositories compare owner, `QUEUED` status,
schedule and update version atomically before replacing caption/settings. Only
caption and YouTube-title keys are merged; no new database column or migration
is required. Public posts expose an additive update version for concurrent clients.

BullMQ data remains a scheduling/target snapshot, but its caption/settings copy
is no longer authoritative for sending. The shared worker reads owned persisted
caption/settings after the successful publish claim and takes one coherent
snapshot. Caption edits cannot succeed once the row is `PUBLISHING`. The same
boundary covers memory polling, including edits between poll and claim. Failure
to load the claimed owned row fails closed. Existing retry/recovery, target,
TikTok and Facebook Reels behavior remains in place. API precedes Mobile.

## Theme membership projection (2026-11-03, local candidate)

Store-link styling separates authored data from effective rendering. The
stored appearance is retained across subscription expiry; a copied Simple
projection is used when active paid or admin-trial membership is absent or
unavailable.
Text, links and owned images remain user content. Public rendering resolves
membership for the owner from an internal owner/profile snapshot, without
exposing the owner identifier or using visitor subscription headers.

The subscription API exposes an additive premium-theme capability. It follows
the effective plan, so an active admin trial enables it (changed 2026-11-12;
before that only a purchase did). Consumable banks and development plan headers
cannot enable it. Selection/publication
and Mobile application use the same Simple-free/non-Simple-paid boundary,
including legacy theme IDs. Existing premium styling may be retained during
content edits, but a new or changed premium style requires access. Legacy
catalog conflict handling and image lifecycle protection remain in place.
Membership restoration changes the effective view, not the saved design.
Expired explicit style retention validates the current row synchronously in
memory or inside a Prisma Serializable transaction. The validator is internal
and never part of request JSON or stored profile data.
No schema migration, automatic deletion or hosted rollout is part of this change.

## Combined Staging integration (2026-11-03, Staging Live)

The owner-approved combined source is Live on Staging at `bd096ea3`, preserving
`6c7ff068` package/top-up behavior and catalog-4 3D/Cartoon readers while adding
Business-aware readers and posting-readiness UX. All 30 migrations are applied;
the API rollout preceded the APK 12096 update. Business and replacement-tier
sales retain default-off code, with environment values unchanged and actual
Dashboard values unread. Native billing/store activation remain pending.
After Business rows exist, rollback must retain Business-aware readers and the
enum; do not down-migrate or delete purchases. Production is unchanged.
See [delivery evidence](docs/STAGING.md#ux-การโพสต์และแพ็กเกจ-business--3-พฤศจิกายน-2026).
Dated preparation records below retain their original scope.

## Premium storefront category (2026-11-03, local candidate)

Catalog version 5 adds the `premium` category (twenty designs) on five
premium-only compositions: `crest` (full-width picture fading into the page,
avatar on its edge, diamond ornament), `cameo` (avatar in the middle of the
picture), `portal` (arched window, avatar on the sill), `atelier` (avatar and
name on the left) and `vitrine` (framed picture, avatar beside the name). Link
finishes are plate, gilded, notched, hairline, stitched and pearl. Public CSS
is `linkInBioPremiumStyles.ts`; native widgets are
`link_in_bio_premium_scenes.dart`; both share one geometry table. Pictures are
SVG written as code in `scripts/premium-storefront-art/` (original, no text,
fonts or third-party assets, enforced by `scenes.test.mjs`) and bundled as
byte-identical PNGs for API and Mobile. The classic `luxury` category stays in
the catalog for saved pages and is no longer listed. See the
[premium plan](docs/superpowers/plans/2026-11-03-premium-storefront-templates.md).

## Cartoon storefront category (2026-11-02, second set 2026-11-03, local candidate)

Catalog version 4 adds the `cartoon` category (twenty designs) on seven
cartoon-only compositions: `banner` (cropped full-width drawing, overlapping avatar),
`beside` (transparent drawing beside the avatar), `signboard` (the logo hangs as
a shop sign over the drawing), `panels` (framed comic panel, avatar panel and
caption box), `chat` (bubble cluster, name in a bubble, alternating bubble
links), `stage` (the avatar in the middle of the drawing) and `pinboard` (the
logo as a pinned photo). Cut link shapes (arrow, flag, pixel steps) draw their
shadow on the list item and keep keyboard focus visible there. Public CSS is `linkInBioCartoonStyles.ts`; native widgets are
`link_in_bio_cartoon_scenes.dart`; both share one geometry table and link
edges. Drawings are SVG written as code in `scripts/cartoon-storefront-art/`
(original, no text, fonts or third-party assets, enforced by
`scenes.test.mjs`) and bundled as byte-identical PNGs for API and Mobile. See
the [cartoon plan](docs/superpowers/plans/2026-11-02-cartoon-storefront-templates.md).

## Additional Business subscription (2026-11-02, local candidate)

An additive `SubscriptionPlan.BUSINESS` enum value feeds the shared subscription
entitlements: 400 post units and 220 AI caption credits each UTC month, and
50 persistent Link-in-Bio rows per account. Authoritative API publish admission,
Mobile DTO parsing and draft capacity all support 50. Scheduling and visual
caption access inherit Pro. Purchased and temporary trial plans use the same
new value; lower trials cannot reduce purchased Business rights.

RevenueCat subscriber snapshots prioritize Business over Pro and Starter and
reconcile active rights after lifecycle events. Real Business checkout and
recovery use RevenueCat; both API readiness and Mobile SDK dispatch fail closed
for the legacy direct Store bypass. That bypass lacks the authoritative native
current-status/grace/refund contract needed for this new product. Existing
Starter/Pro direct paths retain their behavior. Exact store identifiers and native quotes
identify checkout items. The server's default-off Business offer flag and a
plan-specific readiness echo protect against opening checkout against old APIs;
restore and receipt fulfillment remain independent of sale visibility. Existing
post/caption accounting and immutable consumable grant snapshots are unchanged.

A Business-specific gateway capability validates current SDK ownership for both
fresh buys and upgrades, without changing the legacy generic purchase adapter.
Android upgrades supply the unambiguous old product and Store price proration;
iOS retains same-group replacement after checking current Store ownership.
Cross-store, shared, multiple or stale memberships fail before purchase and
require reconciliation, with no fallback that could create a second membership.

The additive enum/paid-trial constraint migration precedes all new Prisma/API
readers, then compatible
Mobile and separately approved sandbox/store activation. Old Mobile readers do
not understand Business or 50-link payloads, so activation requires compatible
builds; rollback must retain Business-aware readers once these rows exist.
Business is a provisional name, not an approved marketing decision. The earlier
`5fa8965` Staging preparation excluded Business; the owner now authorizes the
combined candidate's merge, push and Staging delivery. Verification and actual
deployment readback are still required before reporting success.

## Package categories and immutable top-up grants (2026-11-02, consolidated draft)

The paywall separates Main plans and Add-ons without changing plan products.
For catalog v3, each offer owns its sale state; the legacy scalar flag cannot
override disabled replacement offers. Loading, errors, owned balances and pending
recovery retain the Add-ons content, while a completed empty disabled catalog
shows a localized empty state. Only these paywall safeguards are taken from
pending PR #50; its auth/home/profile/shell/uploader changes are excluded.

An append-only server product registry maps the new 40/25, 90/50 and 190/100
packs to distinct consumable SKUs. The historical 100/50 product keeps its
meaning. Receipt identity remains store/environment/canonical transaction,
bound to its original owner and product. First delivery freezes
`postUnitsGranted` and `aiCaptionsGranted` in memory and PostgreSQL; duplicate
confirmation/webhook deliveries and refund tombstones preserve the snapshot.
The migration defaults historical rows and late old writers to 100/50 and adds
quantity constraints plus a trigger preventing grant edits.

Grant readers sum the frozen quantities and count actual transactions. Existing
post allocations and caption usage still consume their separate banks after
monthly quota, including lifetime spend and refund deficits. New catalog fields
are additive to the legacy scalar response. Mobile resolves each selection and
localized quote by SKU while retaining one account-wide unfinished purchase and
its exact receipt namespace across product changes and app restarts.

New-tier sales are gated off by default. Migration/API rollout must finish on
every instance before new Mobile and different-sized SKU sales. An old
count-based reader is no longer a safe rollback after those purchases exist.
No hosted change is included. See the [consolidation record](docs/superpowers/plans/2026-11-02-packages-consolidated.md).

## Second 3D storefront set (2026-11-02, local candidate)

Catalog version 3 adds ten 3D scenes on five new compositions: `showcase`
(full-bleed banner, overlapping avatar), `neon` (inset glowing banner),
`split-art` (art beside the avatar), `tile-grid` (paired tile links) and `slab`
(art shelf below the name). Public CSS lives in `linkInBio3dSceneStyles.ts`
and native widgets in `link_in_bio_3d_scenes.dart`; both share the same fixed
geometry table and link materials, while the original ten keep their rules.
Artwork is rendered procedurally by `scripts/3d-storefront-art/` (WebGL ray
marching, no third-party assets) and bundled byte-identically for API and
Mobile. Route serialization now compares each template's release with the
client's catalog header. See the
[second-set plan](docs/superpowers/plans/2026-11-02-3d-storefront-second-set.md).

## Caption evidence and request lifetime (2026-11-01, Staging API delivered)

The real-clip Gemini provider separates multimodal evidence extraction from
text-only caption writing and a final evidence audit/repair. Pure audio cannot contribute visual observations;
seller guidance and style samples never become product facts. All three stages
share a bounded, cancellable lifetime. The route owns cancellation/refunds and
media admission, and validates generated text using publishing constraints.
Evidence is request-local: no transcript cache, new database model or additional
retention is introduced. User credit costs remain per selected channel.

Mobile reuses retained media-preparation helpers to make a bounded visual proxy
when large clips lack extractable audio; this does not restore retired editing.
Shared-caption preview/selection/undo follows the existing owner, source and
text-staleness guards. Fallback leaves current text intact. API first, then
Mobile, with no schema migration or new environment variable. See [implementation
and verification](docs/superpowers/plans/2026-11-01-caption-quality-reliability.md).
Staging runs `604ecad7` with unchanged schema/environment; English live quality,
native proxy preparation and hosted end-to-end acceptance remain pending.
Production is unchanged. See the [delivery record](docs/STAGING.md).

## Preserved-work integration (2026-11-01, main / Staging API delivered)

Storefront readability stays in the existing HTML renderer and native preview
helpers, including the ten 3D compositions. Publishing contrast uses existing
theme colors and an opaque label fill without changing result transitions.
Push diagnostic categories pass the existing final Sentry allowlist; Mobile's
gateway owns separate work/prompt deadlines while preserving session binding.

The existing secure-custom-tabs channel additionally attempts a trusted HTTPS
URL in a non-browser Android app on API 30+. Older/unsupported cases retain
Custom Tab and external browser fallback; iOS uses universal-links-only first.
The asynchronous fallback chain remains bound to its initiating owner,
operation and mounted screen. Nonce completion remains authoritative, with no
URL rewriting/logging, WebView, new permission or provider integration.
The API is Live at `449b4657`; Mobile source is integrated, with APK installation
and native acceptance pending. See [implementation and evidence](docs/superpowers/plans/2026-11-01-pending-work-integration.md).

## 3D storefront presentation (2026-11-01, local candidate)

`shared/profile-templates.json` version 2 generates the API and Mobile catalogs.
It appends ten `dimensional` templates using `clay`, `paper-stack` and `frosted`
compositions, while preserving the original 100 entries. The picker exposes
only Minimal (20) and 3D (10). Native widgets and public CSS apply material
depth; fixed PNG header artwork is bundled identically for API and Mobile.
Real store text, links, logos, covers, fonts and colors remain separate editable
data. The rendering path needs no WebGL, external scripts or third-party fonts.

Appearance persistence stays version 1 JSON with existing fallback theme IDs;
there is no database migration. Exact catalog-header negotiation gives new
clients dimensional IDs while legacy GET/POST/DELETE responses use a null ID
fallback without rewriting storage or public rendering. Exact legacy fallback
replay preserves 3D. An edited or stale ambiguous fallback returns
`409 LINK_IN_BIO_APPEARANCE_CONFLICT` before profile/image writes, so an older
app cannot silently remove a newer design. Known classic template IDs,
distinct legacy themes and catalog 2 null selection remain explicit replacements.
API delivery must precede Mobile.

Basic/Starter/Pro keep their existing 2/7/20 active-link limits. Public published
pages remain unauthenticated; owner management and image ownership checks remain
authenticated. Fixed same-origin artwork and the existing script-free CSP remain
the resource boundary. Final verification and delivery remain pending in the
[3D implementation plan](docs/superpowers/plans/2026-11-01-3d-storefront-templates.md).

## System failure recovery (2026-11-01)

The Mobile push gateway keeps a recovered serialized queue for background
sync, while an explicit bell request receives its own registration failure.
Only the initiating account may see that failure. The gateway, not the shell,
bounds a bell request: 10 seconds of app work, excluding the time the user
spends on the system permission prompt (bounded separately at 2 minutes).
Channel requests retain
typed errors for locale-aware recovery copy; publishing sanitizes errors
before storing pending draft status. No API contract, persistence, publishing
retry, entitlement or feature-flag change is required.

The API candidate reports a batch with a non-dead-token FCM rejection through
the existing monitoring boundary as `notifications.delivery`. It uses a fixed
error and no raw provider error, token, recipient or message data; a
`push_error` tag keeps only allowlisted Firebase SDK codes (else `other`). Expected
uninstalled/invalid tokens still return as cleanup candidates; resolved
multicast failures do not become new exceptions or publishing retries.

Custom Sentry workflows notify the owner about error/fatal issues and Staging
availability. The readiness monitor is external to the API process and checks
`/ready`; customer service notices remain administrator-published and use the
API. Push remains best-effort with session-only history. The configured service
account must also have FCM send permission in the target Firebase project.
See the
[configuration and verification record](docs/superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01).

> **Retired features (2026-11-01):** AI video editing / auto editing (editor,
> subtitles, music and sound effects, beat sync, editing minutes), Groq, AI Clip
> Review, social post analytics and its secondary entry points, and the Home
> monthly views/likes cards are out of the active product. `/ai-edits/*` answers
> `410 AI_EDITING_RETIRED` unless `AI_EDITING_ENABLED=true`; the retained
> editing modules are compatibility code, not current architecture. Sections
> below that describe them are history. The canonical list is in `AGENTS.md`
> under "Retired Features" and wins when an older section disagrees.

Social post analytics retirement removes Mobile dashboard routes/actions and
Pro/onboarding claims. The legacy authenticated `GET /analytics/summary`
returns `410 ANALYTICS_RETIRED` without reading subscription or metric stores;
`canUseAnalytics` remains in subscription JSON as `false` for every plan.
Retained stores and metric columns support historical account cleanup and
existing `PlatformPublish` delivery records. Publishing, schedules, drafts,
Firebase app telemetry and error reporting retain their existing behavior.
No migration or environment change is needed. Roll out Mobile removal before
or together with API retirement; older clients then receive the explicit
retired response. This is a local candidate, not a deployment receipt.

## Dot support helper (2026-10-28, phase 3 local candidate)

`apps/api/src/modules/supportBot` adds an AI first responder to the support
chat. After `POST /support/chat/messages` stores a member message, the route
calls a per-member `createSupportBotScheduler` (one run at a time, one
re-run for messages sent meanwhile). `createSupportBot` checks the provider
and the cached global `SupportBotSetting`, the thread's `botEnabled`, and the
daily cap; loads a minimal context (`serviceIncidentStore.active`, plan,
last five posts with `adminPublishFailure` reasons); scrubs the last 20
messages; and calls the provider (`createOpenAiSupportBotProvider`: chat
completions, JSON reply `{reply, handoff}`, no tools). The write goes
through `SupportChatStore.replyAsBot`, which stores only if the answered
message is still the newest and the bot is on, inside the owner-locked
transaction, and runs under `runWithOwnerLifetime`. Failures become a fixed
handoff. A handoff only sets `teamRequested` (the thread stays `WAITING_TEAM`
through later Dot replies); Dot stays on until an administrator switches it
off, because the team may be one person. `src/monitoring/sentrySignals.ts`
derives the Sentry organization/region/project from `SENTRY_DSN` and, with
`SENTRY_SIGNALS_TOKEN`, searches recent unresolved issues per area using the
safe tags `sentryMonitoring.ts` attaches (operation, platform, route). The
cached snapshot feeds Dot's context (fixed Thai labels only) and the admin
status tab (titles and links, plus a button to draft a notice). Mobile shows
Dot bubbles, a typing hint and a "talk to the team" button; the admin console
shows the global and per-thread switches and a team-requested marker.

## Support chat (2026-10-28, phase 2 local candidate)

`apps/api/src/modules/supportChat` keeps one conversation per member:
`SupportThread` (keyed by `userId`, cascades from `User`) and
`SupportMessage` (client-made UUID ids, `MEMBER`/`TEAM` sender, `authorId`
only on team replies). `SupportChatStore` has memory and Prisma adapters; the
Prisma writes run in `runActiveOwnerTransaction`, so nothing lands for an
account being deleted, and a duplicate id replays the stored message. Member
routes (`/support/chat`) sit behind the account-aware auth middleware; the
admin console reuses its session/origin checks, lets viewers as well as
owners reply, runs replies inside `runWithOwnerLifetime`, and calls a
best-effort `createSupportReplyNotifier` (generic push with `userId` and
`type: support_reply`) only when a reply is newly stored. Paging uses opaque
`(createdAt, id)` cursors so polling returns only newer messages. Mobile's
`SupportChatScreen` (pushed from Profile) polls every 5 seconds while open and
the app is foreground, merges by id, never advances the cursor from its own
sends, and reuses `HomeServiceStatusBanner` for known issues.

The 2026-10-29 admin alert candidate adds a created-message receipt to member
writes while keeping `postFromMember` and the public message response
compatible. The receipt also carries the thread status the write replaced
(read inside the owner-locked transaction) and the thread's bot switch. The
route invokes the best-effort administrator notifier after the response only
when a created message moves the thread into `WAITING_TEAM` and the in-app bot
will not answer it; follow-ups while waiting and duplicate-id replays do not. The notifier deduplicates owner/viewer UIDs,
uses their registered devices and the existing Firebase push sender, and sends
generic text with `type: support_new_message` and the recipient administrator
as `data.userId`. A handoff without a new member message sends no extra push.
Delivery is not a durable queue; the pending count remains the team's source
of outstanding conversations. The existing Mobile tap behavior opens the app.

`GET /admin/api/support/pending-count` uses the existing admin authentication,
owner/viewer role gate and rate limit. The store counts all `WAITING_TEAM`
threads independently of inbox pagination or search; the response contains
only `{count, checkedAt}` and is private/no-store. The web navigation polls
it every 30 seconds while visible and on login/resume, separately from view
and open-thread refreshes, so a badge update preserves reply drafts and
filters. Hidden/logout sessions abort reads; stale responses cannot update a
later session. Failed reads keep the prior count with a stale indicator.
No schema migration or new environment setting is required.

## Service status notices (2026-10-28, local candidate)

`apps/api/src/modules/serviceStatus` owns customer-facing outage notices.
`ServiceIncidentStore` has a memory adapter (local/tests) and a Prisma adapter
over the new `ServiceIncident` table (no User relation; stage is a checked
string, `resolvedAt` is set exactly when the stage is `RESOLVED`). Creates are
idempotent by a browser-made UUID and run serializable so at most five notices
stay open; updates use an optimistic `version`. The store is created in
`createApp` from the shared Prisma client and passed to both the public
`GET /support/status` route and the admin console (`incidents` view and
owner-only `POST /admin/api/incidents`). Mobile reads it through
`PostDeeApiClient.loadServiceStatus`; `HomeServiceStatusBanner` sits under the
Home header, refreshes on entry, resume and pull-to-refresh, renders nothing
when there is no notice, and keeps its last known notices on a failed read
without counting as a failed Home refresh.

## Uploader post-quota presentation (2026-10-25, follow-up candidate)

The clip-selection step renders a compact post-quota strip even with no clip
selected, loading on composer entry. A dedicated optional
`UploaderScreen.loadPostQuota` loader returns
the existing `SubscriptionStatusResult`; its default uses the session-bound
client's `loadCurrentSubscription` / `GET /billing/subscription`. It stays
separate from imperative `loadSubscription` preflight calls, so background
refreshes do not consume operation-loader sequences. There is no new quota
endpoint, DTO or local ledger.
Monthly limit/used/remaining fields describe included post units. A paid tier's
nonempty `addonPostUnits` bank gets a short separate line, while
`availablePostUnits` keeps the server's existing usable-total semantics. Basic
phone-verification gates remain authoritative and receive explanatory copy.

Reads capture owner/session, request identity and clip scope, reusing the
existing caption-session listener rather than adding another auth listener.
Load on entry with an empty or handed-in clip; refresh for selection/reselection,
resume, auth-session
changes, successful in-composer subscription resync and post acceptance/failure
or recovery while the composer remains open. Billing/phone changes are observed
on the next supported refresh. Late replies cannot
write into a different session, clip or superseded request. Render a numeric
strip only when monthly limit/used/remaining fields are all valid. Loading,
absent values and failures remain distinct from a known zero and offer retry. The existing
GET's legacy canonical-user preparation is retained; this UI does not make it
a new read-only contract or introduce checkout, AI, upload or publish work.

Preserve the four-step wizard, quota/phone submission guards, one post unit per
destination, monthly-first nonexpiring purchased credits and the pending
caption-per-channel work. No plan/price, backend, schema, migration, provider or
flag change. The follow-up requires a new Mobile build and installation/update;
Render API deployment alone does not change this Flutter screen. Candidate
verification is tracked in the
[post-quota strip plan](docs/superpowers/plans/2026-10-25-post-quota-strip.md).

## Caption credit accounting per channel (2026-10-25, implementation candidate)

The clip-caption route derives `requestedCredits` from its validated `platforms`:
one credit for each of 1–4 unique supported destinations, or one for an omitted
list/shared result. The legacy keyword route remains one credit. New Mobile
shows the derived selection cost in its existing action and sends it as
`expectedCredits`; a multi-platform request without matching confirmation
returns `409 AI_CAPTION_COST_CONFIRMATION_REQUIRED` before reservation or
provider work. Legacy shared/one-platform requests may omit the confirmation.

Memory and Prisma stores reserve a credit batch atomically with the current
owner/month and retained add-on bank. They allocate included monthly credits
first, then purchased credits, preserving the existing one-row-per-credit
ledger without a migration. A balance below the complete cost returns `429
AI_CAPTION_QUOTA_REACHED` with actual remaining quota and `quota.requiredCredits`; it
creates no partial debit and calls no provider. Concurrent requests cannot
overspend the same balance.

One provider generation operation still produces the requested set. Failure,
fallback or incomplete output releases every row of that request's batch
atomically; other requests' records remain untouched. Success quota metadata
adds `requestedCredits` and `chargedCredits`; the latter is zero after a
successful full refund and otherwise equals the request cost, alongside the
existing `charged` boolean. Successful generation remains charged when a user
dismisses the preview or when stale-result guards decline to apply its text.

Coordinate API/Mobile release. Old multi-platform clients must update instead
of silently spending more than their fixed one-credit label; new Mobile can
quote multiple credits against an older one-credit API. Plan limits/prices,
add-on packs, provider configuration, flags and publishing remain unchanged.
This candidate has no deployment claim. See the
[credit-per-channel plan](docs/superpowers/plans/2026-10-25-caption-credit-per-channel.md).

## Compact caption quota boundary (2026-10-25, visibility follow-up candidate)

The pushed composer reads `GET /captions/quota` on entry and app resume. The
authenticated, non-cacheable read combines the effective plan, shared UTC
monthly usage and existing nonexpiring add-on bank without reserving a use.
Paid total availability includes the bank even when new purchases are disabled;
Basic retains its bank but has no available generations. Monthly limits, trials,
refunds and generation's existing atomic reservation rules remain authoritative.

Mobile presents the validated monthly balance, actual plan, usage and remaining
bar in both shared and advanced modes, including Basic. Visibility follows a
valid snapshot rather than paid eligibility. Basic keeps its zero monthly
allowance and recorded historical use, with a small Starter/Pro access hint;
its bank is not presented as spendable and AI generation remains paid-only.
Units remain credits. A paid user's nonempty bank gets a short conditional
credit line; generation is disabled when known total availability
cannot cover the selected cost. Loading or failed reads do not fabricate a
balance. Owner/request guards reject stale
reads, while successful generation updates quota independently of text edits or
advanced-preview acceptance. Errors and a pending refund recount trigger a
read refresh; manual editing and posting remain separate from AI quota.

This ports only the approved presentation to current main, preserving the
wizard, selected-platform generation, preview/apply/undo and owner boundaries.
Deploy the additive API before the new Mobile build; an old API's `404` shows
unavailable/retry rather than zero. No schema, migration, provider or flag
change belongs to this feature. This visibility follow-up requires a new
Mobile build/install; changing the Render API alone does not update Flutter UI.
Verification and delivery status are in the
[quota-strip plan](docs/superpowers/plans/2026-10-25-caption-quota-strip.md).

## Per-channel duration boundary (2026-10-25, local candidate)

The Mobile candidate uses available source duration for early warnings at video
pick, prefill and draft restore. Each connected channel evaluates its own limit:
Facebook Page Reels 3–90 seconds, YouTube Shorts at most 180, Instagram Reels
3–900, TikTok Inbox at most 600 and Direct at most min(600, fresh creator limit).
An incompatible unselected row cannot be added. Selected incompatible rows stay
removable and block Next/confirmation; Select all adds compatible channels only
without clearing earlier selections. The client never trims or deselects silently.

Source hints are not proof of the rendered upload. Unknown hints do not pass a
check; final outgoing-file verification remains authoritative locally, including
unknown-metadata rejection for YouTube/Instagram/Facebook and existing TikTok
preparation/Direct validation. Inbox does not acquire Direct creator permissions.
Reusing a cached TikTok Inbox upload requires positive, finite recorded duration
at most 600 seconds. Missing or over-limit proof blocks a new submission while
retaining its receipt and original request ID. Inspect/recover the original work
before starting again; do not silently render, reupload or resend it.
Owner/account freshness, manual consent, cached receipt/fingerprint binding,
accepted-request recovery before new guards and original request IDs remain
unchanged. Existing accepted schedules are not reinterpreted by this UI change.
No backend/schema/flag change is introduced. Mobile tests, analysis and Staging
APK12052 build/package/signature checks pass; installation/runtime remain unverified. The
[2026-10-25 source review](docs/superpowers/plans/2026-10-15-platform-publish-preflight.md#per-channel-duration-alerts--2026-10-25-local-candidate)
does not prove real-account PostPeer delivery.

## Local post-preview boundary (2026-10-24, local candidate)

The review summary uses one nullable `onPreview` action beneath the thumbnail,
which remains visible but disabled without a clip callback. The thumbnail can
invoke the same callback. Clip/caption edit links are removed from this summary;
channel editing and the wizard's existing Back navigation remain intact.

The uploader captures only selected destinations, effective captions, connected
display identities, the resolved/custom YouTube title, cover and watermark
metadata, then passes that local snapshot to the existing video-player route.
Its approximate per-platform presentation uses the actual local clip. It does
not call AI/upload/publish APIs, run FFmpeg or change quotas. Cover support and
watermark notes describe capabilities rather than promising identical platform
rendering or a burned-in preview watermark.

The current TikTok portrait presentation uses a bottom gradient with real
identity/caption, bounded expansion and a decorative heart/comment/save/share
rail without fabricated counts. `เสียงจากคลิป` identifies the clip audio without
inventing song metadata. Narrow/enlarged-text/landscape layouts retain safe
fallbacks. Preview-only volume runs from 0–100%; slider dragging stages the
displayed value and commits to the native player on release. Mute restores the
last audible level. Tab changes and local retry retain that playback setting,
while command timeout, owner and lifecycle guards remain authoritative. Neither
system volume nor exported/published media is edited.

Metadata-bearing local previews bind to the captured sign-in lifetime and
revoke media/metadata access after account changes. Plain local clip playback
without post metadata retains its existing behavior; authenticated temporary
owned-post network playback keeps its existing ownership/lifecycle fences.
Publishing validation, settings, schedule and queue boundaries are unchanged.
This needs no API/schema/dependency/configuration change relative to refreshed
main `6afe4d6` (runtime `342470f`). Its Facebook provider mapping, settings and
actual-media checks remain intact; this preview uses generic Facebook wording
without a provider acceptance claim. One named Sentry reporter-forwarding unit
fixture removes its default SDK integrations through the public test API and
has a 20-second bound; production monitoring remains unchanged. Tool-only `CI=true` and
`FLUTTER_SUPPRESS_ANALYTICS=true` bypass the verified Windows WMI analytics
startup block without SDK, OS-service or runtime changes. Full Mobile validation
passes **2,867 tests / 6 skipped**, plus **150** Staging checks, **187** API
regressions/typecheck, analyzer (16s) and **10** real-font visual checks.
Staging APK **12049** builds with eight complete-source and packaged-environment
checks passing and is installed with unchanged package UID/storage. Android's
framework restarted during launch. After manual sign-in, the existing draft's
native playback/pause/seek and volume 100% → 36% → mute → 36% → 62% are verified.
Back preserves its clip, empty caption, zero destinations and one draft without
saving or changing fields. An initial transient pause error recovered on later
explicit resume/pause; its cause is unconfirmed. Current Home shows Free and
only YouTube connected, so latest TikTok/Instagram native tabs and restoration
of the earlier Pro demo draft are unverified. Earlier 12048 TikTok native and
final visual tests remain separate evidence. The feature remains local, without
main/push/cloud deployment. Earlier verification history is in the
[implementation record](docs/superpowers/plans/2026-10-24-publish-post-preview.md).

## Immersive post-preview presentation (2026-10-24, local APK 12051)

Only routes carrying `postPreview` use the full-bleed presentation. The player
retains the native video's natural aspect ratio without cropping and exposes
canvas tap play/pause, a central paused-play affordance and a top speaker action.
The old bottom seek/replay/time/volume controls are absent from this path; plain
local and authenticated temporary-network clip playback keeps its existing UI.
Speaker controls are an inline, on-demand playback-only panel rather than a
second Navigator route; they do not alter the system mixer or export audio.

`PublishPostPreviewPane(immersive: true)` fills the available canvas and overlays
selected-platform chips, the selected channel's effective caption/identity and
YouTube title, and an inert social rail without fake counts. With no destinations
it renders the shared caption and generic rail without inventing an identity.
Captions retain bounded expansion/scrolling for narrow, enlarged-text and
landscape layouts. Cover, capability, watermark and approximate-appearance notes
remain accessible through compact controls. The information panel is inline in
the pane, pauses/cancels pending playback when opened and consumes its own taps.
It is removed with the preview when the owner session is revoked, including ABA
transitions, so explanatory metadata cannot outlive its owning route.

The latest working baseline is `8872f0e`, preserving nine incoming API-security/
documentation commits. Those commits introduce no Mobile or schema change;
hashes of all ten candidate Mobile runtime/test files are identical before and
after the refresh. The historical 12049 baseline is recorded separately above.

The existing owner/lifecycle/timeouts, disposal, actual-media and publishing
boundaries are unchanged. No API/schema/dependency/configuration or backend
migration is needed. Before the cosmetic follow-up, 12050 full Mobile validation passes **2,880 tests /
6 skipped** (9m26s), analysis has no issues (16.7s) and joint preview checks pass
**76** (10s). Fresh-baseline API static/build checks and **206 tests in 11 files**
pass; their scope is distinct from historical 12049's 187 checks. Final **163**
Staging checks (58s) and **15** exact-color visual checks (4s) also pass. APK
**12050** builds (44.2s), with eight complete-source and packaged-environment/
Firebase checks matching. Installed 12050 retains UID/storage, the active account
and existing draft. Native generic immersive play/pause, absent bottom controls
and inline volume 100% → 34% → mute → 34% pass. The draft has no destinations or
caption, so connected TikTok-tab acceptance is not established. Initial startup
ANR recovered after one app-only restart; the cause is unconfirmed. Follow-up
**12051** conditionally uses `SystemUiOverlayStyle.dark` only for
`POSTDEE_STAGING_BUILD` with a light outer theme. Dark Staging and normal
immersive routes retain light icons for their dark status surface. Light/dark
player tests cover this cosmetic distinction. Final 12051 player checks pass
**44** (5s), Staging checks pass **165** (11s) and analysis finds no issues
(11.8s). The final information-panel integration verifies pause/no automatic
resume; it changes tests only, so the verified APK runtime remains identical.
APK 12051 builds (93.9s), with all eight complete-source/package/Firebase checks
matching, and installs with the same UID/storage. Its approximately 45-second
cold start reaches Home without another app-only restart. Native play/pause/
replay, volume 100% → 34% → mute → 34%, canvas dismissal of the volume panel,
information open/close with paused state, readable Staging status icons and
Back to unchanged review all pass. The preview is left paused. The actual clip
is landscape/letterboxed with zero destinations and an empty caption; connected
TikTok tabs and native iOS remain unverified. The subsequent user instruction
authorizes `main/push` for this verified UI; the handoff adds no runtime changes
and needs no backend deployment.
Historical 12049 results above retain their stated platform/account limits.
Record final evidence in the
[preview implementation record](docs/superpowers/plans/2026-10-24-publish-post-preview.md).

## Shared wheel time picker (2026-10-24)

`features/shared/postdee_time_picker.dart` provides a 24-hour Flutter
`CupertinoPicker` presentation for uploader schedule time and Calendar
rescheduling, replacing their `showTimePicker` calls. Separate looping hour and
minute wheels return a confirmed `TimeOfDay`; Cancel/dismissal returns no change.
The caller retains its selected date, existing time or uploader 18:30 default.
Wheel wrap does not carry into the other column or advance/reverse the date.

Callers keep the device-local date/time composition and downstream API client's
UTC serialization. Existing future/rolling-instant checks, Starter 14-day/Pro
30-day limits, plan/monthly quota rules, owner/auth guards and queue mutation
boundaries remain authoritative. This adds no API contract, database, migration,
provider or backend runtime change. Uploader also binds the pending choice to
the captured auth session and draft generation, rejecting an old result after
an account A-to-B-to-A change. Candidate tests, analysis and exact-source APK
12046 pass. The user authorized main/push; installation and native acceptance
remain pending. See the
[scope and checks](docs/superpowers/plans/2026-10-24-wheel-time-picker.md).

## Social connection admission boundary (2026-10-23, review candidate)

Batch 2 replaces profile-only import with a durable, single-use attempt. The
authenticated connect route snapshots provider integration IDs and creates a
10-minute, owner/platform/profile-bound nonce. Only its SHA-256 hash is stored.
Before the snapshot, it deletes the platform's leftover integrations: any
integration in the user's own PostPeer profile that is not the saved
connection and is not already being deleted by an explicit disconnect in this
instance. PostPeer confirmed (2026-10-25) that integrations are saved before
the redirect and keep their id when the same account reconnects, so a leftover
from an abandoned attempt would otherwise sit in every later baseline. A
failed delete aborts the attempt with 502.
`SocialConnectAttempt` has one row per user/platform, a unique nonce hash and a
cascading User foreign key. Starting a new attempt replaces that platform's old
one; expiry is checked at admission and rows remain bounded to four per user.
Mobile keeps the raw nonce in memory within the current owner's screen and
submits it only to authenticated refresh. A browser/deep-link return remains
a refresh hint, never ownership evidence.

Refresh can admit exactly one new integration matching an unexpired attempt;
nonce consumption and connection write share a serializable, active-owner
transaction. Database constraints enforce unique `(platform, externalAccountId)`
for non-null external IDs and globally unique `postPeerAccountId`; collisions
roll back nonce consumption and map to a non-identifying 409. Memory stores
perform equivalent uniqueness and one-use checks without an intervening await.
Existing lifecycle fences prevent durable mutations for deleting owners.
Ordinary refresh snapshots exact saved identities before awaiting PostPeer and
uses conditional reconciliation so stale results cannot mutate a newer link.
It cannot import unbound integrations or silently replace external identities.
Explicit disconnect captures account/nonce together before provider cleanup
and conditionally retires only that snapshot after success, preserving newer
connections/attempts and leaving local state intact when provider cleanup fails.

The migration includes a locked duplicate guard; the separate preflight query
is read-only. Neither resolves ownership or deletes records. Hosted database
duplicate inspection remains blocked by Staging's external access restriction
and Production suspension. Migration/API must precede Mobile, and older Mobile
cannot complete new links without the nonce. Existing listing/publishing remain
compatible. No target database was migrated and no dashboard or deployment was
changed for Batch 2.

This boundary does not attest the consenting human behind a forwarded provider
URL. Stable external identifiers, signed completion state/browser binding,
profile isolation and fresh integration IDs on reconnect remain provider-owner
validation requirements. Missing external IDs still allow the provider-ID
constraint, but cannot detect the same physical account represented by different
provider IDs. Lost in-memory nonces or reused IDs intentionally fail closed.
See the [scope, RED evidence and release gates](docs/superpowers/plans/2026-10-23-social-linking-security-batch2.md).

## Compact caption AI presentation (2026-10-23, Staging delivered)

The advanced uploader keeps its generation state and request pipeline while
presenting the target selector as a uniform two-by-two grid. The compact header
`ให้ AI ช่วยเขียน` exposes a `สไตล์` action for existing clip guidance and the
full saved writing-profile controls. Those values retain their current owner,
draft and request boundaries rather than becoming a second profile system.
The helper is `เลือกช่องทางที่ต้องการ`; the single generation action shows
`สร้างแคปชั่น · N เครดิต` for the selected channel count and is disabled for
an empty target set. Separate select-all, clear-selection and cost rows are
removed from this panel. Selected
targets retain the normal surface and use a green outline without a checkmark;
the accessible selected state remains intact.

All four manual editors, local target persistence, selected-only preview/apply/
undo, stale-result checks and publishing destinations remain independent and
unchanged. The original fixed one-credit label/accounting is superseded by the
2026-10-25 contract above. The original presentation release had no API, data
contract, schema, migration, quota or backend runtime change. Source
`4a1c0f9` is on main; installed Staging APK 12045 preserves account/storage.
The outline-only follow-up has local light/dark, semantics and Staging suite
coverage plus partial native selection checks. Earlier compact-panel full-suite
and staged-guidance Cancel/reopen checks remain historical evidence. The
then-deployed API supported that presentation without an API change. The later
pricing change requires coordinated delivery. See its
[scope and acceptance](docs/superpowers/plans/2026-10-23-caption-ai-compact-panel.md).

## Selective caption-generation boundary (2026-10-23, Staging Live)

The uploader retains four manual platform-caption editors while keeping a
separate `Set<SocialPlatform> aiCaptionPlatforms` for generation intent. That
set starts empty, accepts 1–4 supported selections before an explicit request,
and is independent of selected publishing destinations. Only the selected
targets enter the existing real-clip request's `platforms` list. Preview and
application merge just those variants into current caption drafts; selective
undo restores those previous values without replacing unselected captions.
Account/clip, selection, mode and selected-caption edit checks reject stale
results. Unselected-caption edits during generation remain available and survive
application and undo.

`PlatformPublishSettings` includes the set in value equality and local-draft
round trips, retaining it through mode changes and reopening. Optional
`aiCaptionPlatforms` draft metadata serializes supported values in stable order;
legacy drafts default to empty. Post/recovery API settings and reusable
channel/account defaults exclude the metadata. Effective caption delivery,
YouTube titles and existing TikTok consent invalidation keep their boundaries.

The selection release's deployed endpoint already accepted a subset. Its
fixed one-credit reservation rule is superseded by the 2026-10-25 per-channel
contract above; ownership/plan/cleanup boundaries remain in place. The
selection follow-up had no backend runtime, database,
migration, provider integration, credential or configuration change. Combined
checks pass 2,787 Mobile tests, 2,504 API tests, static/schema checks and 28
Staging-configured widget smoke tests. APK 12043 builds with the expected
package, Firebase project, API URL, monitoring release and selector confirmed.
Feature `dab94fb` is merged/pushed with passing Backend/Mobile CI. Its exact
source was redeployed to Staging at the user's request, retaining the existing
one-instance PostPeer publisher, Prisma-backed in-process scheduler, empty
backlog guard and 22 existing migrations/no pending. No runtime setting changed.
APK **12043** is installed with UID/data preserved. Emulator smoke verifies
default-empty targets, one-target mode retention and real local-draft target
restoration after a cold restart; the account and Pro usage remain unchanged.
iOS no-codesign CI also passes. Actual AI generation/publication remains
unverified; no AI credit, purchase or post was consumed by smoke. See the
[implementation record](docs/superpowers/plans/2026-10-23-caption-target-selection.md).

## Advanced platform-caption boundary (2026-10-23, Staging Live)

The existing uploader owns two local caption modes. Shared mode keeps the
original editor; advanced mode hides it and presents four platform editors.
The first activation copies shared text into the new fields, and later mode
switches preserve both sets of edits. Draft `PlatformPublishSettings` retain
`usePlatformCaptions` and `platformCaptions`; reusable account/channel defaults
exclude those clip-specific values. Only enabled advanced overrides for selected
destinations are serialized into publishing settings. Automatic YouTube titles
resolve against the YouTube effective caption, preserving explicit custom titles.

The server uses `platformSettings.<platform>.caption ?? post.caption` as the
effective caption through new-post validation and provider delivery. Existing
`Post.platformSettings` JSON snapshots, normalization and immutable-intent
comparison carry the optional field, including queued/recovered submissions.
YouTube permits an explicit empty/whitespace override, normalized to `''` and
preserved through nullish fallback as an empty description. Missing overrides
still use shared text; TikTok, Instagram and Facebook reject empty overrides.
YouTube's existing title and required-settings guards remain enforced.
There is no new column or migration, and clients without overrides retain the
shared-caption behavior. Facebook retains the `FACEBOOK_REELS` key and now
requests Page Reels only through `contentType: 'reel'`; real-account E2E remains
pending.

Explicit advanced AI generation adds optional `platforms` to the real-clip
caption endpoint. One provider operation produces the selected
`platformCaptions` map while retaining base result fields. Under the 2026-10-25
contract, an atomic batch reserves one credit per selected channel. The
configured primary model's existing transient retry behavior stays intact.
Every requested variant must be valid; an incomplete set uses a labeled
template fallback and releases the whole batch when supported. Templates use
editable placeholders rather than inferred clip facts. Owner/media cleanup,
paid access and quota fences remain at their existing boundaries.

Mobile previews all four results before applying them. Request identity,
account/clip ownership, mode and edited text guards prevent stale asynchronous
results replacing current input; dismissing the preview preserves original text.
Applying a set retains a local undo snapshot; restoring it also invalidates
TikTok confirmation only if that destination's effective caption changes.
Staging API `a391bc4` was deployed before installing APK 12042; the verified
Mobile source tree is unchanged by the release's API-only follow-up. That
follow-up retries only failed Serializable owner transactions on `P2034`, up to
six attempts with positive jitter and at most 1,145ms of backoff. Owner locks,
deletion fences and external-operation lifetimes remain unchanged; provider or
queue actions are not replayed. Installed-client subscription reads pass, while
actual AI generation and destination publication remain separate acceptance; see
[scope, tests and release gates](docs/superpowers/plans/2026-10-23-platform-captions.md).

## Optional Sentry error boundary (2026-10-23, candidate verified)

This candidate pins `@sentry/node` to `11.8.0` and `sentry_flutter` to `9.30.1`.
The existing CocoaPods path is retained. Reporting is enabled only by a valid
project `SENTRY_DSN`; empty configuration preserves current runtime behavior.
`SENTRY_ENVIRONMENT` is a deliberate deployment label (`development`, `staging`
or `production`), independent of Node's production optimization mode. Optional
`SENTRY_RELEASE` carries a safe source/build identifier. API and Mobile use their
own Sentry projects and configuration; no DSN or authentication token is tracked.

The Node reporter is initialized before creating the app/scheduler, with explicit
request/error boundaries and handled publisher/provider/scheduler reports. The
optional standalone worker initializes the same reporter. Capture and transport
failures are contained; final flush is bounded. Reporting observes failures and
never changes response shapes, retries, receipts, quota or publication outcomes.
No Express auto-instrumentation, tracing, breadcrumbs or log export is enabled.
The only automatic fatal integration is `onUncaughtExceptionIntegration`;
Node's default unhandled-rejection path remains intact, including named errors
and fatal exit. A separate Sentry rejection handler is not installed. Both the
event sanitizer and final Node transport rebuild allowlisted error envelopes.

Flutter startup wraps the existing application runner with a single-start
guard. Invalid/absent configuration leaves Sentry disabled; SDK setup failure
falls back before starting the app, without launching it twice. Successful
Sentry startup owns Dart/Flutter error reporting and disables duplicate Firebase
Crashlytics Dart hooks only. Existing native Crashlytics collection stays enabled
whenever Firebase monitoring is available, even when Sentry is enabled. With
Sentry disabled/unavailable, Crashlytics owns Dart `FlutterError` and
`PlatformDispatcher` hooks as before. Firebase Analytics, Auth and FCM remain
connected. Safe handled API 5xx reports contain operation
and status labels only, with no URL, body or exception message.

Both event sanitizers reconstruct an allowlisted event rather than blacklisting
known secrets. Keep bounded error types, safe source locations, deployment/build
labels and fixed operation/status labels; discard raw messages, customer
captions/media, signed URLs, user identifiers, request/provider payloads,
credentials and unknown maps. Mobile reconstructs only bounded technical
contexts: manufacturer/model, OS name/version/build and Dart/Flutter runtime.
Device IDs/names, user records and arbitrary context maps are not retained.
Mobile's final Dart HTTP transport also rebuilds
event envelopes, dropping non-event items, attachments and header baggage.
Performance/tracing, trace propagation, logs, metrics, Replay, screenshots and
view hierarchies are disabled. This does not provide a cross-service trace.

Automatic native SDK initialization, native crash/ANR handling and native scope
sync are deliberately disabled: native envelopes bypass the Dart sanitizer.
Consequently Sentry covers Dart/Flutter errors but does not collect native
crashes/ANRs. The existing native Crashlytics collector is retained without a
new native bridge. Sentry-native collection requires a separate verified native
privacy boundary and device acceptance. Neither retained Crashlytics wiring nor
iOS CocoaPods configuration alone is a new native crash/iOS acceptance result.

No public API/schema/migration changes or new cloud worker are required. The
current deployed publisher remains inside the single API instance. Full API
checks and final-3 Mobile tests/analysis/build/source checks pass. A local API
synthetic error and exact APK12041 production-reporter event reach their own
Sentry projects with matching Staging environment/releases. The guarded
12040-to-12041 update retains QA Pixel_8 UID/data; Home opens, native Crashlytics
collection reads enabled and the debugger detaches with the app still running.
The intermediate APK12040 collector regression is fixed; no native crash was
forced and no new native crash/iOS acceptance is claimed.
Both latest dashboard events lack geography after enabling IP storage
prevention and the advanced `$user.**` removal rule, in addition to application
outbound allowlists and existing default scrubbers. Live entitlement retrieval
and full publish/checkout acceptance are not verified. The user's 2026-10-23
`main/push/deploy` request authorizes main integration, GitHub push and Staging
API activation. Feature `b486ca3` and lockfile-only fix `35512aa` are pushed to
`main`. The first environment-triggered build failed `npm ci`; `35512aa` repaired
that lockfile. Its initial cloud event exposed an empty stack after all unsafe
frames were removed. The minimal API fix `12e0589` omits the stacktrace only
when no safe frames remain, keeping private frames excluded. Its full 2,422-test
API suite and static checks pass, and it was delivered in `dep-dbdcvlmi0phs739c9m20`.
Health/readiness return 200; startup reports 22 migrations/none pending and no
monitoring-init/fatal failure. Only the Sentry release key changed; auto-deploy
remains off. Prior Backend/Mobile CI and unsigned iOS compilation pass; current
CI `39893356044` also passes Backend and Flutter Mobile; the Mobile tree is unchanged.
An isolated Node process in the authenticated Render Web Shell loads only the
deployed monitoring modules and accepts the latest `12e0589` generic event in
Sentry with exact source/environment/release identity and no processing error.
This proves the deployed module,
configuration and network path; it does not load the Express app/server/worker
or force an HTTP failure in the main process. Health/readiness remain 200 and no
SSH key/trust or runtime configuration changes are made by the isolated probe.
The separate deployment's release-key update is recorded above. The iOS build uses
Sentry disabled and does not establish iOS monitoring runtime acceptance. The lock fix
preserves the runtime manifest and optional dependency boundary. Track delivery in the
[work record](docs/superpowers/plans/2026-10-22-sentry-monitoring.md). No paid plan,
GitHub connection, real publication or purchase is needed for these checks.
The initial `35512aa` event remains accepted-with-warning historical evidence;
the repeated `12e0589` event verifies the API correction. No Mobile code or APK
was rebuilt for this fix. Mobile empty/async-stack metadata handling has not
been live-validated and is not inferred from the API result.

A separately authorized Staging drill verifies an actual uncaught fatal in the
API main process after its existing graceful shutdown drains work. Temporary
`NODE_OPTIONS` instrumentation accepts one private OS signal only after exact
service/source/release/main-process/expiry checks and zero global publish
counts; it does not add a repository endpoint, inspector or new port. The main
PID drains, records an uncaught `RangeError` through the existing Sentry fatal
integration and exits 1. Render restarts the API. This is distinct from the
earlier isolated Node ingestion test and from a crash during active publishing,
which remains untested. No real post/purchase or database write is triggered.

The temporary hook is removed and the original 57-key environment set restored.
Clean deploy `dep-dbdddq3rjlhs73ct61hg` serves `a0540a3`, with the same API tree
as CI-tested `12e0589` and release `postdee-api@a0540a3589bd8760343191993140c92e607af67f`.
Final runtime checks show `NODE_OPTIONS` absent, no armed startup marker,
healthy database/queue and zero queued/publishing/platform counts. The observed
gateway 502 interval is about 33 seconds. Forced HTTP-500 middleware failures,
active-publish crashes, native/iOS acceptance and Mobile empty/async-stack live
metadata validation are not inferred from this drained-process drill.

## Calendar selected-cover reads (2026-10-21)

Calendar continues its full metadata-only `GET /posts` read without
`includeMedia` or `limit`, avoiding the list preview path's 50-post cap. Mobile
retains the existing `coverImageS3Key` and `coverFrameTimeMs` fields and loads
safe media from owned `GET /posts/:id?includeMedia=true` only for selected-day
rows with a stored image or video key. A provided safe cover URL needs no extra
read. An image key takes precedence. Legacy records without an image key may
use the owned signed video URL to extract the saved frame, including zero, or
the first frame at zero when no selection was stored. The video URL comes from
the exact owned read, not arbitrary list metadata. Calendar never creates a video
player. Dart may fetch remote video ranges; FFmpeg writes only a temporary 144 by 256 JPEG, limited
to 512 KiB, with an eight-second deadline, scoped cancellation and cleanup.

The existing native FFmpeg video package lacks TLS. A per-extraction
`CalendarCoverVideoProxy` binds only `127.0.0.1` and a random 24-byte (192-bit) path; FFmpeg
receives only that local HTTP URL. The proxy fixes its upstream to the owned
signed URI, retains Dart's HTTPS certificate validation, refuses redirects and
uses identity encoding. It accepts only GET/HEAD and a single byte range; HEAD
probes use an upstream signed GET with `Range: bytes=0-0`. Streaming with
backpressure shares an 8 MiB/24-request/three-active-request budget per proxy;
it does not write or buffer a full video. Extractor completion, its deadline or
owner/day invalidation closes the proxy and its active upstream work. No native
bridge, new dependency, server endpoint or external cleartext hop is added.

The view/session-bound preview cache deduplicates reads, allows at most three
active read/extraction operations and reuses results through rebuilds and silent
status polling. Changing the selected day/filter evicts rows no longer displayed; manual refresh
recreates the cache. Owner/session changes and disposal reject late results;
inactive/background views do not dispatch queued reads. Failures remain static
placeholders until refresh or eviction, avoiding rebuild retry loops. A legacy
gallery image or text overlay that was never uploaded cannot be reconstructed
from video metadata; the fallback is the saved video frame or its first frame.

The uploader previously uploaded the chosen image only for Instagram/Facebook.
New requests retain the chosen image through the existing cover upload and post
fields on all four supported destinations, including its digest in media
identity. Existing non-Meta upload receipts without an image key keep their
original fingerprint and request identity, avoiding another upload or duplicate
publication during recovery. This does not extend provider thumbnail support.

The compact card uses a 48 by 85.33 logical-pixel 9:16 cover and keeps time,
caption, status, channel chips and the original tap action. No new contract,
dependency, schema or feature flag is needed. The existing
single-post API is available in baseline `8c957ab`; this Mobile follow-up needs
no additional backend deployment. The user authorized main integration and
GitHub push on 2026-10-21; no manual cloud deployment or real publishing was
performed for this release. See the
[work record](docs/superpowers/plans/2026-10-21-calendar-post-covers.md).

## Owned post observation and UX boundaries (2026-10-21)

`GET /posts/:id` queries the exact authenticated owner/id pair through the memory
or Prisma post store, returns public post/outcome fields and never mutates a post,
subscription, queue or quota. `includeMedia=true` optionally signs that owner's
clip and cover independently. `404 POST_NOT_FOUND` alone means an unavailable
owned record; a generic old-server 404 remains a load failure. Legacy list reads
retain their contract.

Mobile detail keeps its last confirmed snapshot during read failures, offers a
manual status check and polls pending activity only while the route and app are
visible. Account/session changes invalidate late results. Cancellation errors
are reconciled with reads, not additional publish commands. Result and recovery
navigation uses the original post ID. Remote preview reuses the existing guarded
player and does not upload or resume playback automatically.

The subscription snapshot optionally carries `monthlyQuotaResetsAt` from the
same UTC month boundary as included quota. Mobile displays device-local time;
it is neither the billing renewal date nor purchased-credit expiry. Purchased
bank rules and checkout gates do not change. Local notification read markers
remain session-only, with a route to owned post history instead of an implied
persistent notification service. The former lazy analytics entry is retired
as of 2026-11-01.

Deploy the API before Mobile. No migration, dependencies or environment changes.
See the [work record](docs/superpowers/plans/2026-10-21-ux-review-fixes.md).

## Publishing progress activity (2026-10-20, locally verified and Staging APK installed)

Home's local card-layout follow-up reuses the existing per-post activity scope;
only the sending row presentation changes. It does not create another clock or
change fetching, lifecycle guards or publishing behavior. See the
[Home work record](docs/superpowers/plans/2026-10-20-home-publishing-feedback.md).

The pending PublishFlowScreen view owns one retained clock for its decorative
orbit and clipped light. Real PublishFlowProgress stage/fraction still controls
the labels, rail and stage summary. App lifecycle, TickerMode and reduced motion
stop/reset activity; changing to an outcome disposes the clock. This is separate
from the post-list sending-status scope. No request, queue, schema, dependency,
flag or environment change. All runtime and non-preview tests in delivery
candidate `5eeb1a7` match the full-suite inputs: 2,488 passed / three optional
skips. The final optional production-widget render fixture passes separately;
analysis and the Staging x86_64 APK12028 build pass. Guarded native update and
signed-in Home preservation pass without sending a real post; motion is verified
with controlled fixtures. Source is integrated into `main` on 2026-10-20 for
authorized GitHub delivery. It requires no server migration or API deployment.
[Work record](docs/superpowers/plans/2026-10-20-publish-progress-smooth-motion.md).

## Remembered channel settings boundary (2026-10-20, YouTube native restart verified)

Use a separate allowlisted local preference store, rather than replaying complete
draft JSON. Scope values to the API endpoint, stable owner and verified connected
channel; display-name changes cannot transfer preferences. Explicit platform
Save updates reusable defaults. A fresh form reads them on opening settings and
before review, including when optional sheets are skipped. Saved current-form
values and restored drafts take precedence; merely saving a new local draft does
not disable default loading. Guard async work
against changed auth lifecycles, channel bindings and form intent, serialize
writes and invalidate pending work when clearing a deleted owner's preferences.
Bound reads to eight seconds and let explicit saves finish after normal composer
disposal under the captured auth lifecycle.
Same-opening TikTok viewer/interaction/AI edits retain explicit music and branded
acknowledgments. Commercial/brand changes clear them because the declaration
context changes. Opening/loading fresh creator options, switching delivery mode,
or changing account/clip/content still invalidates consent. Saving captures the
final settings in the existing outer consent-intent fingerprint; that fingerprint
and submission/retry guards are unchanged.
No API/schema/dependency/entitlement changes. Full Mobile tests, analysis and
Staging APK12027 build pass on runtime source `5ac9b5b`; the APK is installed.
After login, native YouTube Save and force-stop/restart verify loading the saved
visibility/audience into a fresh composer, without carrying clip-specific
declarations. Native Cancel/reopen preserves the saved audience. Meta coverage
remains automated fixtures. Integrated into `main` with smooth progress on
2026-10-20; existing API contracts and deployment state are unchanged.
See the
[work record](docs/superpowers/plans/2026-10-18-remember-platform-defaults.md).

## Publishing activity boundary (2026-10-18, Android Staging delivered)

`PostDeePublishingMotion` owns one animation controller per post scope, shared
by the sending badge, indeterminate rail and sending-channel icons in Home,
Calendar and detail (selected variant 3). Ordinary rebuilds retain phase;
stopped sending, disabled animation, reduced motion, disabled `TickerMode` and
background lifecycle stop/reset it. Completed channels use their actual results;
the rail supplies activity feedback without a completion percentage.

Home's 30-second silent refresh uses the existing recent-post loader only while
a loaded post is `PUBLISHING`, the app is resumed, Home is active, its route is
current and its stable owner is still signed in. Owner changes invalidate late
results. Calendar keeps its existing visible `QUEUED`/`PUBLISHING` polling.
Detail received a snapshot in this release; the 2026-10-21 follow-up above adds
single-post observation. No API, schema, dependency, flag,
entitlement or migration changes. Targeted tests pass 145/145; full Flutter
passes 2,437 with two optional previews skipped, and analysis has no issues.
The local tooling blocker was resolved for delivery through opt-in CI Test Store
defines and build number 12026; private configuration and signing keys stay local.
The inspected APK was signed locally and updated on the existing adopted volume.
Home/Calendar/detail/Account smoke checks preserve the account and Pro quota.
Native active-sending/FPS and new provider publication are not inferred from
terminal-post smoke checks. See the
[implementation plan](docs/superpowers/plans/2026-10-18-publishing-motion.md).

## YouTube automatic-title boundary (2026-10-18, local implementation)

`PlatformPublishSettings.youtubeTitle` retains the raw local choice: empty means
automatic, while a nonempty value is an explicit title that caption edits do
not overwrite. `resolvedForCaption` creates the effective settings used for
validation, review and submission. It derives the first sentence of the first
nonempty line after removing `<`/`>`, capped at 100 Unicode code points. The
sheet shows a live preview, hides the custom input behind
`ปรับชื่อเฉพาะ YouTube`, and resets with `ใช้ชื่อจากแคปชัน`. Draft serialization
keeps the raw choice and reads existing explicit titles without migration.
The 2026-10-23 advanced-caption candidate resolves that automatic title from
YouTube's effective caption when advanced mode is enabled; custom titles stay
explicit across both modes.

The existing nested `platformSettings.YOUTUBE_SHORTS.title` carries the resolved
title through immutable intent, JSON persistence, queue and provider mapping.
The full shared caption remains the description; its existing character/length
guards, all required YouTube declarations, target binding and no-resend recovery
remain enforced. Create, accepted replay and read-only recovery permit an empty
caption only for YouTube-only intent with fully valid explicit nested settings.
Other destinations retain the caption requirement. No top-level API field,
schema, dependency or environment change is introduced. Local automated
verification passes; [results and delivery limits](docs/superpowers/plans/2026-10-18-unified-platform-settings.md#youtube-title-follow-up-2026-10-18-local-implementation)
include APK12025 build/install on the existing volume and basic Home launch.
Entitlement loading, exact updated API deployment and provider publication remain
unverified. Blank-caption publishing requires the updated API.

## Unified settings and optional Meta disclosure (2026-10-18, Staging delivered)

One Flutter sheet scaffold owns platform/account identity, bounded content-sized
scrolling, keyboard-safe Cancel/Save actions and validation. Platform controls
remain separate. TikTok reads creator capabilities only for Direct, increments
its generation on leaving Direct and clears options/consent before a fresh read.
Owner/account guards still fence asynchronous results and settings acceptance.

Nullable Instagram/Facebook AI-media declarations preserve missing old draft
fields; explicit false and true participate in model equality, draft/request
serialization, server immutable intent comparison and provider mapping. JSON
storage and existing queue adapters retain the optional field without a schema
change. Recovery preserves the accepted original intent and never creates or
resends work. Existing old-shape defaults are unchanged. All publishing processes
need the new parser before Mobile can submit the field. No permissions, plans,
quota, provider-destination or deployment-configuration change is introduced.
Source `866f0e3` is merged/pushed to main and Live on Staging deploy
`dep-dba2oieq1p3s73a3g6qg`, with health/readiness HTTP 200 and exact-source
Backend/Flutter CI `39089186176` and unsigned iOS CI `39089186129` passing.
Staging uses an in-process memory publishing queue with no separate worker, so
the API rollout updates its publishing process. Android **12024** is installed
after the authorized emulator storage recovery, with the original UID and
adopted volume preserved through a guarded reinstall and cold boot. A separate
16 GiB encrypted private volume was added; the existing internal data disk was
not resized. The installer now pins the package's current mounted volume and
rejects unknown storage/UID/version state instead of migrating or clearing data.
After cold boot, native Home retains the account and two drafts, and local
draft-video playback completes. The compact TikTok Inbox sheet was checked
read-only with Cancel; other new native dialogs/publication are not claimed.
The separate installer/tool follow-up has local validation; it is not covered
by the earlier source-866f0e3 CI and does not require another API deployment.
Other environments must update every publishing process before Mobile. Real
connected-account publication and iOS device delivery remain unverified; see
[scope and verification](docs/superpowers/plans/2026-10-18-unified-platform-settings.md).

## Administrator and trial-access boundary (2026-10-18, Staging enabled)

The existing Express service serves semantic HTML/CSS/ES-module admin assets at
`/admin`, following its public HTML delivery convention. This deliberate choice
avoids another frontend framework/build pipeline or hosting service. A separate
loopback-only memory-fixture preview is available for UI QA and never uses live
credentials. Production configuration cannot enable preview authentication.

Admin authentication uses Firebase Admin with revoked-token checks, explicit
Owner/Viewer UID allowlists, recent authentication for writes, fixed-origin JSON
requests, rate limits, CSP, no-store and memory-only browser tokens. Ordinary
Firebase users have no admin access. The console does not expose provider tokens,
raw provider failures or video storage URLs and cannot publish/retry/delete posts.

Staging source/migrations are deployed and both feature flags are enabled with
the Firebase Admin credential installed. The dedicated verifier uses
`roles/firebaseauth.viewer`; this credential is not suitable for enabling Firebase
user deletion or FCM. The existing deletion-off/mock-push settings are preserved.
The temporary project key-creation and later key-upload exceptions were each
reverted to inherited enforcement and the owner's temporary Organization Policy
Administrator role was removed after each operation. A locally generated key's
public certificate was uploaded; the unavailable original key was deleted.
The CSP permits Firebase's Google popup helper at `https://apis.google.com`,
without wildcard, unsafe-inline or unsafe-eval script execution. Manual Chrome
owner sign-in and all seven live read-only data views pass, including search,
post filters and trial-form validation/review/cancel. Real trial writes, nonempty
CSV export and live ordinary-user denial remain separate acceptance checks.

The UX follow-up only changes presentation: Thai stored-result labels,
neutral member inspection before explicit trial actions, and view-specific empty
states. It preserves routes, enum filters, auth/CSP, trial commands, paid-access
separation and database schema. Draft delivery is not labelled publication, and
missing outcome data remains unconfirmed. Source `50fba5e` is Live in
`dep-dba5im61egvs739eoteg`, with API/Flutter CI `39100690775` successful.
HTTP/readiness, exact JS/CSS hashes and the existing owner's overview/post reads
pass. Fresh owner sign-in into the new UI remains a separate check; no trial or
paid-access write was made during deployment.

`AdminTrialAccess` stores one current expiring trial per existing User;
`AdminTrialAudit` stores append-only command intents and before/after snapshots.
Both cascade on target account deletion. Owner UIDs are deployment configuration,
not self-service database roles. A grant uses target lifetime admission plus the
existing active-owner row lock inside a Serializable transaction, optimistic
versioning and UUID/hash replay checks. Trial and audit commit or roll back together;
deleted-owner markers are never revived. Local validation failures do not retain
ambiguous external-write blockers because this path makes no external mutations.

The subscription factory decorates paid stores with the higher valid trial plan
for both API and publishing workers. RevenueCat continues to own paid entitlements;
trial expiry/revocation never edits the receipt, purchased plan or usage. This local
ledger avoids promotional-entitlement/paid-overlap ambiguity and requires no new
RevenueCat grant credentials. Trial access flags must be consistent on API/workers.
Billing DTOs distinguish effective `plan` from `purchasedPlan`. Mobile store
confirmation uses paid access only, including Starter purchases/restores beneath
a Pro trial. The API requires an explicit compatible purchase-confirmation
protocol during trial upgrades and preserves legacy paid resync semantics;
ordinary AI recovery reloads effective capabilities.
Closing the console flag does not revoke trials; turning off the trial flag does.

Queries return bounded projections and stable pagination. The usage-accuracy
update uses short read-only RepeatableRead transactions for related projections.
Set-based report aggregates replace per-member queries; summary/total cover the
whole filtered cohort while rows/CSV remain paged. The new console starts with all
accounts explicitly; omitted API scope retains legacy latest-trial behavior.
Latest-trial scope intersects UTC date filters. Quota units,
recorded delivery outcomes and reserved AI usage are distinct; delivery outcomes
are current stored states, not transition-event statistics. No online-user signal
or provider-cost reconciliation is introduced. Manual and 60-second visible-page
refresh are single-flight reads, paused during editing/member/trial/CSV workflows;
errors preserve confirmed values and timestamps. Each request sees a new snapshot,
so pagination across requests is not a frozen export. No quota, trial or publishing
write behavior changes. This API/asset-only update needs no migration or Mobile
installation. Source `fc457b2` is merged/pushed to main and Live on Staging
`dep-dba64iqjnfac73egt8i0`; exact-source API/Flutter CI, health/readiness,
source-matching assets, fresh owner login and all-account report reads pass.
The existing memory scheduler restarts with the API; its empty-backlog guard
remains enforced. No separate worker code, schema, flag or dependency changed.
The local concurrency/load evidence and remaining acceptance limits are tracked
in the [usage accuracy plan](docs/superpowers/plans/2026-10-18-admin-usage-accuracy.md).
Reports do not claim that all activity was trial-caused or that a current paid
plan is a conversion. Unit cost estimates are optional operator input, not provider invoices. Operational setup and
limits are in [the admin guide](docs/ADMIN_CONSOLE.md).
Fresh migration-only databases also receive the Shopee/Lazada Platform enum values
already declared in the baseline schema, via an idempotent reconciliation migration.

## Channel publishing preflight boundary (2026-10-15, Staging delivered)

Mobile checks caption rules before a new upload, loads channel-readiness when
opening channels and rechecks before upload and before post submission. Local
owner/generation/connection/revision checks prevent an in-flight response from
being applied to a replaced account. Explicit reconnect or missing publishing
permission blocks submission; successful unknown metadata is labeled unverified.
Only an old API's 404 enables the compatibility fallback; provider failures block
new submissions. Readiness is an observed snapshot, not a future permission grant.

The new authenticated backend GET uses the existing stored owner profile and
read-only integration listing. It bounds time, pagination and payload size and
rejects redirects; only verified boolean capability/reconnect fields are retained.
It checks current owner/profile/target binding before returning safe DTOs. GET
errors are captured inside the owner lifetime so they release normally, preserving
the stronger retention used for ambiguous external writes. It creates no profile,
post, upload, queue item, account repair or external permission grant.

Caption rules run again at the API boundary and before the provider publisher;
accepted idempotent recovery remains before new-request validation. Media checks
remain client-side: a bounded, session-owned FFprobe reads the final upload file,
including a watermark/TikTok render, without depending on global completion events.
Metadata is retained optionally in the fingerprint-bound upload receipt. Old
unproven receipts are preserved and blocked rather than discarded/re-uploaded;
unknown post requests retain their original request ID. A separate owner-bound,
read-only POST can recover an already accepted original intent before new guards,
using legacy settings compatibility and the normal redacted post DTO. It never
creates, reserves quota or enqueues/repairs a queue item; a recovered FAILED post
stays FAILED. Ordinary connection lists and readiness now share opaque revisions
for all platforms. No schema/dependency/env change is introduced. Tested source
`2e86634` is merged/pushed to main and Live on Staging
`dep-db8focbrjlhs73bs5s90`; the API-first rollout then installed Android **12023**
without clearing login or the two local drafts. Exact-source Backend/Flutter and
unsigned iOS CI pass. Runtime activation keeps the empty-backlog guard enforced;
authenticated account/readiness reads and Home refresh pass. Existing connected
TikTok/YouTube capabilities remain explicitly unverified; Instagram/Facebook
are disconnected. Connected-account publication and iOS device checks remain
separate from this release. Earlier TikTok sections record their own deliveries. Details:
[implementation record](docs/superpowers/plans/2026-10-15-platform-publish-preflight.md).

## TikTok Direct Post boundary (2026-10-15, Staging delivered)

The authenticated publishing-options route resolves the owner's stored TikTok
integration and proxies PostPeer creator-info with a timeout and bounded,
strictly validated response. It creates no profile, post, upload or queue item.
An opaque SHA-256 revision binds owner and immutable target account identity;
local connection ID alone is insufficient because an upsert can retain it while
replacing the provider account. Options and connection-list responses are private
and non-cacheable.

Mobile loads current options for the TikTok sheet, requires a manual privacy
choice and consent, and rechecks before preparation/submission. Restoring a draft
or changing the owner, connection or publishing content invalidates consent and
capability freshness. New Direct settings are persisted in the existing JSON
snapshot and every field participates in immutable intent comparison. The API
validates the revision/current capabilities before committing new work; the worker
revalidates before the one provider CREATE, so delayed jobs cannot silently use
changed privacy, interactions or accounts. Duration is derived from Mobile media
metadata and checked against min(creator limit, 600s); the platform still validates
the uploaded media itself.

The worker maps only documented provider options; consent/revision fields are
internal. A final selected Direct result needs a real video reference or Direct
receipt, never an Inbox/messages URL. Missing proof is reconciled through bounded
GET on the original provider ID; ambiguous outcomes do not cause another POST.
`LIVE` describes publication to the selected audience, with privacy retained in
the snapshot. Existing Inbox, legacy private TikTok, other destinations, quota,
owner deletion boundaries, native media preparation and idempotency remain intact.

Source `5681602` is Live on Staging deploy `dep-db8ep7brjlhs73e46qc0`, followed by
the data-preserving Android 12022 update. Health/readiness, the enforced empty
backlog startup guard and the logged-in account-bound options UI pass. The memory
queue/PostPeer configuration and all 18 applied migrations are retained, with no
new migration, environment change, prior-post repair or Production change. This
read-only UI check does not prove provider audit/public approval or actual Direct
publication. API must precede Mobile rollout in other environments. iOS CI
`38757735448` passes the unsigned build and artifact checks; iOS device rollout
and real publication remain unverified. See
[the feature record](docs/superpowers/plans/2026-10-15-tiktok-direct-post.md).

## TikTok Inbox CREATE/GET boundary (2026-10-15, Staging delivered)

CREATE may provide a published parent and successful platform summary without
the selected status/Inbox ID documented in canonical GET. The injected documented
shape exposes a mapper gap; absence of the real historical CREATE payload means
that the later incident's exact response shape is not proven. The narrow
follow-up treats a published requested INBOX_DRAFT summary with selected success
but missing selected status/ID as needing bounded
read-only confirmation using the genuine CREATE provider ID, never as DRAFT proof
or permission to resend. Canonical selected-platform receipt validation and ID
binding remain mandatory. Failure/pending, target, owner and duplicate-post guards
remain; no phone-gate UX, native preparation, schema, flags or quota change is
made. Regression-first tests reproduce 21 failures; all 102 publisher and 1,981
API tests, typecheck/build, Prisma checks and two compiled smokes pass. Independent
review finds no blocker. Source `e191ed7` is on main and Live on Staging deploy
`dep-db8dr449v7es738gr9vg`, after exact-head CI `38747979249` passes both jobs.
Health/readiness pass twice, with 18 migrations/no pending and the empty-backlog
guard verified. The separate guarded two-row repair/readback preserves all five
unresolved markers; APK12021 Calendar/detail confirm `ส่งเป็นร่างแล้ว`. No provider
resend or new APK is included. User-side Inbox/public posting is unverified.
The earlier completed repair stays separate. Receipt:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-create-confirmation.md`.

## TikTok Inbox receipt boundary (2026-10-15, Staging delivered)

PostPeer's completed Inbox jobs can report `published` while TikTok returns an
Inbox publish receipt. The publisher must interpret that selected-platform
receipt against immutable requested INBOX_DRAFT intent, retain the genuine
PostPeer post ID, and produce DRAFT delivery semantics. It must not infer a
public video from a messages URL or promote an Inbox receipt to Direct Post.
Failure/pending precedence, exact account targets and duplicate-post boundaries
remain intact. No queue, database, mode, package or native-media change is
required. Already FAILED receipts need a separate guarded reconciliation rather
than another publish call. All 1,947 API tests, typecheck/build, Prisma checks
and compiled worker smoke pass. Source `7a55fe8` is merged/pushed to main, with
exact-head CI `38741265826` passing Backend API (119 files / 1,947 tests) and
Mobile (2,252 tests/analysis). Staging deploy `dep-db8d6gss728c7391ajp0` is Live
at that source with health/readiness HTTP200, 18 migrations/no pending and the
empty-backlog guard retained. The separately verified one-time historical repair
updates only its parent/selected TikTok receipt to PUBLISHED/DRAFT. Exact owner,
intent, provider and version checks, row locks, Serializable isolation and
independent readback preserve quota and all five unresolved operation markers;
they are neither drained nor expired. Calendar/detail confirm `ส่งเป็นร่างแล้ว`
without error. No provider resend, environment/configuration, Production or
installed APK12021 change is included. User-side TikTok Inbox/public posting
remains unverified. Evidence:
`docs/superpowers/plans/2026-10-15-tiktok-inbox-delivery-status.md`.

## TikTok native session completion boundary (2026-10-15)

Firebase's background FlutterEngine registers another FFmpeg plugin instance.
The pinned plugin stores session-completion callbacks globally, so a UI job's
event may target a background instance with no Dart subscriber. TikTok's native
adapters now pre-create each session, expose its ID-scoped cancellation, and
await the per-session MethodChannel execute result. Android's executor and
iOS's dispatch queue perform native work off the UI thread. No global callback
replacement, artificial delay, or Firebase lifecycle change is needed.
Encoding and validation share expected even dimensions within TikTok's 360–4096
range. Only upload copies resize proportionally; impossible aspect ratios fail
before encoding. The local v2 preparation receipt retains the explicit recovery
boundary for old uploads. The bounded futures, H.264/AAC CFR30, actual decoded
frames, draft ownership, immutable IDs, and Calendar remain intact. Analysis and
all 2,252 Mobile tests pass. The final helper passes six native two-engine cases,
cold startup and scoped cancellation; the exact APK's configuration/startup and
the user-emulator update to 12021 are verified. The retained draft reaches review
with TikTok selected. These native checks do not verify public publication. The
earlier account check showed Free 0/3 and an unverified phone; existing free-plan rules
require phone verification. The native source is included in the main/Staging
delivery above; its installed APK12021 and native verification stay unchanged.
The native fix itself requires no API migration or configuration change. Evidence:
`docs/superpowers/plans/2026-10-15-tiktok-native-session-completion.md`.

## Calendar activity and TikTok media boundary (2026-10-15, Staging delivered)

`CalendarPostResult` extends the existing general post summary with nullable
schedules and optional owner metadata. Calendar fetches unfiltered owner-scoped
`GET /posts`; its compatibility adapter retains the strict scheduled DTO for
legacy callers. Immediate/partial results open the existing detail screen,
while only actual queued schedules expose mutations. Existing owner, lifecycle,
refresh, local-time conversion, and motion boundaries remain in force.

The uploader prepares TikTok-selected media after the watermark decision and
before upload. A scoped FFmpeg session produces H.264/AAC constant 30 FPS, and a
separate stream probe validates codec, rates, dimensions, duration, and audio.
The output probe also decodes a bounded two-second prefix and checks its actual
frame count; declared stream metadata alone cannot prove usable video. Android
keeps H.264 SPS/PPS through `extract_extradata` without the global-header setup
that flushes the encoder after EOS. iOS uses `h264_videotoolbox` without these
Android-specific flags.
Failed, cancelled, or invalid output stops before remote upload. Native sessions
are bounded and cancel individually; temporary outputs do not replace source
media. The logical source fingerprint and request ID remain stable. Local upload
receipts additionally record the preparation policy; an incompatible legacy
receipt is retained behind the existing explicit-new-attempt confirmation.

Provider failure handling exposes one fixed TikTok frame-rate message through
the existing error string, with no raw provider body or identifiers in public
output/logs. Schema, subscriptions, destination modes, and deployment flags are
unchanged. Source `0f2941b` is merged/pushed to main. After Backend/Mobile CI
`38725833299` passes, Staging deploy `dep-db8bdj2vcj2c738t2ke0` is Live. The
single-instance postpeer/memory runtime retains its empty-backlog startup guard;
18 migrations have none pending and health/readiness return HTTP200. No
Production deployment or real social retry is part of this delivery.
See `docs/superpowers/plans/2026-10-14-tiktok-media-and-calendar-activity.md`
for exact verification, native limitations, and delivery state.

## Main integration boundary (2026-10-13, completed)

The canonical main pointer is fast-forwarded from `c4e52201` to verified feature
head `be7732f6a14f9f91e6eda4a39179b30c385427ab`, then pushed normally after
exact-head CI `38386971185` passed. The committed tree is identical to the
tested feature head; its difference from Staging Live `7b0c51d` is seven docs
only. No runtime/schema/config/dependency patch, new APK/migration run or
Production deployment. Local generated/QA files remain unchanged. Staging stays
Live/auto-deploy disabled; Production API/database stay user-suspended with no
new deploy observed. Historical Oct12 “no main merge” receipts are retained.
Plan: `docs/superpowers/plans/2026-10-13-main-motion-audit-integration.md`.

## Mobile motion audit boundary (2026-10-12, Staging delivered)

Shared press/skeleton lifecycle guards settle interrupted feedback, respecting
reduced motion and parent tickers. Home keeps only the current hero controls and
releases its thumbnail decoder in background; Calendar and composer selections,
entrances/results settle without stale replay. BioMotionSurface distinguishes
initial/explicit entrance enable from guard/dependency refresh and preserves
requested ambient motion. Static chooser thumbnails and all 100 templates remain.
Keep native hit targets, semantics, data/owner guards and all business contracts.
Whole-preview per-frame rebuild cost is unproven and is not refactored here.
Final source passes 2,058 Flutter tests and analysis (No issues, 8.6 s); exact
Staging x64 4016/8016 build/install and safe native navigation/preview lifecycle
checks pass with account/shop data retained. Debug emulator Flutter.Frame samples
are diagnostic, with no controlled before/after comparison; physical-device
60/120 FPS and populated-content profiling remain unverified. No API/schema/config/
dependency/backend change or new migration. Combined source
`7b0c51d71090e5c080182daa8630d5b90e6d3d49` is pushed to
`origin/codex/audit-system-fixes`; CI `38249605630` passed both jobs/2,058 Mobile
tests/analysis14.2 s. CI APK build/upload was skipped; installed8016 is unchanged.
Render `dep-db6d96vavr4c73b21o2g` is Live at 19:39:44 GMT+7; 16 existing
migrations/no pending and health/readiness HTTP200. Disabled publishing/memory
queue remain; post-Live Home→Shop→Account→Home retains data. No main merge or
second source deployment for the docs-only receipt; retain initial8015 proof.
Plan: `docs/superpowers/plans/2026-10-12-mobile-motion-smoothness-audit.md`.

## Bottom navigation finite motion boundary (2026-10-12, Staging delivered)

The shell-owned follow-up retains the 260 ms running dot and native dock
controls. Four ordinary icons gain a 36 dp mint halo at .12 alpha without shadow,
finite 220 ms selection scale 1.08/two-pixel lift/color feedback and icon-only
native press scale .9→1 over 80/180 ms. The 84 dp controls/semantics remain stable;
the center green action keeps its blank visible label, no dot and existing pulse.
Lifecycle/parent-ticker/reduced-motion guards settle controllers without replay;
mounted cancellation guards protect disposal. No new request, persistence or
business callback; existing shell/route/owner state remains. No API/schema/
config/dependency/migration change. Initial dock-only source passed 1,979 Flutter
tests and analysis, including 13 new cases; exact APK4015/8015 was installed then.
Native four-tab feedback/composer return preserved data; motion/accessibility/
disposal paths use fixtures. Combined source `7b0c51d` passes CI `38249605630` and
is Live through `dep-db6d96vavr4c73b21o2g`; current installed8016 and 2,058-test
audit proof remain separate from initial8015. No main merge. Plan:
`docs/superpowers/plans/2026-10-12-bottom-nav-ui-motion.md`.

## Account finite UI motion boundary (2026-10-12, Staging delivered)

An Account-owned helper adds lifecycle/active/parent-ticker motion scope, passive
press feedback and finite 220 ms/six-pixel entrances. Keep the stable existing
ListView/children mounted once; provider rebuilds must not replay the entrance.
Navigator overlays listen to the origin notifier with coalesced post-frame
updates and safe listener disposal. Reduced motion keeps native controls working
while finite feedback settles. Preserve existing ProfileScreen ownership and
generation guards and its tab/paywall-return/current-route resume subscription
refresh; the new presentation observer adds no fetch. Existing email/phone,
billing, settings, delete/sign-out and package contracts remain. No API/schema/
config/dependency/migration change. Shared press mounted/dispose
guards prevent held-control cancellation from updating unmounted state. Final
source passes 1,966 Flutter tests and analysis, including 29 new Account cases;
exact Staging x64 APK 4014/8014 is built/installed with the retained account.
Native edit/connections/paywall browse, setting-sheet close, help and tab-return
checks retain account/settings/scroll without mutations. Motion/accessibility/
owner and positive business paths use controlled fixtures; no native verification,
purchase, delete or sign-out action is claimed. Combined source
`904a3f89c3601a1fac28eedfaf8781434b19bd49` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38205149761` passed both jobs
with 1,966 Mobile tests. Render `dep-db66eh8473hc73dabfcg` is Live at 11:53:11
GMT+7; 16 existing migrations/no pending and health/readiness HTTP 200. Publishing
stays disabled and queue memory; no schema/config/dependency change or main merge.
Installed 8014 and post-Live account/shop values are retained. Identity comes
from CI/Render checkout, not health responses. Plan:
`docs/superpowers/plans/2026-10-12-account-ui-motion.md`.

## Shop-link finite UI motion boundary (2026-10-12, Staging delivered)

The approved mobile follow-up adds finite press/section/category/drag feedback
inside the current manager and appearance controls. A current-only 220 ms
fade/six-pixel entrance must avoid duplicate outgoing forms, controller ownership
or actions. Reduced motion, lifecycle, `TickerMode`, hidden tabs and drag guards
stop effects. Preserve the existing owner-scoped serialized autosave and image
protection queue; view/motion changes introduce no persistence or API triggers.
Explicit publishing and confirmed-URL actions remain. Public preview effects,
100-template catalog, backend/schema/configuration/dependencies and migration
requirements are unchanged. Drag overlays listen to their origin ticker via a
coalesced post-frame update; listener swap/disposal and current-only controls are
covered by 22 new motion cases. The earlier Shop-only source passed 1,937 Flutter tests and
analysis. At that Shop release, exact Staging x64 APK 4013/8013 was installed with retained account/shop
data; native read/browse/cancel/navigation checks pass. Mutation/Save/Apply/
publication paths use controlled fixtures. Combined source `904a3f8` passed CI
`38205149761` and is Live via `dep-db66eh8473hc73dabfcg`; installed 8014 is retained.
Post-Live Shop has the two original links/confirmed URL with no mutation.
The Shop-only local receipt remains distinct from combined external checks. See
`docs/superpowers/plans/2026-10-12-shop-link-ui-motion.md`.

## Guided create-post presentation boundary (2026-10-12, Staging delivered)

The approved guided revision stays inside the existing four-step composer and
its state/controller owner. Compact AI controls retain explicit generation,
style/profile learning, review and fallback rules. Destination names come from
the existing confirmed connection identities; clip facts come only from known
local metadata. Connection loading adds owner/request generation guards so a
stale response or its `finally` cannot overwrite/finalize a newer lookup. Review
identities are withheld while loading, after errors or for an owner mismatch.
The motion lifecycle observer does not initiate a fetch on resume. The sticky
confirmation summary projects existing step/selected-channel state without
creating a post or changing readiness checks. Date/time remains in the shared
review and schedule panel.
Home press feedback and keyed current-only step entrance must preserve native
gestures, semantics and hit targets, unmount outgoing controls immediately, and
stop for reduced motion, disabled `TickerMode` and background state. Drafts,
cover handling, account isolation, scheduling and retry/result paths retain
their existing ownership. No backend/API/schema/dependency/environment change
or migration is required. The progress-only connector follow-up adds three thin
decorative lines and pending-circle outlines without hit/semantic actions.
The latest feedback adds field focus/inline required-caption error,
an accessible wait state tied to the actual AI operation/full returned caption
and a 2.2-second saved check only for a verified explicit local Save. Snapshot,
owner/generation and foreground guards invalidate stale saved feedback; manual
edits/late AI/fallback rules remain. No autosave/provider request is introduced.
The final rapid-save guard exits on busy/AI state before clearing feedback
generation, so a rejected duplicate cannot invalidate the first save's check.
Final feedback has 10 new tests; guard/save tests pass 86/86, the full Flutter
suite passes 1,915/1,915 and analysis passes. At that composer release, APK
4012/8012 was installed with the retained account; native blank-caption inline error/focus/keyboard is verified,
then reset to a clean empty caption step without writing data. Prior
187/187, 1,914/1,914 and native 8011 validation are pre-guard receipts; wait/save
outcomes use fixtures. Three test helpers wait explicitly for pending AI while
preserving assertions.
The preceding connector source passed all 1,905 Flutter tests and analysis;
Staging APK 4010/8010 was installed with the same signer and retained session.
Native clip/caption checks showed connectors/outlines and changes without invented
completion. Prior 8009 four-step/blocked-confirmation checks remain a separate
receipt; positive identity/metadata/schedule/AI and motion/narrow/large-text cases
use widget fixtures. The earlier user-selected form was not saved/discarded by
the agent; installation followed the user's return to Calendar.
Authorized source `430f82ad1c493b5a8bcf1f51b007e2a7604dae1e` is pushed to
`origin/codex/audit-system-fixes`; exact-source CI `38200231563` passed Backend
and Mobile. Local 8012 was unchanged in that delivery; no remote APK build was requested. Render
specific-commit deploy `dep-db65d08473hc73d6fp50` is Live at 10:41:35 GMT+7
on the existing Staging service. Its 16 existing migrations have none pending;
health/readiness return HTTP 200 with database/queue ready. Social publishing
stays disabled and the memory queue is unchanged; no main merge is performed.
Render SOURCE/checkout and CI checkout establish identity, not health responses.
The earlier Calendar/Home deliveries are separate receipts. See
`docs/superpowers/plans/2026-10-12-create-post-guided-ux.md`.

## Calendar compact boundary (2026-10-12, Staging delivered)

The implemented compact-list view projects existing scheduled-post results into
week/month periods, selected-day counts and all/four-platform filters. Week is
initial; if today has no post, the existing first on/after-today selection in the
current month is retained. Display
grouping uses local time; terminal results retain actual `publishedAt` with the
existing scheduled-time fallback. Calendar passes a date-only selection through
shell into the existing composer; it does not override a restored draft's
schedule or submit a post. Date/time, entitlement and publishing checks stay in
the existing scheduling flow. Refresh preserves loaded data and selection,
surfaces retryable failures and rejects stale owner/mutation results. Existing
visible/foreground-only 30-second queued/publishing polling, queue actions and
read-only terminal details remain. This revision adds no API, schema, provider,
dependency or configuration. The composer passes its clock into the schedule
panel and normalizes it to local time, keeping policy and relative labels
consistent; the default remains `DateTime.now`. Authorized SHA `3368f4d` is
pushed and exact-source CI `38187776818` passes 1,883 Flutter tests, analysis and
Backend checks. APK 4007/8007 installs with the same package/signature and
retained data/session; post-deploy native verification is a Home cold launch. Full native
Calendar/date-handoff/Free-guard/refresh checks belong to the preceding 8006
revision. Positive queue/partial/mutations remain fixture-based for this empty
account. Exact-source Render deploy `dep-db62jdvlot8c738l37q0` is Live at
07:30:34 GMT+7 on 2026-10-12. Its 16 existing migrations have none pending;
`/health` and `/ready` return HTTP 200. No migration is added, and the existing
memory queue plus disabled social-publishing/publisher mode remain. Evidence:
`docs/superpowers/plans/2026-10-11-calendar-ux.md`.

### Calendar motion boundary (2026-10-12, Staging delivered)

Calendar reuses `PostDeePressFeedback` and `PostDeeSkeleton` from Home.
Presses scale briefly to .97 and restore without changing gesture ownership,
semantics or hit targets. Selection surfaces transition over 160 ms and the
week/month grid uses a 220 ms `AnimatedSize`. A keyed current-only subtree
enters over 180 ms with opacity and an eight-pixel translation; its identity
includes owner generation, day, platform filter and initial-load state.
Outgoing content is unmounted rather than retained by an `AnimatedSwitcher`,
so stale owner/day post controls cannot remain actionable during a transition.
Initial-load skeletons replace the loading notice while preserving its accessible
loading label; silent refresh retains confirmed content and selection.
Calendar gates tickers by active/foreground state and sets selection/entrance
durations to zero for reduced motion or a disabled `TickerMode`. Disabled
resizing uses a static grid instead of a zero-duration `AnimatedSize`, avoiding
a Flutter 3.44 layout assertion when the grid changes height. Existing request/mutation
guards, polling, date handoff and scheduling/package rules are unchanged. No
API, schema, migration, environment setting or dependency is added. Authorized
source `df8df1d` is pushed; exact-source CI `38189859822` passes 1,891 Flutter
tests, analysis and Backend checks. Render deploy `dep-db6327ajnfac73c7vr90`
is Live at 08:02:20 GMT+7; 16 existing migrations have none pending and
health/readiness return HTTP 200. At that Calendar release, local Staging APK
4008/8008 was installed with its account; the later guided revision updates the
local APK. Social publishing/publisher stay disabled and the existing memory
queue remains. Post-Live native refresh preserved the selected date/filter and
account state without saving or publishing. This receipt is separate from the preceding release;
see `docs/superpowers/plans/2026-10-11-calendar-ux.md`.

## Home next-action boundary (2026-10-11, Staging delivered)

Home uses the existing shell navigation and full-screen composer. A continuation
action opens the latest explicitly saved publish draft only for its current
stable UID; creating a post remains available without a social connection.
The draft store remains device-local. The compact plan row retains the existing
subscription refresh/generation protection and never assumes Free after a failed
read. Existing authenticated loaders supply the four-supported-platform
connection summary, earliest future `QUEUED` scheduled post and store-link
publication state. Unknown/error states expose retry without inventing empty
data, ready-to-publish credentials or a published public page. Recent-three
previews keep owner-only signed media and the shared partial/unknown delivery
interpretation. Section refreshes discard stale owner/session responses,
avoid new hidden activity loads and keep failures isolated so one unavailable
section does not block creating a post.

This revision changes mobile presentation/composition, not API contracts,
entitlements, schema, provider activation, dependency locks or environment
configuration. The white/mint/green concept is a design reference with sample
data, not a live-account receipt. The base revision's local full Flutter/API suites, analysis,
API build and Prisma checks pass. The exact-source Staging x86_64 APK (build
4003, installed version code 8003) preserves the account and three existing
drafts. Native Home, blank composer, saved-draft resume, Connections, empty
Calendar and existing shop editor navigation pass without saving or publishing.
Future-queue/partial-outcome behavior is tested with fixtures; active paid
purchase/publishing is outside this read-only check. These are pre-delivery
local receipts. The pushed feature source `ce89a0e464517f87f5902dd8ab32c764f2e67a72`
passes exact-source CI `38125004499` and is Live through Render deploy
`dep-db5kk4h42hec739a7gg0`. The 16 existing migrations have none pending;
`PUBLISH_QUEUE=memory` and disabled social publisher/startup mode stay unchanged.
Post-Live health/readiness are 200 with database/queue ready. Version 8005
refreshes successfully with the same session/Free 0/3/connections 0/4;
CI skips APK build/upload and the local Staging debug/Test Store APK remains
installed. No new migration is required; main and Production are untouched. See
`docs/superpowers/plans/2026-10-11-home-ux.md`.

The approved motion follow-up uses the “พร้อมภาพปก” preview variant. The saved
draft hero uses its real full-width cover, then a local video first-frame
fallback: initialize `VideoPlayerController.file`, mute, pause and seek zero;
never call play. A five-second deadline and decoder errors leave the static
placeholder. Owner/draft/file identity and active/foreground state guard late
frames; inactive/background/replacement/dispose releases the controller. This
does not use FFmpeg, write a file, upload media or fetch a network preview.
The selected preview uses a fixed 120 logical-pixel height and `BoxFit.cover`;
cropping is intentional to keep the draft hero compact rather than preserving
the entire video's aspect ratio. Metadata wraps and actions stack when needed
for narrow layouts or large text. The header notification button exposes an
enabled semantic tap action alongside its existing gesture handler.
The next required form step comes from existing draft fields; manifest version
3 has no saved current wizard-step field. Shared press feedback preserves the
child's actions/semantics/hit area and disables scaling for reduced motion;
skeletons honor reduced motion, `TickerMode` and active state. Home
pull-to-refresh awaits and coalesces subscription, recent posts, local drafts,
connections, upcoming posts and the profile-link read, preserving current
content and known empty results while refreshing.
Success/error announcements stay tied to the resulting section states and
current owner; late responses cannot claim success for a newer session. This
follow-up adds no contract, schema, provider, dependency or configuration change.
The final follow-up Flutter suite passes all 1,863 tests in 2m54s; version 8003
evidence above belongs to the base revision. Intermediate version 8004 covers real empty Home/pull/
press/navigation. Frozen-source version 8005 is built and installed, with clean
analysis and native notification-button/pull/create-and-close checks passing
without saving or losing the current session.
The current follow-up emulator has no draft;
positive draft/cover cases use fixtures under the existing read-only QA scope.

## Audit fix boundary (2026-10-09)

Based on verified main `c4e5220`, the audit patch keeps provider activation and
package limits unchanged. A streamed source-media fingerprint plus an atomic
local upload receipt makes draft replay media-aware; accepted legacy posts with
no fingerprint require exact storage-key matching. Auth restore runs after the
UI starts and is bounded, with session-generation checks discarding late reads.
Notification registration is scoped/rebound on account changes, old token
unregistration is caller-scoped, and push owner/post ids survive cold-start taps.
Profile draft preferences are UID-scoped; legacy migration requires a matching
nonempty email instead of accepting another account's email-less session.

The store service retains an in-flight SDK purchase/restore after the UI wait
deadline. Rechecking shares that future and backend receipt confirmation;
account changes invalidate its ownership. Product-price loading has a cancelable
screen deadline and ignores stale responses. Failed caption-provider requests
release the exact usage row, preserving concurrent requests' charges.
Shop previews pause while hidden; local autosave is serialized and owner-scoped,
and protects new image references before local persistence. Two additive schema
migrations require API-first rollout. Staging API `9f0b729` is Live with all 16
migrations applied and none pending; actual provider/browser return, cold
callback and direct live route checks remain separate gates. Detailed constraints
and verification:
`docs/superpowers/plans/2026-10-09-system-audit-fixes.md`.

## Pending-work integration boundary (2026-10-08)

The main UI cleanup is delivered at `b1f793c`. Source integration
`36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` is pushed/on main; exact-source CI
`37754460435` passed Backend API and Flutter Mobile. This integration keeps
the current dock/running dot and full-screen composer while adding owner-only
Home previews and backend lifecycle hardening. No schema, dependency lock,
provider activation or Render topology changes are part of this integration.
Evidence/delivery: `docs/superpowers/plans/2026-10-08-integrate-pending-main-work.md`.

The same API/runtime is Live on Staging at source
`9baa18c3483b2abd9b6f0ac619e74c00e15cbec6`, deploy `dep-db3m2g59fdbs73ecbib0`
on 2026-10-08. Runtime health/readiness, authenticated empty-owner contracts and
separate R2 delivery/range/cleanup pass without changing the existing topology
or configuration. The owner has zero posts; nonempty Home/two-owner isolation
and provider/crash/scale gates remain unverified. Full evidence is in the plan.

- Home requests the latest three posts with `includeMedia=true`. Media signing
  is opt-in, capped at 50 rows, owner-key checked and bounded per object. Prefer
  the cover and fall back to the clip only when no safe cover URL is available.
  Mobile uses a muted paused frame with an eight-second initialization deadline
  only on active Home, disposes it when hidden and retains the play placeholder
  if older APIs/media fail. No storage objects become publicly readable.
- Account-aware authentication retains the local owner mutation/deletion barrier
  and active-owner checks. Mutating `GET`/`HEAD` social/billing reads normalize
  case/trailing slashes, and upload-status reads enter the same barrier because
  they can reconcile state. The guard drains through response completion even
  if deletion starts during a read. Main already prepares relational Users in
  individual routes after their own validation/quota gates; preserve that
  behavior without duplicate generic preparation. Managed uploads use their
  existing separate owner transaction.
- `/ready` combines two-second single-flight read-only DB/queue checks and
  reports unavailable during shutdown or unresolved interrupted publication.
  `/health` remains process liveness; publishing readiness remains config-only.
  Readiness is not proof of a live provider, storage or independent worker.
- Shutdown marks readiness unavailable, stops scheduler claims and HTTP intake,
  drains active publishing/requests, then closes queue/database resources within
  a 30-second deadline. Startup recovery finalizes interrupted rows only from
  complete saved terminal platform receipts; uncertain rows stay untouched and
  are never automatically requeued or resent.
- Per-route limit keys use Express trusted-proxy `req.ip` and IPv6 `/56`
  grouping. Counters and owner coordination remain process-local. Persisted
  scheduled posts survive in Prisma, but memory execution is still tied to one
  API process. Keep one instance until shared mutation/claim-and-drain barriers,
  shared rate limits and separate-worker failure evidence exist.
- Staging identity is an explicit build define, displayed in a separate 18 dp
  strip outside action hit areas. Production defaults off. The Windows launcher
  resolves exact `main`, environment/local Android SDK paths and the common
  workspace Flutter SDK, then uses the existing validated Staging helper and
  ignored Test Store overlay. `-ResolveOnly` has no build/device/UI side effects.

`docs/superpowers/plans/2026-07-17-scaling-roadmap.md` is future planning only.
It must not enable BullMQ workers, more API instances, Groq, AI editing or new
statistics providers from a user-count assumption.

## Profile Page Boundary (2026-10-05)

Profile link replaces the AI editing navigation entry. AI caption generation
remains in Upload; editing modules are retained compatibility code and do not
have an active mobile entry point or editing-minute offer.

Since 2026-10-24 (security Batch 3) the API registers the AI editing routes
only when `AI_EDITING_ENABLED=true`. By default `/ai-edits/*` answers `410
AI_EDITING_RETIRED` and the edit-plan, sound-effect and visual-plan providers are
not constructed, so no direct caller can spend ElevenLabs or Gemini editing
work. The transcription provider is still built because the legacy
real-clip caption fallback can use it, and the AI-edit usage store is still
built so account deletion clears historical rows. Real-clip captions dedupe
and type-check frame keys, cap each frame at 5 MiB, stream every download
against its byte limit, and allow two clip-caption requests per instance to
hold media at once (`503 AI_MEDIA_BUSY` otherwise).

The 2026-10-30 local admission follow-up shares that counter with legacy
transcription, acquires a slot before reservation/provider work, and releases
it in `finally` after success, failure or quota denial. Gemini reserves its
existing credit cost before downloading; existing fallback and exact-reservation
refund behavior remain. The owner-operation router recognizes `AI_MEDIA_BUSY`
as a pre-provider rejection and releases its deletion ticket, while retaining
the fence for unknown remote outcomes. No schema, entitlement, media limit or
provider configuration changes are needed.

The Android launcher resolves the canonical main worktree, binds the requested
AVD to its actual serial, and rechecks that identity before install, force-stop
and launch. `-OpenOnly` uses the existing package without the build/update path;
the existing APK identity is independent of the newest main source. Launcher
mutex and UID/storage checks remain in place. Fake-bridge workflow regressions
cover serial replacement while builds or package checks are in progress.

The 2026-10-06 bottom-navigation revision presents Home, Calendar, Create post,
Store link, and Account while retaining the existing shell indices and
callbacks. Visual button order maps to indices 0, 3, 2, 1, 5; Create post (2)
now opens `/create-post` above the shell instead of selecting a retained
uploader. IndexedStack slot 2 is empty, so no hidden uploader initializes its
draft/connection loads. The full-screen composer hides the dock; closing it
retains the previous tab, and Calendar Add uses the same entry point.
The former Analytics index 4 is retained only as an empty compatibility slot
after its 2026-11-01 retirement, with no secondary route or selected navigation
dot. Navigation labels are localized separately from screen
headings; the center Create post name remains accessible and in its tooltip,
while a 15 dp spacer replaces its visible label. The corrected opaque dock is
full width, paints through the bottom safe area, and has rounded 24 dp top corners
with no external gutters, shadow or outline border. Its 84 dp control area
contains the 76 dp layout plus an 8 dp raised-action reserve. Keep `extendBody`
and the 116 dp content-overlap allowance for existing footer compatibility.
A shell-local system overlay annotation supplies matching status- and navigation-icon
brightness; on target SDK 36 the Flutter surface painted behind the system
inset supplies its background color. This presentation change adds no API,
schema, package, authentication, or publication behavior.

The existing Express service owns both authenticated profile management and
the public HTML page at `/p/:slug`. A LinkInBioProfile row belongs to one User,
has a globally unique slug, and cascades away when the account is deleted.
Since 2026-10-24 a released slug is not recycled at once:
- A rename or account deletion writes a `LinkInBioSlugReservation` row (slug
  key, nullable `ownerId`, `releasedAt`, `reservedUntil` = 30 days later) in
  the same transaction as the profile change.
- The table has no User relation. Account deletion nulls `ownerId`, so the old
  link stays protected without keeping the owner's id.
- A claim of a new slug runs in one transaction. It rejects brand and system
  names, then reads the profile holding that slug before reading the
  reservation. Because a rename commits both rows together, one of those two
  reads always sees a rename that finished before the claim started. An
  expired or own reservation is then removed with a conditional delete
  (`reservedUntil <= now OR ownerId = claimant`). If a concurrent reclaim and
  rename re-reserved the slug after the read, nothing is deleted and the claim
  fails with `409` instead of removing that fresh reservation (Codex review
  2026-10-25). Real-PostgreSQL coverage is in
  `linkInBioSlugReservation.database.test.ts`.
- Each owner keeps at most three reservations, newest first, so repeated
  renames cannot squat on names. The answer is the existing
  `409 LINK_IN_BIO_SLUG_TAKEN`, so Mobile needs no change.
The repository follows `POST_STORE`: Prisma for durable deployments, memory
for local scaffolding only. Publish atomically saves a snapshot of enabled
custom links. Local unsaved draft changes never change that public snapshot.
Local drafts are scoped to the signed-in user, and tab state resets when the
account changes. The old unscoped draft is retained locally rather than
silently assigned to another signed-in account.

The client constructs a public URL from the configured API origin and the
validated `/p/:slug` path returned by the server. It never trusts request Host
headers or a placeholder domain. Public pages expose store names/link titles
and destinations explicitly published by the owner, not account identifiers,
authentication email/tokens, or disabled links. Owner-chosen email/telephone
contact destinations are public. All user copy is HTML-escaped. Destinations
must be absolute HTTP(S) without credentials, a single plain ASCII `mailto:`
address without query/fragment/percent encoding or multiple recipients, or
`tel:` with an optional leading `+` and 7–15 digits. HTTP(S) outgoing links use
noopener/noreferrer; contact schemes invoke the visitor's handler without a
new tab. Other schemes and malformed contacts are rejected. The server does not
fetch destination URLs. A restrictive Content Security Policy and no-store
responses keep page execution and stale publication state bounded.

This first version has no external analytics provider, click counters, custom
domain, or scheduled-link mutation. Deployment must migrate the API database
before enabling publication on the shipped mobile build.

Profile customization is an additive, versioned appearance snapshot on
LinkInBioProfile (`appearance JSONB`, nullable for legacy rows). The server
normalizes presets and accepts only known fonts/icons/button shapes and exact
six-digit hex colors; it never accepts CSS or HTML. Clients that omit the entire
appearance object retain the current saved settings. Packages keep equal
customization rights and one page each. The 2026-10-26 shop-link change
limits new additions and the next publish to Basic 2 / Starter 7 / Pro 20,
while retaining the 20-link hard compatibility ceiling.

The server derives the additive `subscription.maxProfileLinks` capability
through the existing effective-plan resolver, including active valid trials
and Basic fallback for expired paid access without another valid entitlement.
Every profile publish/update checks the authenticated owner's current limit
against the enabled-link request before changing the stored public snapshot;
an over-limit payload returns `403 LINK_IN_BIO_LINK_LIMIT_EXCEEDED`. Production
does not trust a client/header tier override. The 403 includes the effective
`plan`, `maxProfileLinks` and `requestedLinks`; an unavailable entitlement
returns `503 LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE` without publishing.
Downgrades preserve the previous public snapshot until the owner explicitly
publishes a permitted subset.

Mobile counts all locally stored links, including disabled links, for additions
and refreshes entitlement before opening Add, confirming an addition and
publishing. Legacy over-limit drafts remain viewable/editable/reorderable;
deletion, disabling and publishing a permitted subset remain possible, with no
automatic pruning. Verification errors block new additions and publication,
not local editing of existing content. A successful older subscription response
without `maxProfileLinks` uses the client 2/7/20 mapping; a failed read is not
permission. Deploy API first so older Mobile receives the safe limit rejection.
No schema migration, dependency, provider or appearance-version change is
introduced by this change. API commit `f4f39922` is live on Staging and Mobile
build 12060 is installed on the test Emulator; see the checks and remaining
live-auth/store/Production acceptance limits in
`docs/superpowers/plans/2026-10-26-shop-link-plan-limits.md`.

The mobile draft keeps the same appearance contract, plus disabled links, in
owner-scoped preferences. Choosing/resetting a theme changes style defaults;
content/images are retained. Uploaded draft images do not mutate the published
snapshot. Fonts are bundled locally in Flutter and served by the existing API
under a filename whitelist, with license notices in `apps/api/assets/profile-fonts`.
Public CSS uses nonce styles, self-only fonts/images, and no scripts.

The 2026-10-07 theme expansion extends appearance version 1 with
`pink|garden|cards` and optional validated `effects` (background/entrance/featured
booleans plus `none|hearts|flowers|sparkles` stickers). Existing theme defaults
stay still; new presets enable gentle entrance/decorations. The renderer uses
CSS keyframes and fixed decorative vectors with reduced-motion rules without
adding script permissions. Flutter uses disposable animation controllers
obeying TickerMode/MediaQuery. The 100 original logo assets and
40px visible geometry remain shared. Cards render existing link fields with
`เปิดลิงก์`, not product objects. No schema/entitlement/provider change is required;
ship API before Mobile and update old mobile versions before they read new IDs.
Local verification, successful exact-commit CI and completed Staging delivery
on 2026-10-07 are recorded in
`docs/superpowers/plans/2026-10-07-profile-themes-motion.md`.

The template-category revision adds nullable `appearance.templateId` to version
1. A single authored catalog generates allowlisted TypeScript/Dart definitions:
five categories × twenty header/link-treatment combinations, palettes and
decorative variants. Legacy null/omitted IDs retain the seven existing theme
renderers; known IDs select equivalent CSS/Flutter layout primitives. Preset
selection preserves content/images and per-link overrides, and preview/apply
is local until explicit publishing. Pause controls are removed on both
surfaces; owner effects and OS reduced motion remain. No database migration or
provider is introduced. API/catalog must ship before the mobile chooser: the
earlier API silently discards `templateId`. Older clients sending a complete
appearance without that field can clear a new selection; update them before
editing new-template profiles and avoid rolling back the API after use. This
order was followed for the 2026-10-07 Staging delivery of
`fc087c4119cd46503c569879e61cddf99e402fb2`: exact-commit CI, API Live, then
the matching Android APK. A read-only running-service check normalized/rendered
all 100 templates; account data and existing drafts were preserved. See
`docs/superpowers/plans/2026-10-07-profile-template-categories.md`.

The 2026-10-26 Mobile picker candidate filters selectable templates to the
twenty `minimal` entries (`เรียบง่าย`) and hides the other category controls
and legacy-theme chooser. This is a presentation filter in `BioThemePicker`;
the shared catalog, generated definitions, all 100 template IDs, seven legacy
theme IDs, native/public renderers and API validation remain intact. Existing
drafts and saved appearances retain their selected IDs when the picker opens;
only an explicit preview/apply changes the appearance. No automatic conversion,
migration, configuration, dependency or entitlement change is introduced.

The subsequent 2026-10-07 Pinterest-inspired revision is **Live on the Staging API**.
The user keeps all fifteen A1–E3 short-page samples and expands them to one
hundred choices. `shared/profile-templates.json` now supplies twenty distinct
allowlisted `layout.composition` values per category; the former five-header/
four-button combinations describe the released initial implementation, not
the new structural-variety criterion. Stable hundred IDs, appearance version 1,
seven legacy theme renderers, owner content/images and custom styles remain.
The API/public renderer and Flutter composition renderer read the same generated
catalog. Chooser thumbnails reuse the real native composition with deterministic
sample content, disabled tickers and shared decoded-image caching; the selected
preview uses the owner's draft. Apply/cancel and publication boundaries remain.

Eight built-in ImageGen raster decorations are bundled in
`apps/api/assets/profile-decorations` and
`apps/mobile/assets/images/profile_decorations`. The new read-only public
`/profile-decorations/:file` uses a fixed PNG filename allowlist, `image/png`,
`Cache-Control: public, max-age=86400` and nosniff. It introduces no remote fetch,
Pinterest call, arbitrary filename/storage access, script or CSP expansion.
Raster art supplies paper, leaf and photograph details; real text, links,
platform marks and layout geometry remain code/native elements. These assets
are distinct from the unchanged hundred brand marks and privately owned images.
No database migration, credentials, provider or dependencies are added; pages
stay short link pages. The new renderer/assets must precede the matching Mobile
delivery. Local checks pass: 1,555 API and 1,499 Flutter tests, analysis,
builds/schema checks, all hundred public pages at 320px and twenty native
compositions. Owner filled-button radius, image-backed surface panels and
custom-colored paper/glass surfaces retain public/native parity. The exact
Staging debug APK above belongs to local acceptance before integration. The
initial integrated source `9c7fa74` includes the newest Account UI (`main` `ebc9c47`) and
the previously Live four-step composer (`550f73a`), with blob/delta audits
confirming all three systems are preserved. CI `37623591224` passes 1,555 API
and 1,556 Flutter tests; Render `dep-db342ek9v7es73astung` became Live with fourteen
existing migrations and none pending. Compiled-module fixtures verify catalog,
assets, legacy behavior and route headers without database/provider requests.
The matching Android APK was built by opt-in Actions run `37627939566` from
exact `9c7fa74`, using Flutter 3.47.6 / Dart 3.13.5 after all checks passed.
The tracked example matches all nine local Staging configuration values. The
downloaded APK was re-signed with the existing local debug key and installed
in-place on emulator-5556; installed bytes match the signed artifact and
account/draft/preferences were verified unchanged immediately after installation.
Provisional native navigation QA is complete with account/draft/Flutter
preferences retained. It exposes shop-logo cropping in non-square frames.
The follow-up applies centered `contain` to uploaded logos in the hundred
composition previews and public pages only; cover/background-photo cropping,
initials and frame/color rules are preserved. Corrected source
`ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0` passes exact-source CI
`37633935019` (104 API files / 1,556 tests, Flutter analyze / 1,559 tests and
Staging APK build) and is Live on `dep-db35c71srm7s73e5sf1g`. Compiled fixtures
confirm 100 centered contain-fit logos, cover cropping, stable IDs and eight
PNGs. The matching verified/re-signed APK is installed in place on emulator-5556
with stored account/draft/preferences unchanged immediately after installation.
The `9c7fa74` receipt above is historical. Public Staging browser/owned-image,
iOS and physical-device checks remain unverified.
Signing keys/private JSON stay local. The default CI path keeps
its existing checks and does not build APKs. The historical `fc087c4` receipt
applies to the prior release only; current evidence is in the plan linked above.

The 2026-10-06 platform-mark refinement uses byte-identical bundled PNGs for
YouTube, Shopee, Lazada, LINE, TikTok, Instagram, Facebook, Messenger, WhatsApp
and Google Maps in the mobile
manager/preview and public renderer. Known marks use transparent 40 x 40 slots
with explicit trusted source bounds for all ten assets. One uniform scale
fits the visible bounds' longest side to 40, then centers them; aspect ratio and
original colors remain intact, with no hover filter on the artwork. The image
element may extend beyond its slot to omit transparent source margins; no
visible colored or white content is clipped. Full-canvas app icons retain
contain fitting, and all seven original PNG bytes remain unchanged.
Existing domain recognition and explicit icon overrides select marks; unknown
HTTP(S) links use the website vector; mailto/tel use email/phone vectors, while
manual generic-link overrides remain. Flutter's shared `BioPlatformLogo` widget
loads local assets, and public `GET /profile-platforms/:file` serves only ten
allowlisted files from `apps/api/assets/profile-platforms`, independent of
private profile-image storage. It returns PNG/nosniff with a one-day public
cache; no vendor URL is fetched and `img-src 'self'` remains unchanged.
The background correction replaces only YouTube's white-canvas asset with the
original official transparent PNG and removes the added white frame fill.
Public YouTube images append `?v=2` to bypass cached artwork; the allowlist,
remaining six PNGs and original white artwork within marks remain unchanged.
The subsequent normalization changes only display geometry; asset URLs, cache
policy, authentication and storage boundaries remain unchanged.
Titles retain the accessible link names, with decorative images excluded from
semantics. API/assets deployment changes marks on already-published snapshots
without republishing; there is no database schema migration.
Provenance, verification and delivery status are recorded in the asset README
and `docs/superpowers/plans/2026-10-06-profile-platform-logos.md`.

The contact expansion extends the icon allowlist and safe destination schemes;
its API/assets must be deployed before the new Mobile build, because an older
API rejects the new values. Existing HTTP(S) destinations, icon values, profile
storage and appearance snapshots remain compatible. Strict domain/path rules
recognize Messenger/WhatsApp/Google Maps; Google domains require known map paths,
and lookalike domains remain website icons. Mobile title suggestions are local,
preserve custom titles and never fetch metadata or call AI. The mobile destination
field normalizes a raw single email address or a raw phone number (optional `+`,
7–15 digits) to an explicit contact scheme before local save and API publication.
The API accepts only the explicit schemes. Three added brand
assets are derived from official-source artwork and share the same visible-bound
geometry used by the original seven. Website/email/phone are code-native vector
icons, not PNG assets. This adds no provider call, SDK/dependency, environment
flag, database schema/migration, paid service or account-connection permission.

The 2026-10-07 global expansion supersedes the earlier ten-file catalogue with
100 brand assets: the original ten PNG bytes and 90 new destination marks.
`shared/profile-platforms.json` is the common source for IDs, names, aliases,
countries, strict domain rules, source provenance, SHA-256 values and visible
bounds. `scripts/generate-profile-platforms.mjs` generates TypeScript and Dart
catalogues; its `--check` mode validates the 100 unique IDs, generated output,
PNG hashes/byte parity across API/Mobile and audited bounds. Runtime code reads
the generated local catalogue; it does not fetch website metadata or vendor
logos. The API icon allowlist contains 100 brand IDs and the five existing
`auto|link|website|email|phone` values. The public asset route admits only the
100 corresponding PNG filenames, independent of private owner-image storage.

One mobile picker searches platform names, aliases and country associations
without exposing 100 choices in a long dropdown. Automatic destination matching
can suggest the platform name for an empty title; custom titles and manual icon
overrides remain intact. Matching uses exact/dot-suffix hostname boundaries,
with the existing Messenger and Maps path rules preserved. The curated services
are not a statistical popularity ranking and do not add social connections,
publishing, analytics, payments, messages or paid-provider integration.
Original source backgrounds, white artwork, colors and proportions remain
intact in the shared 40 x 40 normalized slots; no extra white badge is added.
Safe HTTP(S)/mail/tel validation, publication ownership, appearance settings,
all package rights and the 20-link limit remain unchanged. No migration,
dependency or environment flag is added. Ship API/assets before the new mobile
build because older APIs reject the new icon IDs. Verification/release status
is tracked in `docs/superpowers/plans/2026-10-07-global-profile-platform-logos.md`.

The mobile profile UI opens an internal link manager for new, unpublished and
published profiles. Shop identity and separate information/appearance/preview
actions sit above Add link and editable cards. Information, theme and review
remain separate views. The visible footer keeps Save draft separate from review
and its explicit Publish/Update action; a confirmed publish returns to the
manager. Draft previews read the local draft, while public URL actions use only
the confirmed server profile. That manager revision leaves the public layout
and appearance contract unchanged; the platform-mark refinement only replaces
its generic brand symbols.

Link order remains the local `customLinks` array order, including disabled
links; enabled state remains a set of stable link IDs. Drag ordering and the
existing up/down menu change that same array. The mobile draft retains its
20-link hard compatibility ceiling; the 2026-10-26 implementation allows new
additions only below the current plan's 2/7/20 stored-link limit without
trimming legacy content. Publish filters enabled links in order and enforces
the current plan limit, then merges the
server-normalized values by ID without dropping disabled links or optional
styles. Disabling/deleting a featured link clears its featured reference.
View navigation, editing and opening/collapsing advanced settings do not save
or publish. Existing owner checks, late-load protection and uncertain-publication
guards remain; a local save failure after confirmed publication cannot turn
that server result into an unknown outcome. Collapsed form fields retain input
and still validate; errors reopen the affected controls. The dock and 116 dp
content-overlap allowance remain. This UI change adds no server field, migration,
configuration, entitlement rule or provider call. The full Flutter suite,
analysis, Staging debug build and native Android emulator checks pass; evidence
and remaining limits are recorded in
`docs/superpowers/plans/2026-10-06-link-manager-ui.md`.

LinkInBioImage stores user/slot/key/size metadata with a cascading User relation.
The mobile picker decodes/resizes images to PNG; the API checks its PNG structure,
dimensions (maximum 1280 per side) and bytes (maximum 512 KiB). The API puts bytes
into the existing private R2/S3 bucket using bounded signed requests. Mock mode
keeps bytes only in memory and is not production storage. Only registered images
owned by the publisher can enter an appearance snapshot. Authenticated previews
use `/link-in-bio/image`; public `/p/:slug/images/:slot` proxies the current
published reference without exposing storage keys, signed URLs or owner IDs.
Unpublishing/renaming/account deletion invalidates those public image routes.

Logo selection first opens an owned drag/zoom crop dialog. The circular preview
and square PNG export use the same source rectangle; export is bounded to 512
pixels per side and uses the existing normalizer. The cloned image keeps encoding
alive after dismissal, while the captured dialog route must still be current
before returning bytes or displaying an error. Existing session guards reject
late upload results after an account change. See
`docs/superpowers/plans/2026-10-13-shop-logo-position-main.md`.

Image mutations are serialized per owner inside the current single API instance,
in addition to the account-deletion barrier. Metadata is capped at 20 legacy
and 20 managed images per owner, and upload routes share the existing upload
rate limit. Cleanup runs on
upload/publication, removing only managed images older than 24 hours that are
neither saved profile references, protected device-draft references nor the
newest image per slot. Legacy images remain to protect unknown offline drafts.
The transition retains at most 20 legacy plus 20 managed images. Inactive accounts are not
background-swept; account deletion removes all media and metadata. Cleanup errors
after confirmed publication do not turn that publication into a failure. Before
horizontal scaling, replace the process-local image lock with a durable owner
lock/transaction and add scheduled orphan reconciliation.

## Product Goal

PostDee helps e-commerce sellers, affiliate marketers, and creators upload one vertical 9:16 video and publish or schedule it across multiple short-form platforms from one app. The owner's direction (2026-11-05) is to serve many countries, starting with Thailand. The architecture must support other languages, currencies, timezones, phone formats, billing markets, and compliance requirements. Rules are in `AGENTS.md` ("Multi-Country Direction"); current state and remaining gaps are in `ROADMAP.md` ("Global Readiness Plan").

Target platforms:

- TikTok
- YouTube Shorts
- Instagram Reels
- Facebook Page Reels through PostPeer (`FACEBOOK_REELS` retains its existing
  value; PostPeer always receives `platform: 'facebook'` with
  `platformSpecificData.contentType: 'reel'`, with no Page feed fallback;
  real-account E2E remains pending)

## Project Layout

```text
D:\PostDeeMobile
  apps
    mobile  Flutter mobile app
    api     Express + TypeScript backend
  README.md
  API.md
  ARCHITECTURE.md
  AGENTS.md
```

## System Overview

```mermaid
flowchart LR
  Mobile["Flutter Mobile App"] --> API["Express API (Render, 1 instance)"]
  Mobile -->|"Support chat / service status"| API
  Admin["Admin Web Console (when enabled)"] -->|"Verified owner / viewer"| API
  Mobile -.->|purchases_flutter| RC["RevenueCat"]
  RC -.->|Webhooks| API
  API -.->|Subscriber read for Restore| RC
  API --> Auth["Firebase Auth & FCM"]
  API --> DB["PostgreSQL (Render)"]
  API --> Storage["Cloudflare R2 Video Storage"]
  API --> Scheduler["In-process publish scheduler (PUBLISH_QUEUE=memory)"]
  API --> Captions["Gemini Real-Clip Captions"]
  API -.->|"Dot: configured provider + owner switch"| SupportBot["OpenAI Support Helper (off by default)"]
  Browser["Public Profile Page Visitor"] -->|"GET /p/:slug"| API
  Scheduler --> Social["PostPeer API (Unified)"]
  Scheduler --> Storage
  Scheduler --> DB
  Mobile -.->|"opt-in Dart errors only"| Sentry["Sentry (errors only)"]
  API -.->|"opt-in errors only"| Sentry
```

`render.yaml` selects `PUBLISH_QUEUE=memory` and `numInstances: 1`.
`server.ts` starts the scheduler attached by `app.ts`; there is no separate
worker or Redis service in this Blueprint. Redis/BullMQ and
`worker:publish` remain optional adapters for a future separately verified
deployment. Scaling beyond one API instance requires that queue/worker change
first. Support chat and service notices use the API's memory/Prisma stores;
the optional admin console manages support, notices, trials and account
deletion. Sentry reporting requires explicit configuration and is separate
from the retired social post analytics feature.

Production และ Staging ต้องเป็นคนละ data boundary: `render.yaml` ชี้ไป
`postdee-api`/`postdee-postgres` ส่วน `render.staging.yaml` ชี้ไป
`postdee-api-staging`/`postdee-postgres-staging` และต้องใช้ R2, Firebase,
RevenueCat และ PostPeer ชุดทดสอบแยกกัน รายละเอียดอยู่ใน `docs/STAGING.md`
Android Debug เพิ่ม suffix `.staging` และใช้ `src/debug/google-services.json`;
Profile/Release ยังคงใช้ Firebase Production จึงห้ามผสมกับ Staging Dart defines

Security Batch 6 (2026-10-24): Android disables app-data backup and device
transfer (`allowBackup="false"` plus data extraction rules) so the Firebase
session stays on the signing-in device, and drops the unused `postdee://billing`
intent filter. `PostDeeApiClient` refuses a non-HTTPS base URL in release builds
with Firebase auth before loading auth headers, and the iOS CI IPA pins the
production `API_BASE_URL`. Both workflows run with `permissions: contents:
read`, check out without persisted credentials, pin actions by commit SHA, and
restrict a manual `apk_source_ref` to commits on this repository's branches.

## Backend Runtime Dependency Boundary

The backend imports `firebase-admin/app`, `firebase-admin/auth`, and
`firebase-admin/messaging` for Firebase Auth and FCM. The Staging candidate
switches the FCM sender to lazy modular imports and reuses the named
`postdee-backend` app; initialization failures can retry. It does not use the
optional Firestore or Google Cloud Storage clients; persistent application data remains in Render
PostgreSQL through Prisma and video media remains in Cloudflare R2.

The 2026-10-20 candidate, now integrated into main under the user's main/push
request, updates Firebase Admin to 14.5.0 and Morgan to 1.12.1,
while retaining Prisma 6.19.3. Its exact `@prisma/config@6.19.3` override selects
`deepmerge-ts@8.0.2`; recheck that override when upgrading Prisma. These changes
require no schema migration and do not enable Firebase delivery or change the
ElevenLabs/Gemini providers. Predeploy checks found live Node 26.12.0 without an
override; source `0a43e7b` now runs Node 22.23.3 on Live Staging deploy
`dep-dbbmva3bc2fs73bnpemg`, confirmed in the new instance. Live Social
`postpeer` differs from the Blueprint's `disabled`, so this release preserves
Dashboard environment values with a manual specific-SHA deployment rather than
a Blueprint sync/main merge. Environment identity and credential presence were
checked, but provider key validity and delivery E2E remain unverified. Candidate
checks and deployment status belong in `docs/STAGING.md`. Startup confirms 20
migrations with none pending; health/readiness pass. Documentation follow-up
does not change the deployed API SHA or require another API deployment.

CI keeps optional native packages during build and test, but its production
audit excludes unused optional packages. Render keeps the same build-time
packages through Prisma migration and prunes development plus optional packages
before the API starts. This avoids removing platform-native build tools too
early while keeping unused Firebase clients out of the running service.

Express retains its single-hop `trust proxy = 1` setting. Its compatible
`proxy-addr` dependency is locked to `2.0.8` for `GHSA-jqcg-44mw-7w3h`; this
dependency patch changes no route, authentication policy, custom rate limiter,
database schema, or environment setting.

Security Batch 4 (2026-10-24) keeps the same proxy setting and narrows the
identity and pre-auth paths. Both Firebase verifiers pass `email` to the user
store only when `email_verified === true`; the Prisma user repository retries
an email unique conflict once with the per-UID fallback address and never
rewrites the other row. The built-in verifier single-flights certificate
refreshes with a 5-second fetch timeout and a 5-second failure cache. The
in-process rate limiter sweeps once per window and caps each limiter at
10,000 remembered client keys, evicting the oldest. See
`docs/superpowers/plans/2026-10-24-identity-preauth-security-batch4.md`.

## Mobile App

Path:

```text
apps/mobile
```

Current mobile pieces:

- Light and dark Flutter themes; light is the current default.
- Home dashboard prioritizes a saved-draft/new-post action, with compact
  subscription status, supported-channel connections, the next future queued
  post, recent posts and store-link publication state. Monthly views/likes
  cards remain removed; package/Basic Phone OTP gates stay in their existing
  billing/profile flows.
- Full-screen four-step uploader (clip, caption, destinations, review/send)
  with local poster/full-screen playback, manual AI caption requests,
  explicit draft saving and changed-form exit choices. The final step embeds
  `PublishReviewSummary` beside scheduling, with one confirm action and edit
  callbacks returning to the original form steps. Controllers/form state remain
  owned by one uploader instance. It retains 9:16 metadata validation, explicit platform
  selection, and progressive settings: a selected row shows one outcome summary;
  detailed TikTok/YouTube/Instagram/Facebook controls open only in that
  platform's bottom sheet. Review shows the connected account/channel/page and
  requested outcome for every selected destination; missing identity, incomplete
  settings, or an unknown outcome disables confirmation.
- Failed connection-status reads remain unknown, with connection actions
  disabled until a successful refresh; they do not fabricate zero connected
  accounts or a confirmed disconnect.
- Calendar tab refreshes only while visible, polls queued/publishing posts every
  30 seconds, displays terminal posts by their actual publish time, and opens
  completed results read-only.
- Upload AI caption entry point after a video is selected.
- AI video editing is retired and has no navigation entry since 2026-10-05.
  Its accordion settings and locked beat-sync controls exist only in retained
  compatibility code under `features/ai_editing`.
- AI captioning is gated by paid Starter/Pro status. Starter should use
  audio-only understanding from the selected clip; Pro can add selected visual
  frames.
- Legacy Clip Review UI, route, config, and internal mock/provider code have
  been removed from the active app path.
- Saved templates screen.
- Social post analytics is retired; no dashboard or post-result statistics action.
- Firebase/Google auth gateway with an isolated Android Debug Staging config;
  Google login/token/Staging API smoke passes on Emulator. Firebase Phone Auth,
  iOS, Production, and physical-device tests remain.
- PostPeer social authorization uses a browser-owned surface and never a
  Flutter WebView. Android uses a dedicated native Custom Tab bridge whose only
  fallback is the external browser; iOS currently uses the external system
  browser with legacy resume/manual refresh. Android connect requests may send
  only `returnTarget: android|android-staging`; the API maps these to fixed
  `postdee://social-connect/return` or `postdee-staging://social-connect/return`
  provider redirects. Omitted targets retain the legacy request; unsupported
  targets and arbitrary redirect URIs cannot reach the provider.
  The native warm return keeps the original screen and triggers one
  authenticated refresh. The deep link is a signal, not evidence of success;
  only the user's refreshed provider integrations establish connection state.
  A cold start goes through the normal authentication gate and may lack the
  previous in-memory screen. Open App confirmation, X and manual refresh remain
  possible, and iOS automatic return is not claimed. The fixed-target API is Live
  on Staging; other environments must deploy API before mobile. Only newly
  generated connect links receive the new redirect. No new
  permission, provider OAuth app, schema or environment setting is required.
  An injected VIEW URI verified warm return to the same Connections screen on
  the installed Staging APK; its production URI had no handler in the Staging-only
  installation. Real provider/browser handoff, Open App confirmation and cold
  callback remain unverified.
- RevenueCat purchase/restore integration for Starter and Pro, with webhooks
  and authenticated server resync; direct store verification remains a legacy
  path.

Important mobile services:

- `PostDeeApiClient` calls the backend.
- `PostDeeApiAuthHeaders` sends Firebase bearer tokens when available. The
  production Firebase source returns the live UID and token in one credential
  snapshot; the session store rejects it if the UID differs from the stable
  session owner or changes while the async refresh is running.
- Without Firebase auth, the app falls back to local mock headers.
- `PostDeeAuthSessionStore` stores the active mobile auth session.
- Session generations supplement the existing stable UID/credential snapshot.
  Sign-in/logout invalidate delayed operations; display-name/token refresh do
  not. Bound HTTP clients retain API deadlines while checking generation across
  request/response work. Native auth serialization covers phone linking and
  Apple deletion revocation together with login/logout.
- Store link retains its current published profile, images/appearance and local
  per-UID draft structure; generation checks discard stale loads, saves and
  owned modal results without replacing the current UI.
- In-app FCM history clears on identity transitions; registration is bound to
  the original auth operation and publish-result messages require an exact
  recipient UID. Existing token rotation, authenticated unregistration and
  cold-start tap handling are retained. Recipient filtering alone does not
  establish cleanup or OS background suppression; runtime checks remain pending.
- Home uses the legacy `POST /billing/store/verify` path by default for local
  scaffold runs, and can use RevenueCat `purchases_flutter` when
  `ENABLE_REVENUECAT_BILLING=true`; entitlements are then updated by
  `POST /billing/revenuecat/webhooks`. A user-initiated Restore first calls the
  RevenueCat SDK, then the authenticated `POST /billing/revenuecat/resync` route
  to reconcile the server subscription store.

Global readiness principles (PostDee targets many countries):

- Keep visible copy in localization helpers. Thai/English startup loads the saved device-local choice, then the first supported phone preference, then English; the constructor's pre-bootstrap fallback remains Thai.
- Store schedules in UTC and send UTC ISO-8601 from Mobile; display/edit in the user's local time zone. Monthly post-unit and caption-credit windows remain UTC calendar months.
- Keep plan ids provider-neutral (Basic, Starter, Pro, Business) and read checkout prices from store metadata. Scheduling and top-up copy no longer hard-code THB amounts.
- Accept E.164 phone numbers; Thai local `0x` numbers retain their `+66` shortcut. Some phone examples and errors still need broader localization.
- Public store pages negotiate Thai/English from `Accept-Language`, default to English, and preserve owner-written content, `Vary`, `no-store` and CSP/nonce. Fonts and artwork remain unchanged.
- Keep country-specific legal, tax, platform-policy, and privacy requirements behind explicit launch checklists before opening each market.

Design system:

- Light is the default; the saved theme preference can select dark mode.
- `AppTheme` supplies shared palettes, spacing and component tokens. Light
  backgrounds use `#F2F5F2` with white cards; dark backgrounds use `#0E1411`
  with `#19221D` cards.
- Green is the shared action accent; social platform colors remain small
  accents/icons.

## Backend API

Path:

```text
apps/api
```

Backend stack:

- Node.js
- Express
- TypeScript
- Prisma
- PostgreSQL schema (Render)
- Upstash Redis/BullMQ adapter (not enabled in the current single-instance deployment)
- Cloudflare R2 video storage and managed multipart adapters
- Firebase ID token verifier
- Firebase Cloud Messaging (FCM) sender
- Gemini caption provider with production provider/device verification remaining
- ElevenLabs Scribe v2 transcription (available to the real-clip caption fallback); the Gemini AI auto-editing recipe flow is retired and its routes answer `410` unless `AI_EDITING_ENABLED=true`
- RevenueCat webhook and authenticated Restore/resync adapters
- Opt-in Sentry reporter verified by local API/APK12041 ingestion, isolated cloud event and actual drained-main-process fatal/restart; clean Staging a0540a3, temporary hook removed, native Crashlytics retained/enabled

Main route groups:

This is a summary; `API.md` is the full route and payload contract.

- `GET /health`
- `GET /publishing/readiness`
- `GET /auth/me`
- `POST /uploads`
- `POST /uploads/:uploadId/parts/:partNumber`
- `POST /uploads/:uploadId/complete`
- `GET /uploads/:uploadId`
- `DELETE /uploads/:uploadId`
- `GET /posts`
- `POST /posts`
- `PATCH /posts/:id`
- `POST /posts/:id/publish-now`
- `DELETE /posts/:id`
- `GET /captions/quota`
- `POST /captions/generate`
- `GET /templates`
- `POST /templates`
- `GET /analytics/summary` (authenticated legacy route; `410 ANALYTICS_RETIRED`)
- `GET /billing/subscription`
- `POST /billing/revenuecat/webhooks`
- `POST /billing/revenuecat/resync`
- `POST /billing/store/verify`
- `POST /billing/mock-success`
- `POST /billing/google-play/notifications`
- `POST /billing/apple/notifications`
- `POST /devices`
- `DELETE /devices`
- `GET /social-connections`
- `POST /social-connections/:platform/connect`
- `POST /social-connections/refresh`
- `DELETE /social-connections/:platform`
- `GET /social-connections/publishing-readiness`
- `GET /social-connections/TIKTOK/publishing-options`
- Store-link profile, image and customization routes, including public `GET /p/:slug`
- `GET /support/status` and authenticated support chat/message/handoff routes
- Account deletion readiness and `DELETE /account`, with public `/account-deletion`
- Optional `/admin` web console and role-protected `/admin/api/*` routes
- `GET /queue/jobs`

Retired compatibility routes: `/ai-edits/*` (including
`POST /ai-edits/prepare`) return `410 AI_EDITING_RETIRED` unless the explicit
rollback switch `AI_EDITING_ENABLED=true` is set. They are not current product
features. The analytics compatibility route above always returns its retirement
response after authentication.

## Module Layout

```text
apps/api/src
  app.ts
  server.ts
  config
  monitoring
  readiness.ts
  modules
    account
    admin
    aiEdits
    analytics
    auth
    billing
    captions
    clipReviews  (empty local leftover; no tracked source or active routes)
    devices
    linkInBio
    notifications
    platformPublishes
    posts
    queue
    security
    serviceStatus
    socialConnections
    storage
    subscriptions
    supportBot
    supportChat
    templates
    uploads
    users
  routes
  workers
```

The local modules directory contains 24 names above; `clipReviews` is an empty
untracked leftover, so a clean checkout has 23 tracked module directories.
`monitoring/` and `readiness.ts` are siblings of `modules/`, not feature modules.

Key idea:

- Routes parse HTTP requests and return responses.
- Services validate business input.
- Stores/repositories hide memory vs Prisma persistence.
- Factories select mock/local implementations from environment config.

## Data Model

Prisma schema path:

```text
apps/api/prisma/schema.prisma
```

Important models:

- `User`: app user identity.
- `Post`: server-side queued/publishing/result lifecycle record with caption,
  platforms, optional schedule time, an immutable `platformSettings` snapshot,
  and an internal/redacted `platformTargets` snapshot. It has no local-draft
  API contract; the older Prisma `DRAFT` enum value is normalized to `QUEUED`.
- `Template`: reusable text snippets.
- `PlatformPublish`: per-platform publish record with retained historical metric
  columns and public
  `deliveryOutcome` (`LIVE|PRIVATE|UNLISTED|DRAFT`) and internal/redacted
  `providerPostId`.
- `Subscription`: Basic/Starter/Pro entitlement state.
- `RealClipCaptionUsage`: monthly usage ledger for paid AI caption generations
  from selected clips.
- `AiEditUsage`: monthly minute ledger for the retired Pro AI editing feature;
  kept so account deletion can clear historical rows.
- `DeviceToken`: per-user FCM registration token.
- `SocialConnection` and `PostPeerProfile`: per-user provider connection state.
- `SocialConnectAttempt`: expiring per-user/platform connection admission state,
  with a hashed nonce and baseline provider integration IDs.
- `LinkInBioProfile`: store-link content, appearance and publication state.
- `LinkInBioSlugReservation`: temporary protection for released slugs, retained
  after account deletion without a `User` relation.
- `LinkInBioImage`: owned R2 image metadata and draft-reference/deletion guards.
- `SupportThread` and `SupportMessage`: a member's support conversation and
  messages, cascading from `User` on deletion.
- `SupportBotSetting`: the global owner-controlled Dot enablement switch;
  no setting means off.
- `ServiceIncident`: customer-facing service notices and their resolution state.
- `AdminTrialAccess` and `AdminTrialAudit`: trial grants and the corresponding
  operator audit records.
- `AdminAccountDeletion`: durable operator deletion requests, retained without
  a `User` relation.
- `MonthlyAddonPurchase`: add-on purchase/revocation records; consumed
  transaction tombstones survive account deletion to prevent reuse.
- `ManagedUploadOwner`: durable account lifecycle and deletion-authorization
  marker, separate from `User` so cleanup state can survive deletion.
- `ManagedOwnerOperation` and `ManagedOwnerDeletionRun`: admitted operation
  lifetimes and the exclusive deletion run used to drain work before cleanup.
- `ManagedUploadSession`: owned multipart upload state, expiry and completion
  metadata used by upload recovery and account deletion.

Subscription fields are provider-neutral:

- `billingCustomerId`
- `billingSubscriptionId`

This keeps the schema usable for Apple App Store, Google Play, or other future billing providers.

Migration `20260811130000_add_platform_publish_configuration` adds the nullable
Post snapshots and PlatformPublish outcome/provider-id fields. Null keeps old
rows readable: legacy posts normalize to the historical direct/private/publish
defaults, while old platform results keep the old status UI because their exact
delivery visibility cannot be reconstructed.

## Adapters And Stores

| Feature | Local/Mock | Production path |
| --- | --- | --- |
| Templates | `TEMPLATE_STORE=memory` | `TEMPLATE_STORE=prisma` |
| Publish drafts | App-owned Application Support files scoped by stable authenticated user ID | The same local-only store; no backend record or cross-device sync |
| Posts | `POST_STORE=memory` | `POST_STORE=prisma` |
| Subscription | `SUBSCRIPTION_STORE=memory` | `SUBSCRIPTION_STORE=prisma` |
| Platform publish records | Selected with `POST_STORE=memory` | Selected with `POST_STORE=prisma` in the API; retained for delivery status and account cleanup |
| Retained analytics adapter | `ANALYTICS_STORE=memory` | `ANALYTICS_STORE=prisma`; the authenticated summary route stays retired with `410` |
| Queue | `PUBLISH_QUEUE=memory` | Current Blueprint: `memory`, one API instance and its in-process scheduler. Optional `bullmq` requires Redis, Prisma posts and a separate publish worker. |
| Video storage | `VIDEO_STORAGE=mock`, `UPLOAD_PROTOCOL_MODE=legacy` | `VIDEO_STORAGE=r2`, with strict `UPLOAD_PROTOCOL_MODE=multipart` (Staging keeps `dual`) |
| Captions | `CAPTION_PROVIDER=mock` | Real-clip caption provider using backend AI |
| Caption usage | `CAPTION_USAGE_STORE=memory` | `CAPTION_USAGE_STORE=prisma` |
| AI auto editing (retired; only with `AI_EDITING_ENABLED=true`) | `TRANSCRIPTION_PROVIDER=mock` | ElevenLabs Scribe v2 transcribes; `GEMINI_EDIT_PLAN_MODEL=gemini-3.5-flash-lite` plans from visual proxy/transcript with structured JSON and provider-default sampling (no explicit `temperature`); PostDee rules are the final fallback; FFmpeg export stays on mobile |
| Auth | `AUTH_PROVIDER=mock` | `AUTH_PROVIDER=firebase` |
| Billing | `BILLING_PROVIDER=mock` | `BILLING_PROVIDER=revenuecat` |
| Social publishing | Local uses `mock`; initial Staging uses fail-closed `disabled` | `SOCIAL_PUBLISHER=postpeer` with per-user social connections and signed R2/S3 media URLs; `FACEBOOK_REELS` always requests Facebook Page Reels with `contentType: 'reel'`, preserving `PUBLISH` / `PAGE_DRAFT` and optional `isAiGenerated`, with no Page feed fallback; real-account E2E remains pending; shared `POSTPEER_*_ACCOUNT_ID` values are rejected in production |

The authenticated `GET /publishing/readiness` route is deliberately only a
configuration gate: `acceptingPosts: true` means the API process is not using
`SOCIAL_PUBLISHER=disabled`. It does not probe the provider, storage, queue,
separate worker, or a user's connections. Post create, reschedule, and the
publish-now command repeat the gate at their mutation boundaries; cancellation
remains available. Both its
accepting `200` and disabled `503` responses use
`Cache-Control: private, no-store`. This prevents storing either readiness result
but does not prove that caching caused a previous mismatch.

Staging also opts into `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG=true`. When the
single-process memory scheduler is paired with `SOCIAL_PUBLISHER=postpeer`, its
async start performs one atomic global aggregate Prisma `count` with status in
`QUEUED` or `PUBLISHING` before creating the polling timer or opening the HTTP
listener; future schedules are included. A non-zero total or query error fails
closed with no post, owner, caption, or media data loaded or logged. The flag
defaults to `false`, is rejected with BullMQ because it cannot guard a separate
worker, and does not change the Production Blueprint.

The API entry point parses `ServerConfig` once and passes the same object into
`createApp` and the scheduler-start diagnostics, avoiding two independent
environment reads during one process startup. Before the scheduler starts it
logs only `mode`, `publisher`, and `emptyBacklogGuard`; no credential, post, user,
caption, or media value is included. When the PostPeer empty-backlog guard is
enforced, the explicit guard-pass log is written only after `scheduler.start()`
resolves. A missing pass log is not success, and this instrumentation does not
retroactively prove that a previously deployed process ran the guard.

Production account deletion is temporarily disabled with
`FIREBASE_AUTH_DELETE_ENABLED=false`. A controlled environment that enables the
path additionally requires `FIREBASE_SERVICE_ACCOUNT_JSON`. Since 2026-10-27,
whenever `AUTH_PROVIDER=firebase` and a service account is configured (deletion
on or off), the API verifies tokens through Firebase Admin with revocation
checks, so disabled, deleted or revoked users are rejected. Without one, the
certificate-only verifier cannot see revocations. Startup rejects a configured
service account whose project does not match `FIREBASE_PROJECT_ID` before
selecting Firebase Admin authentication, including when the admin console is off.

Account deletion is an idempotent cleanup saga, but is not yet production-safe.
Its durable owner marker applies in legacy upload mode too. Explicit final User
ensure, Post create/quota/reschedule/publish-now and Subscription
activation/RevenueCat event writes lock ACTIVE in the same Serializable
transaction as their final write. The 2026-10-14 implementation delivered to
Staging records admitted
HTTP handler/finally work, managed uploads, queue admission and whole worker
execution in `ManagedOwnerOperation`. Admission/sealing share the owner row
lock; remote I/O runs outside SQL transactions. Deletion seals before shared
drain, claims `ManagedOwnerDeletionRun` exclusively and re-reads provider scope
before cleanup. Memory-only coordination remains process-local. Production
stays off pending its own migration/all-process rollout and real
Redis/provider/Firebase,
legacy upload/OAuth and device/slow-network acceptance.
The admin console's owner-only deletion action reuses this saga through
`deleteAccountAsOperator`, replacing only the member's recent sign-in with the
owner's verified request and recording an `AdminAccountDeletion` row that has
no User relation. Queued jobs are then removed and PostPeer
integration pages are listed so every external integration id can be
disconnected. Only after every disconnect succeeds is the emptied PostPeer
profile deleted, closing late browser OAuth completion, and its local mapping
dropped so a retry skips the deleted profile. An active completion is allowed a short drain window; a stale
completion is reconciled against the R2 object size before persisted and orphan
multipart sessions are aborted. Every R2 object under the user's exact encoded
owner prefix is attempted, user-scoped database records are deleted, and the
Firebase identity is deleted last.
External cleanup failure stops before database deletion and can be retried;
external deletion is not transactional, so some already-deleted objects or
integrations may remain deleted after a retryable response. Late RevenueCat
active events are ignored when their local user no longer exists and cannot
recreate the account.
Firebase deletion authorization is separate from owner lifecycle status.
`ManagedUploadOwner.deletionAuthorizedAt` is a nullable server timestamp on the
UID-keyed owner record, independent of the cascading `User` row. Only the
account route with an extant Firebase identity and finite `auth_time` within
five minutes (future skew at most 60 seconds) may call `authorizeOwnerDeletion`.
It atomically sets `DELETING` and records authorization before cleanup, retaining
the first proof on an idempotent retry. Generic `beginOwnerDeletion`,
`finishOwnerDeletion` and mock deletion do not grant authorization.

`getOwnerDeletionAuthorization` supplies proof only for the same UID. A valid
stored timestamp plus `DELETING`/`DELETED` permits an authorized stale-token or
missing-identity retry. A missing Firebase UID or a lifecycle tombstone with a
`NULL` timestamp is insufficient. The account-only verifier may recognize a
valid token for a UID Firebase confirms is missing; the account routes still
enforce this proof, and revoked tokens remain rejected. An extant-identity
readiness preflight returns `200`/`identityAlreadyDeleted=false` before mobile
reauthentication. Missing-identity readiness returns `200`/`true` only with
proof, otherwise `403 ACCOUNT_REAUTHENTICATION_REQUIRED`. Missing repository
methods or failed proof reads/writes return
`503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before cleanup. Proof is
rechecked under the owner lock before persistence and cleanup, and a failed
proof operation does not mark the owner deleting locally. Busy write/drain
operations retain `ACCOUNT_WRITE_DRAIN_FAILED`.

Migration `20261014003000_authorize_account_deletion` adds the nullable column
without backfilling legacy tombstones. Apply it and regenerate the Prisma client
before deploying the patched API. An old missing-identity account lacking proof
requires verified operator recovery, not inferred or automatic authorization.
This closes the authorization gap observed with an SDK fixture; it does not
prove that Firebase accepts the same condition in a live environment or close
the separate multi-process mutation-drain/provider-call boundary; the later
shared-drain implementation below addresses admitted callback lifetimes. Mobile
response fields, dependencies and feature flags remain unchanged.

### Shared operation lifetimes (2026-10-14, delivered to Staging)

`ManagedOwnerOperation` contains a private random ID, owner FK and start time;
`ManagedOwnerDeletionRun` contains one owner-keyed random run ID and start time.
Both reference the durable owner marker rather than `User`, use restrictive
deletion FKs and receive no backfill. Migration
`20261014020000_track_owner_operations` must commit before new API/worker code
handles authenticated work; build-time Prisma generation may precede migration.
Source `7576ee3` is pushed on main and Live on Staging, where all 18 migrations
are complete. Exact-source feature/main CI pass and post-Live account/R2/native
checks retain the existing session/shop draft. This does not activate deletion,
publishing or Production. See [the delivery receipt](docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md#main-and-staging-delivery-2026-10-14).
For later target environments, upgrade every API/worker process. Quiesce and
drain older binaries before activation: an old process does not register its
already-running work.

The final registered HTTP handler promise, including its `finally` work,
defines the shared lifetime, not response `end`, `finish` or client `close`.
Known mutating reads include auth bootstrap, billing, social refresh and upload
reconciliation; account deletion/readiness use their separate deletion path.
`runWithOwnerLifetime` admits HTTP/worker callbacks concurrently;
`runWithActiveOwner` keeps explicit queue/store FIFO ordering. An AsyncLocalStorage
context shares same-owner nested admission within each surface without FIFO
deadlock; cross-surface calls obtain their own tracked ticket. Started unawaited
children keep the ticket until their promises settle;
later work after context closure must re-admit against the marker.

Worker lifetime covers claim, provider polling/results, post status and
notification, including scheduler retry/failure work. Coordinated ownerless
jobs fail closed. An unknown provider result can return terminal `FAILED` with
an internal `requiresReconciliation` signal; it retains the ticket and makes
scheduler readiness unavailable rather than claiming remote completion.
Callback exceptions, uncertain HTTP server errors, process crashes and failed
ticket releases likewise retain blockers. Explicit configuration failures before
remote work may release normally; not every error response is treated alike.
Successful remote acknowledgement is preserved if ticket release fails.

Only an empty durable ticket set permits the owner-exclusive cleanup claim.
A default five-second drain polling budget returns `ACCOUNT_WRITE_DRAIN_FAILED`
before cleanup while preserving committed proof/`DELETING`; normal SQL wait/
timeout limits still apply. Exact run-token release
occurs after cleanup settles; a crash or failed release leaves the claim.
No TTL, automatic takeover, public ticket endpoint or operator repair tool is
implemented. Verified private reconciliation is required for unresolved work;
neither ticket age nor process death proves a remote effect has stopped.
`finishOwnerDeletion` requires a sealed owner and no tickets before erasing
sessions. See the local two-process receipt and remaining gates in
[`2026-10-14-shared-owner-operation-drain.md`](docs/superpowers/plans/2026-10-14-shared-owner-operation-drain.md).

On iOS/macOS, the mobile app first checks `GET /account/deletion-readiness`, then
reauthenticates and revokes Apple access before calling the delete endpoint.
Apple Sign-In must not be exposed on Android/web until server-side Apple token
revocation is implemented for those platforms.

## Upload And Scheduling Flow

Security Batch 5 (2026-10-24) bounds per-owner state in the single shared API
and scheduler process. Managed upload sessions accept file names up to 255
characters and exact video/image types, and an owner holds at most 10
unexpired `UPLOADING` sessions (counted inside the serializable create
transaction). Templates are capped at 200 per owner with 120/5000-character
fields and a bounded list. Device tokens are FCM-shaped, capped at 10 per owner
with oldest-first eviction, and the notifier reads at most 10. Limited post
lists push `take` into Postgres, single-post reschedule and publish-now read
one owned row, and new captions stop at 63,206 UTF-16 units. Expired upload
sessions are retired by the scheduler sweep described in the upload rules
below. Calendar reads cursor pages (see the `GET /posts` rule below). Still
open: owner/post indexing before BullMQ is enabled. See
`docs/superpowers/plans/2026-10-24-resource-caps-security-batch5.md`.

The 2026-10-07 composer revision changes Mobile presentation only. A local
poster/player uses the selected device file; preview and step navigation do not
publish or consume post quota. AI generation starts only when explicitly
requested and keeps the existing paid-plan/provider contract; late results must
not overwrite a changed clip, account, guidance or caption. Caption templates,
cover editing and EP tools remain secondary controls rather than simultaneous
main-form panels.

Step headers identify the current step out of four. The primary Next button
names the destination; progress buttons remain optional navigation shortcuts.
Previous-step check marks depend on current input readiness, including the
existing account/settings readiness gate for destinations. These cues keep the
existing validation and publishing behavior.

Local Save draft is explicit. The full-screen close action offers continue,
discard or save-and-exit when the form differs from its saved snapshot. The
existing owner-scoped draft store and automatic submission persistence remain:
save the complete request ID/form before publishing side effects, reuse that
ID on retry, and preserve uncertain/failed drafts. The shell tracks composer
route identity and owner, prevents duplicate opens, and closes that route and
its children on an account change. The Finish callback closes only its own
current composer after the publishing route has returned. The former Analytics
callback is retired.

The inline summary reuses the standalone review's account-identity,
`canSubmit` and known-outcome checks. Its optional schedule row is hidden when
the fourth-step schedule panel already displays the same choice. TikTok inbox
draft, YouTube visibility/compliance, Instagram feed choice and Facebook Page
Video publish/page-draft semantics remain unchanged. Server contracts,
package/phone/quota rules, storage/queue adapters, flags and schema are unchanged;
this revision requires no database migration. Final QA is tracked in
`docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md`.

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile
  participant A as API
  participant S as Storage
  participant Q as Queue
  participant W as Worker
  participant P as Social Platforms

  U->>M: Select vertical video
  opt User customizes the cover
    U->>M: Scrub to a frame and style Thai cover text
    M-->>M: Render a 1080x1920 JPEG
  end
  U->>M: Write caption; optionally request AI help
  opt User saves a local draft
    M-->>M: Copy video, optional cover, and manifest to Application Support / stable UID
    M-->>U: Saved locally; no publish API, R2, provider, queue, or quota mutation
  end
  U->>M: Explicitly select destinations
  M-->>U: Reveal one settings summary; open only the selected platform sheet
  M-->>U: Review exact requested outcome for every selected platform
  U->>M: Choose post now or a future schedule in the inline review step
  U->>M: Confirm publish
  M-->>M: Persist owned submission and stable request ID before publish side effects
  M->>A: GET /publishing/readiness
  break SOCIAL_PUBLISHER is disabled
    A-->>M: 503 SOCIAL_PUBLISHING_UNAVAILABLE
    M-->>U: Thai unavailable message; stop before upload
  end
  A-->>M: 200 acceptingPosts=true
  M->>A: POST /uploads (uploadProtocol: multipart-v1)
  alt Managed multipart in dual/multipart mode
    A->>S: Initiate multipart upload
    A-->>M: Session id + videoS3Key + part plan
    loop Every part
      M->>A: POST /uploads/:id/parts/:number
      A-->>M: Just-in-time signed part URL
      M->>S: PUT exact byte range
    end
    M->>A: POST /uploads/:id/complete + ETags
    A->>S: Complete multipart upload
    A-->>M: Upload status COMPLETED
  else Legacy mode or old client during dual rollout
    A->>S: Create upload key / signed URL
    A-->>M: videoS3Key + uploadUrl
    M->>S: PUT full video file
  end
  opt Instagram custom cover or Facebook best-effort thumbnail requested
    M->>A: POST /uploads for JPEG/PNG cover
    M->>S: Upload rendered cover image
  end
  M->>A: POST /posts + stable clientRequestId + complete platformSettings
  break Publishing was disabled after preflight
    A-->>M: 503 SOCIAL_PUBLISHING_UNAVAILABLE
    Note over M,S: Uploaded media remains temporary and needs cleanup
  end
  A->>A: Resolve/revalidate and persist internal platformTargets snapshot
  A->>A: Create or find durable owner-scoped QUEUED post
  A->>Q: Enqueue or repair publish job
  alt Queue handoff succeeds
    A-->>M: 201 new post or 200 idempotent replay + post/job
    opt This publish came from an active local draft
      M-->>M: Delete after accepted/recovered lifecycle response
    end
  else Queue unavailable
    A-->>M: 503; durable post remains for same-key repair
  end
  Q->>W: Run job immediately or at scheduled time
  W->>A: Revalidate current connection against target snapshot
  W->>P: Publish to selected platforms
  opt Cleanup enabled or storage lifecycle policy
    W->>S: Delete temporary video and cover after success
  end
  W->>A: Record platform publish result
```

Rules:

- Mobile checks `GET /publishing/readiness` after confirmation and before
  watermarking or uploading. A disabled response is shown in Thai and stops the
  client-side flow.
- `acceptingPosts: true` is only a configuration signal. It does not prove that
  PostPeer, R2/S3, the queue/worker, or every selected account is operational.
- `POST /posts` and `PATCH /posts/:id` return
  `503 SOCIAL_PUBLISHING_UNAVAILABLE` before upload-readiness, quota, post-store, or
  queue mutations when publishing is disabled. `DELETE /posts/:id` remains
  available so users/operators can cancel old queued or scheduled records.
- Old clients do not run the preflight, and a configuration change can race a
  new client after its preflight. Media uploaded before the authoritative `503`
  is not deleted by the post route and must be covered by temporary-object
  cleanup.
- Basic users can create real-time posts only.
- Basic users must verify a phone number before using the free quota.
- Basic users are limited to 3 post units per month after phone verification.
- Starter can schedule posts up to 14 days in advance; Pro can schedule up to
  30 days. The mobile date picker and post API enforce the current plan's limit
  for new schedules and reschedules. Previously accepted queue entries retain
  their time after a policy change or a downgrade between paid plans, without
  data migration. Since 2026-10-24 the worker re-reads the owner's plan
  (including admin trials) when a scheduled post comes due:
  - If the plan is now `BASIC`, it sends nothing. It records each platform as
    `FAILED` with `errorMessage: "PAID_PLAN_REQUIRED"`, marks the post `FAILED`
    and sends the usual failure push.
  - Units charged at creation stay counted.
  - Post-now posts are not re-checked.
  - The plan is read before the owner's operation lifetime and before the post
    is claimed. A read failure leaves the post `QUEUED` for the pre-publish
    retry and never keeps the owner's operation ticket, which would otherwise
    block a later account deletion.
  - With an ended plan, the worker claims the row with one atomic
    `UPDATE ... RETURNING "scheduledAt"` (`claimForPublishWithSchedule`). It
    accepts a row still scheduled at its run time or one the owner switched to
    Publish now, and reports which:
    - Still scheduled: the post fails with `PAID_PLAN_REQUIRED`.
    - Switched to Publish now: the post publishes in the same run, because
      post-now is not plan-checked.

    A single statement leaves no gap in which a schedule rollback could strand
    the row without a job, which matters in BullMQ mode where nothing polls.
    There is no extra read inside the owner lifetime. Scheduled-at and
    updated-at values are compared and written as UTC timestamps without time
    zone, so the session time zone doesn't matter.
  - Local mock auth, whose plan came from a request header, skips the check.
  - The scheduler and the BullMQ worker share the rule.

  The API accepts only calendar-valid
  RFC 3339 timestamps with `Z` or `±HH:mm`, normalizes them to UTC, and rejects
  past, timezone-free, or malformed values for create and reschedule requests.
- Starter is limited to 120 post units per month.
- Pro is limited to 250 post units per month.
- Post units count unique selected platforms, not post rows. Duplicate platform
  values are collapsed, and the monthly-unit check plus post insert is atomic
  (a serializable Prisma transaction in the persistent store).
- Upload metadata is capped by `UPLOAD_MAX_SIZE_BYTES`. Managed multipart part
  sizes are selected by the server, and a post can reference the key only after
  its session reaches `COMPLETED`.
- Cover fields are optional. The post, queue, scheduler, and worker carry
  `coverImageS3Key` and `coverFrameTimeMs` only after the seller saves a cover.
  Both storage keys remain owner-scoped and must be completed before queueing.
- Managed cover uploads accept JPEG or PNG up to 2 MiB. Mobile avoids uploading
  an unused image for TikTok/YouTube-only posts.
- Platform adapters send controls per destination: Instagram uses the signed
  image or frame offset. Facebook Page Reels always sends `contentType: 'reel'`
  and optionally sends the signed image as best-effort `videoThumbnailUrl`;
  display on the Reel still needs real-account verification, and the provider
  may choose the cover. TikTok receives the frame time, and YouTube Shorts
  receives no custom thumbnail.
- New clients opt in with `multipart-v1`. `UPLOAD_PROTOCOL_MODE` defaults to
  `legacy`; Staging uses `dual`, and Production uses strict `multipart`
  because no legacy build was distributed for it.
- Managed part URLs are issued just in time and can be retried per part. The
  server owns completion and abort, which lets account deletion invalidate
  unfinished sessions before object cleanup.
- Completion and abort transitions use compare-and-set rules. If R2 completes
  an object before the database acknowledgement survives, `GET /uploads/:id`
  verifies its exact size with `HEAD` and reconciles the session.
- The in-process scheduler sweeps expired sessions on its own 10-minute timer,
  separate from the publish poll. Each sweep takes at most 25 `UPLOADING`
  sessions that expired more than five minutes ago, using the
  `(expiresAt, status)` index. It aborts the R2 multipart upload first, then
  retires the row to `ABORTED` only if the row is still expired and
  `UPLOADING`. A failed abort is retried by the next sweep. Sweep errors go to
  monitoring as `scheduler.uploadSweep` and never change `/ready`. Expiry
  already blocks new parts and completion, so the sweep cannot race a
  completing upload. R2 uploads with no session row are still aborted only
  by account deletion or a bucket lifecycle rule.
- The legacy single-file signed `PUT` remains a bearer URL that cannot be
  revoked individually. It keeps a replay window while `legacy` or `dual` mode
  accepts old clients; strict `multipart` closes that remaining path.
- Every route except `GET /health` sits behind a global per-IP rate limit (`RATE_LIMIT_WINDOW_MS` / `RATE_LIMIT_MAX_REQUESTS`); auth, upload, AI, and social-connection routes add tighter fixed per-IP buckets.
- Starter unlocks real-clip AI captioning from audio.
- Pro unlocks AI captioning from audio plus selected frames, subject to its
  release gates. Social post analytics and AI auto editing are retired;
  hashtag radar, AI comment center and team/editor access remain planned
  rather than active package promises.
- A PostPeer `202 pending/publishing` response stays inside the publisher until
  `GET /v1/posts/{postId}` reaches a terminal result or the roughly two-minute
  bounded poll expires. Success requires a real platform URL/id; no synthetic
  external id is stored.
- `GET /posts` joins each authenticated user's posts with their persisted
  `platformResults`, including partial and failed platform outcomes.
- Calendar reads history in cursor pages (2026-10-24):
  - The app sends `GET /posts?pageSize=100`, then `cursor=<nextCursor>`. Each
    page is a `createdAt desc, id desc` keyset query of at most 101 rows on
    `(userId, createdAt)`.
  - Since 2026-10-25 the app adds `activeSince` = the start of the oldest
    period the user has viewed. The API then keeps only posts created,
    scheduled or published at or after it (an `AND (createdAt >= s OR
    scheduledAt >= s OR publishedAt >= s)` filter on the same keyset query).
    The app pages until `nextCursor: null` or 20 pages.
  - The earlier rule ("stop 31 days before the window, by creation time") was
    replaced after the Codex review: every reschedule allows 30 days from the
    reschedule, so a post can move arbitrarily far from its creation date.
  - The first window starts at the earlier of the current month's first day
    and the current week's Monday, because the default week view can begin in
    the previous month.
  - Browsing to an earlier month or week, or switching week/month view,
    extends that window and reloads.
  - Plain `GET /posts` keeps returning the full history for installed apps. An
    older API that ignores `pageSize` returns everything in one response, which
    the new app treats as the last page.
- Mobile presents the returned post lifecycle without upgrading it to success:
  `QUEUED`, `PUBLISHING`, `PUBLISHED`, and `PARTIAL_PUBLISHED` have distinct
  messages; an unknown status retains the local draft and blocks a success view.
  Recovered requests are labelled as the existing item.
- Post detail shows each failed platform's `errorMessage` as `สาเหตุ: …`,
  mapping known server messages to Thai. Since 2026-10-24 the reason
  `PAID_PLAN_REQUIRED` (a scheduled post stopped because the owner's paid plan
  ended) reads "แพ็กเกจหมดอายุก่อนถึงเวลาโพสต์ …". The "ทบทวนช่องทางนี้"
  channel-review action is hidden for it, because reconnecting an account
  cannot fix an expired plan.
- Per-platform `deliveryOutcome` separates `LIVE`, `PRIVATE`, `UNLISTED`, and
  `DRAFT`. Internal `PUBLISHED` means the requested delivery was confirmed; it
  does not imply public visibility. Existing null outcomes fall back to legacy
  status wording.
- Provider retries are explicit-safe-only. Unknown network/polling outcomes are
  terminal and tell the user to inspect the destination before trying again.
- Each in-process scheduler poll reads due posts in batches of 50 across all
  owners (`take: 50`, in `id` order), selecting only publish fields (no media
  fingerprint or add-on allocation). A cursor kept across polls resumes after
  the last post tried (`id > cursor`) and wraps to the start at the end of the
  due list. Posts the scheduler cannot start, for example an owner whose
  account deletion is in progress, are visited once per cycle and never hide
  later owners' posts. One poll reads at most 10 batches (500 posts), and the
  next poll continues about five seconds later.

The mobile HTTP client applies an end-to-end 20-second deadline to ordinary
JSON requests, including token refresh, connection, and body consumption.
Transcription, prepare, planning, and caption-generation POSTs use 120 seconds;
legacy upload PUTs and each multipart part PUT use 180 seconds. Constructor
overrides support deterministic tests. On `API_REQUEST_TIMEOUT` (client-local
`ApiException` status `408`), a pending request is aborted or an active response
subscription is canceled; late completions cannot start the next HTTP stage.
The client does not close a shared HTTP client to cancel unrelated requests.
The server may already have accepted a timed-out mutation. Draft/request IDs,
explicit publish retry, signed-URL expiry retry, and multipart completion
reconciliation retain their existing rules; remote-object orphan cleanup is
still a separate release gate. Local FFmpeg rendering has its own deadlines.

## RevenueCat Subscription Flow

PostDee uses RevenueCat as the main mobile paid subscription provider.

Starter/Pro eligibility is bound to `REVENUECAT_SUBSCRIPTION_ENVIRONMENT`
(`PRODUCTION` by default), independently from the add-on environment. The
subscriber adapter retains boolean `is_sandbox` and normalized `store` from
the product subscription, including lifetime access. The shared selection policy
filters provenance before prioritizing Pro over Starter. Only App Store and
Play Store are accepted in production; Test Store requires `SANDBOX`. Missing
or invalid proof cannot grant access. Subscription lifecycle webhooks apply the
same checks before any subscription/cursor mutation; mismatches receive 202.
Add-on confirmation, webhooks and both ledger adapters also disallow production
Test Store grants.

RevenueCat promotional grants are ineligible paid access. If only promotional
entitlements without purchase provenance remain, a fresh resync cancels the
matching RevenueCat subscription through the normal cursor fence. Trial grants
belong to the existing audited admin-console trial store, which is separate
from purchased subscriptions and is not canceled by subscriber reconciliation.

Authenticated webhook `TRANSFER` has a separate parser and reuses the same
subscriber client as Restore. It admits mutations only for existing active
owners, loads all participating subscriber snapshots before writing, then
reconciles each via `applyRevenueCatEvent`. No entitlement is inferred from a
destination ID. Sources retain independently verified purchases; sources with
no eligible access lose only their matching RevenueCat subscription. Unknown
and deleting owners are skipped, without `ensure`. Provider failures and
snapshots older than the transfer remain retryable, while eligible unmapped
access is treated as configuration drift. Snapshot observation timestamps and
namespaced event IDs use the existing durable per-user cursor and active-owner
transaction fence. Cross-user application is not atomic; retries repair partial
delivery without overriding newer state. See
`docs/superpowers/plans/2026-10-23-billing-security-batch1.md` for rollout limits.

The 49 THB post/caption add-on is a distinct consumable, never a perpetual
Starter/Pro entitlement. Its server-owned grant is 100 post units plus 50 caption
credits, usable only with an effective paid tier. Purchased credits never
expire and share the same policy on native Android and iPhone. Included UTC
monthly quota is consumed first; purchased credits pay only the remainder.
The purchase ledger supplies lifetime non-refunded grant totals. Each post
persists its exact purchased portion in `addonPostUnits`; each caption
reservation persists `usesAddonCredit`. Monthly usage excludes those purchased
allocations, while lifetime purchased usage is subtracted from lifetime grants.
There is no independently mutable wallet counter or editing-minute allowance.

Post multi-platform allocation, caption reservation, grant/refund updates and
account deletion share the active-owner transaction fence. Quota reads and the
usage write occur in the same Serializable transaction. Memory adapters do not
await between their final quota check and write. A post can split between
included and purchased units; rollback/release restores its original allocation
after month rollover too. Plan changes do not reallocate earlier usage. Refunds
retain spent allocations, including an internal deficit, instead of minting
credits by clamping history. Only displayed availability is clamped to zero.
Basic retains balances but cannot use purchased credits; turning off new sales
does not disable credits already bought by paid members.

The purchase ledger deduplicates store/environment/transaction identity across
webhooks and authenticated confirmation. Immutable ownership and sticky refund
tombstones prevent replay after a refund, account switch or account deletion.
Consumable events do not advance the subscription lifecycle cursor or activate
a subscription. Mobile uses the shared RevenueCat owner-bound SDK queue and
checks the specific transaction with the server before reporting fulfillment;
a pending confirmation retries that purchase without another checkout.
The immediate store result and SDK history may use different transaction ID
namespaces. Durable receipt recovery explicitly preserves `STORE` or
`REVENUECAT`; confirmation resolves only that namespace using trusted provider
data while preserving canonical ledger identity. Internal IDs never take a
canonical-ledger shortcut. Missing canonical IDs remain pending; matching
timestamps or balances cannot safely prove identity under eventual consistency.
An exact trusted internal-to-store mapping can settle restart recovery without
creating a second grant alongside its store webhook. Missing-mapping recovery
remains a native acceptance/release gate, with new sales default-off.
Catalog and confirmation identify non-expiring policy version 2. The app blocks
checkout against an incompatible/old monthly policy before any store payment.
Rollout starts disabled and requires the purchase-ledger and usage-allocation
migrations, API, matching consumable products and separate sandbox/production
environment configuration. The monthly prototype never received live purchases;
default-zero allocation columns are not a safe backfill if an environment has
historical spent add-on credits. Such an environment needs explicit migration
reconciliation before switching policy. See
`docs/superpowers/plans/2026-10-21-nonexpiring-post-caption-credits.md`.

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile (purchases_flutter)
  participant RC as RevenueCat
  participant Store as Apple/Google Store
  participant A as API Webhook
  participant DB as Subscription Store

  U->>M: Tap Start Starter or Start Pro
  M->>A: POST /billing/purchase-readiness
  A->>DB: Check active owner and ensure canonical User
  A-->>M: purchaseReady true, preparationProtocol 1
  M->>RC: Request purchase
  RC->>Store: Process payment
  Store-->>RC: Receipt/Token
  RC-->>M: Entitlement unlocked
  RC->>A: POST webhook with event id + timestamp
  A->>DB: Atomically advance cursor + apply subscription
```

Actionable RevenueCat events require `id` and `event_timestamp_ms`. PostgreSQL
stores the latest per-user cursor in the same serializable transaction as the
subscription change; retries and older events are acknowledged without
overwriting newer entitlement state.

Restore is an explicit user action and uses a separate reconciliation path:

```mermaid
sequenceDiagram
  participant U as User
  participant M as Mobile (purchases_flutter)
  participant A as Authenticated API
  participant RC as RevenueCat Subscriber API
  participant DB as Subscription Store

  U->>M: Tap Restore purchases
  M->>RC: restorePurchases with Firebase uid
  RC-->>M: Customer info refreshed
  M->>A: POST /billing/revenuecat/resync
  A->>RC: GET subscriber using server REST key
  RC-->>A: Entitlements, expiry, request_date_ms
  A->>DB: Atomically advance cursor + reconcile subscription
  A-->>M: Current subscription
```

The implemented AI preflight reuses only the server
resync endpoint. A successful initial subscription GET denying AI access with
RevenueCat enabled allows one resync per Generate action, then a fresh GET.
The resync reply's plan is ignored; the second GET controls the existing paid
gate and Pro frames. Paid users, disabled RevenueCat and failed initial GETs
do not resync. Lookup/read failures keep the gate closed, show a Thai
rights-verification error and allow manual retry. It calls neither SDK Restore
nor purchase, grants no free access, and preserves owner/generation/source
guards and quotas. The server lookup keeps its 8-second bound, ordinary client
calls keep 20 seconds per request, and resync shares the existing per-IP
10-per-10-minute limit per API instance. No API route, response contract, schema
or key handling changes.
Automated verification passes; the exact-source Staging APK is built and
installed. Native Free/denied gating and button usability pass; live HTTP
sequencing and active-paid reconciliation/generation remain unverified.

Subsequent Staging delivery on 2026-10-09 is Live at source `c8e463d`, Render
deploy `dep-db4ccku0tbcc73dtlasg`, after exact-source CI `37918977276` passed.
The installed `24266aa` APK has the same runtime. API/schema/environment,
memory scheduler and disabled social publishing stay unchanged; 16 existing
migrations have none pending. This delivery adds no live HTTP trace or
active-paid AI acceptance; the chronological audit receipt retains those gates.

The mobile app never receives `REVENUECAT_REST_API_V1_KEY`. The API derives the
RevenueCat app user id only from the authenticated Firebase user, prefers Pro if
both paid entitlements are active, and leaves the existing plan unchanged if the
provider lookup fails. Zero active RevenueCat entitlements deactivates only the
matching RevenueCat-backed record. Active but unmapped access returns a
configuration error and does not downgrade the user. Webhooks and subscriber
resync share the same per-user serializable cursor, so a stale snapshot cannot
undo a newer lifecycle event. Equal millisecond timestamps are non-newer. When
RevenueCat omits `request_date_ms`, the API falls back to local receipt time;
server clock skew remains an operational risk and clocks must stay synchronized.

Mobile distinguishes store purchase completion from PostDee confirmation. If
verification or the subscription read fails after a purchase, it retains a
pending-confirmation state and offers receipt/read retry without another
purchase; paid benefits require backend confirmation. A failed initial
current-plan lookup disables new purchases while preserving retry and Restore.
`StoreSubscriptionSessionCache` retains this service in memory under the stable
signed-in UID, so reopening the paywall preserves pending confirmation. Token
rotation under the same UID keeps it; sign-out/account changes invalidate the
service, clear pending state, and reject old in-flight verification results.
The cache does not persist receipts. After app restart, recovery uses Restore.
Package entitlements and API/database contracts are unchanged.

Production status and remaining work:

- RevenueCat already has the Play Store app, `postdee_starter_monthly` and
  `postdee_pro_monthly` products, Starter/Pro entitlements, and the default
  offering.
- Link Apple and Google service credentials to the RevenueCat dashboard after
  the matching store apps are available.
- Configure `REVENUECAT_WEBHOOK_AUTH_TOKEN` and the RevenueCat webhook URL.
- Staging already has the server-only `REVENUECAT_REST_API_V1_KEY`; Test Store
  true Restore/resync E2E passes there.
- The production Android public SDK key is configured through an ignored local
  production config, and a signed AAB is ready. The iOS platform key and store
  configuration still remain.
- Create the Play Console app/subscriptions, configure its service credentials,
  and open internal testing after the developer account is verified on a
  physical Android device. The Emulator cannot complete this verification.
- Run sandbox/device purchases and renewal/cancel/refund webhook tests.

## Real-Clip AI Caption Flow

AI caption video uploads use `POST /uploads` with the explicit
`purpose: "ai-caption-video"`. This accepts `.mp4` / `video/mp4` at any aspect
ratio within the existing upload size limit. Mobile retains known dimensions,
including `1080x2400` (9:20); dimensions can be omitted together, otherwise both
must be positive finite integers. Generic uploads and mobile posting keep their
existing 9:16 validation. The generation endpoint keeps its Starter/Pro gate,
owner checks, monthly quota and media-processing limits.

The additive video purpose is Live on Staging at `9f0b729`. Other environments must
deploy it before the mobile build; no migration is required for this purpose.
Older APIs ignore that purpose and still reject known non-9:16
dimensions. Generation sends clips and optional Pro frames to configured
storage/providers and may consume mobile data. No real remote user upload,
provider generation or paid state change was performed for this fix; production
generation remains unverified. The 2026-10-27 transport follow-up keeps whole
MP4 uploads when the clip is at most 15,000,000 bytes. Larger clips use temporary
on-device M4A extraction and the existing `purpose: "ai-edit-audio"` upload path;
the caption request sends exactly one of `videoS3Key` or `audioS3Key`. The M4A
must fit the same clip budget. Release the API that accepts `audioS3Key` before
the corresponding Mobile build; older Mobile requests remain compatible.

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API
  participant Sub as Subscription Store
  participant Usage as Caption Usage Store
  participant S as Storage
  participant AI as Caption Provider

  M->>A: POST /uploads for AI-only MP4 or extracted M4A, plus optional frames
  A-->>M: user-scoped media keys
  M->>A: POST /captions/generate-from-clip with media keys and deleteAfterUse
  A->>Sub: Check user plan
  A->>A: Verify media keys belong to auth user
  A->>Usage: Reserve monthly caption quota
  alt User is Starter
    A->>AI: Generate from MP4 or M4A (legacy AUDIO_ONLY)
    A-->>M: caption + hashtags + SEO + hooks
  else User is Pro
    A->>AI: Generate from MP4 or M4A + up to 3 selected frames
    A-->>M: caption + hashtags + SEO + hooks
  else User is Basic
    A-->>M: 402 PRO_REQUIRED
  end
  A->>S: Best-effort delete AI-only media when requested
```

Current local mode has two caption routes:

- `POST /captions/generate` remains the legacy keyword scaffold, but paid users still spend monthly AI caption quota and each keyword is capped at 80 characters.
- `POST /captions/generate-from-clip` is the implemented clip-first flow with
  historical `AUDIO_ONLY` / `AUDIO_WITH_FRAMES` modes, SEO fields, hook
  ideas, transcription-backed language/market context, authenticated media-key
  ownership checks, opt-in cleanup for AI-only clip/frame uploads, and monthly
  quota reservation through memory or Prisma-backed usage storage.

Both Gemini modes transport the whole MP4 when it fits the clip budget, or
extracted M4A for a larger source; Pro adds up to three selected frames. The
15,000,000-byte cap applies to the clip, not the complete provider request:
frames, base64 expansion and request overhead can still cause provider fallback.
A legacy video above the clip budget, up to the existing 200 MiB media ceiling,
returns the local template without buffering the whole clip. Cleanup remains
best effort after the caption request; a completed upload abandoned before that
request can still be orphaned. The caption-quality follow-up
changes prompt instructions and result normalization, keeping models, retries,
mode enums, paid rules, quota and four-platform posting unchanged. The prompt
grounds the opening hook and caption in speech and visible evidence, including
silent clips, and avoids invented instructions or claims. Thai is the prompt
default unless actual speech or dominant meaningful text across the clip clearly
establishes another language; brands, account names, dates and numbers do not
override it. Captions use creator voice rather than an analysis summary, in one
or two short sentences. Silent menu navigation only previews visible menus/data;
the same evidence boundary applies to options, hooks and metadata, without
inferred business setup, store creation or promotional benefits. Visible buttons,
plan and link labels
do not prove setup, editing, purchase, scheduling or integrations. Real-clip
temperature decreases from 0.8 to 0.4 to reduce speculation. Prompt rules cannot
guarantee factual accuracy. Hooks remain separate from the primary caption;
missing/invalid Gemini hashtags or SEO keywords stay empty, and valid items are
normalized and deduplicated up to five each without unrelated generic defaults.

Mobile keeps SEO suggestions in a collapsed current-screen area instead of
appending `SEO:` to publish text, and deduplicates hashtags against the caption.
Actual clip replacement retains caption/guidance and flags a nonempty caption
for review; applied fallback AI also sets the flag. The optional boolean
`captionNeedsReview` stays within local manifest version 3, defaults to false
when absent, and persists across draft reopening. Explicit `ตรวจแล้ว` or an
applied non-fallback AI result clears it; ordinary edits do not. Cancelled or
same-path selection does not add a review flag. Keyword suggestions clear on
source change, draft restoration and owner reset. No API field or database
migration is added. Limited direct-provider probes improved one final primary
caption but still returned wrong silent-language metadata. This metadata is
echoed in Mobile's DTO and does not control caption selection, routing or
entitlements. General quality, deployed API/quota and authenticated caption UI
remain unverified; the local Staging APK is installed and this patch is not
pushed/deployed.

### Caption writing style follow-up (2026-10-09, verification in progress)

The additive optional `writingStyle` request carries selected tone, length,
emoji and at most three trimmed examples of 500 UTF-16 code units each. Omitted
style keeps legacy behavior; invalid supplied data is rejected. Presets have
priority over untrusted examples, which guide writing form only. Current
clip/frame evidence and clip-language rules retain priority; no social-history
fetch, model training or additional provider call is introduced. Local fallback
keeps its existing label/behavior, and prompt compliance is not guaranteed.

Mobile's version-1 SharedPreferences profile is keyed by stable account UID,
with owner guards around asynchronous access. It retains selected settings and
up to three latest unique human edits on this device, not a cloud profile.
Remember-edits defaults on; off excludes examples from generation and learning.
Clear memory retains manual settings. Learning occurs only on caption Next to
platforms after an edited accepted non-fallback baseline for the same owner and
source, with review cleared; jump/save/cancel/unchanged AI/fallback do not learn.
Style/examples are transmitted with the explicit AI request.

After successful backend account DELETE, Shell clears the captured owner's
style profile before sign-out, even if auth has already disappeared. Pending
store work is invalidated; other accounts' keys remain. Cleanup failure still
signs out and reports incomplete local data cleanup. Deploy API before this
mobile feature; older servers ignore style. Automated checks and the local
`089dcb52` APK build pass. Staging API source `7d568458` is Live; the new APK
remains uninstalled to preserve the open form. Native, real paid AI/style-quality
and live HTTP verification remain pending, without schema, environment or
package changes. The audit follow-up records exact-source CI and deployment.

The clip-first route now reuses the configured transcription provider for
spoken-language detection. Local mode uses a mock Thai transcript; production
can use ElevenLabs/OpenAI by downloading the stored clip through signed storage
access. The route still does not sample real frames. The mobile app keeps
language and market selection automatic; provider-level R2/ElevenLabs clip testing is
still required. User text can remain as optional guidance after clip selection,
not as the main sold feature. Production can use a backend AI provider such as
Gemini with:

```env
CAPTION_PROVIDER="gemini"
GEMINI_CAPTION_MODEL="gemini-2.5-flash-lite"
GEMINI_CAPTION_SMART_MODEL="gemini-3.5-flash-lite"
GEMINI_CAPTION_FALLBACK_MODEL="gemini-3.1-flash-lite"
AI_CAPTION_SMART_ENABLED="false"
GEMINI_API_KEY="..."
```

Caption tiers (2026-11-08, current): the provider factory builds a Standard and
a Smart Gemini provider that share the backup model, and a tiered wrapper picks
one by `captionTier`. Each provider runs evidence → write → slim audit on one
model; a hedge timer per stage starts the backup in parallel, the first valid
result wins and the other is aborted. The route prices Standard at 1 and Smart
at 2 credits per channel whichever model answers (the backup gets the same
Smart media), keeps all inline media under 15,000,000 bytes (frames dropped
from the end), and uses separate Standard/Smart deadlines. Every paid plan
sends up to 10 frames; Smart large clips send a 480p 1-fps preview video.
Mobile prepares this media on the device when the AI section opens, uploads
only after the tap, and stops at 30 s (Standard) or 60 s (Smart) from the tap
with an uncharged "try again". Older notes below about a single model without
a secondary are superseded.

The configured primary caption model retries transient failures, then falls
back directly to the existing local template; no secondary Gemini model is
attempted.

Production SEO fields should be generated in the same AI call when possible:

- `seoKeywords`
- `searchTitle`
- `captionOptions`

This keeps SEO cost low because the app avoids a second AI request just for search keywords.

## Removed Legacy AI Clip Review Route

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API

  M->>A: POST /clip-reviews
  A-->>M: 404 Not Found
```

The active route and mobile UI have been removed. It should not be marketed as
a separate "AI audio review" package feature. Useful output ideas such as
caption angles, hooks, hashtags, and SEO keywords should move into real-clip AI
captioning (AI auto editing is retired and is not a destination for them).

Known limitations:

- The route is not mounted.
- Subscription responses keep old audio/video review fields only as
  compatibility fields, and they should remain `false`.
- The old config and internal mock/provider files have been removed.
- It does not download uploaded media, run audio extraction, sample frames,
  persist AI review usage, create review-specific SEO suggestions, or call a
  review-specific multimodal provider.

Cleanup direction:

- Keep the standalone Clip Review UI removed.
- Keep `/clip-reviews` returning 404 unless a future approved plan reintroduces
  it under a clearer product name.
- Do not put AI audio review in Starter or Pro package copy.
- Reuse useful product ideas such as hooks, hashtags, and SEO fields inside
  real-clip captioning where they help.

## AI Auto Editing With ElevenLabs + Gemini Flow (retired; history only)

This flow was retired from the product on 2026-10-05, and its API routes answer
`410 AI_EDITING_RETIRED` by default since 2026-10-24. It is kept here only to
explain the retained compatibility code.

```mermaid
sequenceDiagram
  participant M as Mobile
  participant A as API
  participant Sub as Subscription Store
  participant W as ElevenLabs Scribe v2
  participant G as Gemini 3.5 Flash-Lite
  participant F as Mobile FFmpeg

  M->>A: POST /ai-edits/transcribe or /ai-edits/prepare
  A->>Sub: Check Pro plan and editing minutes
  alt User is Pro with minutes
    A->>W: Transcribe audio with word + segment timestamps
    W-->>A: transcript + word timing + segment timing
    alt /ai-edits/transcribe
      A-->>M: transcript + quota
    else /ai-edits/prepare
      A->>G: Plan transcript and visual proxy with structured JSON (no explicit temperature)
      G-->>A: coherent target-length story window
      A-->>M: mobile render recipe + transcript + quota
      M->>F: Render adaptive lightweight preview from original clip
      F-->>M: reviewable MP4
      M-->>M: Stay on AI review and toggle supported edits off or back on
      M->>F: Automatically re-render preview from original clip after each toggle
      alt User chooses Post
        M->>F: Render full-source-dimension export
        F-->>M: publishable MP4
        M-->>M: Open Upload/Post with full-quality result
      else User chooses more editing
        M-->>M: Open manual editor with latest result
      end
    end
  else Basic or Starter
    A-->>M: 402 PRO_REQUIRED
  end
```

Mobile preflights the current subscription before creating an AI-edit upload.
Basic/Starter users receive the Pro message locally and no `POST /uploads`, R2
transfer, or metered prepare request is started. The API Pro check remains the
authoritative security boundary for stale or modified clients.

The core Pro flow is implemented. For current audio-driven capabilities, mobile
extracts mono 16 kHz/64 kbps AAC into balanced temporary M4A chunks no longer
than 30 seconds and uploads only those files with the narrow `ai-edit-audio`
purpose. Balanced chunking avoids a very short final request while keeping every
part within the speech provider's short audio context. Backend validates ownership of every
chunk, transcribes them sequentially, and shifts local timing back onto the
source timeline. If a segment or word would need to be clipped or dropped at a
chunk boundary, the complete merged timeline becomes untrusted and cannot
authorize planning or cuts. A trusted merged transcript is metered once, and
the backend cleans
all temporary audio even after a partial failure; the untouched original video
remains local for rendering. Legacy single `audioS3Key` and `videoS3Key`
requests remain supported, and legacy videos are not automatically deleted.
`POST /ai-edits/prepare` combines the AI editing UI
capability toggles, selected style/prompt, transcript, cut plan, overlay hints,
and quota into one mobile render recipe. The API pre-checks estimated duration,
then derives `analysisOutcomes` from the actual plan, subtitle, silence, and
repeated-speech results. A pure usage policy reserves the transcribed minutes
only when at least one requested outcome succeeded; unavailable-only results do
not consume minutes, while a completed safe silence analysis succeeds even with
no candidate. The reservation remains atomic and occurs immediately before the
successful response, so concurrent requests cannot exceed the monthly limit.
Explicit empty and colour-only API requests are rejected before provider work.
Color-only edits at original duration render locally for Pro users and do not
consume AI editing minutes. After the local Pro entitlement check, the official
mobile client selects
`localRenderOnly` only when colour adjustment is the sole enabled capability and
the original duration is retained. It builds a cut-free full-duration recipe and
renders the original source without audio extraction, upload,
`/ai-edits/prepare`, or quota mutation. Colour plus a shortened target or any
audio-dependent capability remains on the normal API route, while any unknown
enabled capability fails closed before side effects. Requests from legacy
clients that omit the capability field remain metered for backward
compatibility. Mobile setup owns the optional-capability selection state: every
supported switch starts off and only explicit user selections are sent as
enabled. A no-capability request is still meaningful for target-length-only
shortening. Review summaries and local processors must gate provider detections
by the matching selected capability so data returned for one analysis cannot
silently activate another edit. Mobile caches that successful recipe and maps its
subtitle segments and source-timeline cuts into a versioned local
`SubtitleProject`. Separately, `mapAiEditTimelineEvidence()` reads repaired
`transcript.boundarySegments` for sentence alignment and builds conservative
protected-speech ranges from valid raw segments, global words, and validated
segment words. It never substitutes raw provider segments for missing boundary
evidence. Mobile renders a lightweight preview and opens result review
first. Subtitle Studio opens only from the explicit review action:
it restores an exact source/setup draft from app-owned storage, previews edits
with a Flutter overlay, and supports cue editing plus whole-clip style changes
without rerendering. Confirmation sends the corrected source-timeline cues and
style to FFmpeg; cancelling leaves the draft available and does not start a
render. Thai word timestamps that degrade into character fragments are
rebuilt from reliable segment text with `Intl.Segmenter`; their timing remains
bounded by the provider segment. Subtitle fragments below 0.7 seconds are
joined only across a nearby gap. Mobile keeps unspaced Thai phrases intact and
auto-fits the live preview rather than cutting a word or showing an ellipsis.
Before prepare, the subtitle setup uses a paused `VideoPlayerController` to show
one real frame from the selected source. Scrubbing changes only local preview
state; it creates no JPEG, is not uploaded, and is not a cover choice. Subtitle
position is stored as normalized centre X/Y and can be changed by dragging in
both setup and Subtitle Studio. Legacy top/middle/bottom drafts map to
`(.5,.12)`, `(.5,.5)`, and `(.5,.88)` only when normalized coordinates are
absent.
Review checkboxes automatically
re-render from the original clip when supported edits are removed or restored,
without another metered prepare request. The last successful preview remains
available if a new render fails. The user can then continue either to
Upload/Post or the manual editor. Mobile handles FFmpeg
subtitle burn-in, supported visual adjustments, and final MP4 export. Mobile
names an output `_subtitled.mp4` only when actual subtitle content is present;
otherwise the neutral output suffix is `_edited.mp4`. Mobile
keeps the setup's pending source separate from the accepted active source. The
active source/duration, recipe, silence verification, subtitle project,
capabilities, selected repeat occurrences, and rendered result are committed
atomically only after a render succeeds. Review, Subtitle Studio, retry, and
export read only that accepted set, so a failed render for a new source leaves
the previous result coherent and available. A local colour retry repeats only
the phone-side render and follows the same source A/source B atomicity rule.
Output codec, FPS, file size, audio peak, and A/V sync still require fresh
device-matrix evidence and are not recorded as completed renderer guarantees.

Transcript gaps are silence candidates only. The Android/iOS client confirms
each candidate against the source waveform before rendering; failed or
ambiguous verification keeps the original audio. Mobile runs FFmpeg
`silencedetect`, intersects candidates with waveform silence, applies padding,
rejects source edges and protected speech, and forwards only verified ranges to
all local render paths. Successful verification, including an empty result, is
cached by source fingerprint and timing evidence; failed probes are not cached.
Retry runs only the waveform verifier and local renderer—never transcription,
upload, `/ai-edits/prepare`, or another quota reservation. Capabilities marked
`planned` or unverified `hinted` candidates are not shown as already applied.

Two independent build-time rollback flags provide a fail-safe. Disabling
verified silence removes its effective capability, verifier, and final cuts.
Disabling automatic repeat cuts preserves detected groups as read-only evidence
but empties selected occurrence IDs and blocks structured and legacy repeat cuts
at the renderer boundary. Neither rollback changes subtitle, target-length, or
colour behavior.
The official client reports source duration as `durationSeconds` for quota
preflight and media timeline recovery. Prepare uses the longer available
client/provider duration for planning, recipe duration, and quota reservation,
while preserving provider word/segment endpoints. This is correct for the
current first-party app but is not a tamper-resistant server measurement; a
server-side M4A/MP4 duration probe and API 600-second ceiling remain public
release gates. Mobile accepts sources up to 10 minutes and sends a
slider-selected shortened result from 5 seconds up to 3 minutes (or from 1
second for a source under 5 seconds) separately as `targetDurationSeconds`;
mobile omits it when the slider is at “keep original”. The first successful prepare stores its transcript in
the current mobile editing session. A duration-only change calls the non-metered
`POST /ai-edits/plan` with that cached transcript instead of uploading and
transcribing audio again. The planner rejects known prompt leakage and low-quality
provider segments, scores seller-oriented signals such as hook, benefit, proof,
offer, and CTA, then returns one continuous target-length story window as
complementary cut ranges.
For a result shorter than the transcript, mobile creates a whole-duration visual
proxy rather than a sparse frame set: 360 px H.264 at 1 fps plus mono 16 kHz AAC.
The proxy is purpose-limited to 50 MiB, user-owned in R2, downloaded once by the
API, uploaded to Gemini Files API, and paired with timestamped transcript
segments. `gemini-3.5-flash-lite` therefore sees the full clip timeline and
audio before choosing cuts. Both transcript and visual GenerateContent requests
require structured JSON and use provider-default sampling without
`generationConfig.temperature`. The API falls back to Gemini transcript planning
if visual download, upload, processing, or generation fails; if Gemini itself is
unavailable, deterministic PostDee rules produce the final plan. The original
source remains on device and is always used for preview/full-quality rendering.
Mobile retains one local proxy for the current source so duration-only replans skip FFmpeg proxy
extraction; replacing/removing the source or leaving the screen deletes it.
Gemini and R2 copies remain request-scoped. Gemini file upload, status polling,
and deletion use the official `@google/genai` server SDK instead of maintaining
a hand-written resumable upload contract. Visual and transcript planners apply
a soft penalty to Thai
continuation-fragment openings and may nudge a suggested window to a nearby
complete transcript boundary while preserving target length.
The recipe also omits those unreliable time ranges from user-facing subtitle
lines, including clearly unexpected mixed-script recognition noise, while
retaining their speech timing for conservative silence detection.
Mobile still applies a final target cap as a compatibility safety guard.
The target guard restores nearby context only within the AI story-plan cuts.
Validated silence and repeated-speech cleanup ranges stay immutable and are
unioned after story fitting, so a removed word can never return merely to fill
the slider target. This prevents incomplete transcript timing from turning a
slider request into a near-empty clip without sacrificing confirmed cleanup. A
separate transcript-boundary guard, independent of visible subtitle state,
detects when the leading target cut lands inside a repaired spoken cue, moves
the opening just before that cue with a small pre-roll, and balances the duration
at the trailing cut so the result stays near target without opening
mid-sentence. This alignment still runs when subtitles are off and sends no
visible subtitle segment to the renderer. Missing or rejected boundary evidence
keeps the planner story-window cut unchanged and produces a review warning;
mobile does not infer a replacement boundary from raw transcript segments.
Pre-roll is limited to the real subtitle-free gap, so adjacent cues cannot leak
a 0.15-second tail from the previous sentence. If the final visible cue ends in
a dangling Thai connector, mobile preserves the opening and all internal
AI/silence cuts, then moves only the trailing boundary to the earliest complete
phrase. The allowed semantic tail is 10% of target bounded to 1–3 seconds, and
the FFmpeg hard cap uses that same allowance. If no complete phrase fits, mobile
moves the tail before the dangling cue. The separate three-second hook feature
remains unchanged.
If transcription fails, the API returns the stable
`AI_TRANSCRIPTION_PROVIDER_FAILED` code with HTTP 502 before quota reservation;
provider internals are not exposed. Mobile translates that code into a Thai
retry message and leaves the setup available for another attempt.
The seller-facing production capability allowlist includes `subtitle`,
`silence`, `filler`, and `sfx`. The internal `color` renderer and `audio`
contract stay available for compatibility with older results, but both setup
cards are hidden and restored presets are forced off so no invisible edit can
run. SFX uses a dedicated AI planner over strict transcript boundaries. The
planner sees catalog metadata rather than audio assets and can return only an
allowlisted `soundId` plus a source-timeline anchor. Atomic server validation
produces the recipe `soundEffects` list and a separate SFX analysis outcome for
fair quota decisions. Unavailable analysis never falls back to a random sound.
Auto-reframe, zoom, audio cleanup, translation, price tags, CTA cards, and the
AI-page watermark remain `planned`.

A strict mobile catalog maps the ten PostDee procedural IDs to bundled 48 kHz
stereo WAV assets. Mobile fixes volume at 25%, converts source anchors through
the final merged cut timeline, drops anchors inside removed ranges, and includes
the resulting output placements in the render-cache signature. FFmpeg copies
the assets into its private workspace, delays and mixes them after the edited
source-audio timeline, applies a limiter, and encodes AAC. Preview, review
rerenders, and full export derive placements from the same accepted recipe.
Manual selection state and the Sound Effect Studio are not part of the product.
Physical Android/iPhone listening, level, and A/V-sync evidence remains a
release gate.
The AI header independently reads the authenticated monthly quota and replaces
that value with `prepare.quota` as soon as a metered recipe succeeds. Local
preview re-renders and manual quota refreshes do not call the metered endpoint.
Review renders are disposable adaptive previews: sources longer than 60 seconds
use a maximum 540 dimension, 20 fps, and 1 Mbps; shorter sources use a maximum
720 dimension, 24 fps, and 2 Mbps. FFmpeg writes processed-time progress to a
local file because Android completion/statistics callbacks are not reliable on
all devices. Mobile polls that file and treats its exact `progress=end` marker
as a lost-callback fallback, but accepts the result only after probing a real
video stream. The progress UI labels this final 99% probe as video verification
so the user can distinguish finalization from a stalled encoder. Entitlement
preflight stops waiting after 30 seconds. FFmpeg startup is considered stalled
only when there is no processed-time, terminal session, or exact `progress=end`
signal for 30 seconds in preview or 90 seconds in full export. It supports
cancellation and timeouts, and
caches identical successful renders for the current editing session. Entering
Upload/Post triggers a separate full-source-dimension render, so preview media
is never treated as the publishable export.
The renderer copies the selected bundled Thai-safe Bai Jamjuree, Prompt, or
Anuphan font into each subtitle render workspace and passes that directory plus
verified style values (font size, text/active-word/outline/shadow colours,
outline/shadow depth, fade/pop effect, and normalized centre X/Y) to libass.
Custom positions force ASS with `\\an5\\pos(x,y)` on every dialogue. A custom
position never silently retries through SRT, because that would lose the
seller-approved placement. Complete validated cue-word timing produces escaped
ASS active-word events; legacy placement without custom coordinates may still
use the static SRT compatibility path.
Subtitle files stay on the original source timeline and are burned before video
and audio keep ranges are compacted. A diagnostic SRT may therefore extend past
the shortened MP4 without indicating a timing bug; removed-range cues never
appear in the final output.
The API can prebuild one-, three-, and five-word subtitle variants from a single
validated transcript. Mobile keeps those variants in the current editing
session and selects the requested density locally. Presentation-only changes
(font, colours, outline, and normalized position) and density changes therefore
do not invoke the transcription provider or reserve another editing minute.
Server and mobile both fail closed unless timed words reconstruct the cue with
the same case and Unicode code points after only untimed separators are
removed. Media probes retry one unavailable native result, and rotated video
metadata is converted to display-oriented width/height before one-line fitting.
For silence cuts, video frames use the
selected keep timeline while audio keep ranges are reset and concatenated, so
both streams finish together after local preview re-renders.

Pace cleanup is an end-to-end recipe input. The backend first validates that
word timings cover the transcript text and timeline, then `silencePreset`
selects their minimum gap: `natural` = 1.0 s, `balanced` = 0.6 s, and
`compact` = 0.4 s. A complete reliable segment timeline is used only when safe
word evidence is unavailable. Leading and trailing gaps are excluded. Overlapping
ranges are merged before internal gaps are calculated. Provider Thai
character-level timings remain useful for gap detection, while subtitle text
falls back to segments instead of being split
into individual characters. Thai fallback segments that are long or contain
several words are rebuilt with estimated Thai word boundaries and capped at
two estimated words per cue.
all multi-token Thai recipe paths additionally enforce no more than five
semantic words and 20 graphemes per cue before mobile rendering, including
short-cue and tail merges. An indivisible single token may exceed the grapheme
ceiling to avoid cutting a brand name or URL in half; the server isolates it in
one cue and mobile measures real width before shrinking the preview/export
font. Provider fragments are expanded with Thai word segmentation and timing
is distributed across the original span without cutting through a word.
Mobile presents each cue on one subtitle line;
legacy two-line draft styles normalize to one line when loaded. The
transcription request carries no free-form PostDee spelling prompt because
real-clip validation showed provider context leaking
into transcript text. Optional segment-level log-probability, no-speech, and
compression signals are retained for highlight and rendered-subtitle quality
gating.
Whitespace-only provider tokens do not invalidate an otherwise complete timing
stream; malformed tokens containing transcript text still fail closed.
Missing or invalid silence preset values use `balanced`. Mobile exposes local
`AI เลือกให้` and `เลือกเอง` modes, but both send `speechReductionMode: auto`
instead of a fixed filler-word allowlist so they reuse the same AI analysis.
The API builds stable repeated-speech groups and occurrence IDs only from a
complete, trusted Thai word timeline. Adjacent repeated words/phrases can be
recommended for removal; distributed frequent words are reported but retained.
This timing-evidence path is separate from subtitle fallback: it reads provider
fragments in their original order and reconstructs a word only when exact NFC
text stays inside one reliable segment with internal gaps no greater than 0.15
seconds. The output range uses the first and last proven fragments; it never
sorts, estimates, crosses an unreliable segment, or bridges a timed audio event.
Punctuation remains a sentence barrier. Negation, emphasis marks, numbers/prices,
fragments that cannot be proven exact, sentence boundaries, and unsafe timing
fail closed and retain the original speech. Legacy `fillerWords`/`fillerRanges`
semantics remain available only for older clients.
AI mode starts from the API's `defaultCutRanges`; manual mode starts from an
explicit empty selection and ignores legacy-only filler cuts. Mobile stores
subsequent keep/remove choices by occurrence ID. It fits and aligns the AI
story-plan cuts first, sanitizes the matching source-timeline subtitle words,
and then unions protected silence/repetition cleanup ranges. A cleanup range is
never resized to restore target length, and a range that cannot be removed from
an enabled subtitle safely is not cut from audio/video either. The review shows
detected groups and selected occurrences without promising the exact final
duration savings.

The opening 3-second hook has no highlight selector or timeline renderer yet.
`ENABLE_EXPERIMENTAL_AI_HOOK` defaults to `false`, so production mobile locks it
as `เร็ว ๆ นี้` and clamps the effective request to false. Internal QA may expose
the setup control, but the API still returns `planned` and no hook render hint.

Beat-sync setup is currently a safe contract/UI foundation. Mobile can keep the
original audio or pick an owned MP3/M4A/WAV file, requires the user to confirm
usage rights, and sends `recipe.music` preferences for source, beat intensity,
volume, and voice ducking. Local absolute paths stay on the device. Clients send
only an opaque catalog `trackId`; the current backend validates and passes the
reference through. A future catalog resolver must verify storage ownership and
licensing instead of trusting a client-supplied storage key. Beat analysis, catalog licensing,
audio mixing, and ducking are still planned processors and must not be reported
as applied until the renderer implements them. The compile-time
`ENABLE_EXPERIMENTAL_BEAT_SYNC` flag defaults to `false`, so production clamps
the capability off and shows `เร็ว ๆ นี้`. Setting it to `true` is limited to
internal QA of the setup UI and does not change the API contract or renderer.
Advanced capability controls use local accordion state with at most one section
open and no default expansion; this is presentation state only and is never sent
to the backend recipe.

## Analytics compatibility flow (retired 2026-11-01)

Mobile no longer opens or requests a social post analytics dashboard. Older
clients retain an authenticated endpoint with an explicit retirement response:

```mermaid
sequenceDiagram
  participant M as Older Mobile
  participant A as API

  M->>A: GET /analytics/summary
  A->>A: Authenticate
  A-->>M: 410 ANALYTICS_RETIRED
```

No plan lookup or metric aggregation runs on this route. `ANALYTICS_STORE`
and existing `PlatformPublish` metric columns remain for historical account
cleanup and publishing compatibility. Firebase app telemetry is separate from
the retired customer statistics feature.

## Auth Flow

Local development:

- `AUTH_PROVIDER=mock`
- User is read from development headers.
- If no header is sent, `MOCK_USER_ID` is used.
- Use `x-postdee-phone-verified: true` to simulate phone verification for Basic free-post testing.
- Request-body subscription plan overrides and mock billing activation are
  development-only shortcuts and are rejected when `NODE_ENV=production`.
- `AUTH_PROVIDER=mock` and `BILLING_PROVIDER=mock` are rejected at startup in
  production so local shortcuts cannot be deployed accidentally.
  `BILLING_PROVIDER=store` is rejected too, because no direct App Store /
  Google Play verifier is wired into the server.

Firebase path:

- `AUTH_PROVIDER=firebase`
- Mobile signs in with Google/Firebase.
- Home lets Basic users send an SMS OTP and link/verify a phone number through Firebase Phone Auth before the Basic free quota is unlocked.
- Mobile binds `Authorization: Bearer <Firebase ID token>` to the live Firebase
  UID observed in the same refresh. Upload separately checks the captured draft
  owner/session generation before and after remote boundaries; an account switch
  fails closed and stops the remaining upload/create-post flow.
- Backend verifies Firebase token issuer, audience, expiry, subject, and signature.
- Backend reads `phone_number` from the verified Firebase ID token and treats that as phone verification.

## Security Notes

- Never store social access tokens as plain text.
- Scope every user-owned query by `userId`.
- Require authentication before issuing signed upload URLs or returning template
  and queue data.
- Verify Firebase ID tokens before trusting user identity.
- Require phone verification before granting the Basic free post quota.
- Verify RevenueCat webhook authorization before changing subscription state.
- Verify Google Play notification bearer authorization before changing subscription state.
- Keep legacy store receipt and notification verification enabled only for the legacy direct-store path.
- Use signed R2/S3 URLs or a controlled upload endpoint.
- Only allow post creation from upload keys owned by the authenticated user.
- Do not allow a scheduled job to publish another user's post.
- Keep cancel/reschedule actions synchronized with the backing publish queue so
  stale jobs cannot publish at the old time. Create intentionally commits a
  durable post before enqueue and repairs it on a same-key replay. Reschedule and
  publish-now use persisted compare-and-set transitions plus conditional rollback
  when queue replacement fails.
- Owner/post maps remain process-local optimizations; the implementation
  delivered to Staging adds
  PostgreSQL admission tickets and an exclusive cleanup claim spanning upgraded
  API/worker lifetimes. Before treating deletion as production-safe or enabling
  multi-instance/separate-worker publishing, complete migration/all-process
  rollout and actual Redis/provider/Firebase, legacy upload/OAuth and device
  cleanup acceptance. Crashes and uncertain outcomes require reconciliation,
  never TTL expiry.
- Keep secret keys in environment variables, not source files.

## Testing Strategy

Backend checks:

```powershell
cd apps/api
npm.cmd run test
npm.cmd run build
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npx.cmd prisma validate --schema prisma\schema.prisma
```

Mobile checks:

```powershell
cd apps/mobile
..\..\.tools\flutter\bin\flutter.bat analyze
..\..\.tools\flutter\bin\flutter.bat test
```

## Current Limits

- Social platform publishing defaults to mock. The PostPeer path is wired, but
  production must use per-user social connections and a real provider-level
  publish test before user publishing is enabled. One controlled Staging
  YouTube Shorts Private immediate E2E passed on 2026-08-10; the other
  platforms, scheduling/recovery paths, and Production remain unverified. A new
  identity is ensured in the local `User` store before its provider profile is
  saved, and the required PostPeer profile name is stable and pseudonymous.
  Phase 2 explicit settings/target/outcome persistence exists. The new TikTok
  Direct flow adds current capabilities, consent and account revision checks and
  is delivered to Staging API/Android. Provider audit/publication verification,
  iOS and other-environment rollout remain pending. Provider-draft, YouTube
  compliance/visibility, immutable-target, migration/backlog, and redaction E2E
  remain required. Shared
  `POSTPEER_*_ACCOUNT_ID` values are rejected in production. The internal
  `FACEBOOK_REELS` key requests Facebook Page Reels only through
  `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`; missing
  video fails before submission and there is no Page feed fallback. Existing
  `PUBLISH|PAGE_DRAFT`, explicit optional `isAiGenerated`, immutable target
  snapshots and unknown-outcome safeguards are preserved. Real-account E2E is
  still pending; deployment also changes existing queued/scheduled Facebook
  jobs to this route without new client fields, environment variables or migrations.
- `render.yaml` currently selects `SOCIAL_PUBLISHER=postpeer` while broader
  connected-account E2E and Production verification remain pending. Repository
  configuration cannot prove the live Render value or provider health; resolve this fail-closed policy
  mismatch before launch. The publishing-readiness change does not modify the
  Production Blueprint.
- New PostPeer profile names carry a versioned 128-bit HMAC suffix. Legacy
  40-bit profile recovery is disabled by default and can target only one
  operator-approved Firebase user/profile pair through a full HMAC fingerprint
  plus exact provider profile id. Profile pagination, uniqueness, name, and id
  must all validate before the recovered mapping is persisted. The
  `PostPeerProfile.profileId` database unique constraint is the final atomic
  ownership boundary. The first mapping remains authoritative during same-user
  races, while cross-user claims fail without returning ownership details.
- The publish worker atomically claims only `QUEUED` posts, then checks the
  durable account-deletion barrier before calling PostPeer or the
  mock publisher. Jobs for posts already `PUBLISHING`, `PUBLISHED`,
  `PARTIAL_PUBLISHED`, or `FAILED` are skipped to avoid duplicate provider
  calls. Scheduled jobs whose `runAt` no longer matches the post's current
  `scheduledAt` are skipped after reschedules, and optional R2/S3 cleanup
  failures are reported in the worker result without changing a successful post
  to `FAILED`.
- The implementation delivered to Staging additionally holds a durable operation
  ticket throughout
  worker execution and retains unknown outcomes for reconciliation. Production
  deletion and multi-instance/separate-worker publishing remain blocked on
  migration/all-process rollout and actual Redis/provider/Firebase and legacy
  upload/OAuth acceptance described above.
- Direct social OAuth/token storage is not implemented because the MVP
  production path uses PostPeer first. The native Android Custom Tab bridge is
  presentation-only and does not fall back to an embedded WebView:
  PostPeer/provider infrastructure remains the owner of the OAuth flow and
  Mobile neither sees passwords nor stores provider tokens.
- Per-platform disconnect is provider-first and user-scoped: PostPeer must
  confirm the saved integration is gone before the local connection row is
  removed. Missing integrations are idempotent; provider failures keep local
  state so later refreshes cannot silently recreate a supposedly disconnected
  account.
- Real Gemini calls require credentials and provider testing.
- Real-clip AI captioning can use the transcription provider for audio
  language detection, but still needs real R2/ElevenLabs clip testing, visual-frame
  inputs, production migration verification for the Prisma usage ledger, and
  provider-level testing.
- Legacy AI Clip Review internals have been removed; only false compatibility
  fields remain for older clients.
- AI auto editing is retired. Its retained prepare recipes and local
  review/render states are compatibility code, not a launch requirement.
- Real R2 upload requires Cloudflare credentials and integration testing.
- Redis/BullMQ scheduling needs infrastructure testing.
- The publish-draft/replay path still needs physical Android/iPhone storage,
  restart, account-switch, backup, lost-response, truthful-status, schedule, and
  cleanup testing plus controlled Staging E2E. TikTok inbox/Facebook Page draft
  and target-change paths are not yet provider-verified. Remote upload orphan
  cleanup must be verified against R2.
- The in-app Privacy Policy and Terms are working drafts. Final reviewed/hosted
  text and matching Android Data Safety, iOS App Privacy, and OS-backup
  disclosures remain release gates.
- Firebase Android Debug Staging Google auth passes end to end; Phone Auth,
  Production/iOS capability setup, and physical-device testing remain.
- RevenueCat Test Store products/entitlements/current offering and authenticated
  webhook transport are configured; purchase and true Restore/resync E2E pass on
  the Android Emulator with a Firebase UID after the Render Staging key was set.
  RevenueCat also has the Play Store app/products/entitlements/default offering
  and production Android public SDK key, and a signed AAB is ready. Play Console
  app/subscriptions, internal testing, Google service credentials, real Google
  Play purchase, lifecycle tests, and physical Android verification remain. Play
  Console requires a physical Android device for account verification and does
  not accept an Emulator. The legacy direct store verifier remains a scaffold.
- Social post analytics is retired; real platform metric fetchers are not launch work.

## Recommended Next Steps

1. Verify Play Console access with a physical Android device, then create the
   Play app/subscriptions, service credentials, and internal-testing track.
2. Upload the signed AAB and test RevenueCat purchase and restore through Google
   Play internal testing.
3. Complete the matching App Store product and platform-key setup.
4. Test RevenueCat renewal/cancel/refund webhook delivery from sandbox events.
5. Keep the legacy store notification scaffold covered, but do not make it the
   preferred production billing path.
6. Expand RevenueCat notification event coverage from sandbox evidence.
7. Verify deployed caption usage persistence and migration state in each target
   environment before selling paid AI caption quotas. `render.yaml` already
   sets `CAPTION_USAGE_STORE=prisma` and runs `prisma:migrate:deploy`; repository
   configuration alone does not confirm a target database's migration or ledger state.
8. Retired, not a next step: ~~Harden Pro ElevenLabs + Gemini job/session persistence, top-up, retry/recovery, and real-device review/export states.~~
9. Test Firebase Google Sign-In and Phone Auth on real Android/iOS devices.
10. Test video picker and 9:16 preview on real devices.
11. Connect disposable per-user PostPeer accounts and run the full controlled
    upload → publish → polled result → `GET /posts.platformResults` E2E for each
    advertised capability before enabling social publishing.
