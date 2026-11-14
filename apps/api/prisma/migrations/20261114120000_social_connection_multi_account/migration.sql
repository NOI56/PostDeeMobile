-- A member may connect more than one account per platform (plan limit).
-- The per-platform uniqueness moves to an ordinary lookup index; each social
-- account still belongs to one member (platform+externalAccountId and
-- postPeerAccountId stay unique).
DROP INDEX "SocialConnection_userId_platform_key";
CREATE INDEX "SocialConnection_userId_platform_idx" ON "SocialConnection"("userId", "platform");

-- Nullable: set when the member picks which accounts stay active after a
-- downgrade. Accounts without it rank by connectedAt.
ALTER TABLE "SocialConnection" ADD COLUMN "activeSelectedAt" TIMESTAMP(3);
