-- Automatic PostProxy group cleanup (SOCIAL_GROUP_CLEANUP). Additive only:
-- nullable columns and new tables, so existing rows read as "nothing
-- pending" and older API builds keep working (they never read or write them).

-- When the account set was first seen locked by the plan limit, and first
-- seen without an active connected profile. NULL = not now.
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "lockedSince" TIMESTAMP(3);
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "unhealthySince" TIMESTAMP(3);

-- First run that read the group without any profile. The group counts as
-- empty only when a later run reads it empty again.
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "emptySeenAt" TIMESTAMP(3);

-- The warning sent for a coming removal, why
-- (SET_LOCKED | INACTIVE_FREE_ACCOUNT | CONNECTIONS_UNHEALTHY), and the
-- earliest time the group may then be deleted (shown in the app).
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "cleanupWarnedAt" TIMESTAMP(3);
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "cleanupWarnReason" TEXT;
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "cleanupDeleteAfter" TIMESTAMP(3);

-- One row per cleanup warning or removal, for the admin console. Cascades
-- from User, so account deletion removes it.
CREATE TABLE "SocialGroupCleanupEvent" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "setNumber" INTEGER NOT NULL,
    "action" TEXT NOT NULL,
    "reason" TEXT NOT NULL,
    "deleteAfter" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "SocialGroupCleanupEvent_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "SocialGroupCleanupEvent_userId_createdAt_idx" ON "SocialGroupCleanupEvent"("userId", "createdAt");

ALTER TABLE "SocialGroupCleanupEvent" ADD CONSTRAINT "SocialGroupCleanupEvent_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Where a background sweep resumes after a restart (one row per job).
CREATE TABLE "BackgroundJobCursor" (
    "name" TEXT NOT NULL,
    "cursor" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "BackgroundJobCursor_pkey" PRIMARY KEY ("name")
);
