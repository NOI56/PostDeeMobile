-- Per-account calendar: the account set (1..10) each post goes to. Additive
-- only: a nullable column with no backfill. Older rows stay null and the API
-- works their set out from the member's current connections; older API builds
-- never read or write it.
ALTER TABLE "Post" ADD COLUMN "accountSet" INTEGER;
