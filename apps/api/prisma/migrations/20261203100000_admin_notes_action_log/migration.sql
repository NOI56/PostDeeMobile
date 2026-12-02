-- Admin console batch 3: internal member notes, the admin action log and an
-- index for the advanced member search. Additive only; no existing column or
-- row is changed, so installed app builds are unaffected.

-- Newest sign-ups first, paged by (createdAt, id).
CREATE INDEX "User_createdAt_id_idx" ON "User"("createdAt", "id");

-- Notes administrators write about a member. Never returned to members;
-- removed with the account (cascade).
CREATE TABLE "AdminMemberNote" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "authorId" TEXT NOT NULL,
    "body" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "AdminMemberNote_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "AdminMemberNote_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "AdminMemberNote_body_length" CHECK (char_length("body") BETWEEN 1 AND 1000)
);
CREATE INDEX "AdminMemberNote_userId_createdAt_id_idx" ON "AdminMemberNote"("userId", "createdAt", "id");

-- Admin actions without a table of their own. Rows about a member are removed
-- with the account (cascade), like "AdminTrialAudit"; other rows stay.
CREATE TABLE "AdminActionLog" (
    "id" TEXT NOT NULL,
    "actorId" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "targetUserId" TEXT,
    "detail" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "AdminActionLog_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "AdminActionLog_targetUserId_fkey" FOREIGN KEY ("targetUserId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE INDEX "AdminActionLog_createdAt_id_idx" ON "AdminActionLog"("createdAt", "id");
CREATE INDEX "AdminActionLog_targetUserId_createdAt_idx" ON "AdminActionLog"("targetUserId", "createdAt");
CREATE INDEX "AdminActionLog_kind_createdAt_idx" ON "AdminActionLog"("kind", "createdAt");

-- What the existing tables still know about earlier actions, marked
-- "backfilled": the creation and the closing of each service notice, the last
-- Dot switch and the last cost settings save. Notice titles are the current
-- ones. Earlier store page takedowns were written to the API log only and
-- cannot be recovered here. None of these rows concerns a member.
INSERT INTO "AdminActionLog" ("id", "actorId", "kind", "targetUserId", "detail", "createdAt")
SELECT 'backfill:incident-create:' || "id", "createdBy", 'INCIDENT_CREATE', NULL,
       jsonb_build_object('incidentId', "id", 'title', "title", 'backfilled', true), "startedAt"
FROM "ServiceIncident";

INSERT INTO "AdminActionLog" ("id", "actorId", "kind", "targetUserId", "detail", "createdAt")
SELECT 'backfill:incident-resolve:' || "id", "updatedBy", 'INCIDENT_RESOLVE', NULL,
       jsonb_build_object('incidentId', "id", 'title', "title", 'backfilled', true), "resolvedAt"
FROM "ServiceIncident"
WHERE "resolvedAt" IS NOT NULL;

INSERT INTO "AdminActionLog" ("id", "actorId", "kind", "targetUserId", "detail", "createdAt")
SELECT 'backfill:support-bot-switch', "updatedBy", 'SUPPORT_BOT_SWITCH', NULL,
       jsonb_build_object('enabled', "enabled", 'backfilled', true), "updatedAt"
FROM "SupportBotSetting"
WHERE "id" = 'global';

INSERT INTO "AdminActionLog" ("id", "actorId", "kind", "targetUserId", "detail", "createdAt")
SELECT 'backfill:cost-settings-save', "updatedBy", 'COST_SETTINGS_SAVE', NULL,
       jsonb_build_object('version', "version", 'backfilled', true), "updatedAt"
FROM "AdminCostSetting"
WHERE "id" = 'global';
