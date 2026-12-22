# LAUNCH_CHECKLIST.md

เช็กลิสต์ก่อนเปิดใช้งานจริง / ทดสอบกับผู้ใช้จริง สำหรับ PostDee

> ภาพรวม: โครงสร้างหลักและ adapter มีแล้ว แต่ provider/device E2E หลายรายการยัง
> ไม่ผ่าน จึงยังห้ามถือว่าเปิดใช้จริงครบ เพื่อลดความเสี่ยงให้ตั้งค่าชุดทดสอบและ
> ผ่านเช็กลิสต์ตามลำดับด้านล่างก่อน Production
>
> ช่อง `[x]` ที่อ้าง provider หรือ E2E คือบันทึกผลทดสอบในอดีต ไม่ได้ยืนยันว่า
> secret ปัจจุบันหรือ release candidate ล่าสุดยังผ่าน ต้องตรวจ Dashboard โดยไม่
> เปิดเผยค่าและรันทดสอบที่เกี่ยวข้องซ้ำก่อน Production

---

## 0) Staging แยกจาก Production

- [x] เตรียมชุดแก้แยกจาก remote `main` `c2777a8` ที่ตรวจแล้ว โดยไม่ใช้ checkout
      เก่าที่มีงานค้าง และคง Mobile/admin/CI/ElevenLabs/Gemini ปัจจุบันไว้
- [x] ตรวจ candidate ด้วย Node 22.23.3/npm 10.9.9: API 2,305 tests (`--maxWorkers=2`),
      typecheck/build/Prisma/catalog, clean install และ tree ผ่าน; production
      audit รวม optional dependencies เหลือ 0 findings รายละเอียดใน `docs/STAGING.md`
- [x] ตรวจ local Blueprint ให้ตรง Starter/main/manual และ Basic 256 MB/1 GB/
      PostgreSQL 18; targeted tests และ official JSON schema ผ่าน
- [x] อ่าน live environment/remote shell โดยไม่แสดงค่าลับ: DB/Firebase/R2 ตรง
      Staging, credentials 8 keys มีอยู่, read-only `SELECT 1` ผ่าน, migrations
      20 รายการตรง source และ publish backlog เป็น 0
- [x] ยืนยัน live Social `postpeer` ต่าง YAML `disabled`; เลือก manual deploy
      เฉพาะ candidate SHA โดยคง Dashboard flags ไม่ sync Blueprint/merge `main`
- [x] Pin Node 22.23.3 และตรวจ typecheck/build/full tests/fresh install/tree/audit
      ซ้ำผ่านหลัง pin; public checks ของ Staging เดิม health/ready 200, no-token 401
- [x] Deploy เฉพาะ Staging `dep-dbbmva3bc2fs73bnpemg` ที่ source `0a43e7b`;
      instance ใหม่ยืนยัน SHA/Node 22.23.3, health/ready 200, no-token 401,
      startup 20 migrations ไม่มี pending และ backlog guard ผ่านด้วยคิวว่าง
      ไม่ sync Blueprint/แก้ environment/merge `main` หรือเปลี่ยน Production
- [x] ตรวจ DB จาก instance ใหม่: read-only query ผ่าน และสร้าง/อ่าน/แก้ไขข้อมูล
      จำลองใน transaction แล้ว rollback สำเร็จ ยืนยันว่าไม่เหลือแถวจำลอง
- [x] ตรวจ DB integration ที่เคยข้ามบน PostgreSQL 18.1 local fixture แยก:
      18/18 ผ่านทั้ง UTC/Asia/Bangkok และ API เต็ม 2,323 tests ไม่มี skip
      ล้างข้อมูลจำลอง/ปิด cluster แล้ว รายละเอียดใน `docs/STAGING.md`
- [x] ภายหลังผู้ใช้อนุมัติ main/push รวม runtime/เอกสาร Staging และผล DB เข้า
      `main` โดยคง verified runtime, Mobile, schema และ migrations เดิม
      ใช้ `[skip render]` ใน commit เอกสารสถานะ คง Production user-suspended
      และ Staging auto-deploy off โดยไม่สั่ง deploy ซ้ำ
- [ ] ตรวจ Staging/provider/device flows ของ candidate ใหม่
- [x] เตรียม `render.staging.yaml` และเทสต์ว่าชื่อ service/database แยกจาก Production
- [x] รอบสร้างเดิมตรวจสิทธิ์และสร้าง Free PostgreSQL แยกจาก Production สำเร็จ;
      ผลอ่านสถานะ 20 ตุลาคม 2026 พบว่าฐานปัจจุบันเป็น Basic และ `available`
- [x] สร้าง Blueprint `postdee-api-staging` และตั้งให้ติดตาม branch `main`
- [x] รอบสร้างเริ่มต้นใช้ค่า Staging สำหรับ health-only โดยไม่ใช้ Production
      credentials; ค่า secret ปัจจุบันมองไม่เห็นจาก repository และต้องตรวจใน
      Render Dashboard ก่อน functional smoke ทุกครั้ง
- [x] API deploy, Prisma migration และ `GET /health` ผ่านบน Render Staging
- [x] สร้าง Firebase Staging, เปิด Email/Google, จำกัด Android API key และตั้ง
      `FIREBASE_PROJECT_ID` บน Render ให้ตรงกัน
- [x] ตั้ง RevenueCat Test Store products/entitlements/current offering และ
      authenticated sandbox webhook; transport/auth smoke ได้ HTTP 202 ตามคาด
- [x] Test Store purchase E2E ผ่านบน Android Emulator ด้วย Firebase UID
      (เป็นราคาทดสอบและไม่มีการเรียกเก็บเงินจริง)
- [x] Deploy true server resync, ตั้ง server REST key ใน Render Staging และทดสอบ
      Restore/resync E2E บน Android Emulator แล้ว
- [x] เตรียม RevenueCat Play Store app/products/entitlements/default offering,
      production Android public SDK key และ signed AAB แล้ว
- [ ] ยืนยันสิทธิ์ Play Console ด้วยมือถือ Android จริง แล้วสร้าง Play Console
      app/subscriptions (รายเดือนและรายปี ดูข้อ 6), service credentials และ
      internal testing; Emulator ใช้ยืนยันบัญชีขั้นตอนนี้ไม่ได้
- [ ] ยืนยันใน Render Dashboard ว่า R2/Gemini/ElevenLabs เป็น credentials ของ
      Staging จริงและยังใช้งานได้ก่อน functional smoke ห้ามอนุมานจากชื่อ
      `sync: false` ใน Blueprint ว่าค่าจริงถูกตั้งแล้ว
- [x] ตั้ง Staging เริ่มต้นเป็น `SOCIAL_PUBLISHER=disabled`; กำหนดให้สลับ
      PostPeer เฉพาะ controlled test ด้วยบัญชีทดสอบแล้วสลับกลับ
- [x] เตรียม Android Debug Firebase config แยกด้วย application id
      `com.postdee.postdee_mobile.staging`; Release ยังใช้ Production
- [x] Android Emulator ผ่าน Google Sign-In → Firebase ID token → Render Staging API
- [ ] ผ่าน smoke test ใน `docs/STAGING.md` บน release candidate เดียวกันก่อน
      deploy Production การ merge เข้า `main` และ Staging `/health` ผ่านอย่างเดียว
      ยังไม่ถือว่า provider E2E ผ่าน

---

## 1) สลับ provider เป็นของจริง (ตัวแปร env ของ API)

ค่าเริ่มต้นทั้งหมดเป็น `mock`/`memory` และใน `NODE_ENV=production` เซิร์ฟเวอร์จะไม่
ยอมสตาร์ทถ้า `AUTH_PROVIDER=mock` หรือ `BILLING_PROVIDER=mock` / `store`

| ตัวแปร | จาก → เป็น | คีย์/สิ่งที่ต้องมี |
|---|---|---|
| `NODE_ENV` | `development` → `production` | — |
| `AUTH_PROVIDER` | `mock` → `firebase` | `FIREBASE_PROJECT_ID` |
| `BILLING_PROVIDER` | `mock` → `revenuecat` (`store` ถูกปฏิเสธใน production เพราะยังไม่ได้ต่อระบบตรวจ App Store / Google Play) | webhook token + REST key (ดูข้อ 6) |
| `VIDEO_STORAGE` | `mock` → `r2` | `CLOUDFLARE_R2_*` |
| `CAPTION_PROVIDER` | `mock` → `gemini` | `GEMINI_API_KEY` |
| `TRANSCRIPTION_PROVIDER` | `mock` → `disabled` บน Production (เจ้าของตัดสินใจ 24 พ.ย. 2026: AI แคปชั่นส่งคลิปให้ Gemini โดยตรง) Staging ใช้ `elevenlabs` เป็นทางสำรอง | Production: ไม่ต้องมี · Staging: `ELEVENLABS_API_KEY` |
| `EDIT_PLAN_PROVIDER` | ไม่ต้องใช้แล้ว: เป็นของ AI ตัดต่อที่ยกเลิก โค้ดที่อ่านค่านี้ถูกลบเมื่อ 29 พ.ย. 2026 (ลบออกจาก Render ได้) | — |
| `SOCIAL_PUBLISHER` | `mock` → `postpeer` | (ดูข้อ 5) |
| `PUBLISH_QUEUE` | คง `memory` สำหรับหนึ่ง instance; เปลี่ยนเป็น `bullmq` เมื่อต้องการ durable/scale | `REDIS_URL` (Upstash) + worker แยก |
| `*_STORE` (post/subscription/analytics/template/captionUsage/aiEditUsage) | `memory` → `prisma` | `DATABASE_URL` |

> มีบันทึกการทดสอบเดิมของ **Gemini, Cloudflare R2 และ ElevenLabs** แต่ repository
> ยืนยันค่า secret หรือความพร้อมปัจจุบันไม่ได้ ต้องตรวจ Dashboard และทดสอบใหม่กับ
> release candidate ที่จะปล่อย

---

## 2) ฐานข้อมูล (Render PostgreSQL)

- [x] สร้าง Render PostgreSQL และ API แล้ว; ต้องตรวจ `DATABASE_URL` และ secrets
      ใน Dashboard ซ้ำก่อนเปิดจริง เพราะสถานะที่บันทึกไว้เป็น snapshot แบบลงวันที่
- [x] รัน migration: `npm run prisma:migrate:deploy`
      (รวม migration ใหม่ `*_add_partial_published_status` สำหรับสถานะ
      `PARTIAL_PUBLISHED` ที่เพิ่งเพิ่ม) Production รันตอน deploy แล้วตั้งแต่
      24 พ.ย. 2026 และอีกครั้ง 29 พ.ย. 2026 ("All migrations have been successfully
      applied." ดู `docs/PRODUCTION.md`)
- [ ] ตั้ง `*_STORE=prisma` ทุกตัว แล้วทดสอบ `GET /posts`, `POST /posts`,
      `GET /billing/subscription`

---

## 3) Worker แยก (สำคัญ — จำเป็นเมื่อ `PUBLISH_QUEUE=bullmq`)

- [ ] Deploy **worker service แยก** ที่รัน `npm run worker:publish`
- ⚠️ ถ้าไม่มี worker: โพสต์ทันทีและตั้งเวลา **จะค้างสถานะ QUEUED** ไม่ถูกประมวลผล
- worker ตัวนี้เป็นคนอัปเดตสถานะโพสต์ (QUEUED → PUBLISHED/PARTIAL_PUBLISHED/FAILED)
  Retry ทำเฉพาะ error ที่ยืนยันว่าปลอดภัย; network/timeout หรือ outcome ที่ไม่
  แน่นอนต้องหยุดและให้ผู้ใช้ตรวจปลายทางก่อน เพื่อไม่สร้างโพสต์ซ้ำ

---

## 4) การลบวิดีโอชั่วคราว (R2 lifecycle) — ต้องแยกประเภทไฟล์ก่อน

- การลบวิดีโอทันทีหลังโพสต์ถูก **ปิดเป็นค่าเริ่มต้น** (กัน PostPeer ดึงไฟล์ไม่ทันแล้ว
  โพสต์หลุดเงียบ)
- [ ] ห้ามตั้ง lifecycle ลบทั้ง prefix `uploads/` ภายใน 7 วัน เพราะโพสต์อาจตั้งเวลา
      ล่วงหน้าได้นานกว่านั้น ให้แยก prefix ของไฟล์ AI ชั่วคราวออกจากไฟล์ที่รอโพสต์ก่อน
      แล้วจึงตั้งอายุเฉพาะ prefix ชั่วคราว
- ✅ ตอนผู้ใช้ลบบัญชี API จะไล่ลบทุก object ใต้ owner prefix ของ Firebase UID
      ก่อนลบฐานข้อมูล; Production Blueprint ใช้ `UPLOAD_PROTOCOL_MODE=multipart`
      แล้ว (25 ต.ค. 2026) จึงไม่มี legacy signed upload ที่มาช้าหลังลบบัญชี
      แต่ lifecycle ยังจำเป็นสำหรับไฟล์ AI ชั่วคราว
- signed download URL ตั้งอายุขั้นต่ำ 1 ชม. แล้ว (ให้ PostPeer/Gemini ดึงทัน)

---

## 5) PostPeer (การโพสต์จริง — หัวใจของแอป)

- [ ] `SOCIAL_PUBLISHER=postpeer`, ตั้ง `POSTPEER_API_KEY`
- [ ] ในแอป ให้ผู้ใช้ทดสอบเชื่อมบัญชีผ่าน PostPeer แล้วกด refresh จนสถานะขึ้น connected
- [ ] `POSTPEER_*_ACCOUNT_ID` เป็น optional legacy/operator id เท่านั้น สำหรับ setup ที่ไม่มี per-user connection store
- [x] Profile creation ใส่ชื่อ pseudonymous ที่ PostPeer บังคับและ ensure `User`
      ก่อนบันทึก profile แล้ว
- [x] รองรับ `202 pending/publishing` ด้วย bounded poll ประมาณ 2 นาที, ไม่สร้าง
      external id ปลอม และ `GET /posts` คืน user-scoped `platformResults` แล้ว
- [x] Controlled-first request ใช้ YouTube `private` และ TikTok `SELF_ONLY`
      (`draft: false`) แล้ว; ก่อนเปิด public ต้องเพิ่มตัวเลือก privacy ที่ผู้ใช้ยืนยัน
- [ ] ยืนยันบน Render Dashboard ว่า Production ตั้ง `TIKTOK_DIRECT_POST_ENABLED=false`
      (TikTok โพสต์ตรงปิดอยู่: แอปซ่อนตัวเลือก และ API ตอบ
      `403 TIKTOK_DIRECT_POST_DISABLED`) เปิดเป็น `true` ได้เมื่อมีหลักฐานว่า
      ผู้ให้บริการเผยแพร่ผ่านการตรวจ (audit) ของ TikTok แล้ว ทดสอบโพสต์ตรงแบบ
      สาธารณะด้วยบัญชีทดสอบผ่านแล้ว และเจ้าของอนุมัติ
- [ ] ทดสอบโพสต์จริง 1 คลิปด้วยบัญชี disposable ที่เชื่อมแล้ว: TikTok,
      YouTube Shorts, Instagram Reels และ Facebook Page Reels พร้อมตรวจ URL/ID,
      partial/failed และ outcome-unknown ก่อน retry
- หมายเหตุ: `FACEBOOK_REELS` ส่ง PostPeer `platform: 'facebook'` กับ
  `platformSpecificData.contentType: 'reel'` เสมอ ไม่มี Page feed fallback;
  คง `PUBLISH|PAGE_DRAFT` และ optional `isAiGenerated` และต้องผ่าน Reel/draft E2E
  ด้วยบัญชีจริงก่อนใช้เป็นคำรับรอง production ใน Store
- หมายเหตุ: Shopee/Lazada ยังไม่รองรับใน PostPeer mapping (เพิ่มภายหลัง)

---

## 6) Subscription / การเก็บเงิน

- [x] เลือก RevenueCat เป็นเส้นทางหลัก: มือถือใช้ `purchases_flutter` + backend
      `BILLING_PROVIDER=revenuecat` + `REVENUECAT_WEBHOOK_AUTH_TOKEN`
- [x] สร้าง Test Store products `postdee_starter_monthly` / `postdee_pro_monthly`,
      entitlements, current offering และ webhook ของ Staging
- [x] ทดสอบซื้อ Test Store ด้วย Firebase UID บน Android Emulator สำเร็จ
- [x] Deploy `POST /billing/revenuecat/resync`, ตั้ง server REST key ใน Render
      Staging และทดสอบ true Restore/resync E2E บน Android Emulator แล้ว
- [x] เตรียม RevenueCat Play Store app, Starter/Pro products, entitlements,
      default offering, production Android public SDK key และ signed AAB แล้ว
- [ ] ทดสอบ renew/cancel/refund และ replay ด้วย Test Store
- [ ] ยืนยัน Play Console ด้วยมือถือ Android จริง จากนั้นสร้าง Play Console
      app/subscriptions, service credentials และ internal testing แล้วอัปโหลด AAB
      เพื่อทดสอบซื้อ/Restore ผ่าน Google Play จริง; Emulator ใช้ยืนยันบัญชีไม่ได้
- [x] หน้า Google Play เปิดให้ทุกคนเห็นแล้ว: ตั้ง `postDeePlayListingIsPublic`
      เป็น `true` และหน้าแรกของเว็บมีปุ่ม Google Play กับป้าย "แอปสำหรับ iPhone
      เร็วๆ นี้" แล้ว (22 ธ.ค. 2026)
- [ ] เมื่อหน้า App Store เปิด ให้เปลี่ยนป้าย "เร็วๆ นี้" ใน
      `apps/mobile/web/index.html` เป็นลิงก์ App Store และเปลี่ยนบรรทัด iPhone ใน
      หน้าเข้าสู่ระบบบนเว็บ (`postDeeSaysIphoneAppIsComing`) แล้ว deploy เว็บใหม่
      และเอาบรรทัด "ตอนนี้ต้องมีมือถือ Android…" (`hero.android`) ใต้ปุ่ม
      เริ่มใช้ฟรีออกพร้อมกัน
- [ ] ตั้ง product ใน App Store Connect และทดสอบซื้อบน iOS sandbox แยกต่างหาก
- [ ] สินค้ารายปี (เจ้าของตัดสินใจ 14 พ.ย. 2026): หลัง API และแอปรุ่นที่รองรับขึ้นแล้ว
      สร้าง `postdee_starter_yearly` / `postdee_pro_yearly` (และ
      `postdee_business_yearly` ถ้าจะขาย Business) ใน Play Console (base plan รายปี
      หนึ่งตัวต่อสินค้า แนะนำ id `yearly`) และ App Store Connect (subscription group
      เดียวกับตัวรายเดือน; Business > Pro > Starter โดยรายเดือนกับรายปีของแพ็กเกจ
      เดียวกันอยู่ level เดียวกัน) ผูกกับ entitlement เดิม `starter` / `pro` /
      `business` ใน RevenueCat แล้วทดสอบ sandbox บนมือถือจริง: ซื้อรายปีใหม่,
      รายเดือน → รายปี, รายปี → รายเดือน, อัปเกรด, ดาวน์เกรด, ยกเลิก, restore และคืนเงิน
      (ขั้นตอนเต็มใน `docs/PLAY_STORE_LISTING.md` หัวข้อ 9) ไม่ต้องตั้งค่าใหม่บน
      Render ถ้าใช้ product id ตามนี้
- [ ] (เฉพาะถ้าจะขาย Business) สร้าง subscription `postdee_business_monthly` และ
      `postdee_business_yearly` ใน Play Console / App Store Connect และ entitlement
      `business` ใน RevenueCat
      แล้วทดสอบซื้อ/ต่ออายุ/ยกเลิก/คืนเงิน/Restore บนมือถือจริง ก่อนตั้ง
      `BILLING_BUSINESS_ENABLED=true` บน Production (ค่าเริ่มต้นปิด, Blueprint
      ทั้งสองไม่ได้ตั้งไว้, และต้องใช้ `BILLING_PROVIDER=revenuecat` + REST key)
- ✅ มีตาข่ายกันหมดอายุแล้ว: ถ้า webhook พลาด ระบบจะตัดเป็น BASIC เมื่อเลย
      `currentPeriodEnd`

---

## 7) Firebase (Auth + Phone + Push)

- [x] ไฟล์ config มีครบแล้ว (`google-services.json`, `GoogleService-Info.plist`)
- [x] เพิ่ม SHA-1 และ SHA-256 ของ release keystore ใน Firebase และอัปเดต
      `google-services.json` ให้มี Android OAuth client ของ Release แล้ว (14 ก.ค. 2026)
- [x] Staging: เปิด Email/Password และ Google, เพิ่ม Debug SHA-1/SHA-256 และผ่าน
      Google Sign-In/token/API smoke บน Android Emulator
- [ ] Production: เปิด/ยืนยัน provider **Google, Apple, Phone, Cloud Messaging**
- [ ] iOS: เพิ่ม capability "Sign in with Apple" + "Push Notifications" + อัป APNs key
- [x] Android Debug Staging build ด้วย `staging.local.json`; ห้ามใช้ไฟล์นี้กับ
      Profile/Release ซึ่งยังผูก Firebase Production
- ✅ token รีเฟรชอัตโนมัติ + กู้ session ตอนเปิดแอปแล้ว (ไม่หลุดล็อกอินทุกครั้ง)
- ✅ มือถือส่ง device token ขึ้น `POST /devices` แล้ว (เก็บราย user, ลบตอนลบบัญชี)
- ✅ backend ยิงแจ้งเตือนผลโพสต์ (สำเร็จ/บางส่วน/ล้มเหลว) ไปยัง device ของ user หลังโพสต์เสร็จ ผ่าน `PublishNotifier` + `PushSender`
- ✅ เขียน adapter ส่งจริงด้วย firebase-admin ไว้แล้ว (`createFirebasePushSender`, โหลดแบบ dynamic import)
- ✅ ติดตั้ง `firebase-admin` ใน `apps/api` แล้ว (test/build ผ่าน, default ยังเป็น mock)
- ✅ **เปิดใช้ push จริงบน Production แล้ว (3 ธ.ค. 2026):** เจ้าของตั้ง `PUSH_SENDER=firebase` ใน Render Dashboard
  (ใช้ `FIREBASE_SERVICE_ACCOUNT_JSON` ที่มีอยู่แล้ว) และ `render.yaml` ตั้งค่าเดียวกัน
  ทดสอบบนมือถือจริงด้วยแอปจาก Google Play: ทีมงานตอบแชท → แจ้งเตือนเด้งภายในไม่กี่วินาที → แตะแล้วเปิดหน้าแชทถูก
  ถ้าต้องปิด ให้ตั้งกลับเป็น `mock` (ไม่ส่งแจ้งเตือน) ส่วน Staging ยังเป็น `mock`
- [x] Production ตั้ง `FIREBASE_AUTH_DELETE_ENABLED=true` แล้วตั้งแต่ 24 พ.ย. 2026
      (เจ้าของอนุมัติ, แก้ใน Render Dashboard และ `render.yaml` ตั้ง `"true"` ตรงกัน)
      ก่อนเปิดเซิร์ฟเวอร์วันเดียวกันตรวจผ่าน Chrome ของเจ้าของว่า
      `FIREBASE_SERVICE_ACCOUNT_JSON` เป็นของโปรเจกต์ Firebase Production และมีบทบาท
      Firebase Authentication Admin (ดู `docs/PRODUCTION.md` หัวข้อ "ตั้งค่า environment
      variable ที่ไม่ลับบน Production" และ "เปิด Production (`postdee-api`)")
      โหมดนี้ใช้ Firebase Admin ตรวจ token ที่ถูก revoke/ลบแล้วด้วย
  - [ ] ยังไม่มีบันทึกการทดสอบลบบัญชีจริงบน Production (ผ่านเฉพาะบน Staging)
        ต้องทดสอบลบบัญชีทดสอบในแอปรุ่น Production แล้วตรวจว่า Firebase/R2 ถูกลบครบ
- [x] Staging เปิด `FIREBASE_AUTH_DELETE_ENABLED=true` และ `UPLOAD_PROTOCOL_MODE=multipart`
      ตั้งแต่ 23 พ.ย. 2026 (เจ้าของขอ) ใช้ service account ชุด Staging ที่มีบทบาท
      Firebase Authentication Admin; ทดสอบลบบัญชีในแอปผ่านวันเดียวกัน (ดู `docs/STAGING.md`)
      ส่วนการลบกลุ่มบัญชีโซเชียลที่ผู้ให้บริการยังไม่ได้ทดสอบกับบริการจริง

- [x] โค้ด App Check (มีแค่แอปของแท้ที่เรียก API ได้) อยู่ใน main แล้วตั้งแต่ 25 พ.ย. 2026
      ทั้งแอปและ API แต่ API ยังเป็น `APP_CHECK_MODE` off
- [ ] ตั้ง App Check ใน Firebase console (Production: Play Integrity + DeviceCheck,
      Staging: debug provider + debug token ของเครื่องทดสอบ) ดู `FIREBASE_SETUP.md`
- [ ] Staging `APP_CHECK_MODE=monitor` แล้วตามด้วย `enforce` หลังตรวจผลบน Pixel_8
- [ ] Production `APP_CHECK_MODE=monitor` ตั้งแต่ช่วงทดสอบแบบปิด แล้วเปลี่ยนเป็น
      `enforce` เมื่อคำขอที่ล็อกอินแล้วเกือบทั้งหมดมี token ถูกต้อง (เจ้าของอนุมัติทุกขั้น)

---

## 8) ทดสอบบนเครื่องจริง (smoke test ปลายทาง)

- [x] อัปเดต `ffmpeg_kit_flutter_new_video` เป็น `2.3.2` ซึ่งรวม FFmpeg 8.1.2
      และการแก้ CVE-2026-8461 สำหรับ Android/iOS แล้ว
- [x] Android API 34 Emulator: เลือกคลิป 720×1280, อ่าน metadata, เรนเดอร์ AI
      เป็น MP4 และเปิด preview/เลื่อนเวลาได้ด้วย FFmpeg 8.1.2
- [ ] ทดสอบการประมวลผลวิดีโอด้วย FFmpeg 8.1.2 (ดึงเสียงสำหรับ AI แคปชั่นและดึงเฟรมหน้าปก)
      บน Android และ iPhone จริงก่อนรับไฟล์จากผู้ใช้ทั่วไป ระหว่างนี้ให้ทดสอบเฉพาะคลิปที่ทีมสร้างหรือเชื่อถือได้
- [ ] ล็อกอิน Google + Apple + ยืนยันเบอร์ (OTP) สำเร็จ บนมือถือจริง
- [ ] อัปคลิป → โพสต์ทันที → ขึ้นจริงทุก capability ที่ระบุไว้ → provider URL/ID
      และ `GET /posts.platformResults` ตรงกัน (Facebook ต้องเป็น Page Reel)
- [ ] ตั้งเวลาโพสต์ → ปฏิทินแสดง → ถึงเวลาแล้วโพสต์จริง
- [ ] AI แคปชั่นจากคลิป (ทุกแพ็กเกจที่จ่ายเงิน Starter/Pro/Business: ส่งคลิปหรือเสียงคลิป
      พร้อมภาพนิ่งสูงสุด 10 เฟรม; โหมด Smart ใช้ 2 เครดิตและดูคลิปตัวอย่าง 480p เมื่อคลิปใหญ่
      แสดงเฉพาะเมื่อตั้ง `AI_CAPTION_SMART_ENABLED=true`)
- ~~AI ตัดต่อ/ซับ (Pro) + export บนเครื่อง~~ ยกเลิกแล้ว ไม่ต้องทดสอบก่อนเปิด (ดูตาราง Retired Features ใน `AGENTS.md`)
- [ ] ซื้อแพ็กเกจ (sandbox) → ปลดล็อกฟีเจอร์
- [x] Staging 26 ต.ค. 2026: ลบบัญชีทดสอบผ่านทั้งทางแอป (`DELETE /account`) และหน้าแอดมิน
      ข้อมูลและ Firebase UID หายจริง; ยังไม่ครอบคลุม PostPeer และ R2 object จริง (ดู `docs/STAGING.md`)
- [ ] ลบบัญชี → โปรไฟล์/โพสต์/R2/Firebase UID หายจริง และแพ็กเกจใน Store
      ยังแสดงขั้นตอนจัดการสมาชิกแยกอย่างถูกต้อง

---

## 9) ภายหลัง (ไม่บล็อกการเปิด)

- [ ] Sentry (error tracking) — โค้ดมีแล้วแบบ opt-in ทั้ง API (รวม worker ในตัว) และ mobile;
      งานที่เหลือคือตั้ง `SENTRY_DSN` และ Mobile define ต่อ environment แล้วยืนยันว่ารายงานไปถึงจริง
- [ ] ไฟล์ symbols ของ build ที่พรางโค้ด — build ขึ้น Store ของ Android และ iOS ใช้ `--obfuscate` กับ `--split-debug-info` แล้ว;
      งานที่เหลือคือตั้งการอัปโหลด symbols ให้ระบบรายงานข้อผิดพลาดอัตโนมัติ ระหว่างนี้ต้องเก็บโฟลเดอร์ symbols คู่กับทุก release แล้วใช้ `flutter symbolize` อ่าน stack trace เอง
- [x] FCM backend sender + device token endpoint มีในโค้ดแล้ว; Production ตั้ง `PUSH_SENDER=firebase`
      และทดสอบบน Android จริงผ่านแล้ว (3 ธ.ค. 2026); งานที่เหลือคือตั้ง APNs และทดสอบบน iPhone
- ~~Analytics: ตัวดึง views/likes จริงจากแพลตฟอร์ม (ตอนนี้แสดง 0)~~ — **ยกเลิกแล้ว**
  ตาม [Retired Features ใน AGENTS.md](AGENTS.md#retired-features-do-not-revive);
  การดึงสถิติโพสต์โซเชียลไม่ใช่งานเปิดบริการที่เหลือ
- [ ] PostPeer: รองรับ Shopee/Lazada + ยิงรวมหลายแพลตฟอร์มในคอลเดียว
- [ ] รองรับ Shopee/Lazada ครบทั้ง backend (validation/Prisma enum) + โลโก้จริง
