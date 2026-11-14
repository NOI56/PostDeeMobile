-- Saved channel setups (channel presets). Additive only: one new table that
-- cascades from User, so account deletion removes a member's presets.
-- CreateTable
CREATE TABLE "ChannelPreset" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "channels" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ChannelPreset_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "ChannelPreset_userId_createdAt_idx" ON "ChannelPreset"("userId", "createdAt");

-- AddForeignKey
ALTER TABLE "ChannelPreset" ADD CONSTRAINT "ChannelPreset_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
