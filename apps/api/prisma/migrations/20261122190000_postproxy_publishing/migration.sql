-- PostProxy publishing. Additive only: nullable columns or columns with
-- defaults on Post and PlatformPublish, new indexes, and a new table, so
-- existing rows keep their meaning (legacy in-process publishing) and older
-- API builds keep working (they never read or write the new columns).

-- POSTPROXY for posts handed to PostProxy; NULL = legacy in-process publishing.
ALTER TABLE "Post" ADD COLUMN "publishProvider" TEXT;

-- Platforms whose post unit was returned because the post never reached them.
-- Existing rows get the empty default, so every count stays as it was.
ALTER TABLE "Post" ADD COLUMN "refundedPlatforms" "Platform"[] DEFAULT ARRAY[]::"Platform"[];

-- PostProxy outbox state per platform row.
ALTER TABLE "PlatformPublish" ADD COLUMN "providerAttempts" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "PlatformPublish" ADD COLUMN "providerNextAttemptAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "providerAcceptedAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "providerLastError" TEXT;
ALTER TABLE "PlatformPublish" ADD COLUMN "providerGeneration" INTEGER NOT NULL DEFAULT 0;
-- When the platform is due (the give-ups count from it), and whether its unit
-- is returned after a failure that never reached the social platform.
ALTER TABLE "PlatformPublish" ADD COLUMN "providerDueAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "providerRefundable" BOOLEAN NOT NULL DEFAULT false;

-- Outbox and reconciler: waiting rows whose next step is due.
CREATE INDEX "PlatformPublish_status_providerNextAttemptAt_idx" ON "PlatformPublish"("status", "providerNextAttemptAt");

-- Result webhooks look rows up by the PostProxy post id.
CREATE INDEX "PlatformPublish_providerPostId_idx" ON "PlatformPublish"("providerPostId");

-- 24-hour give-up and schedule guard: waiting rows by due time.
CREATE INDEX "PlatformPublish_status_providerDueAt_idx" ON "PlatformPublish"("status", "providerDueAt");

-- Settle sweep: rows that became final recently.
CREATE INDEX "PlatformPublish_status_updatedAt_idx" ON "PlatformPublish"("status", "updatedAt");

-- Schedule guard: one owner's waiting posts.
CREATE INDEX "Post_userId_status_idx" ON "Post"("userId", "status");

-- PostProxy posts owed a DELETE, retried until PostProxy confirms. No member
-- data and no foreign key: a record outlives the post it came from.
CREATE TABLE "PostProxyPendingDelete" (
    "providerPostId" TEXT NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "nextAttemptAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "lastError" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PostProxyPendingDelete_pkey" PRIMARY KEY ("providerPostId")
);

CREATE INDEX "PostProxyPendingDelete_nextAttemptAt_idx" ON "PostProxyPendingDelete"("nextAttemptAt");
