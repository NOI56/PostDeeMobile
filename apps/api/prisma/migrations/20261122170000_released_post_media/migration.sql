-- Files of deleted posts whose storage deletion is owed. Additive only: one
-- new table that cascades from User, so account deletion removes the rows
-- (and the owner storage prefix delete removes the files). Existing rows are
-- untouched: posts deleted before this migration left no record, so their
-- files are not found by this change.
-- CreateTable
CREATE TABLE "ReleasedPostMedia" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "storageKey" TEXT NOT NULL,
    "releasedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "claimedAt" TIMESTAMP(3),
    "purgedAt" TIMESTAMP(3),

    CONSTRAINT "ReleasedPostMedia_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "ReleasedPostMedia_userId_storageKey_key" ON "ReleasedPostMedia"("userId", "storageKey");

-- CreateIndex
CREATE INDEX "ReleasedPostMedia_claimedAt_releasedAt_id_idx" ON "ReleasedPostMedia"("claimedAt", "releasedAt", "id");

-- CreateIndex
CREATE INDEX "ReleasedPostMedia_purgedAt_claimedAt_id_idx" ON "ReleasedPostMedia"("purgedAt", "claimedAt", "id");

-- AddForeignKey
ALTER TABLE "ReleasedPostMedia" ADD CONSTRAINT "ReleasedPostMedia_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
