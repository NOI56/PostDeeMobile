-- Optional per-platform video upload keys. Nullable: existing posts keep
-- sending videoS3Key to every platform.
ALTER TABLE "Post" ADD COLUMN "platformVideoS3Keys" JSONB;
