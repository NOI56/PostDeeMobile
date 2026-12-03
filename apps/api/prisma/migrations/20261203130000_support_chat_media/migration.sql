-- Support chat stickers, pictures and typing dots. Additive only: existing
-- messages become TEXT and installed app builds keep reading the same fields.

-- Last "is typing" signal from each side of a conversation.
ALTER TABLE "SupportThread" ADD COLUMN "memberTypingAt" TIMESTAMP(3);
ALTER TABLE "SupportThread" ADD COLUMN "teamTypingAt" TIMESTAMP(3);

-- TEXT, STICKER or IMAGE; a sticker names one of the app's own stickers.
ALTER TABLE "SupportMessage" ADD COLUMN "kind" TEXT NOT NULL DEFAULT 'TEXT';
ALTER TABLE "SupportMessage" ADD COLUMN "stickerId" TEXT;

-- A sticker or picture message carries no text, so only TEXT messages still
-- need a body. Older app builds only write TEXT and keep passing this rule.
ALTER TABLE "SupportMessage" DROP CONSTRAINT "SupportMessage_body_length";
ALTER TABLE "SupportMessage" ADD CONSTRAINT "SupportMessage_body_length"
    CHECK (char_length("body") <= 1000 AND ("kind" <> 'TEXT' OR char_length("body") >= 1));
ALTER TABLE "SupportMessage" ADD CONSTRAINT "SupportMessage_kind"
    CHECK ("kind" IN ('TEXT', 'STICKER', 'IMAGE') AND (("kind" = 'STICKER') = ("stickerId" IS NOT NULL)));

-- A member's picture on a support message. Removed with the message (and so
-- with the account); the stored file is deleted after the retention period,
-- leaving purgedAt set.
CREATE TABLE "SupportImage" (
    "id" TEXT NOT NULL,
    "messageId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "storageKey" TEXT NOT NULL,
    "contentType" TEXT NOT NULL,
    "sizeBytes" INTEGER NOT NULL,
    "width" INTEGER NOT NULL,
    "height" INTEGER NOT NULL,
    "sha256" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL,
    "purgedAt" TIMESTAMP(3),

    CONSTRAINT "SupportImage_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "SupportImage_messageId_fkey" FOREIGN KEY ("messageId") REFERENCES "SupportMessage"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "SupportImage_messageId_key" ON "SupportImage"("messageId");
CREATE UNIQUE INDEX "SupportImage_storageKey_key" ON "SupportImage"("storageKey");
CREATE INDEX "SupportImage_userId_createdAt_idx" ON "SupportImage"("userId", "createdAt");
CREATE INDEX "SupportImage_purgedAt_createdAt_idx" ON "SupportImage"("purgedAt", "createdAt");
