# PostDee

PostDee is a mobile app for online sellers, creators, and affiliate marketers.
A seller uploads one video, vertical or landscape, then posts or schedules it to several
social platforms from one place. The app also offers AI captions, trimming a
clip to a channel's time limit (only that channel's copy is cut), local clip
splitting with a schedule for each part, a public store-link page, and support
chat. Thailand is the starting market, but the product is built for many
countries; the interface supports Thai, English, Vietnamese, Filipino/Tagalog,
Japanese, Latin-American Spanish and Brazilian Portuguese (Spanish and
Portuguese in every build since 2026-12-09, when thirteen Latin-American
countries were opened; see "Global Readiness Plan" in `ROADMAP.md`).

Publishing goes through PostPeer and currently targets four platforms:

- TikTok
- YouTube Shorts
- Instagram Reels
- Facebook Page Reels

A replacement path through PostProxy (`SOCIAL_PUBLISHER=postproxy`) is built
but not switched on in any environment yet. With it, PostProxy connects the
accounts, holds the schedule and publishes at the scheduled time; results come
back by signed webhook. The owner's decisions and the remaining switch steps
are in
[docs/superpowers/plans/2026-11-22-postproxy-switch.md](docs/superpowers/plans/2026-11-22-postproxy-switch.md).

Reminder channels (built 2026-12-16; `REMINDER_CHANNELS` on in Production
since 2026-12-21): no provider can post to an Instagram personal account,
a Facebook personal profile or a Facebook group, so a member adds one by name
only. At the post time PostDee sends a push instead of posting; the Android app
downloads the clip, copies the caption and hands the clip to the Instagram or
Facebook app, and the member posts there and answers "posted" or "didn't
post" within 7 days. Since 2026-12-18 each kind is its own platform
(`INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`), so one account
set holds an automatic Instagram and an Instagram personal account, and a
Facebook Page, a profile and a group, one of each kind (owner request
2026-12-17). No posting provider is called. Every plan may use them,
the free plan included; see "Reminder channels" in `API.md` and
[docs/superpowers/plans/2026-12-16-reminder-channels.md](docs/superpowers/plans/2026-12-16-reminder-channels.md).

Shopee Video and Lazada Video are future targets. Checks that are still open
before launch, including real-account publishing, are listed under
[Current Limits](#current-limits).

The repository holds two apps under `apps/`:

- `apps/api`: the backend (Express, TypeScript, Prisma/PostgreSQL), including
  the publishing workers and the private admin console. See [Backend](#backend).
- `apps/mobile`: the Flutter app for Android and iOS. See [Mobile](#mobile).

This file describes the current state only. Dated delivery records are kept in
[docs/history/README-history.md](docs/history/README-history.md); add new ones
there, not here. [AGENTS.md](AGENTS.md) holds the working rules for
contributors and AI assistants.

## Project Structure

```text
apps/
  api/      Express + TypeScript API, Prisma/PostgreSQL stores, publishing and admin console
  mobile/   Flutter app for iOS and Android: posts, captions, store links and account management
```

## Deployment Environments

- เตรียมชุดแก้ Staging วันที่ 20 ตุลาคม 2026 ใน worktree แยกจาก remote `main`
  `c2777a8` ที่ตรวจแล้ว: dependency fixes, modular FCM และ Blueprint/tests/docs
  โดยคง Mobile/admin/CI/ElevenLabs/Gemini ปัจจุบัน ไม่มี migration ใหม่
  ปรับโครงสร้าง local ให้ตรง Starter/main/manual และ Basic 256 MB/1 GB/
  PostgreSQL 18 แล้ว ผล API 2,305 tests (`--maxWorkers=2`), typecheck/build/Prisma และ clean install
  ผ่าน; audit รวม optional dependencies เหลือ 0 findings ส่วน DB integration
  18 tests ข้ามในรอบก่อน deploy ต่อมาตรวจบน PostgreSQL 18.1 local fixture แยก
  ผ่าน 18/18 ทั้ง UTC/Asia/Bangkok และ API เต็มผ่าน 2,323 tests ไม่มี skip
  ล้างข้อมูลจำลอง/ปิด cluster แล้ว Predeploy อ่าน live DB/environment พบ Social `postpeer`
  ต่าง YAML `disabled` จึงรักษา Dashboard flags และ manual deploy เฉพาะ SHA
  ที่ตรวจแล้ว โดยรอบ deploy เดิมไม่ sync Blueprint/merge `main`
  ส่งมอบ source `0a43e7b` เป็น Live
  บน Staging deploy `dep-dbbmva3bc2fs73bnpemg` แล้ว instance ใหม่ยืนยัน SHA,
  Node 22.23.3, health/ready 200 และ 20 migrations ไม่มี pending;
  Node 26.12.0 เป็นข้อมูลก่อน deploy Provider/device E2E ยังต้องตรวจต่อ
  ไม่ใช้ checkout เก่าที่มีงานค้างเป็นชุดปล่อย
  ภายหลังผู้ใช้อนุมัติ main/push จึงรวม runtime และเอกสารผล DB เข้า `main`
  แล้ว โดยใช้ `[skip render]` กับ commit เอกสารสถานะ ไม่ deploy ซ้ำหรือเปลี่ยน
  บริการที่ Production user-suspended / Staging auto-deploy off
  รายละเอียดและสถานะผลตรวจอยู่ใน [Staging delivery](docs/STAGING.md)
- `render.yaml` จัดการ Production (`postdee-api` และ `postdee-postgres`)
- `render.staging.yaml` เป็น Blueprint แยกสำหรับ Staging แบบต้นทุนต่ำ และต้องใช้
  database, R2 bucket, Firebase project, RevenueCat webhook และ PostPeer account
  ชุดทดสอบเท่านั้น
- ขั้นตอนและข้อจำกัดค่าใช้จ่ายอยู่ใน `docs/STAGING.md` ปัจจุบันสร้างทรัพยากร
  Staging บน Render แล้ว, `/health` ผ่าน และ Android Debug ใช้ Firebase project
  แยกพร้อมผ่าน Google Sign-In → Firebase token → Staging API บน Emulator แล้ว
  RevenueCat Test Store/offering/webhook ตั้งค่าแล้ว และทั้ง purchase กับ true
  Restore/resync E2E ผ่านบน Android Emulator ด้วย Firebase UID หลัง deploy backend
  และตั้ง `REVENUECAT_REST_API_V1_KEY` ใน Render Staging (เป็นราคาทดสอบและไม่มีการ
  เรียกเก็บเงินจริง) ฝั่ง RevenueCat มี Play Store app, Starter/Pro products,
  entitlements, default offering และ production Android public SDK key แล้ว พร้อม
  signed AAB สำหรับอัปโหลด แต่ Play Console app/subscriptions, internal testing,
  service credentials และ Google Play purchase จริงยังทำไม่ได้จนกว่าจะยืนยันสิทธิ์
  ด้วยมือถือ Android จริง; Emulator ใช้ยืนยันขั้นตอนนี้ไม่ได้
- Render Staging ติดตาม branch `main` แล้ว บันทึกการทดสอบเดิมระบุว่าการอัปโหลด
  R2 จากแอปผ่านและเคยตั้ง `GEMINI_API_KEY`/`ELEVENLABS_API_KEY` ชุด Staging
  รอบเดิมที่ส่งวิดีโอ 38 MB ทั้งไฟล์หยุดที่ transcription เพราะเกินขนาดไฟล์ของ
  provider โดยโควตาไม่เปลี่ยน โค้ดปัจจุบันจึงแยกเสียง M4A ขนาดเล็กก่อนอัปโหลด;
  ผลดังกล่าวเป็นประวัติของ AI editing ที่ยกเลิกแล้ว ไม่ใช่งาน E2E ที่ต้องเปิดใช้ใหม่
  ส่วน AI captions จากคลิปยังใช้ตัวแยกเสียงนี้ในเส้นทางปัจจุบัน

## Backend Runtime Dependency Boundary

GitHub CI installs all optional packages because native build and test tools use
platform-specific optional binaries. Its production audit excludes optional
packages that are not part of the PostDee runtime. Render completes the build
and Prisma migration first, then prunes development and optional packages before
starting the API. PostDee uses `firebase-admin` for Auth and FCM only; the
optional Firestore and Google Cloud Storage clients are not shipped in the
running service. Video storage continues to use Cloudflare R2.

The lockfile resolves Firebase Admin's compatible `@fastify/busboy` dependency
to `3.2.3`, including fixes for the multipart parser advisories
`GHSA-xjh9-v7x6-24jw` and `GHSA-x8mw-p69m-v3mx`. CI continues to reject high
severity findings in the production dependency audit.

The compatible Express dependency `proxy-addr` is locked to `2.0.8` to patch
`GHSA-jqcg-44mw-7w3h`. Express trusts two forwarding hops (`trust proxy = 2`),
the chain measured on Render. A dependency regression covers the advisory's
mapped-IPv6 subnet case, and a global rate-limit integration test verifies that
neither a changing edge address nor a forged forwarded prefix changes the
caller's bucket.
The 2026-10-05 pre-merge audit recorded no high/critical findings and four
moderate findings in `docs/superpowers/plans/2026-10-05-profile-link-simpler-ui.md`.
That is a historical result; current candidate dependency checks are recorded
separately in `docs/STAGING.md`.

## Legacy AI Editing Runtime Reference (retired)

The following notes describe retired compatibility code and historical test
results, not current product capabilities or release requirements. Since
2026-10-05 this flow is absent from mobile navigation and package marketing.
Every `/ai-edits/*` request returns `410 AI_EDITING_RETIRED`. The editing code
on both sides and the `AI_EDITING_ENABLED` rollback switch were deleted on
2026-11-29. AI captions remain active; the audio and visual extraction they
share lives in `apps/mobile/lib/features/uploader/caption_media/`, and the
cover editor's timeline in `apps/mobile/lib/features/uploader/cover_video_timeline.dart`.

- Both `render.yaml` and `render.staging.yaml` set
  `TRANSCRIPTION_PROVIDER=elevenlabs`, `EDIT_PLAN_PROVIDER=gemini`, and
  `GEMINI_EDIT_PLAN_MODEL=gemini-3.5-flash-lite`. ElevenLabs Scribe v2
  produces timed Thai transcripts; Gemini 3.5 plans from the full visual proxy
  and transcript with structured JSON and provider-default sampling (no
  explicit `temperature`); deterministic PostDee rules are the final fallback.
  Groq is not selectable in runtime configuration.
- Transcript gaps are silence candidates only. The Android/iOS client confirms
  each candidate against the source waveform before rendering; failed or
  ambiguous verification keeps the original audio. The verifier uses FFmpeg
  `silencedetect`, keeps only padded intersections away from source edges and
  protected speech, and passes those verified ranges through preview, review,
  subtitle re-render, and export. Local retry does not transcribe, upload, call
  `/ai-edits/prepare`, or consume another AI-edit minute. A successful probe
  with no safe range is shown separately from a probe failure.
- The retained color-only compatibility path renders original-duration edits
  locally for Pro users and does not consume AI editing minutes. It does not
  extract audio, upload media, or call `/ai-edits/prepare`; the seller-facing
  setup card is now hidden. Colour plus shortening or any audio-dependent
  capability keeps the normal API path. Unknown enabled capabilities fail
  closed before either route starts side effects.
- Fresh device measurements for output codec, FPS, file size, audio peak, and
  A/V sync remain a release gate. The local colour-only path now has one exact
  Pixel 8 export measurement, but the API-dependent matrix is blocked and the
  repository does not claim the renderer acceptance checks are complete.
- The verified Tasks 3–8 implementation is committed locally in `43fa6e0`.
  Task 9 Steps 1–5 are complete, with exact deployed Staging SHA/health and the
  fresh APK/fixture hashes recorded. Step 6 is `BLOCKED`: a new 30-day,
  Speech-to-Text-only Staging key was installed and deployed on the unchanged
  code SHA, but `target-30` still failed closed with upstream HTTP 401 at 21:57
  ICT, without output or PostDee quota use. ElevenLabs showed 9,994/10,000
  workspace credits used (6 remaining), so provider-side quota exhaustion is
  the leading diagnosis; the upstream response detail was not available to
  prove the exact cause. Colour-only local render/export evidence passed
  without consuming quota, while direct zero-upload/prepare log evidence
  remains pending.
  Remaining matrix rows are open.

## Backend

Path: `apps/api`

Current backend pieces:

- `GET /health`
- Mock-safe route implementations for uploads, posts, captions, templates,
  and billing; the legacy analytics summary route returns `410 ANALYTICS_RETIRED`
- In-memory stores for local posts, templates, and single-process publish queue testing
- Optional BullMQ publish queue adapter selectable with `PUBLISH_QUEUE=bullmq`
- Optional Cloudflare R2 video storage adapter selectable with `VIDEO_STORAGE=r2`, including signed upload and signed download access scaffolds
- Optional Gemini caption adapter selectable with `CAPTION_PROVIDER=gemini`
- ElevenLabs Scribe v2 adapter selectable with
  `TRANSCRIPTION_PROVIDER=elevenlabs`; brand-name keyterms are opt-in because
  the provider charges extra for keyterm prompting
- Legacy S3/OpenAI adapters remain available with `VIDEO_STORAGE=s3` and `CAPTION_PROVIDER=openai`
- Mock/Firebase auth middleware selectable with `AUTH_PROVIDER=firebase`
- RevenueCat webhook receiver for Starter, Pro and Business subscription
  entitlements, each sold monthly or yearly
- Authenticated RevenueCat subscriber resync for reconciling restored purchases
- Legacy `POST /billing/store/verify` route (its direct Apple App Store / Google Play verifier scaffold was removed on 2026-12-16; outside local mock billing it answers `501`)
- Store notification handler that updates paid entitlement state for known verified store purchases
- Mock publish worker scaffold for the `publish-posts` queue
- Prisma schema for users, posts, platform publishing records, saved templates, and subscriptions
- Prisma schema and repository for persistent real-clip AI caption usage
  counts
- `.env.example` with required environment variables

Run backend checks:

```powershell
cd apps/api
npm.cmd install
npm.cmd run prisma:generate
npm.cmd run typecheck
npm.cmd run test
npm.cmd run build
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npm.cmd run prisma:validate
```

After changing the public Store link pages (themes, templates, renderer,
fonts or their security headers), also open every design in real browsers
with Playwright and axe-core; see
[docs/STORE_LINK_BROWSER_CHECKS.md](docs/STORE_LINK_BROWSER_CHECKS.md). This
check runs locally and is not part of CI.

```powershell
cd apps/api
npm.cmd run check:store-link-pages:install
npm.cmd run check:store-link-pages
```

Prepare a local PostgreSQL database after `DATABASE_URL` is set:

```powershell
cd apps/api
npm.cmd run prisma:generate
npm.cmd run prisma:migrate:dev
npm.cmd run prisma:seed
```

The seed command upserts the mock auth user from `MOCK_USER_ID`, `SEED_USER_EMAIL`, and `SEED_USER_DISPLAY_NAME`.

Start the backend in development:

```powershell
cd apps/api
npm.cmd run dev
```

The API listens on port `4000` by default.

Start the publish worker scaffold after Redis is available and `PUBLISH_QUEUE=bullmq`, `POST_STORE=prisma`, and `DATABASE_URL` are configured:

```powershell
cd apps/api
npm.cmd run worker:publish
```

The worker defaults to mock platform publishing for local work; configured
PostPeer and R2/S3 adapters provide real publishing and cleanup. Prisma-backed
publishing retains `PlatformPublish` delivery records for post status and
account cleanup; the retired analytics summary no longer reads them. It claims posts with `QUEUED -> PUBLISHING` before calling external publishers, skips jobs for posts that are already running or finished, skips stale scheduled jobs whose `runAt` no longer matches the post's current schedule, and treats optional R2/S3 cleanup failures as best-effort cleanup results instead of changing a successfully published post to failed. The Production Blueprint uses one API instance with `PUBLISH_QUEUE=memory` and its in-process scheduler; Redis/BullMQ and a separate worker are optional deployment paths. The existing `FACEBOOK_REELS` value always sends PostPeer `platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`, preserving `PUBLISH|PAGE_DRAFT` and optional `isAiGenerated`. Facebook requires a video and never falls back to a Page feed video; real-account E2E remains pending.

PostPeer `202 pending/publishing` responses are polled through
`GET /v1/posts/{postId}` for roughly two minutes. A platform is marked
`PUBLISHED` only when PostPeer returns a real platform URL or id; the backend no
longer invents an external id. Only errors explicitly known to be safe may be
retried. An uncertain provider outcome fails closed with instructions to check
the platform before trying again, so a retry cannot silently create a duplicate.

### Backend API

The API defaults to mock-safe/local adapters. When explicitly configured, it
can call real R2, Gemini, ElevenLabs, Firebase, PostPeer, and RevenueCat services.
Having an adapter in code does not mean its provider-level production test has
passed; see `docs/GO_LIVE.md` for the current activation checklist.

The examples below cover selected routes. [API.md](API.md) is the full API
contract, including social connections (`/social-connections/*`), store-link
publication (`/link-in-bio`, `/link-in-bio/publish`) and public pages (`/p/:slug`,
or `/<slug>` on the optional short-link host),
support chat and service status (`/support/chat/*`, `/support/status`), the
private admin console (`/admin`, `/admin/api/*`), account deletion/readiness
(`/account`, `/account/deletion-readiness`, `/account-deletion`), the age
self-declaration record (`/account/age-confirmation`), push devices
(`/devices`), and AI caption quota (`/captions/quota`).

#### `GET /health`

Returns service status.

```json
{
  "status": "ok",
  "service": "postdee-api"
}
```

#### `GET /publishing/readiness`

Authenticated configuration preflight for new social posts. A `200` response
with `{ "status": "ok", "acceptingPosts": true,
"platformSettingsVersion": 1 }` means that this API process is not configured
with `SOCIAL_PUBLISHER=disabled` and accepts the Phase 2 settings contract. It
does not probe
PostPeer, object storage, the publish queue, or the signed-in user's connected
accounts, and it is not provider-level readiness evidence.

Roll out this contract API-first: apply the Prisma migration, deploy the API,
and verify `platformSettingsVersion: 1` before releasing Mobile that sends
per-platform settings. The version is an operational compatibility signal, not
a provider-health check; current Mobile also fails closed before upload when the
field is missing, malformed, or lower than `1`.

Both the accepting `200` response and disabled `503` response set
`Cache-Control: private, no-store` so a previous readiness result is not stored
for reuse. This is a defensive response contract; it does not establish that
caching caused any earlier observation.

When publishing is disabled, the route returns `503` with
`SOCIAL_PUBLISHING_UNAVAILABLE`. Current mobile clients call this endpoint
before uploading media and show a Thai unavailable message.
`POST /posts`, `PATCH /posts/:id`, and `POST /posts/:id/publish-now` repeat the
same authoritative gate in case the configuration changes after the preflight;
`DELETE /posts/:id` remains available so an existing queued post can still be
canceled.

#### `GET /auth/me`

Returns the current scaffold auth user. With `AUTH_PROVIDER=mock`, the API uses `MOCK_USER_ID` by default and supports development headers such as `x-postdee-user-id`, `x-postdee-email`, `x-postdee-display-name`, `x-postdee-phone-verified`, and `x-postdee-phone-number`.
`AUTH_PROVIDER=mock` is for local development only; startup rejects it when
`NODE_ENV=production`.

Response:

```json
{
  "status": "ok",
  "user": {
    "id": "local-dev-user",
    "provider": "mock"
  }
}
```

#### `POST /uploads`

Creates upload metadata and returns a temporary object key; local mock storage
keeps this flow provider-safe during development.
This route requires the current authenticated user. In local mock mode, the
mobile app sends `x-postdee-user-id`; in Firebase mode, it sends a bearer token.

Request:

```json
{
  "fileName": "demo reel.mp4",
  "contentType": "video/mp4",
  "sizeBytes": 12345678,
  "width": 1080,
  "height": 1920,
  "uploadProtocol": "multipart-v1"
}
```

Response includes `upload.videoS3Key`, the existing legacy field name for the temporary object key that can be passed to `POST /posts`. New upload keys are scoped to the authenticated user, for example `uploads/<user-id>/<upload-id>/<file>`.
For generic video uploads, provided `width` and `height` may describe any
orientation (since 2026-11-22). Generic image uploads must still be vertical
9:16, such as `1080x1920`. AI caption clip uploads use the explicit
`"purpose": "ai-caption-video"`: an `.mp4` file with `video/mp4` can have any
aspect ratio. Mobile retains known source dimensions, so `1080x2400` (9:20)
can be analyzed without changing its metadata. Dimensions may be omitted
together; when supplied, both must be positive finite integers.

Posting accepts any orientation. Mobile sends each destination the
highest quality it accepts, at most 1080p class: a 1440p or 4K clip is
encoded once as a 1080p-class file that every channel shares, YouTube
included, because short videos are shown at about 1080p and a 4K file
takes far longer to prepare and upload (owner decision 2026-12-02; the
website still uploads the original as it is). Mobile makes at most two
extra files:
- A 1080x1920 black-bar copy for Facebook Reels (any clip that is not 9:16)
  and YouTube Shorts (landscape clips).
- A 1080p-class copy for Instagram or Facebook when the clip is more than
  they accept (for example 120 FPS or above 25 Mbps).

Source frame rates up to 60 FPS are kept. `POST /posts.platformVideoS3Keys`
tells the worker which file goes where. See ARCHITECTURE.md, "Per-destination
video files".
The backend rejects uploads above `UPLOAD_MAX_SIZE_BYTES` (default `524288000`, or 500 MiB).

This additive upload purpose is Live in Staging API `9f0b729`. Other environments
must deploy the API before the new mobile build; no database migration is
required for this purpose. An older API ignores the unfamiliar purpose and still
rejects known non-9:16 dimensions.

New mobile clients opt in with `"uploadProtocol": "multipart-v1"`. In `dual`
or `multipart` mode, the response contains an opaque session `id`,
`partSizeBytes`, `partCount`, and `sessionExpiresAt`. The client requests each
part URL just in time from `POST /uploads/:uploadId/parts/:partNumber`, uploads
that exact byte range, and sends the returned ETags to
`POST /uploads/:uploadId/complete`. Since 2026-12-02 the app sends up to three
parts at once (`multipartPartConcurrency`); a cancel or a part that fails for
good stops the others and aborts the session. A managed `videoS3Key` can be used by
`POST /posts` only after the session reaches `COMPLETED`; status and abort are
available through `GET /uploads/:uploadId` and `DELETE /uploads/:uploadId`.
Ambiguous completion responses are polled with bounded backoff, and the API can
reconcile a `COMPLETING` session by checking the completed R2 object's exact
size before marking it `COMPLETED`. A completion that R2 rejects, or a
`COMPLETING` session whose object still does not exist two minutes after the
completion started, goes back to `UPLOADING`, so it can be completed again or
aborted (`409 UPLOAD_COMPLETION_FAILED` reports the rejection).

`UPLOAD_PROTOCOL_MODE` defaults to `legacy`, so existing clients still receive
the original signed `PUT` fields (`uploadUrl`, `uploadMethod`, `uploadHeaders`,
and `uploadExpiresAt`). Staging uses `dual`: opted-in clients use managed
multipart while older clients keep working. The legacy URL is a replay risk
and cannot be revoked by account deletion, so the Production Blueprint uses
strict `multipart` since 2026-10-25; no legacy build was distributed for
Production.

#### `POST /captions/generate`

Generates a local Thai affiliate caption template from 1 or 2 keywords. This route requires a paid plan, either Starter or Pro, limits each keyword to 80 characters, and consumes the same monthly AI caption generation quota used by paid caption features.

Current product direction: AI captioning should start from a selected real
clip. Starter uses audio-only understanding, while Pro can combine audio with
selected visual frames. The app should let AI detect the spoken language and
best caption direction from the clip automatically; if a seller wants a
different language, market, or style, they can write that in optional guidance.
The keyword endpoint remains a temporary scaffold and should not be the main
paid package promise.

Request:

```json
{
  "keywords": ["กันแดด", "ผิวใส"]
}
```

Response includes `caption`, `hashtags`, `[ใส่ลิงก์ Affiliate ที่นี่]`, and the remaining monthly `quota`.

If the authenticated user is Basic, the API returns `402` with code `PRO_REQUIRED`. If the monthly caption quota is exhausted, it returns `429` with code `AI_CAPTION_QUOTA_REACHED`.

#### `POST /captions/generate-from-clip`

Generates the new mock-safe real-clip AI caption package after a clip is
selected. This route accepts exactly one of `videoS3Key` or `audioS3Key`,
optional `guidance`, optional `writingStyle`, optional `selectedFrameKeys`, and
optional `deleteAfterUse`.
The mobile upload flow sends `deleteAfterUse: true` for AI-only clip/audio/frame
uploads so the backend attempts
R2/S3 cleanup after the caption request. The route also checks that media keys
belong to the authenticated user and reserves monthly quota before calling the
AI provider.

AI caption generation uploads the selected clip or its extracted audio and
optional Pro frames to configured storage/providers and may consume mobile data.
Existing Starter/Pro access, owner checks and generation quota remain unchanged.
This fix has not performed real remote user uploads, provider generation or paid
state changes; production generation remains unverified.

- Starter retains the historical `AUDIO_ONLY` mode and 50 caption credits/month.
- Pro retains `AUDIO_WITH_FRAMES`, adds up to three selected frames, and has
  120 caption credits/month. Both modes receive the whole MP4 when it fits the
  15,000,000-byte clip budget. For a larger clip, Mobile extracts temporary M4A
  audio, uploads it with `purpose: "ai-edit-audio"`, and sends `audioS3Key`;
  the extracted audio must fit the same budget. Pro can still add selected frames.
  This is a transport fallback, with no package or mode-enum change.
- The clip budget is not a total-request guarantee: frames, base64 expansion
  and other request fields can still exceed the provider's inline budget and
  cause fallback. Legacy `videoS3Key` clips above the clip budget, up to the
  existing 200 MiB media ceiling, return the local template without downloading
  the whole clip. Deploy this API before distributing Mobile that sends
  `audioS3Key`; older Mobile requests remain compatible. The release plan is in
  `docs/superpowers/plans/2026-10-27-security-staging-delivery.md`.
- Standard generate/change requests cost one credit and Smart requests two,
  regardless of how many channels are selected (2026-11-11). An installed
  client's former per-channel quote is still accepted but charged the lower
  price. The API atomically reserves the full
  cost, using monthly quota before nonexpiring add-on credits.
- The current scaffold returns caption options, hooks, hashtags, SEO keywords,
  a search title, auto language/market context, source mode, and remaining
  quota.
- Local development can keep usage in memory with `CAPTION_USAGE_STORE=memory`;
  production should use `CAPTION_USAGE_STORE=prisma` after the Prisma migration
  is applied.
- In local mode, `TRANSCRIPTION_PROVIDER=mock` returns a safe Thai transcript.
  Production sets `TRANSCRIPTION_PROVIDER=disabled` (since 2026-11-24), which
  builds no speech client and needs no key because Gemini captions read the clip
  directly. With `elevenlabs` (Staging) or legacy `openai`, the server downloads the stored
  clip through signed storage access and sends it to the speech provider.
- The backend does not sample frames; Pro's mobile flow extracts them.

The caption-quality follow-up asks Gemini to ground a natural opening hook and
caption in observed speech, visible actions and legible text. Silent clips must
not invent speech, tutorial steps, product claims or incidental identifiers.
Thai is the prompt default unless actual speech or dominant meaningful text
across the clip clearly establishes another language; brands, account names,
dates and numbers do not override it. Captions use the creator's voice for the
viewer, rather than an analysis summary, in one or two short sentences.
Silent menu navigation should preview only the menus/data actually visible,
without inferred store creation, business setup or promotional benefits.
Visible buttons, plan or link labels do not prove setup, editing, purchase,
scheduling or integrations. Real-clip generation temperature is reduced from
0.8 to 0.4 to discourage speculative claims. Prompt instructions cannot
guarantee accuracy; sellers must review
the result. Gemini hashtags and SEO keywords are normalized and deduplicated,
with at most five each; missing or invalid metadata stays empty instead of receiving
unrelated generic defaults. Hooks remain a separate response field.

Instagram has allowed five hashtags per post since December 2025. When
Instagram Reels is a chosen channel and its caption holds more than five
hashtags (repeats count; digit-only tags, `page#part` and `&#35;` do not),
Mobile shows a non-blocking warning under the shared caption or Instagram's own
caption, repeats it on the review step with a way back to the caption, and shows
it in the caption editor of an existing post. Posting is not blocked, because
the publishing API documents no outcome above the cap; no API field or server
check changes.

Mobile inserts the caption and only hashtags not already present; it does not
append a literal `SEO:` paragraph. Suggested search keywords stay in the collapsed
`คำค้นที่ AI แนะนำ` area for the current screen. Replacing a clip retains existing
caption and guidance and asks for review; applied fallback AI also requires
review. The optional local draft `captionNeedsReview` flag defaults to false in
existing version-3 manifests and persists until `ตรวจแล้ว` or an applied
non-fallback AI result. Ordinary text edits do not clear it. This follow-up adds
no API field, migration, model, retry, quota or publishing-platform change.
Limited direct-provider probes improved the final primary caption but still
returned incorrect silent-language metadata; they do not establish general
quality or deployed API/quota behavior. The local Staging APK is installed;
authenticated caption-screen smoke remains pending at the user's choice, and
this caption patch has not been pushed or deployed.

The subsequent caption-style follow-up is in progress. Optional `writingStyle`
selects tone (`auto`, `friendly`, `playful`, `direct_review`, `soft_sell`), length
(`auto`, `short`, `medium`) and emoji (`auto`, `none`, `light`). Omitted fields
default to `auto`, with no examples; an omitted object keeps legacy requests.
The prompt requests 1–2 sentences for auto/short and 3–4 for medium, without
inventing facts to fill the length. Presets outrank remembered style; examples
are untrusted style data, not clip evidence or instructions. Compliance is not
guaranteed and local fallback retains its existing labeled behavior.

Mobile keeps the selected style and up to three human-edited caption examples
on this device, separately per account. Each stored example is trimmed and
limited to 500 UTF-16 code units. The visible remember-edits switch defaults on;
when off, examples are neither learned nor sent. Clear memory keeps manual
style choices; successful account deletion clears that owner's whole profile.
An example is learned only after editing an applied non-fallback AI caption
for the same account/clip, with review cleared, then tapping Next from caption
to platforms. Progress jumps, draft saves, cancellation, unchanged AI and
fallback do not learn. Style/examples accompany manually requested generation
to the configured AI; there is no cloud style profile or social-history import.

Deploy the additive API support before installing/shipping this mobile feature;
an older API ignores `writingStyle`. Automated checks and the local `089dcb52`
APK build pass. Staging API source `7d568458` is Live; the new APK remains
uninstalled to preserve the open form. Native, real paid AI/style-quality and
live HTTP verification remain pending. Prices, rights, quotas, model/provider
settings, schema and environment remain unchanged; see the chronological audit
follow-up for the exact-source CI and deployment receipt.

#### Removed: `POST /clip-reviews`

The legacy AI Clip Review endpoint is no longer mounted. Requests to
`/clip-reviews` return `404`.

Reason: it overlaps with AI caption from the real clip and made the package
copy confusing. Useful ideas from the old mock review output should move into
AI caption from the real clip or the Pro ElevenLabs + Gemini auto-editing flow.

#### `GET /templates` and `POST /templates`

Stores reusable text templates for the current authenticated user. Template
lists and creates are scoped by `userId`. Since 2026-11-15 the mobile app no
longer offers caption templates; the routes stay for older installed builds and
account deletion (see Retired Features in `AGENTS.md`).

Create request:

```json
{
  "title": "Affiliate disclosure",
  "body": "ลิงก์นี้เป็นลิงก์ Affiliate"
}
```

#### `GET /posts` and `POST /posts`

Stores queued posts in the configured memory/Prisma post store and creates a
publish job in the configured queue.
The mobile publish-draft feature is deliberately outside this API: saving a
draft copies its video, optional cover, and manifest into app-owned Application
Support storage scoped by the signed-in stable user ID (the Firebase UID with
real authentication). It does not create
an API post, upload to R2, contact PostPeer/social platforms, enqueue work, or
consume post quota. Consequently there is no `DRAFT` value in the backend post
status contract and `GET /posts` never returns these local drafts. They are not
synced between devices, although the operating system may include app-owned
files in a device/cloud backup according to its backup settings.

The scaffold can still accept `subscriptionPlan` as a temporary request override
only in local mock development. When `NODE_ENV=production`, the backend rejects
request-body plan overrides and uses the configured subscription store instead.
If no plan is available, the request is treated as `BASIC`.
Posts are scoped to the current auth user. With `AUTH_PROVIDER=mock`, use `x-postdee-user-id` to simulate different sellers during development.
With the memory subscription store, use `x-postdee-subscription-plan: STARTER` or `PRO` to simulate a paid seller.

Create request:

```json
{
  "clientRequestId": "submit_2d7d3b0b7d8e4ec58c0e4d72",
  "caption": "ของดีต้องลอง #ของดีบอกต่อ",
  "videoS3Key": "uploads/local-dev-user/upload-id/demo-video.mp4",
  "coverImageS3Key": "uploads/local-dev-user/cover-upload-id/post-cover.jpg",
  "coverFrameTimeMs": 4200,
  "platforms": ["TIKTOK", "YOUTUBE_SHORTS"],
  "platformSettings": {
    "TIKTOK": { "publishMode": "INBOX_DRAFT" },
    "YOUTUBE_SHORTS": {
      "title": "รีวิวสินค้าชิ้นใหม่",
      "visibility": "private",
      "madeForKids": false,
      "containsSyntheticMedia": false
    }
  },
  "subscriptionPlan": "PRO",
  "scheduledAt": "2026-06-02T10:00:00.000Z"
}
```

Phase 2 keeps the main screen compact: selecting a connected destination reveals
one short outcome summary and a settings button; the detailed controls open in
that platform's sheet instead of placing every platform field on the main form.
The review also names the connected account/channel/page using its display name
or external account id. Mobile fails closed when that identity is missing, a
required setting is incomplete, or the requested outcome cannot be determined;
the seller must refresh or reconnect instead of confirming an inferred target.
The complete explicit settings shapes are:

- TikTok: `INBOX_DRAFT`, or the complete `DIRECT_POST` shape documented in
  `API.md`. Direct requires current creator options, an account revision,
  explicit privacy/interaction/disclosure choices and consent. The old two-field
  `DIRECT_POST`/`SELF_ONLY` shape remains readable only for persisted legacy work.
  Direct is offered only while the server switch `TIKTOK_DIRECT_POST_ENABLED` is
  `true` (code default and Production `false`, Staging `true`). Otherwise the API
  answers `403 TIKTOK_DIRECT_POST_DISABLED`, the worker fails a queued Direct
  Post without calling the provider, and Mobile hides the choice. Turning it on
  in Production still requires provider approval verification and controlled
  publication testing.
- YouTube Shorts: a title (1–100 characters, no `<` or `>`),
  `private|unlisted|public`, the made-for-kids answer, and the answer to "does
  this clip have AI-made images or audio that look real?" (`containsSyntheticMedia`).
  The former PostDee community-guidelines tick was removed on 2026-11-15; the API
  still accepts `communityGuidelinesCertified: true` from older installed apps.
- Instagram Reels: `shareToFeed: true|false`; there is no per-post Private mode.
- Facebook Page Reels: `publishMode: PUBLISH|PAGE_DRAFT`. The user must choose;
  the internal compatibility platform name remains `FACEBOOK_REELS`.

“Save draft in PostDee” and provider drafts are different. A PostDee draft stays
local and has no remote side effect. TikTok `INBOX_DRAFT` and Facebook
`PAGE_DRAFT` run only after Post: they upload media, create a server post, enter
the queue, contact the provider, and consume one post unit for that destination.

The new-post response includes `post` and `publishJob`. If `scheduledAt` is
present, the job status is `SCHEDULED`; otherwise it is `READY`. A replay of a
post that has already advanced beyond `QUEUED` can return the existing `post`
without a job.
For new connected-account posts, the API also saves an immutable internal target
snapshot and revalidates that account before the final database write and again
before the worker calls PostPeer. A disconnected or changed account fails
closed. Provider account ids in `platformTargets` and the provider-level
`providerPostId` are internal and are removed from public post, queue, and
platform-result responses.
Current Mobile stores one stable `clientRequestId` in each local draft. The
first accepted request returns `201`; a matching retry returns the same durable
post with `200` and `idempotentReplay: true`, repairing its missing queue job
when it is still `QUEUED`. A committed key reused for a different publishing
intent—including different platform settings—or one whose original post is
terminal `FAILED`, returns a safe `409`
instead of reporting a new queue success. Legacy requests may omit the field,
but every such call is treated as a new attempt and has no deduplication
guarantee.
After `409 IDEMPOTENT_POST_FAILED` or `409 IDEMPOTENCY_KEY_REUSED`, Mobile keeps
the original local draft and records the block against that draft ID in the
current Upload state, so another Post tap does not upload again. The only way to
submit again from this state is the explicit “เริ่มรายการโพสต์ใหม่” action: it
warns that the old attempt may already exist, requires confirmation, then saves
the same editable content as a new draft with a new request ID while retaining
the original draft for inspection.
One completed upload may back several posts of the same user, each created
with its own `clientRequestId`. Mobile's separate-schedule mode does this: it
sends one `POST /posts` per destination with `<draft request id>:<PLATFORM>`
(for example `submit_<sha256>:TIKTOK`), so a retry of any destination is a
replay of that destination's post, and "เริ่มรายการโพสต์ใหม่" never re-sends a
destination the server already accepted.
An accepted schedule must be strictly in the future and no more than 14 days
ahead for Starter or 30 days for Pro, measured from the server's current time.
The current plan's window applies when creating or rescheduling a post. Existing
accepted schedules keep their original time after this policy change or a plan
downgrade; listing and automatic publishing do not reapply the shorter window.
`videoS3Key` and optional `coverImageS3Key` must come from `POST /uploads` for
the same authenticated user; the backend rejects media keys owned by another
user. `coverFrameTimeMs` stores the selected source-video frame in milliseconds.
Cloud Scheduling requires Starter or Pro, both when a post is scheduled and,
since 2026-10-24, again when it comes due. A scheduled post whose owner is back
on `BASIC` by then is not sent: it becomes `FAILED` with platform reason
`PAID_PLAN_REQUIRED`, its units stay used, and the usual failure push is sent
(see
[`2026-10-24-scheduled-post-plan-check.md`](docs/superpowers/plans/2026-10-24-scheduled-post-plan-check.md)).
The `BASIC` path supports
real-time posting only after phone verification, and only from its one-time
free welcome credits: 5 post units and 5 AI caption credits, usable for 30
days from the first time the server sees the member on Basic with a verified
phone, once per phone number and once per account, never refilled (owner
decision 2026-12-07; it was 3 post units every month). The server keeps a keyed
one-way code of the phone number (`FreeWelcomeGrant`), not the number, after
account deletion so the same number cannot claim again; the contract is in
`API.md`. Starter is limited to 120 post units per month, and Pro is limited
to 250 post units per month. A post unit is counted per selected platform, so
one video posted to four platforms uses four units. Repeated platform values
are collapsed, and the quota check plus post insert is atomic. `scheduledAt`
must be a valid future RFC 3339 timestamp with `Z` or an explicit `±HH:mm`
timezone, and stay within the current plan's window (Starter 10 days, Pro 15, Business 30
since 2026-12-09). The API rejects
impossible calendar dates and normalizes accepted offsets to UTC.

When `SOCIAL_PUBLISHER=disabled`, `POST /posts` returns
`503 SOCIAL_PUBLISHING_UNAVAILABLE` before managed-upload readiness checks,
subscription/quota reads, post persistence, or queue enqueue. The mobile
preflight normally prevents the media upload too, but an old client or a race
between preflight and submit can already have uploaded an object; that orphan
must be handled by the normal temporary-media cleanup policy.

Post creation is database-first: the durable owner-scoped `QUEUED` row remains
when queue enqueue returns `503 PUBLISH_QUEUE_UNAVAILABLE`, and a retry with the
same supplied request ID repairs the queue without a second post/quota charge.
The draft now persists completed remote video/cover keys with a stable source
media fingerprint before submitting the post. A matching retry reuses them;
changing the clip or cover conflicts with an already accepted request and keeps
the draft. Pre-upgrade uncertain drafts without upload receipts cannot infer
the old media safely; check the existing post before explicitly starting anew.
Interrupted pre-submit uploads still need a verified R2 lifecycle rule.
Since 2026-10-24 the scheduler retires unfinished managed multipart sessions:
every 10 minutes it aborts the R2 upload of up to 25 sessions that expired more
than five minutes ago and marks them `ABORTED`. Completed objects that never
reached a post, and R2 multipart uploads with no session row, still rely on
that lifecycle rule. See
[`2026-10-24-upload-session-sweeper.md`](docs/superpowers/plans/2026-10-24-upload-session-sweeper.md).

Mobile bounds each ordinary JSON request to 20 seconds from authentication
refresh through connection and response-body completion. AI transcription,
prepare, planning, and caption-generation POST requests allow 120 seconds.
Legacy file PUTs and each multipart part PUT follow progress: they time out
only after 60 seconds with no body bytes moving, or 180 seconds (or as long as
the body took) without an answer after the last byte; on the website a part
allows 180 seconds per part in flight. A local
`API_REQUEST_TIMEOUT` (`ApiException` status `408`) aborts a pending HTTP request
or cancels its response-body subscription. It does not prove that server work
was canceled: Mobile retains the draft and original `clientRequestId`, and does
not automatically retry `POST /posts`. These durations are injectable in tests.

#### `POST /posts/:id/publish-now`

Moves an authenticated user's still-queued scheduled post into the ready queue
without pretending that the scheduled time is the current time. The route is
owner-scoped, returns `404 SCHEDULED_POST_NOT_FOUND` when the post is missing or
no longer an editable schedule, and returns `503 PUBLISH_QUEUE_UNAVAILABLE` if
the queue replacement fails. It first clears the exact persisted schedule with
a compare-and-set, then replaces the job; failure conditionally restores the
original schedule only if no newer state has advanced. It also returns
`503 SOCIAL_PUBLISHING_UNAVAILABLE` before reading or changing the post when
social publishing is disabled.

#### `GET /queue/jobs`

Lists publish job placeholders created by `POST /posts` for the current
authenticated user.

Response:

```json
{
  "status": "ok",
  "jobs": [
    {
      "id": "mock-job-id",
      "queueName": "publish-posts",
      "postId": "mock-post-id",
      "platforms": ["TIKTOK", "YOUTUBE_SHORTS"],
      "runAt": "2026-06-02T10:00:00.000Z",
      "status": "SCHEDULED",
      "createdAt": "2026-06-01T00:00:00.000Z"
    }
  ]
}
```

#### `GET /analytics/summary?range=30d`

Retired on 2026-11-01. Authentication is still required. Every authenticated
request returns `410 ANALYTICS_RETIRED`, regardless of plan or `range`, without
reading subscription entitlements or analytics metrics. See `API.md` for the
compatibility error response.

#### `GET /billing/subscription`

Returns the current authenticated user's plan status and feature flags for the mobile Home screen.

The 2026-10-26 shop-link change adds `subscription.maxProfileLinks` from
the current effective plan: Basic 2 / Starter 7 / Pro 20, including valid active
trial access. Existing subscription fields and social-post/AI accounting are
unchanged; deploy this additive API and its publish gate before new Mobile.

Basic response example:

```json
{
  "status": "ok",
  "subscription": {
    "userId": "local-dev-user",
    "plan": "BASIC",
    "maxProfileLinks": 2,
    "status": "INACTIVE",
    "monthlyPostLimit": 0,
    "usedPostsThisMonth": 0,
    "remainingPostsThisMonth": 0,
    "phoneVerified": false,
    "requiresPhoneVerification": true,
    "canUseFreePostQuota": false,
    "canSchedule": false,
    "canUseAiCaptions": false,
    "canUseAnalytics": false,
    "canUseAiAudioReview": false,
    "canUseAiVideoReview": false,
    "freeWelcome": {
      "postUnits": 5,
      "aiCaptions": 5,
      "days": 30,
      "status": "PHONE_REQUIRED",
      "startedAt": null,
      "expiresAt": null,
      "remainingPostUnits": 0,
      "remainingAiCaptions": 0
    }
  }
}
```

Since 2026-12-07 `freeWelcome` is present for every plan (`NOT_APPLICABLE` on a paid plan or trial). After phone verification the first request starts the one-time grant: status `ACTIVE` for 30 days, `monthlyPostLimit` and `monthlyAiCaptionLimit` `5`, `remainingPostsThisMonth` the welcome post units left, `canUseFreePostQuota` and `canUseAiCaptions` `true`. When the grant ends the status is `EXPIRED` (or `PHONE_ALREADY_USED` when the number already had a grant on another or a deleted account) and those limits are `0`. `API.md` holds the full contract.
Starter response sets `plan` to `STARTER`, `status` to `ACTIVE`,
`monthlyPostLimit` to `120`, `maxProfileLinks` to `7`, enables AI captions and
scheduling.
Pro response sets `plan` to `PRO`, `status` to `ACTIVE`, `monthlyPostLimit` to
`250`, `maxProfileLinks` to `20`, enables scheduling and the higher
AI caption tier.
Compatibility analytics and AI review flags remain present for older clients,
but stay `false` for every plan and must not appear in package copy.

If the current-plan lookup fails, Mobile disables new purchases until a
successful reload; retry and Restore remain available. A completed store
purchase whose PostDee confirmation fails is shown as awaiting confirmation,
not as a failed purchase. Receipt verification or subscription reads can be
retried without buying again, and paid benefits require backend confirmation.
The pending receipt/read state stays in memory for the same stable signed-in
UID when the paywall is reopened. Sign-out or account changes clear it and
reject stale results. An app restart requires Restore; receipts are not
persisted locally by this cache.

#### `POST /billing/revenuecat/webhooks`

Receives RevenueCat subscription lifecycle events when `BILLING_PROVIDER=revenuecat`.
The webhook requires `Authorization: Bearer <REVENUECAT_WEBHOOK_AUTH_TOKEN>`.
RevenueCat `app_user_id` must match the PostDee user id, which should be the
Firebase uid in production. The backend maps RevenueCat product ids (monthly or
yearly, for example `postdee_pro_monthly` and `postdee_pro_yearly`) or, for an
unknown product, entitlement ids to Starter, Pro or Business, then updates the
configured subscription store. With the server REST key configured, plan and
billing-period changes are resolved from a fresh subscriber snapshot; see
"Subscription products and billing periods" in `API.md`.

Request shape:

```json
{
  "event": {
    "id": "event-id-from-revenuecat",
    "type": "INITIAL_PURCHASE",
    "app_user_id": "firebase-user-id",
    "product_id": "postdee_pro_monthly",
    "entitlement_ids": ["pro"],
    "environment": "PRODUCTION",
    "store": "PLAY_STORE",
    "event_timestamp_ms": 1780444800000,
    "expiration_at_ms": 1780531200000
  }
}
```

Active purchase and renewal events activate the mapped plan. `EXPIRATION`
removes paid access. `SUBSCRIPTION_PAUSED` and `BILLING_ISSUE` keep access
until the paid period expires. `CANCELLATION` (renewal turned off, or a store
refund) and `REFUND_REVERSED` are settled from a fresh subscriber snapshot when
`REVENUECAT_REST_API_V1_KEY` is set, so a refund ends access at once; without
it they change nothing and a refunded plan lasts until it expires. Actionable events
require `id` and `event_timestamp_ms`; the per-user cursor and subscription
change are atomic, so retries and older events cannot overwrite newer state.

Subscription webhooks and subscriber resync enforce
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT` (`PRODUCTION` by default). Production
accepts only verified App Store/Play Store purchases. Sandbox and Test Store
access requires an isolated server configured as `SANDBOX`; missing purchase
provenance cannot grant paid access. Mismatched subscription lifecycle webhooks
are acknowledged with HTTP 202 without changing access or the ordering cursor.

RevenueCat promotional grants do not unlock paid access. A fresh resync with
only promotional entitlements lacking verified purchase provenance cancels the
matching RevenueCat subscription. Use PostDee's audited admin-console trial
flow instead; an independent valid admin trial remains available.

`TRANSFER` re-reads both source and destination subscribers for existing active
PostDee users, then reconciles each through the same durable per-user cursor.
It does not grant from the transfer payload alone or create unknown users.
Provider errors or snapshots older than the transfer return a retryable error
without guessing a cancellation. See the
[Batch 1 rollout and validation plan](docs/superpowers/plans/2026-10-23-billing-security-batch1.md).

#### `POST /billing/revenuecat/resync`

Reconciles the authenticated Firebase user's subscription. Explicit mobile
Restore calls RevenueCat `restorePurchases` first; this server endpoint does not
require SDK Restore. The backend reads the RevenueCat subscriber
with the server-only `REVENUECAT_REST_API_V1_KEY`, prefers Pro when both paid
entitlements are active, and updates the configured subscription store. If
RevenueCat has no active entitlement, only the matching RevenueCat-backed local
subscription is deactivated. An active but unmapped entitlement returns a safe
configuration error without removing existing access.
Clients must not send or choose another RevenueCat app user id; the route always
uses the authenticated PostDee user id.

In the implemented AI preflight, only a successful initial subscription GET
denying AI access, with RevenueCat enabled, triggers one
authenticated server resync per Generate action, then a fresh subscription GET.
That second GET is authoritative; the resync reply's plan is ignored. Paid users,
disabled RevenueCat and a failed initial GET do not trigger extra resync calls.
Failures keep the paid gate closed and show a Thai rights-verification error;
the user can retry manually. This adds no SDK Restore, purchase or free grant,
and keeps owner/source guards, Pro frames, Starter mode and quota unchanged.
Automated checks pass; the exact-source Staging APK is built and installed.
Native Free/denied gating and button usability pass. Live HTTP sequencing and
active-paid reconciliation/generation remain unverified, as recorded in the
audit plan.

Subsequent authorized Staging delivery on 2026-10-09 pushed source `c8e463d`
on the audit branch. Exact-source CI `37918977276` passed both jobs, and Render
deploy `dep-db4ccku0tbcc73dtlasg` is Live. The installed `24266aa` APK has the
same runtime; the intervening changes are documentation only. This delivery
keeps the paid AI/HTTP-trace limits above and leaves `main` and Production
unchanged. The chronological delivery receipt is in the audit plan.

The subscriber response's `request_date_ms` and webhook `event_timestamp_ms`
share one per-user serializable ordering cursor. Older or equal snapshots/events
are acknowledged without overwriting newer state. If `request_date_ms` is
absent, local API receipt time is used; synchronized server clocks are required
because skew can temporarily suppress a legitimate webhook as apparently old.

This route is not operational in an environment until the current backend is
deployed and its RevenueCat REST API v1 secret is configured. Provider failures
return an error without downgrading the existing plan.

#### `POST /billing/store/verify`

Legacy direct Apple/Google store verification route (the verifier scaffold code
was removed on 2026-12-16 and remains in git history). With a verifier it
verifies a Starter or Pro subscription purchase from the mobile store flow and
activates the matching plan for the authenticated user based on `productId`. In
`BILLING_PROVIDER=mock`, `provider` is `mock-store`. The server entry point
(`src/server.ts`) injects no Apple/Google verifier, so with
`BILLING_PROVIDER=store` the route answers `501 STORE_VERIFIER_NOT_CONFIGURED`
outside production, and with `NODE_ENV=production` the API refuses to start.
Production billing should use RevenueCat instead of this custom
store verifier.

Request:

```json
{
  "platform": "ANDROID",
  "productId": "postdee_pro_monthly",
  "purchaseToken": "google-play-purchase-token"
}
```

Use `productId: "postdee_starter_monthly"` for Starter 199 THB/month and `productId: "postdee_pro_monthly"` for Pro 299 THB/month (Thailand reference prices). This legacy path is monthly-only; yearly products are sold only through RevenueCat. For iOS, send `platform: "IOS"` with `transactionId`. When the App Store verifier decodes `originalTransactionId`, the backend uses it as the durable Apple billing id so renewal notifications can match the same subscription even when later transaction ids change.

Response includes the verified store purchase metadata and the activated subscription:

```json
{
  "status": "ok",
  "purchase": {
    "provider": "mock-store",
    "platform": "ANDROID",
    "productId": "postdee_pro_monthly",
    "verifiedAt": "2026-06-04T00:00:00.000Z"
  },
  "subscription": {
    "userId": "local-dev-user",
    "plan": "PRO",
    "status": "ACTIVE"
  }
}
```

#### `POST /billing/mock-success`

Activates the Starter or Pro plan for the authenticated mock user. This endpoint exists only for local scaffold testing before real Apple/Google store receipt verification is connected.
It is disabled when `NODE_ENV=production` or when real store billing mode is enabled.
Startup also rejects `BILLING_PROVIDER=mock` when `NODE_ENV=production`.

Request:

```json
{
  "plan": "STARTER"
}
```

#### `POST /billing/google-play/notifications`

Receives Google Play Real-time Developer Notifications through a Pub/Sub push payload. The endpoint requires `Authorization: Bearer <GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN>`, decodes the Pub/Sub `message.data`, supports subscription, test, and voided purchase notifications, maps clear subscription events to local entitlement status, and returns an acknowledgement. It updates only subscriptions that were previously bound through `POST /billing/store/verify`.

Current Google status mapping:

- `1`, `2`, `4`, `6`, `7` -> `ACTIVE`
- `5` -> `PAST_DUE`
- `12`, `13`, `20` -> `CANCELED`
- `voidedPurchaseNotification` with `productType: 1` -> `CANCELED`
- `3` is intentionally ignored because user cancellation can still leave entitlement active until the paid period ends.

#### `POST /billing/apple/notifications`

Receives App Store Server Notification V2 payloads. The scaffold requires `signedPayload` verification through Apple `SignedDataVerifier` or an injected test decoder, extracts the decoded transaction id and original transaction id when available, maps clear subscription events to local entitlement status, and returns an acknowledgement. It updates only subscriptions that were previously bound through `POST /billing/store/verify`.

Current Apple status mapping:

- `SUBSCRIBED`, `DID_RENEW`, `DID_RECOVER`, `REFUND_REVERSED` -> `ACTIVE`
- `DID_FAIL_TO_RENEW` with subtype `GRACE_PERIOD` -> `ACTIVE`
- `DID_FAIL_TO_RENEW` without subtype `GRACE_PERIOD` -> `PAST_DUE`
- `EXPIRED`, `REFUND`, `REVOKE`, `GRACE_PERIOD_EXPIRED` -> `CANCELED`

Response includes the parsed notification event and `status: "ok"` after the handler finishes.

## Mobile

Path: `apps/mobile`

Current mobile pieces:

- Light and dark Flutter themes (light is the current default)
- Generated Android and iOS platform folders with app display name `PostDee`
- A website built from the same code (`flutter build web`), phase 1 since
  2026-11-29: sign in with the same account and view Home, Calendar, Store
  link, Account, connected channels, posts and plans; phase 2 creates and
  schedules posts from a browser file. Wide browser windows show web-native
  pages (sidebar, page headers, tables, side panels and dialogs) over the same
  data and rules; narrow windows keep the phone layout. Store link images can
  be picked in the browser too. Trimming, splitting
  and buying plans or extra account sets stay in the mobile app for now. Since 2026-12-01 the
  Production website runs at `https://postdee.app` (since 2026-12-02;
  `https://app.postdee.link` serves the same site) and Staging at
  `https://staging.postdee.link` (both Cloudflare Pages). Since 2026-12-03
  the root of each site is a plain front page in the app's seven languages (what
  PostDee does, plans, questions) and the app itself runs at `/app/`; old
  `/#/...` links move to `/app/#/...`. See "Website, phase 1" and "Website
  front page" in `apps/mobile/README.md`.
- One-time age confirmation after sign-in and before the first-run intro: a
  self-declaration that the member has reached the age of majority where they
  live and is at least 18, with no date of birth. It is remembered per account
  on the device and recorded through `/account/age-confirmation`; choosing "not
  old enough" signs the member out. The API gates nothing else on it.
- TikTok ad measurement for Android store builds (2026-12-10): TikTok's App
  Events SDK tells TikTok Ads Manager which of PostDee's TikTok ads led to an
  install, a sign-up or a purchase. It is off until `production.local.json`
  sets `TIKTOK_APP_ID` with its `TIKTOK_APP_SECRET`, never runs in Staging, iOS or the website, and starts
  only after a signed-in member passes the age confirmation. The app shows no
  ads. See `ARCHITECTURE.md`, "System Overview".
- Reminder channels (2026-12-16, off until `REMINDER_CHANNELS` is on): the
  Instagram and Facebook account type sheet offers "use reminders to post"
  for an Instagram personal account or a Facebook profile or group (the free
  plan too), a name sheet saves it, and Connections lists it as "Reminder".
  Create post sends reminder channels as their own post in the send group
  (phone: one post per channel; website: one post for the automatic channels
  and one for the reminder channels). A `post_reminder` push, its notification,
  the Home card or the post's details (also from the phone's Calendar) opens
  the finish screen, which downloads the clip, copies
  the caption and hands the clip to the Instagram or Facebook app (fallbacks:
  save to the gallery under Movies/PostDee and open the app, or the phone's
  share menu); the member then taps "I posted it" or "I didn't post". Nothing
  reads as published before that answer. Since 2026-12-17 the caption step
  also offers, while a reminder channel is chosen, an optional first comment
  (up to 2,196 characters) and a note to self (up to 1,000), one of each per
  post: the finish screen shows the note and offers "copy first comment"
  after the clip step, and the scheduled-post caption editor changes both
  (`docs/superpowers/plans/2026-12-17-first-comment-and-note.md`). Round 2
  (2026-12-17) sends the same first comment with automatic Instagram
  professional and Facebook Page posts where the member posts through the
  paid-plan publisher (`firstCommentEnabled` on the connection), and the
  provider comments right after the post goes up; it cannot be edited after
  the post is created. Round 3 (2026-12-17) adds TikTok (Direct Post with
  comments allowed, at most 150 characters, after TikTok's moderation),
  YouTube Shorts (not made for kids) and Threads (at most 500 characters);
  the box's limit is the smallest of the chosen channels'. Since 2026-12-18
  the API checks the post's comments after it goes up, pins the comment on
  TikTok, and pushes the member when it did not go up or could not be found;
  post detail shows the first comment with a copy button and its result per
  channel. The website and iPhone show the
  caption and ask to finish on an Android phone. See "Reminder channels" in
  `apps/mobile/README.md`.
- Home dashboard with a compact current-plan row, an owner-local saved-draft or
  new-post action, supported-channel connection summary, the earliest future
  queued post, recent posts and the server-confirmed store-link state. Load
  failures stay distinct from empty states; the monthly views/likes cards remain
  removed. Local revision verification is tracked in
  `docs/superpowers/plans/2026-10-11-home-ux.md`.
- Full-screen create-post flow with four steps: choose connected
  destinations, choose clip, write caption, then review/send now or schedule
  (destinations first since 2026-12-06, so the clip step speaks about exactly
  the channels chosen). Step headers
  show the current step out of four, and the primary Next action names its
  destination. Previous steps show a check only when their input is ready;
  progress buttons remain optional shortcuts. It uses a
  small local poster that opens a full-screen local video player on tap, a large
  caption field, manually requested AI help, and collapsed additional tools.
  Caption templates were retired from Create post on 2026-11-15. Back/edit actions retain the current form. Save draft
  stays explicit; closing a changed form offers continue editing, discard, or
  save and exit. The fourth step combines scheduling and the shared review
  summary with one publish confirmation, without a second review route.
  For a single clip with at least two destinations, the schedule card has a
  `ตั้งเวลาแยกตามช่องทาง` ("Schedule each channel separately") switch. Off, the
  default, keeps one shared time and one post. On, each destination gets its
  own row and time (post now or a date and time, chosen in a bottom sheet);
  turning it on needs a plan that can schedule, and the plan's schedule window
  applies to each destination. Sending then uploads the video and cover once
  and creates one post per destination. Each post carries the send's group
  (`sendGroupId`, since 2026-12-08), so Home, All posts and Calendar (phone
  and website) show the destinations that go at the same time as one row with
  every channel's logo and one combined status; tapping that row asks which
  channel to open (`features/shared/post_send_groups.dart`,
  `post_send_group_sheet.dart`). Destinations with their own times stay
  separate rows, and posts sent before this change stay separate. Once sending has started or an upload receipt
  exists, the switch is locked for that draft. Clip sets keep their own
  per-clip schedules.
  The single-clip channels step also has saved channel sets
  (`ชุดช่องทางที่บันทึกไว้`, owner decision 2026-11-14): up to 3 per account
  on every plan (5 until 2026-11-15; accounts that already hold more keep them
  and can delete down), stored on the account through `/channel-presets` so a new
  phone keeps them. `บันทึกชุดนี้` saves the chosen channels, the account per
  channel and the reusable settings (YouTube made-for-kids, Instagram share
  to feed). Every post goes out public (owner decision 2026-12-15), so a set
  saved earlier with a TikTok draft, a private or unlisted YouTube video or a
  Facebook Page draft is applied as a public post (TikTok as a Direct Post
  while the server offers it). Tapping a set replaces the selection with its channels; a
  channel that is not connected, whose saved account is gone or locked, or
  that cannot take the clip's length is left out and named in one notice.
  The AI answers are remembered too (owner decisions 2026-11-15): YouTube's
  "does this clip have AI-made images or audio that look real?" and the
  Instagram and Facebook AI labels; they stay visible in each channel's
  settings and in the review. Only TikTok's per-clip choices (who can view,
  comments/Duet/Stitch, branded content, confirmations) are never stored,
  because TikTok's rules require choosing them for every post; the TikTok
  sheet says so, and saving or applying a set with TikTok Direct Post adds a
  one-line reminder. The YouTube title still follows each clip's caption. `จัดการ` renames a set, replaces it with the
  current channels or deletes it. Clip sets do not show saved channel sets.
  For a clip set (a clip split into parts), the fourth step shows one timing
  card (send all now or schedule each part) and one short row per part: cover,
  part label, its post time, its channels as logos, and a chevron. Tapping a
  row opens that part's schedule controls and summary in a bottom sheet.
  While scheduling, `ตั้งเวลาทั้งชุด` ("Schedule the whole set") takes a first
  time and a spacing (every hour, 3 hours, day or 2 days) and fills every part
  that is not yet accepted or started, in row order, inside the plan's window
  and never in the past; any part can still be changed afterwards. Accepted
  parts stay read-only. Every schedule picker counts dates in calendar days,
  so "Tomorrow", a picked date and the plan's last day stay right across a
  daylight-saving change (Australia, New Zealand).
  Nothing is added to what a part posts: the app no longer puts "(ตอน 1/3)"
  in front of a part's caption or YouTube title (owner decision 2026-12-11;
  builds from 2026-12-10 to 2026-12-11 did, and a part one of them sent is
  still found). When AI writes the set's caption it also writes one short
  opening line per part from what is heard and seen in that part, at no
  extra credit, and turns separate captions on, so the parts of a channel
  do not read as one post repeated: each part's own text starts with
  "EP 2 <that part's line>", then the channel's caption on the next line.
  The seller can change or delete EP and the line in the part's field like
  any other text, and the review shows each part as it posts. Deleting EP
  from every part of a set is remembered for the account on the phone, so
  the next set's parts start with their line only; typing EP back into
  every part turns it on again. Undoing the AI caption goes back to one
  caption and the earlier text. With one caption for the set nothing is
  added. Turning on separate captions hides the main caption, which keeps
  its text for when they are turned off again (as before 2026-11-11).
  Saved drafts and clip sets remember the account set ("Account N") they were
  made for, on the phone only: a reopened draft and every part of a clip set,
  also when resumed, post to that set; if it was removed or is beyond the plan,
  sending stops with a notice naming it instead of falling back to the first
  account. While account sets are off, posts go out without a set as before.
  per-destination media checks, future schedules capped at the plan's window (Starter 10 days, Pro 15,
  Business 30 since 2026-12-09), explicit account selection,
  package/phone gates and required per-platform settings are preserved. The
  cover picker (`เลือกหน้าปก`) lets a seller scrub to one source-video frame and
  review it before posting; there is no cover text or styling (removed
  2026-11-14 because most destinations cannot take a custom cover image).
  Mobile renders that frame as a plain 1080x1920 JPEG; Instagram and Facebook
  receive the image, TikTok receives the frame time (used by Direct post; an
  Inbox draft is finished in TikTok), and YouTube Shorts leaves final cover
  selection to the YouTube mobile app. The compact
  tool area still exposes only `ตัดคลิปเป็น EP`; the removed manual editor,
  automatic-watermark, and advanced-mode cards must not return (the automatic
  watermark itself was retired on 2026-12-02 and no plan includes it).
  The shell does not create a hidden uploader or load its connections before
  the composer is opened. Calendar uses the same full-screen entry; closing it
  keeps the previous calendar state. This mobile-only revision adds no API,
  schema, provider, pricing, entitlement or environment change, and needs no
  database migration. Final whole-suite/build/device verification is tracked
  in `docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md`.
- Publish drafts are copied into per-stable-UID Application Support storage with
  their video, optional cover, caption/settings, selected destinations, and
  optional schedule. Saving locally does not call publishing readiness, upload,
  post, provider, queue, or quota paths. Drafts do not sync across devices and
  may be included in OS backup. After an active draft is accepted into the post
  queue, Mobile deletes its local copy; a failure before queue acceptance
  retains it, and a local cleanup failure is reported rather than hidden. This source-level path
  still needs real-device save/restore/storage/backup verification.
- The pre-publish review shows the requested per-platform outcome and connected
  account/channel/page before confirm: TikTok Direct Post (an inbox draft only
  while Direct Post is closed), YouTube public with its completed compliance
  answers, Instagram share-to-feed, and Facebook Page Reels published on the
  Page. Since 2026-12-15 every post goes out public (owner decision): the app
  offers no TikTok draft while Direct Post is open, no other YouTube
  visibility and no Facebook Page draft, and turns those choices from older
  drafts, presets or remembered settings public. A missing account identity, incomplete setting, or unknown
  outcome blocks confirmation and asks the seller to refresh/reconnect or fix the
  setting. Scheduled-post detail uses the dedicated authenticated
  `POST /posts/:id/publish-now` command.
- The result screen reports the server lifecycle truth: `QUEUED` means accepted
  into the queue, `PUBLISHING` means still sending, `PUBLISHED` means every
  requested delivery was confirmed (which may be private or a provider draft),
  and `PARTIAL_PUBLISHED` means only some destinations succeeded. An
  unrecognized status is not shown as success and the local draft is retained;
  an idempotent replay is labelled as the existing item.
- A failed connection-status lookup is shown as unknown, never as
  zero connected accounts or a confirmed disconnect; connection actions stay
  disabled until status is successfully refreshed.
- Social account authorization opens the PostPeer URL in a browser-owned
  surface, never a Flutter WebView. Before any link is requested, a short guide
  sheet says what happens (the page opens, approve PostDee there, come back);
  closing it starts nothing. Android uses a dedicated native Custom Tab
  bridge with external-browser fallback. The Custom Tab opens as a resizable
  partial sheet over PostDee (75% of the screen, 90% for Facebook and
  Instagram) with the action-green toolbar; browsers without partial tabs open
  it full screen. The seller's own attempt that connects a channel ends with a
  "connected" message on return. New Android connect requests use the
  fixed `android` or `android-staging` return target. On iPhone the page opens
  in the system's in-app sign-in sheet (`ASWebAuthenticationSession`, opened by
  `ios/Runner/AppDelegate.swift`) with the fixed `ios` or `ios-staging` return
  target; the sheet closes by itself at the return link (or when the seller
  cancels it), and its closing, not the system "Sign in" prompt before it,
  triggers one authenticated refresh. An iOS sheet that cannot open, or an API
  that refuses the iOS target, falls back to the external browser as before.
  A native return preserves
  the original screen while the app process is alive, then triggers one
  authenticated `POST /social-connections/refresh`; the return itself does not
  prove that connection succeeded. A cold start uses the normal authentication
  gate and cannot restore a previous screen that existed only in memory.
  Browsers may require an Open App confirmation. Closing with X and manual
  refresh remain available. The iOS sheet has been checked only by unit and
  widget tests and the iOS CI build, not on a real iPhone. The Android
  fixed-target API is Live on Staging; the iOS targets need the API deployed
  before mobile in each environment. Create a new connect link to use
  the return target; links already open retain their prior flow.
  No new permission, provider OAuth app, database schema or environment setting
  is required. An injected VIEW URI verified warm return to the original
  Connections screen on the installed Staging APK. Real provider/browser
  handoff, Open App confirmation and cold callback remain unverified.
- Calendar tab that refreshes when opened, polls queued/publishing posts while
  visible, uses the real publish time, and opens completed results read-only;
  plus AI caption entry points from Upload after a clip is selected
- In-app notifications list kept on the phone per account (at most 50, for 30
  days, times stored in UTC so a change of time zone does not shift them). A
  push that arrives while the app is in the background or closed is kept by
  the background handler and joins the list when the app opens or comes back,
  once even if it is also tapped. On Android pushes use the high-importance
  channel `postdee_alerts`, so they pop up at the top of the screen; a post
  result that arrives while the app is open drops down as a card at the top
  instead (the clip's picture, how many channels received it, and each
  channel's logo with a check or a cross; a tap opens the post, a swipe up or
  6 seconds puts it away). Bottom toasts are the same card, starting with a
  picture of what they are about; those with a button leave by
  themselves after 10 seconds (plain toasts after 4; a toast given its own
  time, such as an undo toast, keeps it).
- Mobile API client and Upload UI call `POST /captions/generate-from-clip` for
  the new real-clip caption scaffold after a clip is selected.
- AI video editing is retired, including automatic cuts, burned subtitles,
  sound effects, music and editing-minute purchases. See the
  [retired compatibility reference](#legacy-ai-editing-runtime-reference-retired);
  none of these are current Mobile capabilities or launch TODOs.
- Legacy AI Clip Review UI, `/clip-reviews` route, config, and internal
  mock/provider code have been removed from the active app path.
- Saved templates wired to `GET /templates` and `POST /templates`
- Social post analytics is retired. Post details and publish results retain
  delivery outcomes without a statistics action or analytics request.
- Home plan status refresh wired to `GET /billing/subscription`; Basic Phone OTP
  UI unlocks the 3-post free quota. Home refreshes the plan after returning from
  the paywall without requesting analytics.
- Upload AI captions keep the customer flow simple: select a clip, optionally add guidance, then let AI infer language and market from the clip.
- Starter and Pro CTAs on Home can use the legacy Flutter `in_app_purchase`
  scaffold by default, or the RevenueCat `purchases_flutter` path when
  `ENABLE_REVENUECAT_BILLING=true`; purchases are confirmed through
  `POST /billing/revenuecat/webhooks`, while user-initiated Restore runs the SDK
  restore then `POST /billing/revenuecat/resync`

Local API config can be passed with Dart defines:

```powershell
flutter run --dart-define=API_BASE_URL=http://localhost:4000 --dart-define=POSTDEE_MOCK_USER_ID=local-dev-user
```

Use `STORE_STARTER_MONTHLY_PRODUCT_ID=postdee_starter_monthly` and `STORE_PRO_MONTHLY_PRODUCT_ID=postdee_pro_monthly` when testing non-default store subscription product ids. The yearly products use `STORE_STARTER_YEARLY_PRODUCT_ID`, `STORE_PRO_YEARLY_PRODUCT_ID` and `STORE_BUSINESS_YEARLY_PRODUCT_ID` (defaults `postdee_starter_yearly`, `postdee_pro_yearly`, `postdee_business_yearly`); the paywall shows its Monthly / Yearly switch only when those products load from the store through the RevenueCat path.
Use `POSTDEE_MOCK_SUBSCRIPTION_PLAN=STARTER` or `PRO` when testing scheduled posts against the mock backend.
For local RevenueCat Test Store billing, keep the public `test_` SDK key in the
ignored `apps/mobile/revenuecat.local.json`, then run
`powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command run`
from `apps/mobile`. The helper validates and supplies both the Staging base
defines and Test Store overlay, including when invoked from a Git worktree. It
fails closed when the overlay is missing or contains a non-Test-Store key or a
server secret. Never use that overlay for App Store or Google Play release
builds.

A local Flutter SDK is available at `.tools/flutter` for this workspace and is ignored by Git. If you do not add Flutter to the system `PATH`, run mobile checks through the local SDK:

```powershell
cd apps/mobile
..\..\.tools\flutter\bin\flutter.bat pub get
..\..\.tools\flutter\bin\flutter.bat analyze
..\..\.tools\flutter\bin\flutter.bat test
```

Android build/run still requires Android Studio and the Android SDK. Production iOS build/run requires Xcode on macOS.

If platform folders ever need to be regenerated:

```powershell
cd apps/mobile
..\..\.tools\flutter\bin\flutter.bat create --platforms=android,ios .
```

## Required Environment Variables

Copy `apps/api/.env.example` to `apps/api/.env` and replace the placeholder values before connecting real services.

Services used by configured adapters:

- PostgreSQL for app data
- Redis only for the optional BullMQ queue/worker deployment; `render.yaml`
  currently uses an in-process scheduler with `PUBLISH_QUEUE=memory`
- Cloudflare R2 for temporary video storage
- Firebase Auth for Google Sign-In and Phone OTP verification
- Gemini API for Thai caption generation
- PostPeer for real TikTok, YouTube Shorts, Instagram Reels, and Facebook Page
  Reels publishing (`FACEBOOK_REELS` always sets `contentType: 'reel'`, with no
  Page feed fallback; real-account E2E is still required)
- RevenueCat subscriptions for Starter and Pro, backed by Apple App Store and Google Play products

Add-on packs are retired from sale since 2026-11-24 (see Retired Features in
`AGENTS.md`): `GET /billing/addons` reports sales off, while a purchase already
charged is still credited and leftover credits stay usable by Starter/Pro and
never expire. History of the original design: the post/caption add-on was a
separate, repeatable consumable purchase: target
price 49 THB for 100 additional post units and 50 additional real-clip caption
credits. Native Android and iPhone use the same non-expiring purchased
credit policy. Only effective Starter/Pro members can buy/use it. Included
monthly quota is consumed first; purchased credits cover only the remainder
and carry over across monthly resets. A post to two destinations uses two
units. AI caption generation costs one credit (Standard) or two (Smart) per
generation, regardless of how many channels are selected. Purchased balances remain stored during a downgrade
to Basic and become usable again with Starter/Pro. Existing tier features and subscription prices
do not change. The app displays the store's actual localized checkout price.

Purchases stay disabled by default (`BILLING_ADDONS_ENABLED=false`) until the
add-on migration/API, RevenueCat webhook verification, and the matching
consumable store products are ready. This gate controls new sales, not access
to existing purchased balances for paid members. Server-verified transactions
grant once; subscription Restore is not a second grant. See the
[non-expiring credit implementation and rollout record](docs/superpowers/plans/2026-10-21-nonexpiring-post-caption-credits.md).
Native purchase/refund acceptance on both stores remains required before sale;
the shared non-expiring policy does not imply store review approval.

See `FIREBASE_SETUP.md` for the Firebase Auth and Google Sign-In setup checklist.

The public `GET /account-deletion` page (Play "Account deletion URL",
`https://postdee.link/account-deletion`, also served on the API host) explains the
in-app steps and an email request to `postdee.support@gmail.com`, plus the data
deleted and kept; see `API.md`. Support contact in the app and legal documents is
`postdee.support@gmail.com`. The published Privacy Policy and Terms of Service
(version 1.0, effective 24 November 2026) are served by the API at `/privacy`
and `/terms`, with English at `/privacy/en` and `/terms/en`, also on the
short-link host (`https://postdee.link/privacy`). They are generated from the
Markdown in `docs/`; after editing it, run `npm run legal:generate` in
`apps/api`. Verified email requests are handled with the
owner-only **ลบบัญชีนี้** action in the admin console, which runs the same
deletion saga and keeps an email-free `AdminAccountDeletion` record (migration
`20261026010000_admin_account_deletions`); see `docs/ADMIN_CONSOLE.md`.

Production account deletion is temporarily disabled with
`FIREBASE_AUTH_DELETE_ENABLED=false`; the shared drain is delivered to Staging,
while Production rollout and real-provider acceptance remain pending. In a
controlled environment, enabling the path also requires
`FIREBASE_SERVICE_ACCOUNT_JSON`. When enabled, `DELETE /account` disconnects
the user's PostPeer integrations, deletes the emptied PostPeer profile so a
connect flow left open in a browser cannot attach a new account, removes
the R2 owner prefix (or an S3-compatible client that implements owner-prefix
listing), deletes local data, and deletes the Firebase identity last. Active
Firebase users starting deletion must present a finite `auth_time` within five
minutes, with no more than 60 seconds of future clock skew, while the Firebase
identity still exists. The API atomically marks the owner `DELETING` and records
the server time in `ManagedUploadOwner.deletionAuthorizedAt` before cleanup.
This owner record is separate from `User` so the proof survives data deletion.
A dedicated account-only retry path accepts a still-valid token for the same
UID, including an older token or an already-missing Firebase identity, only
when a valid stored proof exists on a `DELETING` or `DELETED` owner. Revoked
tokens remain rejected. Missing identity alone, a lifecycle marker alone, and
legacy `NULL` proof never authorize deletion. If proof storage is unavailable
or cannot be read/written, the API fails closed with
`503 ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE` before cleanup or a local
deleting mark. Authorization is rechecked under the owner lock before cleanup.
RevenueCat webhooks do
not recreate users that no longer exist. PostPeer cleanup follows every page of
the profile's integrations and fails before local deletion when provider cleanup
is unavailable or any external disconnect fails. A durable marker protects the
managed-upload owner prefix before queue/provider cleanup. In the Prisma-backed
implementation delivered to Staging, `ManagedOwnerOperation` records span
admitted HTTP handler/finally work, managed uploads, queue admission and worker
execution across upgraded
Prisma-backed processes. Admission and sealing share the owner row lock;
remote I/O runs outside SQL transactions. Deletion waits for these records and
claims `ManagedOwnerDeletionRun` before cleanup. Crashes, ambiguous outcomes
and release failures block cleanup until verified reconciliation, without TTL
expiry. Memory-only coordination remains process-local. Keep the Production
feature disabled until the migration/all-process rollout, real Redis/provider,
legacy upload/OAuth and device/slow-network gates pass.

Queue/storage scaffold switches:

- `TEMPLATE_STORE=memory` keeps saved templates in memory; `TEMPLATE_STORE=prisma` uses PostgreSQL through Prisma.
- `POST_STORE=memory` keeps posts in memory; `POST_STORE=prisma` uses PostgreSQL through Prisma and upserts the current auth user before creating posts.
- `SUBSCRIPTION_STORE=memory` reads mock subscription headers and local mock billing activations; `SUBSCRIPTION_STORE=prisma` reads and upserts active subscriptions through PostgreSQL.
- `BILLING_PROVIDER=mock` keeps the local billing scaffold; `BILLING_PROVIDER=store` keeps the legacy direct Apple/Google verifier route (no verifier is wired, so it answers `501`, and production refuses to start with it); `BILLING_PROVIDER=revenuecat` receives RevenueCat webhooks and is the production billing path.
- `REVENUECAT_WEBHOOK_AUTH_TOKEN` is required when `BILLING_PROVIDER=revenuecat` in production.
- `REVENUECAT_REST_API_V1_KEY` is a server-only RevenueCat secret used by the
  authenticated restore/resync route and TRANSFER reconciliation. Never put it in Flutter or commit it.
- `REVENUECAT_SUBSCRIPTION_ENVIRONMENT=PRODUCTION|SANDBOX` isolates Starter/Pro
  purchases. The production Blueprint pins `PRODUCTION`; Staging pins `SANDBOX`.
  Configure the environment before rolling out the API. No mobile or schema
  migration is required. `REVENUECAT_ADDON_ENVIRONMENT` remains independent;
  `TEST_STORE` is accepted only when that purchase environment is `SANDBOX`.
- `REVENUECAT_STARTER_ENTITLEMENT_ID` and `REVENUECAT_PRO_ENTITLEMENT_ID` map RevenueCat entitlements to PostDee plans.
- `REVENUECAT_STARTER_PRODUCT_ID` and `REVENUECAT_PRO_PRODUCT_ID` map RevenueCat products to PostDee plans when entitlement ids are not present in the webhook.
- `GOOGLE_PLAY_PACKAGE_NAME`, `GOOGLE_PLAY_SERVICE_ACCOUNT_KEY_JSON` and `GOOGLE_PLAY_ACCESS_TOKEN` belonged to the direct Google Play verifier scaffold, removed on 2026-12-16. They are still parsed but no longer read for anything.
- `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN` is required by the Google Play Real-time Developer Notifications endpoint.
- `APPLE_APP_BUNDLE_ID`, `APPLE_APP_STORE_ISSUER_ID`, `APPLE_APP_STORE_KEY_ID`, `APPLE_APP_STORE_PRIVATE_KEY`, `APPLE_APP_STORE_ROOT_CERTIFICATES_BASE64`, `APPLE_APP_APPLE_ID` and `APPLE_APP_STORE_ENVIRONMENT=sandbox|production` belonged to the direct App Store verifier scaffold, removed on 2026-12-16. They are still parsed (an `APPLE_APP_STORE_ENVIRONMENT` other than `sandbox` or `production` still fails startup) but no longer read for anything.
- `ANALYTICS_STORE=memory|prisma` selects the retained legacy analytics adapter
  and does not enable the retired summary endpoint. In the API, platform publish
  record persistence follows `POST_STORE`, independently of `ANALYTICS_STORE`;
  keep those records for delivery status and account cleanup.
- `CAPTION_USAGE_STORE=memory` keeps real-clip AI caption usage in memory;
  `CAPTION_USAGE_STORE=prisma` persists monthly usage in PostgreSQL through
  Prisma.
- `PUBLISH_QUEUE=memory` keeps publish jobs in memory; `PUBLISH_QUEUE=bullmq`
  uses Redis/BullMQ. Create commits the durable post before enqueue; a queue
  failure returns `503 PUBLISH_QUEUE_UNAVAILABLE` and a same-key replay repairs
  the job. Reschedule/publish-now update the post first and use a conditional
  rollback if queue replacement fails.
- `PUBLISH_QUEUE=bullmq` requires `POST_STORE=prisma` and `DATABASE_URL` so the API and separate worker process share the same post records.
- Publish workers claim only `QUEUED` posts before calling a publisher. Duplicate
  retry jobs for posts already `PUBLISHING`, `PUBLISHED`,
  `PARTIAL_PUBLISHED`, or `FAILED` are skipped. Scheduled jobs whose `runAt`
  no longer matches the post's current `scheduledAt` are also skipped.
- Provider publishing retries are bounded and run only for an explicitly safe
  pre-accept failure. Network/timeouts or a PostPeer result that cannot be
  confirmed are not submitted again; the user must check the destination first.
- `SOCIAL_PUBLISHER=mock` returns fake success only in local development;
  `SOCIAL_PUBLISHER=disabled` fails closed without contacting a platform and is
  the initial Staging setting. It also makes publishing readiness, post create,
  post reschedule, and publish-now fail with
  `503 SOCIAL_PUBLISHING_UNAVAILABLE`, while cancel remains available.
  `SOCIAL_PUBLISHER=postpeer` calls PostPeer and requires `POSTPEER_API_KEY` plus
  `VIDEO_STORAGE=r2|s3`.
- `TIKTOK_DIRECT_POST_ENABLED=true` offers TikTok Direct Post (member-chosen
  audience and interactions). The code default is `false`: TikTok deliveries
  then go only as inbox drafts, Direct Post requests answer
  `403 TIKTOK_DIRECT_POST_DISABLED`, and Mobile hides the choice. See API.md,
  "TikTok direct posting".
- `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG=true` is an opt-in activation guard for
  the single-process `PUBLISH_QUEUE=memory` scheduler. Before a real PostPeer
  process starts its scheduler or listens for traffic, it runs one atomic
  global aggregate count with status in `QUEUED` or `PUBLISHING`; future
  schedules are therefore included. A non-zero total or inspection error blocks startup
  without loading post/user/media details. Staging enables this guard; its
  default is `false`, and the Production Blueprint is unchanged.
- Each memory-scheduler poll reads due posts in batches of 50 (all owners
  combined) with only the fields needed to publish, at most 10 batches per
  poll. A cursor kept across polls resumes after the last post tried, so posts
  it cannot start are visited once per cycle and never block other owners. See
  [`2026-10-24-due-post-read-bound.md`](docs/superpowers/plans/2026-10-24-due-post-read-bound.md).
  Since 2026-11-17 the read follows the `Post (status, scheduledAt, id)` index:
  post-now posts by id, then due scheduled posts by time and id, so a poll
  touches only due rows (migration `20261117090000_post_due_poll_index`).
- Post media retention (2026-11-17): the video and cover files of a post are
  deleted from storage 7 days after the post finished (published, partly
  published or failed), once no waiting or recently finished post of the owner
  uses them. The post stays, with `mediaDeletedAt` and no preview links; a new
  post pointing at a deleted file gets `409 UPLOAD_MEDIA_EXPIRED`. Migration
  `20261117120000_post_media_retention`. See "Post media retention" in API.md.
  Since the second change on 2026-11-17 the mark is never undone and failed deletions are retried
  (migration `20261117160000_post_media_purge_tracking`), and the new-post
  check also runs inside the locked insert.
- Files of deleted posts (2026-11-22): deleting a waiting post releases its
  video, platform copies, cover and thumbnail (table `ReleasedPostMedia`,
  migration `20261122170000_released_post_media`); the media retention sweep
  deletes each file about a day later unless another post still names it.
  The delete request never waits for storage. See "Files of deleted posts" in
  API.md.
- Unused uploads (2026-12-03): a finished upload that no post uses is
  released 7 days after it completed and deleted about a day later by the
  same sweep (migration
  `20261203120000_managed_upload_session_completed_index`). The app then
  uploads the clip again when the member sends. See "Unused uploads" in
  API.md.
- Deleting a post that already went out (PostProxy posts): when at least one
  channel already received the post, `DELETE /posts/:id` keeps it with that
  result and its used post unit, cancels only the channels still waiting
  (their units come back) and answers `409 POST_ALREADY_PUBLISHED` with the
  latest post. Installed app builds read the post again after any refused
  delete. See `DELETE /posts/:id` in API.md.
- Unpaged post lists: `GET /posts` and `GET /posts?scheduled=true` without
  paging, `limit`, `includeMedia` or `upcoming` (how older installed builds
  read their Calendar) return at most the 2000 newest posts. See "Unpaged
  lists" under `GET /posts` in API.md.
- Post thumbnails (2026-11-18): the app uploads the small still it makes for a
  sent post and stores its key as `Post.thumbnailS3Key` (migration
  `20261118090000_post_thumbnail`). Media retention never deletes it, so Home,
  Post details and the Calendar keep a picture on every phone after the video
  and cover are deleted. See "Post thumbnails" in API.md.
- `PUBLISH_MAX_CONCURRENT=4` sets how many posts the scheduler publishes at once
  (1–32) and `AI_CAPTION_MAX_CONCURRENT` how many AI caption requests may hold
  clip media at once per instance (1–64 since 2026-12-07, was 1–16). Unset
  (2026-11-28), the API sizes it from the instance memory at startup (about
  80 MB per request: 3 on 512 MB, 22 on 2 GB, 48 on 4 GB, at most 64, 3 if the
  limit is unknown) and logs `AI caption slots`.
- API startup reads server configuration once and passes that same object to the
  app and scheduler diagnostics. It logs only the non-secret social mode,
  publisher name, and whether the empty-backlog guard is enforced. When that
  guard is enforced, a guard-pass message is emitted only after scheduler
  startup succeeds. Staging SHA `208b4e580ddd2291a7a32e718c2519d785730895`
  recorded the enabled mode and guard-pass before one authorized YouTube Shorts
  Private publish passed, then recorded the disabled mode after restoration.
  This evidence does not retroactively prove that an earlier deployment ran the
  guard.
- `POSTPEER_TIKTOK_ACCOUNT_ID`, `POSTPEER_YOUTUBE_ACCOUNT_ID`, `POSTPEER_INSTAGRAM_ACCOUNT_ID`, and `POSTPEER_FACEBOOK_ACCOUNT_ID` are non-production/operator smoke-test integration ids only. Production rejects them and must publish through per-user social connections.
- New per-user PostPeer profiles use versioned 128-bit HMAC pseudonyms. A lost
  mapping to one older 40-bit profile may be repaired temporarily with both
  `POSTPEER_LEGACY_RECOVERY_FINGERPRINT` and
  `POSTPEER_LEGACY_RECOVERY_PROFILE_ID`. The fingerprint is the full
  `HMAC-SHA256(POSTPEER_API_KEY, "postdee-legacy-recovery:<firebase-user-id>")`;
  remove both values immediately after that user's refresh restores the
  mapping. Partial, malformed, duplicate, or mismatched recovery data fails
  closed.
- `PostPeerProfile.profileId` is uniquely claimed by one PostDee user at the
  database boundary. The first mapping remains authoritative for same-user
  races; cross-user claims fail safely without exposing the existing owner.
- `VIDEO_STORAGE=mock` creates mock S3-style upload keys and mock read placeholders; `VIDEO_STORAGE=r2` uses Cloudflare R2 through the S3-compatible API for signed upload and signed download access; `VIDEO_STORAGE=s3` remains available as a legacy AWS S3 path.
- `CLOUDFLARE_R2_BUCKET`, `CLOUDFLARE_R2_ACCOUNT_ID`, `CLOUDFLARE_R2_ACCESS_KEY_ID`, and `CLOUDFLARE_R2_SECRET_ACCESS_KEY` configure R2 uploads.
- `CLOUDFLARE_R2_ENDPOINT` can override the default `https://<accountId>.r2.cloudflarestorage.com` endpoint when needed.
- `CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS=300` keeps R2 signed upload URLs usable for five minutes. Legacy upload retries request one fresh URL after explicit expiry; managed multipart retries request a fresh URL only for the affected part.
- `UPLOAD_PROTOCOL_MODE=legacy|dual|multipart` selects the upload rollout. It
  defaults to `legacy`; Staging uses `dual`, and Production uses strict
  `multipart` to remove the legacy signed-URL replay and late-upload window.
- `MULTIPART_UPLOAD_PART_SIZE_BYTES=16777216` sets the server-selected managed
  part size (16 MiB by default).
- `MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS=3600` sets how long an unfinished
  managed upload session remains usable.
- `UPLOAD_MAX_SIZE_BYTES=524288000` controls the maximum declared upload size accepted by `POST /uploads`.
- `PUBLIC_STORE_LINK_BASE_URL` (optional, off) is the origin of the short public store links, for example `https://postdee.link`. When set, store-link responses add `publicUrl` (`<origin>/<slug>`) and that host redirects `/` to the PostDee website (`https://postdee.app/`, since 2026-12-08) and serves store pages and their assets, `/health`, the legal pages and `/account-deletion`. Unset keeps the `/p/<slug>` link on the API host. The domain must be attached to the same API service first. Mobile trusts the host in the `PUBLIC_STORE_LINK_HOST` build define (default `postdee.link`). See "Short store links" in API.md.
- `RATE_LIMIT_WINDOW_MS=60000` and `RATE_LIMIT_MAX_REQUESTS=300` cap anonymous requests per client address, and signed-in requests per account, per window; `RATE_LIMIT_ADDRESS_MAX_REQUESTS=3000` caps requests carrying a sign-in token, and separately store visitors, per address (a flood ceiling for shared mobile-network addresses). Exceeding a cap returns `429` with code `RATE_LIMITED` (`GET /health` is exempt). Auth and admin routes also have fixed per-address buckets; upload, store-link image, AI caption, social-connection, resync and support-chat routes have fixed per-account buckets (see Rate Limits in API.md).
- `AWS_S3_UPLOAD_EXPIRES_SECONDS=900` controls how long legacy S3 signed upload URLs remain usable.
- `CAPTION_PROVIDER=mock` uses the local Thai template; `CAPTION_PROVIDER=gemini` runs real-clip captions in two tiers (2026-11-08): Standard on `GEMINI_CAPTION_MODEL=gemini-2.5-flash-lite` (1 credit per generation) and Smart on `GEMINI_CAPTION_SMART_MODEL=gemini-3.5-flash-lite` (2 credits per generation, offered only when `AI_CAPTION_SMART_ENABLED=true`), both with `GEMINI_API_KEY`. A stalled or failing primary starts the hedged backup `GEMINI_CAPTION_FALLBACK_MODEL=gemini-3.1-flash-lite` (`GEMINI_CAPTION_HEDGE_DELAY_MS`, `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS`); server deadlines are `CAPTION_GENERATION_TIMEOUT_MS` (25 s) and `CAPTION_SMART_GENERATION_TIMEOUT_MS` (50 s). If every model fails, the uncharged local template is returned. `CAPTION_PROVIDER=openai` remains available as a legacy path. See API.md, "Caption tiers, visual evidence and time limits".
- `EDIT_PLAN_PROVIDER`, `GEMINI_EDIT_PLAN_MODEL`, `OPENAI_EDIT_PLAN_MODEL`
  and `AI_EDITING_ENABLED` belonged to retired AI editing; the code that read
  them was deleted 2026-11-29, so the API ignores them.
- `TRANSCRIPTION_PROVIDER=mock` uses the local Thai transcript for AI caption
  language detection; `TRANSCRIPTION_PROVIDER=elevenlabs` calls Scribe v2 with
  `ELEVENLABS_API_KEY`, `ELEVENLABS_TRANSCRIPTION_MODEL`, and optional
  `ELEVENLABS_TRANSCRIPTION_KEYTERMS`; `TRANSCRIPTION_PROVIDER=openai` remains
  available as a legacy path.
- `AUTH_PROVIDER=mock` uses development headers; `AUTH_PROVIDER=firebase`
  requires `FIREBASE_PROJECT_ID`. It verifies Google Secure Token certificates
  when no service account is configured. With `FIREBASE_SERVICE_ACCOUNT_JSON`,
  it uses Firebase Admin revocation/user-existence checks even when account
  deletion is disabled; the service account must match `FIREBASE_PROJECT_ID`.
- `APP_CHECK_MODE=off|monitor|enforce` (default `off`) checks the mobile app's
  `X-Firebase-AppCheck` token on signed-in routes (not on account deletion or
  public routes); `APP_CHECK_ALLOWED_APP_IDS` lists the Firebase app ids whose
  tokens count. `monitor` only records results; `enforce` answers missing or
  invalid tokens with `403 APP_NOT_VERIFIED`. Both need Firebase Admin
  credentials and the id list or the API refuses to boot. Staging and
  Production stay unset until the rollout steps in
  `docs/superpowers/plans/2026-11-23-app-check.md` (owner approval each).
- The mobile app has an auth session store, Google Sign-In UI, and
  Firebase/Google auth gateway. In the production Firebase path, each API header
  refresh reads the live UID and ID token as one credential snapshot and checks
  that UID against the stable session/draft owner before and after the async
  refresh. If the signed-in account changes or no longer matches, the request
  fails closed; Upload also rechecks ownership around remote steps and stops the
  remaining publish flow so one account's draft/video cannot continue under
  another account. Without a Firebase token, local development keeps using mock
  headers. If Firebase auth is enabled before project files are configured,
  startup falls back to a readable sign-in setup message.

Seed helpers:

- `MOCK_USER_ID` controls the default local auth user.
- `SEED_USER_EMAIL` and `SEED_USER_DISPLAY_NAME` control the Prisma seed user.

## Roadmap

See `ROADMAP.md` for the build roadmap. The current product keeps real-clip AI
captions and replaces AI video editing with a publishable profile link. Thailand
reference prices are Basic free, Starter 199, Pro 299 and Business 399 THB/month;
checkout uses the store's localized price. Business is enabled for Staging
Test Store acceptance; code defaults and Production are unchanged. Package
rules since 2026-11-24: every plan includes 1 account set and more are bought
(since 2026-12-09 Pro up to 1 more, Business up to 5 more, Starter and Basic
none); Business has 700 post units a month since 2026-12-09 (unlimited from
2026-11-24; AI captions 220/month); add-on packs
are no longer sold; every plan may post at most 15 posts per connected account
per platform in any rolling 24 hours (TikTok inbox drafts at most 5 of those).
Posts to reminder channels (off until `REMINDER_CHANNELS` is on) are open to
every plan, use no post unit on Pro and Business (Basic and Starter count them
like any post), and are exempt from that daily limit; "didn't post" or no
answer within 7 days keeps the unit, a reminder PostDee could not send returns
it.
See "Package rules (2026-11-24)" in `API.md`. Local splitting/grouped review has emulator evidence, while real
publishing, EP link comments, hashtag radar, AI comment center, viral alerts,
and team access retain their separate release gates.

## Current Limits

The backend defaults to mock-safe adapters and in-memory stores for local work,
while production can use Prisma and real provider adapters. Per-user PostPeer
social connections and the connect/refresh/provider-first disconnect API flow
are implemented. A fresh Firebase user is ensured locally before its PostPeer
profile is persisted, and the provider receives a stable pseudonymous profile
name rather than the Firebase UID/email. `GET /posts` now returns user-scoped
`platformResults` for each post. Phase 2 persists one explicit settings snapshot
and reports `deliveryOutcome` as `LIVE`, `PRIVATE`, `UNLISTED`, or `DRAFT` so a
provider draft/private delivery is not described as publicly live merely because
the internal platform result reached `PUBLISHED`. Existing rows may have a null
outcome and continue to use their legacy status display. New TikTok requests can
use Inbox, or the complete Direct settings flow where
`TIKTOK_DIRECT_POST_ENABLED=true` and current creator options can be verified
(delivered on the Staging API); other environments need API-first rollout. The provider's audit approval and a real public Direct Post remain
unverified. One immediate Staging YouTube Shorts Private
connected-account E2E passed on 2026-08-10 with a real non-mock external
reference and exactly one post unit, but it predates the complete Phase 2
settings/target/delivery matrix. Production, provider-draft behavior, and the
remaining platforms/scheduling paths still require controlled E2E tests and
never use shared `POSTPEER_*_ACCOUNT_ID` values. The internal
`FACEBOOK_REELS` value targets Facebook Page Reels only through PostPeer
`platform: 'facebook'` with `platformSpecificData.contentType: 'reel'`, with no
Page feed fallback. Optional signed thumbnails remain best effort; their display
on a Reel needs real-account verification, and the provider may choose the cover.
Page Video duration/width limits are not Reel limits. Deploying the updated
publisher also routes existing queued/scheduled Facebook jobs to Page Reels,
retaining their accepted `PUBLISH|PAGE_DRAFT`, optional `isAiGenerated` and
immutable target snapshots; no new client fields, environment variables or
migrations are needed. The repository's Production Blueprint currently selects
`SOCIAL_PUBLISHER=postpeer` even though broader provider-level E2E is still
pending. Treat this as an unresolved configuration risk, not proof that the
deployed Production environment or a user connection is ready; this safety
change does not alter the Production Blueprint.
Owner/post mutation maps remain local optimizations. The 2026-10-14 implementation
delivered to Staging adds PostgreSQL operation tickets and exclusive cleanup claims,
including worker provider/status/notification lifetime, and passes separate-
process synthetic tests. It is not production-safe: before activation in any
other environment, apply the additive migration, upgrade and drain all older
API/worker processes, then
validate actual Redis/BullMQ, real provider/Firebase cleanup and legacy signed-
PUT/OAuth effects. No ticket or cleanup claim may expire by elapsed time.
The in-app Privacy Policy and Terms are still labelled working drafts. Final
hosted legal text, Android/iOS backup behavior for app-owned draft media, Data
Safety/App Privacy disclosures, physical-device draft/replay tests, the
`platformSettingsVersion: 1` API-first migration, legacy-null backlog review,
immutable target revalidation, and the full controlled social
scheduling/provider-draft/recovery matrix remain release gates.
Real-clip AI captioning,
Firebase device auth, RevenueCat Google Play purchases, R2 media flow, and
renewal/refund/cancel handling still need their listed real-device/provider
checks. RevenueCat Test Store purchase and true Restore/resync E2E pass on the
Emulator after the Staging deploy and server REST key configuration. The
RevenueCat Play app/products/entitlements/default offering, production Android
public SDK key, and signed AAB are prepared, but Play Console app/subscriptions,
internal testing, service credentials, and a real Google Play purchase remain
blocked until the developer account is verified with a physical Android device;
the Emulator cannot complete that verification.
Reminder channels are on in Production since 2026-12-21 (owner); the hand-off to the real
Instagram and Facebook apps on phones (including Facebook Lite and groups), a
real reminder push and any iPhone hand-off are not verified yet.
Sentry activation/native-crash acceptance remains a release gate. Social post
analytics and AI video editing are retired and are not pending launch features.
See `docs/GO_LIVE.md` and
`LAUNCH_CHECKLIST.md` for the operational truth.
