# Rollback

What to do when a Production API deploy goes wrong. Everything here is a default (2026-11-30) and not yet exercised: no failed Production deploy and no Production rollback have been recorded. Check the service state with the Render tools rather than assuming it.

## What a failure looks like

- Recorded for Staging only: a failed migration or start does not go Live and the previous instance keeps serving (`postdee-staging-deploy`). Production runs `prisma migrate deploy` as `preDeployCommand`, so a failed migration blocks the deploy before the new code starts.
- A deploy that goes Live but misbehaves is the case that needs a decision.

## Decide by harm

- Testers or customers are blocked (cannot sign in, errors on main screens, wrong data): roll back.
- A cosmetic or minor fault: fix forward through a normal pull request and a new approved deploy.
- Ask the owner with one plain question (SKILL.md, "Asking the owner"): recommend "roll back" or "fix forward" and why. Nothing below starts without their yes.

## Roll back

1. Dashboard, the service's Deploys page, the deploy recorded as the rollback point (Order step 1), "Rollback", in the owner's Chrome after their yes.
2. Per Render's documentation (checked 2026-11-30), this starts a new deploy from that deploy's stored build without rebuilding; it is possible only while that build is still retained; and a Dashboard rollback switches auto-deploy off. Production's auto-deploy is already off: confirm it stays off.
3. If the build is no longer retained, deploy the old commit with Manual Deploy, "Deploy a specific commit" (SKILL.md, step 5).
4. Follow it with `get_deploy` until Live; the Live commit must equal the rollback point's commit.

## The database is not rolled back

- Migrations stay applied. That is safe only because migrations must be additive and safe on populated tables (`postdee-api-schema-change`), so the old code still works on the new schema.
- If a migration in the bad deploy was not backward compatible, do not roll the code back blindly: stop, explain, and plan with the owner.
- Restoring the database from an export is the last resort and loses everything written since the export.

## After a rollback

- Run the same verification list as after a deploy (SKILL.md, step 7).
- Say which installed app builds may now call routes the old API lacks (API before Mobile, release-check gate 3).
- Record it in `docs/PRODUCTION.md` like any other Production change.
