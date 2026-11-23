-- Paid extra account sets (SOCIAL_EXTRA_SETS_ENABLED). Additive only: a new
-- table, so existing rows and older API builds are unaffected (they never
-- read or write it). One row per member, kept after the add-on ends;
-- cascades from User, so account deletion removes it.
CREATE TABLE "ExtraAccountSetSubscription" (
    "userId" TEXT NOT NULL,
    "productId" TEXT NOT NULL,
    "boughtSets" INTEGER NOT NULL,
    "status" TEXT NOT NULL,
    "periodEnd" TIMESTAMP(3),
    "willRenew" BOOLEAN NOT NULL DEFAULT true,
    "billingIssue" BOOLEAN NOT NULL DEFAULT false,
    "continuingSets" INTEGER NOT NULL DEFAULT 0,
    "store" TEXT NOT NULL,
    "environment" TEXT NOT NULL,
    "lapsedFromSets" INTEGER,
    "lapsedAt" TIMESTAMP(3),
    "lastEventId" TEXT,
    "lastEventTimestampMs" BIGINT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ExtraAccountSetSubscription_pkey" PRIMARY KEY ("userId")
);

ALTER TABLE "ExtraAccountSetSubscription" ADD CONSTRAINT "ExtraAccountSetSubscription_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
