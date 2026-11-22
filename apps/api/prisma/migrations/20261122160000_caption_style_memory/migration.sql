-- Saved AI-caption writing style (caption style memory). Additive only: one
-- new table keyed by the user id that cascades from User, so account deletion
-- removes a member's saved style.
-- CreateTable
CREATE TABLE "CaptionStyleMemory" (
    "userId" TEXT NOT NULL,
    "rememberEdits" BOOLEAN NOT NULL DEFAULT true,
    "slots" JSONB NOT NULL DEFAULT '[]',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "CaptionStyleMemory_pkey" PRIMARY KEY ("userId")
);

-- AddForeignKey
ALTER TABLE "CaptionStyleMemory" ADD CONSTRAINT "CaptionStyleMemory_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
