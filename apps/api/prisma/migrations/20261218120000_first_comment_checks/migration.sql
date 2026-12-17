-- Automatic first comment checks (2026-12-18): after a PostProxy platform row
-- is PUBLISHED, PostDee looks for its first comment through PostProxy's
-- comments list, pins it on TikTok and pushes the member when it did not go
-- up. Additive only: nullable columns or a column with a default, and one new
-- index. No backfill: rows published before this change are never checked.
-- Older API builds never read or write these columns, so a rollback of the
-- code needs no change to the data.

-- The check's state, next due time, checks (or pin requests) made, the
-- matched comment's PostProxy id and when the check last wrote a result. No
-- comment text or author is stored.
ALTER TABLE "PlatformPublish" ADD COLUMN "firstCommentState" TEXT,
ADD COLUMN "firstCommentCheckAt" TIMESTAMP(3),
ADD COLUMN "firstCommentChecks" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN "firstCommentProviderId" TEXT,
ADD COLUMN "firstCommentUpdatedAt" TIMESTAMP(3);

-- First comment checks: rows whose next check is due.
CREATE INDEX "PlatformPublish_firstCommentCheckAt_idx" ON "PlatformPublish"("firstCommentCheckAt");
