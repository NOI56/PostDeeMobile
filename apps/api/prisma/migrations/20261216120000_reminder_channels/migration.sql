-- Reminder channels (2026-12-16): accounts saved by name only (an Instagram
-- personal account, a Facebook profile or group) that PostDee cannot post to;
-- at the post time it pushes a reminder and the member posts by hand.
-- Additive only: nullable columns or columns with defaults, no backfill and
-- no new index. Existing rows keep their meaning; older API builds never read
-- or write these columns.

-- PERSONAL (Instagram), PROFILE or GROUP (Facebook) on REMINDER connections.
ALTER TABLE "SocialConnection" ADD COLUMN "accountKind" TEXT;

-- True for reminder posts made on Pro or Business: they count no post unit.
ALTER TABLE "Post" ADD COLUMN "unitFree" BOOLEAN NOT NULL DEFAULT false;

-- Reminder rows (deliveryProvider 'REMINDER'): push time, answer time, answer.
ALTER TABLE "PlatformPublish" ADD COLUMN "memberNotifiedAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "memberConfirmedAt" TIMESTAMP(3);
ALTER TABLE "PlatformPublish" ADD COLUMN "memberResult" TEXT;

-- What the installed app can show (e.g. 'reminders').
ALTER TABLE "DeviceToken" ADD COLUMN "capabilities" TEXT[] DEFAULT ARRAY[]::TEXT[];
