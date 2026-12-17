-- Reverse of the reminder platforms (migrations 20261218100000_reminder_platform_values
-- and 20261218100100_reminder_platform_backfill). Not a migration: run it by
-- hand, only when rolling the API back to a build older than 2026-12-18,
-- BEFORE that build starts:
--
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql
--
-- Why: an older build's database client fails on any row that holds
-- INSTAGRAM_PERSONAL, FACEBOOK_PROFILE or FACEBOOK_GROUP. This script moves
-- every such row back to INSTAGRAM_REELS / FACEBOOK_REELS with provider
-- 'REMINDER', the way reminder channels were stored on 2026-12-16. The enum
-- values themselves stay (PostgreSQL cannot drop one); unused, they are
-- harmless. Re-deploying the newer build later re-runs nothing (both
-- migrations are recorded); run the backfill SQL again by hand to move the
-- rows forward again.
--
-- The older build has one reminder slot per platform and set, beside nothing
-- else, so some data cannot go back and is removed:
--   * a reminder post that holds both a Facebook profile and a group keeps
--     the profile only; the group's row and any unit returned for it go,
--     and the member keeps the group's unit (it is no longer counted);
--   * an Instagram personal channel in a set that also has an automatic
--     Instagram is removed; a Facebook profile or group in a set that also
--     has a Facebook Page is removed; with both a profile and a group (and no
--     Page) the group is removed. A waiting reminder post bound to a removed
--     channel fails at its time as REMINDER_CHANNEL_REMOVED, with its unit
--     back, as for a channel the member removed.
-- Channel presets and app drafts are not touched (older builds skip unknown
-- entries).
--
-- Safe to run again: every statement is limited to rows that still hold a
-- new value. The final check aborts the whole transaction if any remain.

BEGIN;

-- Renames one key of a JSON object (a no-op without it). Session-only.
CREATE OR REPLACE FUNCTION pg_temp.postdee_rename_key(doc jsonb, old_key text, new_key text) RETURNS jsonb
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN (doc -> old_key) IS NOT NULL
    THEN (doc - old_key) || jsonb_build_object(new_key, doc -> old_key)
    ELSE doc END
$$;

-- Renames a reminder platform's settings key and gives it the settings shape
-- the older build requires ({ shareToFeed } for Instagram, { publishMode }
-- for Facebook), keeping its caption.
CREATE OR REPLACE FUNCTION pg_temp.postdee_settings_back(doc jsonb, old_key text, new_key text, base jsonb) RETURNS jsonb
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN (doc -> old_key) IS NOT NULL
    THEN (doc - old_key) || jsonb_build_object(new_key, base ||
      CASE WHEN (doc -> old_key -> 'caption') IS NOT NULL
        THEN jsonb_build_object('caption', doc -> old_key -> 'caption')
        ELSE '{}'::jsonb END)
    ELSE doc END
$$;

-- 1. Reminder posts with both a Facebook profile and a group: drop the group
--    part (its platform row, its returned unit, then the post's entries).
DELETE FROM "PlatformPublish" pp
USING "Post" p
WHERE pp."postId" = p."id"
  AND pp."platform" = 'FACEBOOK_GROUP'
  AND p."selectedPlatforms" @> ARRAY['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[];

DELETE FROM "MonthlyPostUnitReturn" r
USING "Post" p
WHERE r."postId" = p."id"
  AND r."platform" = 'FACEBOOK_GROUP'
  AND p."selectedPlatforms" @> ARRAY['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[];

UPDATE "Post" p
SET
  "selectedPlatforms" = array_remove(p."selectedPlatforms", 'FACEBOOK_GROUP'::"Platform"),
  "refundedPlatforms" = array_remove(p."refundedPlatforms", 'FACEBOOK_GROUP'::"Platform"),
  -- Post_addonPostUnits_bounds: never more add-on units than platforms.
  "addonPostUnits" = LEAST(p."addonPostUnits", cardinality(p."selectedPlatforms") - 1),
  "platformTargets" = p."platformTargets" - 'FACEBOOK_GROUP',
  "platformVideoS3Keys" = p."platformVideoS3Keys" - 'FACEBOOK_GROUP',
  "platformSettings" = p."platformSettings" - 'FACEBOOK_GROUP'
WHERE p."selectedPlatforms" @> ARRAY['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[];

-- 2. Platform rows and returned units of reminder posts.
UPDATE "PlatformPublish"
SET "platform" = CASE WHEN "platform" = 'INSTAGRAM_PERSONAL' THEN 'INSTAGRAM_REELS'::"Platform"
  ELSE 'FACEBOOK_REELS'::"Platform" END
WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP');

UPDATE "MonthlyPostUnitReturn"
SET "platform" = CASE WHEN "platform" = 'INSTAGRAM_PERSONAL' THEN 'INSTAGRAM_REELS'::"Platform"
  ELSE 'FACEBOOK_REELS'::"Platform" END
WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP');

-- 3. The reminder posts themselves (after step 1 a post holds at most one
--    Facebook reminder platform).
UPDATE "Post" p
SET
  "selectedPlatforms" = array_replace(array_replace(array_replace(p."selectedPlatforms",
    'INSTAGRAM_PERSONAL'::"Platform", 'INSTAGRAM_REELS'::"Platform"),
    'FACEBOOK_PROFILE'::"Platform", 'FACEBOOK_REELS'::"Platform"),
    'FACEBOOK_GROUP'::"Platform", 'FACEBOOK_REELS'::"Platform"),
  "refundedPlatforms" = array_replace(array_replace(array_replace(p."refundedPlatforms",
    'INSTAGRAM_PERSONAL'::"Platform", 'INSTAGRAM_REELS'::"Platform"),
    'FACEBOOK_PROFILE'::"Platform", 'FACEBOOK_REELS'::"Platform"),
    'FACEBOOK_GROUP'::"Platform", 'FACEBOOK_REELS'::"Platform"),
  "platformTargets" = pg_temp.postdee_rename_key(pg_temp.postdee_rename_key(pg_temp.postdee_rename_key(p."platformTargets",
    'INSTAGRAM_PERSONAL', 'INSTAGRAM_REELS'), 'FACEBOOK_PROFILE', 'FACEBOOK_REELS'), 'FACEBOOK_GROUP', 'FACEBOOK_REELS'),
  "platformVideoS3Keys" = pg_temp.postdee_rename_key(pg_temp.postdee_rename_key(pg_temp.postdee_rename_key(p."platformVideoS3Keys",
    'INSTAGRAM_PERSONAL', 'INSTAGRAM_REELS'), 'FACEBOOK_PROFILE', 'FACEBOOK_REELS'), 'FACEBOOK_GROUP', 'FACEBOOK_REELS'),
  "platformSettings" = pg_temp.postdee_settings_back(pg_temp.postdee_settings_back(pg_temp.postdee_settings_back(p."platformSettings",
    'INSTAGRAM_PERSONAL', 'INSTAGRAM_REELS', '{"shareToFeed": true}'::jsonb),
    'FACEBOOK_PROFILE', 'FACEBOOK_REELS', '{"publishMode": "PUBLISH"}'::jsonb),
    'FACEBOOK_GROUP', 'FACEBOOK_REELS', '{"publishMode": "PUBLISH"}'::jsonb)
WHERE p."selectedPlatforms" && ARRAY['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[];

-- 4. Reminder channels whose old slot is taken: removed (see the header).
DELETE FROM "SocialConnection" c
WHERE c."platform" = 'INSTAGRAM_PERSONAL'
  AND EXISTS (SELECT 1 FROM "SocialConnection" o
    WHERE o."userId" = c."userId" AND o."setNumber" = c."setNumber" AND o."platform" = 'INSTAGRAM_REELS');

DELETE FROM "SocialConnection" c
WHERE c."platform" IN ('FACEBOOK_PROFILE', 'FACEBOOK_GROUP')
  AND EXISTS (SELECT 1 FROM "SocialConnection" o
    WHERE o."userId" = c."userId" AND o."setNumber" = c."setNumber" AND o."platform" = 'FACEBOOK_REELS');

DELETE FROM "SocialConnection" c
WHERE c."platform" = 'FACEBOOK_GROUP'
  AND EXISTS (SELECT 1 FROM "SocialConnection" o
    WHERE o."userId" = c."userId" AND o."setNumber" = c."setNumber" AND o."platform" = 'FACEBOOK_PROFILE');

-- 5. The remaining reminder channels go back to their old slot, with the
--    kind the older build reads from accountKind.
UPDATE "SocialConnection"
SET
  "platform" = CASE WHEN "platform" = 'INSTAGRAM_PERSONAL' THEN 'INSTAGRAM_REELS'::"Platform"
    ELSE 'FACEBOOK_REELS'::"Platform" END,
  "accountKind" = CASE "platform" WHEN 'INSTAGRAM_PERSONAL' THEN 'PERSONAL'
    WHEN 'FACEBOOK_PROFILE' THEN 'PROFILE' ELSE 'GROUP' END
WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP');

-- 6. Nothing may hold a new value any more; otherwise roll everything back.
DO $$
DECLARE
  remaining bigint;
BEGIN
  SELECT
    (SELECT count(*) FROM "Post"
      WHERE "selectedPlatforms" && ARRAY['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[]
        OR "refundedPlatforms" && ARRAY['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[]
        OR ("platformTargets" -> 'INSTAGRAM_PERSONAL') IS NOT NULL
        OR ("platformTargets" -> 'FACEBOOK_PROFILE') IS NOT NULL
        OR ("platformTargets" -> 'FACEBOOK_GROUP') IS NOT NULL)
    + (SELECT count(*) FROM "PlatformPublish" WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'))
    + (SELECT count(*) FROM "MonthlyPostUnitReturn" WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'))
    + (SELECT count(*) FROM "SocialConnection" WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'))
    + (SELECT count(*) FROM "SocialConnectAttempt" WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'))
    + (SELECT count(*) FROM "SocialConnectionTransfer" WHERE "platform" IN ('INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'))
    + (SELECT count(*) FROM "ServiceIncident"
      WHERE "platforms" && ARRAY['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']::"Platform"[])
  INTO remaining;
  IF remaining > 0 THEN
    RAISE EXCEPTION 'Reminder platform values remain in % rows; nothing was changed', remaining;
  END IF;
END
$$;

COMMIT;
