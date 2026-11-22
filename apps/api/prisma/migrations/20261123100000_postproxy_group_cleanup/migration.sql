-- Automatic PostProxy group cleanup (SOCIAL_GROUP_CLEANUP). Additive only:
-- nullable columns, so existing rows read as "nothing pending" and older API
-- builds keep working (they never read or write the new columns).

-- When the account set was first seen locked by the plan limit, and first
-- seen without an active connected profile. NULL = not now.
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "lockedSince" TIMESTAMP(3);
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "unhealthySince" TIMESTAMP(3);

-- The warning push sent for a coming removal, and why
-- (SET_LOCKED | INACTIVE_FREE_ACCOUNT | CONNECTIONS_UNHEALTHY).
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "cleanupWarnedAt" TIMESTAMP(3);
ALTER TABLE "PostProxyProfileGroup" ADD COLUMN "cleanupWarnReason" TEXT;
