-- Lets the publish scheduler read only due posts (PostStore.listDue) instead
-- of walking every finished post. Index only: no row is read or changed.
CREATE INDEX "Post_status_scheduledAt_id_idx" ON "Post"("status", "scheduledAt", "id");
