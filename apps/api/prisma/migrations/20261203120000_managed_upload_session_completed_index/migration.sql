-- Lets the unused-upload release walk COMPLETED sessions in completion order.
CREATE INDEX "ManagedUploadSession_status_completedAt_id_idx" ON "ManagedUploadSession"("status", "completedAt", "id");
