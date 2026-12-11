---
name: postdee-pr-delivery
description: Push a finished PostDee change, open or update its pull request, wait for CI the way this repository needs, merge into main with the required subject, and confirm main afterwards. Use when a task's checks have passed and the work should land on main, or when the owner asks to merge or check a pull request; not for deploying or for Production.
---

# PostDee PR delivery

The rules are in `AGENTS.md`: "Shared main-first rule", "Mandatory Baseline and No-Regression Policy" and "Standing Delivery Authorization". This skill is the procedure and its traps.

## 1. Before pushing

1. `git fetch origin main`; `git merge-base --is-ancestor origin/main HEAD` must succeed, otherwise merge `main` into the branch first.
2. Run the affected tests locally before pushing. Actions minutes are limited: a full `ci.yml` run takes about 32 minutes, Backend API about 3 and Flutter Mobile about 29 (session history, 2026-11-13).
3. Claude Code only, when the diff is not documentation only (section 2): run `/code-review medium` on the task branch (its diff from `origin/main`) once the change is finished, before this push, so its fixes ride the same CI run (owner decision 2026-12-11; the rule is the "reviews its own code before merging" bullet in `AGENTS.md`).
   - 🔴 Important: fix it, with a regression test first when it is a code bug, or write in the pull request why it is wrong.
   - 🟡 Nit: fix only when trivial.
   - 🟣 Pre-existing: list it in the final summary; do not widen the pull request for it.
   - Rerun the affected tests after fixes. Review again only if code changes later for a reason other than its findings or a merge of `main`.
   - Never `max` or `ultra`, and never the paid managed Code Review service, without the owner.
4. List the diff with `git diff --name-only origin/main...HEAD` and check it holds only the intended files. Keep the generated Windows plugin files out of the commit (see "Generated Windows files" in `postdee-dev`).
5. Push the branch and open its pull request against `main` (`gh pr create --base main`), or push to update the one that exists. When step 3 ran, put its result in the pull request body: the level, the findings by severity, and what was done with each Important one.

## 2. Which CI the pull request gets

From the `pull_request` path filters in `.github/workflows/ci.yml` and `scripts/ci-changed-areas.mjs`:

| Diff | CI |
| --- | --- |
| Documentation only: any `*.md` file and everything under `docs/`, `.agents/` and `.claude/skills/`, except `apps/mobile/README.md` and `docs/STAGING.md`, which still start CI | No run, by design. Merge after confirming the diff. |
| Only `apps/api/` plus documentation, at least one `apps/api/` file | Backend API runs; Flutter Mobile is skipped by design. |
| Anything else | Both jobs. |

Flutter Mobile appears only after Backend API ends (`needs: api`). Green means the whole run is `completed` with conclusion `success`, not that the checks listed so far are green.

## 3. Waiting

```powershell
gh run list --workflow ci.yml --branch <branch> --limit 1 --json databaseId,status,conclusion,headSha
gh run watch <id> --exit-status
```

- Check that `headSha` is the commit you pushed. Tell the owner the expected finish time instead of making them ask.
- A push to an open pull request re-runs CI on the whole diff, even when that push is documentation only. Batch late wording fixes into one push, or put them in a separate documentation-only pull request.
- Cancel a superseded run: `gh run cancel <id>`.
- A run that "fails" within a couple of seconds: read its annotations first. An Actions billing block looks like that; it is the owner's to fix, not a code failure (session history, 2026-11-13).

### When Actions cannot start

Since 2026-11-29 every run has ended `startup_failure` with no jobs and no annotations (the month's Actions minutes ran out; `gh run view` only says "likely failed because of a workflow file issue", and `gh run rerun` refuses such a run). The owner decided on 2026-11-30 that the assistant then merges on local evidence without asking; the rule is the bullet "When GitHub Actions cannot start at all" in `AGENTS.md`.

1. Confirm the block: `gh run list --limit 5 --json headBranch,conclusion,createdAt` shows `startup_failure` on other branches too, `gh api repos/NOI56/PostDeeMobile/actions/runs/<id>/jobs --jq .total_count` is `0`, and `git diff --name-only origin/main...HEAD` lists nothing under `.github/`. If the pull request changes a workflow, a `startup_failure` may be its own fault: ask the owner.
2. In the pull request's worktree, `git status --porcelain --untracked-files=no` lists nothing but the generated Windows plugin files, `git merge-base --is-ancestor <tested main SHA> HEAD` succeeds, and you record both SHAs.
3. Run what `ci.yml` would have run (section 2 decides which jobs), and stop at the first failure:

```powershell
# Backend API: every change outside documentation
cd apps/api
npm.cmd ci --no-audit --no-fund
npm.cmd run prisma:generate
npm.cmd run typecheck
node ../../scripts/generate-profile-templates.mjs --check
node --test ../../scripts/generate-profile-templates.test.mjs
node ../../scripts/generate-caption-languages.mjs --check
node --test ../../scripts/generate-caption-languages.test.mjs
node --test ../../scripts/cartoon-storefront-art/scenes.test.mjs
node --test ../../scripts/premium-storefront-art/scenes.test.mjs
node --test ../../scripts/ci-changed-areas.test.mjs
npm.cmd run lint
npm.cmd run test
npm.cmd run build
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npm.cmd run prisma:validate
npm.cmd audit --omit=dev --omit=optional --audit-level=high
# Flutter Mobile: unless only apps/api/ and documentation changed
cd ../mobile
<root>\.tools\flutter\bin\flutter.bat pub get
python -B -m unittest discover -s ../../scripts -p test_prepare_staging_ci_defines.py -v
<root>\.tools\flutter\bin\flutter.bat analyze
<root>\.tools\flutter\bin\flutter.bat test --no-pub
```

   The full `flutter test` takes 10 to 35 minutes: run it detached with its output in a log file on `E:` (see `postdee-dev/references/mobile-testing.md`), and do not build an APK or drive the emulator at the same time. Keep the generated Windows plugin files that `pub get` rewrites out of every commit.
4. Post one pull request comment with the head SHA, the tested `main` SHA, each command and its result (test counts), and the failing run id that shows the block. Then merge with the race guard in section 5.
5. Once Actions starts again, run `ci.yml` on `main` once (the commands in section 4) and fix at once if it fails.

A run that started and failed, a pending run, or a missing step (no network, no Python) is not this case: ask the owner.

## 4. When `main` moves while you wait

See the bullet "CI no longer runs on pushes to `main`" in "Standing Delivery Authorization". After `git fetch origin main`, `git diff --name-only HEAD...origin/main` shows what `main` has that the branch lacks. Nothing, or documentation only: the pull request's green run still stands, so go on to the merge. Anything else:

| Pull request | Path |
| --- | --- |
| CI never fully green | Merge `main` into the branch, push, wait for a full green run. |
| Already had a fully green run on an earlier head | Owner decision 2026-11-27: merge `main` in (no conflicts, or conflicts understood), run `flutter analyze` and the affected tests locally on the combined code (the API suite too when `apps/api/` is involved), merge, then start one run on `main`. |

Before starting a run on `main`, check that another session has not already started one for that commit:

```powershell
gh run list --workflow ci.yml --branch main --event workflow_dispatch --limit 3
gh workflow run ci.yml --ref main
```

Report the run id and fix at once if it fails.

## 5. Merge

Never `gh pr merge --auto`: this repository has no required status checks, so it merges at once (2026-11-08, a pull request merged while Flutter Mobile was still pending (session history)).

Race guard (session history, 2026-11-15: three sessions merged three pull requests within 16 seconds; a fetch done seconds earlier was already stale, and GitHub still showed MERGEABLE, which is only a textual check). Compare the remote `main` with the commit you tested against in the same command. Write `$tested` as the literal SHA you recorded when you ran the checks, never `git rev-parse origin/main` at merge time: every worktree shares that ref, so another session's fetch moves it and the guard then compares `main` with itself (2026-11-30: a documentation pull request landed that way between the check and the merge; harmless only because it was documentation):

```powershell
$tested = '<main SHA you tested against>'
$live = (git ls-remote origin refs/heads/main).Split("`t")[0]
if ($live -ne $tested) { "main moved to $live; stop and go back to step 4" } else {
  gh pr merge <N> --merge --match-head-commit <head SHA> --subject "Merge PR #<N>: <summary> [skip render]"
}
```

## 6. After the merge

1. `git fetch origin main` and confirm the merge commit is on `origin/main`.
2. Look at its neighbours: `git log --first-parent -5 --format="%h %p | %s" origin/main`.
3. If another code pull request landed beside it, the combination was never tested, because CI does not run on pushes to `main`. Run analyze and the affected tests on the combined `main`, or start `ci.yml` on `main` (step 4).
4. Report the pull request number, merge SHA and any run id.

## 7. Next

| Change | Skill |
| --- | --- |
| API on Staging | `postdee-staging-deploy` |
| Website | `postdee-web-deploy` |
| Check on a device | `postdee-android-build` |

## 8. Ask first

Everything under "Still ask the owner first for" in `AGENTS.md`, for example another author's pull request, a failing or pending check, force pushes, and deleting branches or worktrees. An owner "wait" overrides everything here.
