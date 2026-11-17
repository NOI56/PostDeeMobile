-- Post thumbnails: a small display-only still the app shows for a post after
-- its video and cover files are deleted by post media retention. Nullable,
-- so existing rows and older clients that send no thumbnail keep working.
ALTER TABLE "Post" ADD COLUMN "thumbnailS3Key" TEXT;
