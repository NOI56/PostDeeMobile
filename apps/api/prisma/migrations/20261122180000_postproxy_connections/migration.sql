-- PostProxy connections. Additive only: new columns with defaults or NULL and
-- a new table, so existing rows read as PostPeer and older API builds keep
-- working (they never read or write the new columns).

-- Which provider a saved connection belongs to. Every existing row is PostPeer.
ALTER TABLE "SocialConnection" ADD COLUMN "provider" TEXT NOT NULL DEFAULT 'POSTPEER';

-- PostProxy Facebook: the chosen Page (placement) id used for posting.
ALTER TABLE "SocialConnection" ADD COLUMN "providerPlacementId" TEXT;

-- Which provider a pending connect attempt belongs to, the hash of its return
-- token, where the return route sends the browser, and what the return URL
-- reported (never trusted alone).
ALTER TABLE "SocialConnectAttempt" ADD COLUMN "provider" TEXT NOT NULL DEFAULT 'POSTPEER';
ALTER TABLE "SocialConnectAttempt" ADD COLUMN "returnTokenHash" TEXT;
ALTER TABLE "SocialConnectAttempt" ADD COLUMN "returnTarget" TEXT;
ALTER TABLE "SocialConnectAttempt" ADD COLUMN "providerResult" JSONB;

CREATE UNIQUE INDEX "SocialConnectAttempt_returnTokenHash_key" ON "SocialConnectAttempt"("returnTokenHash");

-- One PostProxy profile group per account set.
CREATE TABLE "PostProxyProfileGroup" (
    "userId" TEXT NOT NULL,
    "setNumber" INTEGER NOT NULL,
    "groupId" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PostProxyProfileGroup_pkey" PRIMARY KEY ("userId", "setNumber")
);

CREATE UNIQUE INDEX "PostProxyProfileGroup_groupId_key" ON "PostProxyProfileGroup"("groupId");

ALTER TABLE "PostProxyProfileGroup" ADD CONSTRAINT "PostProxyProfileGroup_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
