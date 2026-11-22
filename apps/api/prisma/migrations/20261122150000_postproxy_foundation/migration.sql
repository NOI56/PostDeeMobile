-- PostProxy foundation. Additive only: a nullable column, its index and a new
-- table, so existing rows and older API builds keep working.

-- Last signed-in API request per account, written at most once per UTC day.
-- Null for every existing row until that account's next request.
ALTER TABLE "User" ADD COLUMN "lastActiveAt" TIMESTAMP(3);

-- Lets a later "inactive accounts" query find old or missing activity
-- without walking every user.
CREATE INDEX "User_lastActiveAt_idx" ON "User"("lastActiveAt");

-- Received provider webhook deliveries, for replay and retry de-duplication.
-- No payload is stored.
CREATE TABLE "ProviderWebhookEvent" (
    "deliveryId" TEXT NOT NULL,
    "provider" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "receivedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "processedAt" TIMESTAMP(3),

    CONSTRAINT "ProviderWebhookEvent_pkey" PRIMARY KEY ("deliveryId")
);

CREATE INDEX "ProviderWebhookEvent_receivedAt_idx" ON "ProviderWebhookEvent"("receivedAt");
