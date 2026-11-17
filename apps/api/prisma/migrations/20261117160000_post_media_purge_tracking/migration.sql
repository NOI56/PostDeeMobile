-- Post media retention: records when every file of a marked post was
-- confirmed deleted from storage. A post marked by mediaDeletedAt with no
-- mediaPurgedAt still owes a deletion, which later sweeps retry. Nullable;
-- posts already marked before this column existed are retried once (deleting
-- an already deleted object succeeds), then recorded.
ALTER TABLE "Post" ADD COLUMN "mediaPurgedAt" TIMESTAMP(3);

-- Lets the sweep read marked posts that still owe a deletion, oldest mark
-- first, without walking the posts whose files are long gone.
CREATE INDEX "Post_mediaPurgedAt_mediaDeletedAt_id_idx" ON "Post"("mediaPurgedAt", "mediaDeletedAt", "id");
