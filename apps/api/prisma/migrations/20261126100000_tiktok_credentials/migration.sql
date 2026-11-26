-- Direct TikTok publishing, step 1 (TIKTOK_PUBLISHER=direct). Additive only:
-- a new table that nothing reads or writes until the connect flow ships, so
-- existing rows and older API builds are unaffected. Rows cascade from
-- SocialConnection, which cascades from User, so disconnecting or deleting
-- the account removes the stored (sealed) tokens.
CREATE TABLE "TikTokCredential" (
    "connectionId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "openId" TEXT NOT NULL,
    "accessTokenSealed" TEXT NOT NULL,
    "accessExpiresAt" TIMESTAMP(3) NOT NULL,
    "refreshTokenSealed" TEXT NOT NULL,
    "refreshExpiresAt" TIMESTAMP(3) NOT NULL,
    "scopes" TEXT[],
    "keyVersion" INTEGER NOT NULL DEFAULT 1,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "TikTokCredential_pkey" PRIMARY KEY ("connectionId")
);

CREATE INDEX "TikTokCredential_userId_idx" ON "TikTokCredential"("userId");

CREATE INDEX "TikTokCredential_refreshExpiresAt_idx" ON "TikTokCredential"("refreshExpiresAt");

ALTER TABLE "TikTokCredential" ADD CONSTRAINT "TikTokCredential_connectionId_fkey" FOREIGN KEY ("connectionId") REFERENCES "SocialConnection"("id") ON DELETE CASCADE ON UPDATE CASCADE;
