-- Post media retention: records when a finished post's video and cover files
-- were deleted from storage. Nullable, so existing rows keep their files.
ALTER TABLE "Post" ADD COLUMN "mediaDeletedAt" TIMESTAMP(3);

-- Lets the retention sweep read finished posts whose files are still kept,
-- oldest first, without walking deleted ones.
CREATE INDEX "Post_mediaDeletedAt_updatedAt_idx" ON "Post"("mediaDeletedAt", "updatedAt");
