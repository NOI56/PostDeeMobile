-- When PostProxy reported a connected profile disconnected because the
-- platform rejected its credentials, so Connect channels can show the account
-- as "reconnect needed" and the member is told once. Additive only: one
-- nullable column, no backfill; older code that never writes it is unaffected.
ALTER TABLE "SocialConnection" ADD COLUMN "providerDisconnectedAt" TIMESTAMP(3);
