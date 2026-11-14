-- Account sets (owner decision 2026-11-14): a member's accounts are grouped in
-- numbered sets ("account 1", "account 2", ...), each with at most one account
-- per platform. This replaces the per-platform account list of
-- 20261114120000_social_connection_multi_account (Staging only).

-- AlterTable
ALTER TABLE "SocialConnection" ADD COLUMN "setNumber" INTEGER NOT NULL DEFAULT 1;

-- A member who already holds two accounts of one platform keeps both: the
-- earlier connected stays in set 1, the next ones move to sets 2, 3, ...
UPDATE "SocialConnection" AS connection
SET "setNumber" = ranked.position
FROM (
    SELECT "id", ROW_NUMBER() OVER (PARTITION BY "userId", "platform" ORDER BY "connectedAt", "id") AS position
    FROM "SocialConnection"
) AS ranked
WHERE connection."id" = ranked."id" AND ranked.position > 1;

-- DropIndex
DROP INDEX "SocialConnection_userId_platform_idx";

-- CreateIndex
CREATE UNIQUE INDEX "SocialConnection_userId_platform_setNumber_key" ON "SocialConnection"("userId", "platform", "setNumber");

-- The active-account choice now belongs to the set.
ALTER TABLE "SocialConnection" DROP COLUMN "activeSelectedAt";

-- AlterTable
ALTER TABLE "SocialConnectAttempt" ADD COLUMN "setNumber" INTEGER NOT NULL DEFAULT 1;

-- CreateTable
CREATE TABLE "SocialAccountSet" (
    "userId" TEXT NOT NULL,
    "setNumber" INTEGER NOT NULL,
    "name" TEXT,
    "activeSelectedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "SocialAccountSet_pkey" PRIMARY KEY ("userId", "setNumber")
);

-- AddForeignKey
ALTER TABLE "SocialAccountSet" ADD CONSTRAINT "SocialAccountSet_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
