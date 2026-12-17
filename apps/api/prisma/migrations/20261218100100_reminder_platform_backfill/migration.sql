-- Reminder platforms backfill (2026-12-18). Until now a reminder channel was a
-- SocialConnection on INSTAGRAM_REELS or FACEBOOK_REELS with provider
-- 'REMINDER', and a reminder post (Post.publishProvider = 'REMINDER') used
-- those two platforms. They move to the platforms added by
-- 20261218100000_reminder_platform_values:
--   INSTAGRAM_REELS -> INSTAGRAM_PERSONAL
--   FACEBOOK_REELS  -> FACEBOOK_GROUP when the Facebook reminder channel the
--                      post is bound to (platformTargets.FACEBOOK_REELS.accountId
--                      = SocialConnection.postPeerAccountId) is a GROUP,
--                      else FACEBOOK_PROFILE
-- Every column that names a post's platforms is rewritten together, so the
-- post, its platform rows and its unit returns keep matching.
--
-- Safe to run again and a no-op where there is nothing to move: every
-- statement is limited to reminder rows still on INSTAGRAM_REELS or
-- FACEBOOK_REELS (Production has none). Automatic rows are never touched.
-- Channel presets and app drafts keep their old entries; a stale preset entry
-- reads as an unavailable account in the app.
-- Rollback (an older API build): run
-- apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql
-- first; the enum values stay.

-- 1. Platform rows of reminder posts. Before the Post rows, whose
--    platformTargets give the Facebook kind.
WITH "reminderPost" AS (
  SELECT p."id",
    CASE WHEN EXISTS (
      SELECT 1 FROM "SocialConnection" c
      WHERE c."provider" = 'REMINDER' AND c."accountKind" = 'GROUP'
        AND c."postPeerAccountId" = p."platformTargets" -> 'FACEBOOK_REELS' ->> 'accountId'
    ) THEN 'FACEBOOK_GROUP'::"Platform" ELSE 'FACEBOOK_PROFILE'::"Platform" END AS "facebookPlatform"
  FROM "Post" p
  WHERE p."publishProvider" = 'REMINDER'
    AND p."selectedPlatforms" && ARRAY['INSTAGRAM_REELS', 'FACEBOOK_REELS']::"Platform"[]
)
UPDATE "PlatformPublish" pp
SET "platform" = CASE WHEN pp."platform" = 'INSTAGRAM_REELS' THEN 'INSTAGRAM_PERSONAL'::"Platform"
  ELSE rp."facebookPlatform" END
FROM "reminderPost" rp
WHERE pp."postId" = rp."id"
  AND pp."platform" IN ('INSTAGRAM_REELS', 'FACEBOOK_REELS');

-- 2. Post units returned for reminder posts (no relation to the post; matched
--    by its id).
WITH "reminderPost" AS (
  SELECT p."id",
    CASE WHEN EXISTS (
      SELECT 1 FROM "SocialConnection" c
      WHERE c."provider" = 'REMINDER' AND c."accountKind" = 'GROUP'
        AND c."postPeerAccountId" = p."platformTargets" -> 'FACEBOOK_REELS' ->> 'accountId'
    ) THEN 'FACEBOOK_GROUP'::"Platform" ELSE 'FACEBOOK_PROFILE'::"Platform" END AS "facebookPlatform"
  FROM "Post" p
  WHERE p."publishProvider" = 'REMINDER'
    AND p."selectedPlatforms" && ARRAY['INSTAGRAM_REELS', 'FACEBOOK_REELS']::"Platform"[]
)
UPDATE "MonthlyPostUnitReturn" r
SET "platform" = CASE WHEN r."platform" = 'INSTAGRAM_REELS' THEN 'INSTAGRAM_PERSONAL'::"Platform"
  ELSE rp."facebookPlatform" END
FROM "reminderPost" rp
WHERE r."postId" = rp."id"
  AND r."platform" IN ('INSTAGRAM_REELS', 'FACEBOOK_REELS');

-- 3. The reminder posts: selected and refunded platforms, the keys of the
--    platform targets and per-platform video keys, and the platform settings
--    (a reminder platform's settings hold only its caption). The CTE renames
--    the Instagram keys, the UPDATE the Facebook keys.
WITH "reminderPost" AS (
  SELECT p."id",
    CASE WHEN EXISTS (
      SELECT 1 FROM "SocialConnection" c
      WHERE c."provider" = 'REMINDER' AND c."accountKind" = 'GROUP'
        AND c."postPeerAccountId" = p."platformTargets" -> 'FACEBOOK_REELS' ->> 'accountId'
    ) THEN 'FACEBOOK_GROUP'::"Platform" ELSE 'FACEBOOK_PROFILE'::"Platform" END AS "facebookPlatform",
    CASE WHEN (p."platformTargets" -> 'INSTAGRAM_REELS') IS NOT NULL
      THEN (p."platformTargets" - 'INSTAGRAM_REELS')
        || jsonb_build_object('INSTAGRAM_PERSONAL', p."platformTargets" -> 'INSTAGRAM_REELS')
      ELSE p."platformTargets" END AS "targets",
    CASE WHEN (p."platformVideoS3Keys" -> 'INSTAGRAM_REELS') IS NOT NULL
      THEN (p."platformVideoS3Keys" - 'INSTAGRAM_REELS')
        || jsonb_build_object('INSTAGRAM_PERSONAL', p."platformVideoS3Keys" -> 'INSTAGRAM_REELS')
      ELSE p."platformVideoS3Keys" END AS "videoKeys",
    CASE WHEN (p."platformSettings" -> 'INSTAGRAM_REELS') IS NOT NULL
      THEN (p."platformSettings" - 'INSTAGRAM_REELS')
        || jsonb_build_object('INSTAGRAM_PERSONAL',
          CASE WHEN (p."platformSettings" -> 'INSTAGRAM_REELS' -> 'caption') IS NOT NULL
            THEN jsonb_build_object('caption', p."platformSettings" -> 'INSTAGRAM_REELS' -> 'caption')
            ELSE '{}'::jsonb END)
      ELSE p."platformSettings" END AS "settings"
  FROM "Post" p
  WHERE p."publishProvider" = 'REMINDER'
    AND p."selectedPlatforms" && ARRAY['INSTAGRAM_REELS', 'FACEBOOK_REELS']::"Platform"[]
)
UPDATE "Post" p
SET
  "selectedPlatforms" = array_replace(
    array_replace(p."selectedPlatforms", 'INSTAGRAM_REELS'::"Platform", 'INSTAGRAM_PERSONAL'::"Platform"),
    'FACEBOOK_REELS'::"Platform", rp."facebookPlatform"),
  "refundedPlatforms" = array_replace(
    array_replace(p."refundedPlatforms", 'INSTAGRAM_REELS'::"Platform", 'INSTAGRAM_PERSONAL'::"Platform"),
    'FACEBOOK_REELS'::"Platform", rp."facebookPlatform"),
  "platformTargets" = CASE WHEN (rp."targets" -> 'FACEBOOK_REELS') IS NOT NULL
    THEN (rp."targets" - 'FACEBOOK_REELS')
      || jsonb_build_object(rp."facebookPlatform"::text, rp."targets" -> 'FACEBOOK_REELS')
    ELSE rp."targets" END,
  "platformVideoS3Keys" = CASE WHEN (rp."videoKeys" -> 'FACEBOOK_REELS') IS NOT NULL
    THEN (rp."videoKeys" - 'FACEBOOK_REELS')
      || jsonb_build_object(rp."facebookPlatform"::text, rp."videoKeys" -> 'FACEBOOK_REELS')
    ELSE rp."videoKeys" END,
  "platformSettings" = CASE WHEN (rp."settings" -> 'FACEBOOK_REELS') IS NOT NULL
    THEN (rp."settings" - 'FACEBOOK_REELS')
      || jsonb_build_object(rp."facebookPlatform"::text,
        CASE WHEN (rp."settings" -> 'FACEBOOK_REELS' -> 'caption') IS NOT NULL
          THEN jsonb_build_object('caption', rp."settings" -> 'FACEBOOK_REELS' -> 'caption')
          ELSE '{}'::jsonb END)
    ELSE rp."settings" END
FROM "reminderPost" rp
WHERE p."id" = rp."id";

-- 4. The reminder channels. Each (member, set) held at most one reminder row
--    per platform, so the moved rows never meet on the new platforms. The
--    account kind is written from the new platform.
UPDATE "SocialConnection"
SET
  "platform" = CASE
    WHEN "platform" = 'INSTAGRAM_REELS' THEN 'INSTAGRAM_PERSONAL'::"Platform"
    WHEN "accountKind" = 'GROUP' THEN 'FACEBOOK_GROUP'::"Platform"
    ELSE 'FACEBOOK_PROFILE'::"Platform" END,
  "accountKind" = CASE
    WHEN "platform" = 'INSTAGRAM_REELS' THEN 'PERSONAL'
    WHEN "accountKind" = 'GROUP' THEN 'GROUP'
    ELSE 'PROFILE' END
WHERE "provider" = 'REMINDER'
  AND "platform" IN ('INSTAGRAM_REELS', 'FACEBOOK_REELS');
