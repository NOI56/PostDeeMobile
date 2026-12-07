-- Free plan welcome grant (owner decision 2026-12-07). Additive only: one row
-- per phone number code and per account. "phoneHash" is a keyed one-way code
-- (HMAC) of the verified number, never the number. The row stays after
-- account deletion with "userId" set to NULL, so the same number never
-- claims a second grant. Existing members have no row; their grant starts the
-- first time the server sees them on Basic with a verified phone.
CREATE TABLE "FreeWelcomeGrant" (
    "phoneHash" TEXT NOT NULL,
    "userId" TEXT,
    "startedAt" TIMESTAMP(3) NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "postUnitsGranted" INTEGER NOT NULL,
    "aiCaptionsGranted" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "FreeWelcomeGrant_pkey" PRIMARY KEY ("phoneHash")
);

CREATE UNIQUE INDEX "FreeWelcomeGrant_userId_key" ON "FreeWelcomeGrant"("userId");

ALTER TABLE "FreeWelcomeGrant" ADD CONSTRAINT "FreeWelcomeGrant_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;
