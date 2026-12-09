-- Two post-allowance fixes (2026-12-10). Additive only: a new table that
-- cascades from User and a Post column with a constant default (no table
-- rewrite). Older code never reads or writes either, so a rollback keeps
-- working; existing rows keep today's counting.

-- A monthly post unit returned because the post never reached a platform,
-- with when it was returned, so a unit returned in a later month than the
-- post was created counts in the month it was returned. Refunds recorded
-- before this table have no row and keep counting in their post's own month.
-- CreateTable
CREATE TABLE "MonthlyPostUnitReturn" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "postId" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "postCreatedAt" TIMESTAMP(3) NOT NULL,
    "returnedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "MonthlyPostUnitReturn_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "MonthlyPostUnitReturn_userId_returnedAt_idx" ON "MonthlyPostUnitReturn"("userId", "returnedAt");

-- AddForeignKey
ALTER TABLE "MonthlyPostUnitReturn" ADD CONSTRAINT "MonthlyPostUnitReturn_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Posts paid for by the free plan's one-time welcome grant, which a paid
-- plan's monthly allowance never counts. Existing rows get false and keep
-- counting in their calendar month, as before.
-- AlterTable
ALTER TABLE "Post" ADD COLUMN "freeWelcome" BOOLEAN NOT NULL DEFAULT false;
