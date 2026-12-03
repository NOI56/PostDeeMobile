-- Capacity alerts. Additive only: the last team push of each capacity check
-- (checkId such as 'posts:YOUTUBE_SHORTS:PAID'), so a deploy does not repeat
-- a push. No member data and no relation to "User"; a missing row means the
-- check was never pushed.
CREATE TABLE "AdminCapacityAlert" (
    "checkId" TEXT NOT NULL,
    "level" TEXT NOT NULL,
    "value" INTEGER NOT NULL,
    "lastSentAt" TIMESTAMP(3) NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "AdminCapacityAlert_pkey" PRIMARY KEY ("checkId"),
    CONSTRAINT "AdminCapacityAlert_level" CHECK ("level" IN ('WATCH', 'PROBLEM'))
);
