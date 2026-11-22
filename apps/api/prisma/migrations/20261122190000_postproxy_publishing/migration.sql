-- PostProxy publishing. Additive only: a nullable column on Post and new
-- PlatformPublish columns with defaults or NULL, so existing rows keep their
-- meaning (legacy in-process publishing) and older API builds keep working
-- (they never read or write the new columns).

-- POSTPROXY for posts handed to PostProxy; NULL = legacy in-process publishing.
ALTER TABLE "Post" ADD COLUMN "publishProvider" TEXT;

-- PostProxy outbox state per platform row.
ALTER TABLE "PlatformPublish" ADD COLUMN "providerAttempts" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "PlatformPublish" ADD COLUMN "providerNextAttemptAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "providerAcceptedAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "providerLastError" TEXT;
ALTER TABLE "PlatformPublish" ADD COLUMN "providerGeneration" INTEGER NOT NULL DEFAULT 0;

-- Outbox and reconciler: waiting rows whose next step is due.
CREATE INDEX "PlatformPublish_status_providerNextAttemptAt_idx" ON "PlatformPublish"("status", "providerNextAttemptAt");

-- Result webhooks look rows up by the PostProxy post id.
CREATE INDEX "PlatformPublish_providerPostId_idx" ON "PlatformPublish"("providerPostId");
