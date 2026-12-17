-- Reminder platforms (2026-12-18): an Instagram personal account, a Facebook
-- personal profile and a Facebook group become their own Platform values, so
-- one account set holds one of each kind beside the automatic Instagram and
-- Facebook Page (owner decision 2026-12-17).
-- Additive: a value is only ever appended, never renamed or removed. A new
-- value cannot be used in the transaction that added it, so the backfill that
-- moves existing reminder rows is the next migration
-- (20261218100100_reminder_platform_backfill). IF NOT EXISTS tolerates
-- databases synchronized with the schema.
ALTER TYPE "Platform" ADD VALUE IF NOT EXISTS 'INSTAGRAM_PERSONAL';
ALTER TYPE "Platform" ADD VALUE IF NOT EXISTS 'FACEBOOK_PROFILE';
ALTER TYPE "Platform" ADD VALUE IF NOT EXISTS 'FACEBOOK_GROUP';
