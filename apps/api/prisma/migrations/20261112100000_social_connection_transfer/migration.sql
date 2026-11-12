-- A saved social account that left a member (moved to another member after
-- confirmed OAuth). Read-only history; no existing row changes.
-- CreateTable
CREATE TABLE "SocialConnectionTransfer" (
    "id" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "fromUserId" TEXT NOT NULL,
    "toUserId" TEXT,
    "displayName" TEXT,
    "kind" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "SocialConnectionTransfer_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "SocialConnectionTransfer_fromUserId_createdAt_idx" ON "SocialConnectionTransfer"("fromUserId", "createdAt");

-- CreateIndex
CREATE INDEX "SocialConnectionTransfer_toUserId_idx" ON "SocialConnectionTransfer"("toUserId");

-- AddForeignKey
ALTER TABLE "SocialConnectionTransfer" ADD CONSTRAINT "SocialConnectionTransfer_fromUserId_fkey" FOREIGN KEY ("fromUserId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "SocialConnectionTransfer" ADD CONSTRAINT "SocialConnectionTransfer_toUserId_fkey" FOREIGN KEY ("toUserId") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;

