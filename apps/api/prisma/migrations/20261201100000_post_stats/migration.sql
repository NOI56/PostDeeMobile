-- Post stats on Home (POST_STATS_SYNC, default off). Additive only: four new
-- columns with defaults or NULL on PlatformPublish, one new index, and a new
-- table that cascades with its platform row. No backfill; older API builds
-- never read or write the new columns or table.

-- Latest totals read from PostProxy (views and likes already exist).
ALTER TABLE "PlatformPublish" ADD COLUMN     "comments" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "shares" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "statsUpdatedAt" TIMESTAMP(3),
ADD COLUMN     "statsCheckedAt" TIMESTAMP(3);

-- Post stats sync: published rows by publish time (read for 30 days).
CREATE INDEX "PlatformPublish_status_publishedAt_idx" ON "PlatformPublish"("status", "publishedAt");

-- CreateTable
CREATE TABLE "PlatformPublishStatsDay" (
    "id" TEXT NOT NULL,
    "platformPublishId" TEXT NOT NULL,
    "day" DATE NOT NULL,
    "views" INTEGER NOT NULL DEFAULT 0,
    "likes" INTEGER NOT NULL DEFAULT 0,
    "comments" INTEGER NOT NULL DEFAULT 0,
    "shares" INTEGER NOT NULL DEFAULT 0,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "PlatformPublishStatsDay_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "PlatformPublishStatsDay_day_idx" ON "PlatformPublishStatsDay"("day");

-- CreateIndex
CREATE UNIQUE INDEX "PlatformPublishStatsDay_platformPublishId_day_key" ON "PlatformPublishStatsDay"("platformPublishId", "day");

-- AddForeignKey
ALTER TABLE "PlatformPublishStatsDay" ADD CONSTRAINT "PlatformPublishStatsDay_platformPublishId_fkey" FOREIGN KEY ("platformPublishId") REFERENCES "PlatformPublish"("id") ON DELETE CASCADE ON UPDATE CASCADE;
