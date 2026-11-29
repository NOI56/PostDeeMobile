-- Direct TikTok publishing (TIKTOK_PUBLISHER=direct, step 3). Additive only:
-- a nullable column with no backfill and one new index. Existing rows stay
-- null and keep their meaning (the post's provider); older API builds never
-- read or write the column, and their PostProxy 24-hour give-up still fails a
-- 'TIKTOK' row with a refund after a rollback.

-- 'TIKTOK' for platform rows PostDee's own TikTok app delivers; NULL = the post's provider.
ALTER TABLE "PlatformPublish" ADD COLUMN     "deliveryProvider" TEXT;

-- Direct TikTok runner: waiting TIKTOK rows whose send or result check is due.
CREATE INDEX "PlatformPublish_deliveryProvider_status_providerNextAttempt_idx" ON "PlatformPublish"("deliveryProvider", "status", "providerNextAttemptAt");
