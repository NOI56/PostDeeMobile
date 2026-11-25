---
name: postdee-release-check
description: Produce an evidence-based go/no-go report for a PostDee release candidate before the Production API deploy, a Google Play upload, or an App Store build. Use when the owner asks whether PostDee is ready to launch or release; it checks and reports, it does not deploy or upload.
---

# PostDee release check

The output is a report, not a release. Resuming or deploying Production, uploading to a store, changing Production environment variables, or dropping `[skip render]` from a `main` commit each need the owner's explicit approval for that action.

Start by fixing the candidate: one exact commit SHA on `main`, and the targets (Production API, Android Play track, iOS). Every check below is about that SHA. Evidence from an older SHA, an old CI run, or a dated doc entry does not count; record it only as history.

## Gates

### 1. Source and CI

- The SHA is on `origin/main`, and `.github/workflows/ci.yml` (jobs "Backend API" and "Flutter Mobile") passed for that exact SHA. Merges into `main` no longer start CI, so give the candidate a hand-started run on `main` at that SHA (`gh workflow run ci.yml --ref main` while `main` is at the candidate; confirm the run's head SHA is the candidate), in which both jobs run and pass; a pull request run alone does not count here. For Mobile changes, `build_ios.yml` (manual only) was started for that exact SHA and passed.
- Local full suites per `AGENTS.md` on the same SHA, plus `npm.cmd run typecheck`. Opt-in database tests need their own run (see `postdee-api-schema-change`).

### 2. API configuration

- `apps/api/src/config/env.ts` refuses to boot in production with mock `AUTH_PROVIDER`, `BILLING_PROVIDER`, `SOCIAL_PUBLISHER`, `VIDEO_STORAGE`, or `SUPPORT_BOT_PROVIDER`, or with shared `POSTPEER_*_ACCOUNT_ID`. With `SOCIAL_PUBLISHER=postproxy` it also requires `POSTPROXY_API_KEY`, `PUBLIC_API_BASE_URL`, `PUBLISH_QUEUE=memory` and, in production, `POSTPROXY_WEBHOOK_SECRET`. Confirm no change weakened these guards, and report the configured publisher and `SOCIAL_GROUP_CLEANUP` mode (`off`, `dry_run` or `on`).
- `render.yaml` (Production) and `render.staging.yaml` are pinned by `src/config/renderConfig.test.ts` and `renderStagingConfig.test.ts`; CI config by `githubCiConfig.test.ts`. A Blueprint change must update those tests in the same commit.
- The trusted proxy hop count (`trust proxy = 2` in `apps/api/src/app.ts`) has not been measured on Production, which is suspended. After its first deploy, the `Proxy chain shape` log must show `resolved` equal to the `cf-connecting-ip` position; otherwise address-keyed rate limits are shared or forgeable (see `API.md`, "Rate Limits").
- Production runs one instance because `PUBLISH_QUEUE=memory` uses an in-process scheduler. More instances would publish the same post twice.
- Hidden values (`sync: false`) live only in the Render Dashboard. Confirm they are set for the right environment without printing them.
- Report `APP_CHECK_MODE` (`off`, `monitor` or `enforce`) and whether `APP_CHECK_ALLOWED_APP_IDS` is set, for Staging and Production. `enforce` refuses requests without a valid App Check token, so it needs store-installed builds: sideloaded Release APKs fail Play Integrity. Moving Production to `enforce` needs the owner's approval and monitor numbers showing valid tokens on nearly all signed-in requests.
- Read the Status table in `docs/GO_LIVE.md` for switches that must stay off until their own acceptance (for example account-deletion Firebase cleanup). A release does not flip them.

### 3. Database and compatibility

- List migrations added since the last Production deploy. Render's `preDeployCommand` runs `prisma migrate deploy` before the new code starts; a failed migration blocks the deploy.
- Installed Mobile builds keep calling the API. The API must accept the requests of every Mobile build still in use; deploy API before Mobile. Note any Mobile build that the new API will refuse (for example `426` upgrade responses).

### 4. Staging acceptance

- The same SHA is Live on Staging (see `postdee-staging-deploy`) and the checklist in `docs/STAGING.md` → "Smoke test ก่อนอนุญาตให้ deploy Production" has current-candidate evidence for every item touched by this release. Unchecked items are blockers or explicit owner-accepted risks, never silent passes.
- Real publishing claims need `postdee-publish-e2e` evidence. Facebook Page Reels delivery is not yet proven on a real account.

### 5. Android release build

- Built with `apps/mobile/tool/postdee-production.ps1 -Command build-appbundle`, which reads the ignored `production.local.json` and rejects Test Store (`test_`) and placeholder RevenueCat keys; Android requires `REVENUECAT_ANDROID_API_KEY`. Output: `apps/mobile/build/app/outputs/bundle/release/app-release.aab`.
- The helper adds `--obfuscate --split-debug-info=build\symbols\android` to `build-apk` and `build-appbundle` and refuses `--no-obfuscate`. Archive `apps/mobile/build/symbols/android` with the release record, outside Git, before `flutter clean` or the next build replaces it; without those files that release's Dart crash traces cannot be read (`flutter symbolize -i <trace file> -d <matching app.android-*.symbols file>`). Uploading symbols to the crash-reporting services is not automated yet.
- Signed with the release key from the ignored `android/key.properties` (see `docs/ANDROID_SIGNING_KEYS.md`). Never print or commit signing material.
- Release package is `com.postdee.postdee_mobile` (Debug/Staging is `.staging`). Play needs a higher version code than the last uploaded bundle; check the build number in `apps/mobile/pubspec.yaml` `version` before building.
- Smoke-test the release build against Production config only with the owner's approval.

### 6. iOS build

- `build_ios.yml` produces an unsigned IPA. It runs only when started by hand (Actions tab, or `gh workflow run build_ios.yml --ref main`); a manual run builds the tip of the given ref, so start it while that ref points at the candidate commit and confirm the run's head SHA.
- The IPA is built with `--obfuscate`, and the same run uploads the artifact `PostDee_iOS_symbols`. Download it with the IPA and keep both together, since artifacts expire.
- Minimum iOS 15.0 must match in `apps/mobile/ios/Podfile` (`platform :ios`) and all three `IPHONEOS_DEPLOYMENT_TARGET` entries in `Runner.xcodeproj/project.pbxproj`.
- All `firebase_*` plugins must resolve to the same Firebase iOS SDK; mismatched FlutterFire versions break Swift Package resolution.

### 7. Store listing and policy

- `docs/PLAY_STORE_LISTING.md` separates claims allowed after final AAB checks from integrations that must not be advertised yet. Retired features (`AGENTS.md`) never appear in listing text or screenshots.
- Data safety and `docs/PRIVACY_POLICY.md` must name every processor the release actually sends data to, and Android permissions must match the manifest.

### 8. Production service state

Read the Production service's current state with the Render tools: suspended or running, auto-deploy setting, deployed commit. Do not rely on a remembered state. Production auto-deploy should be off (`autoDeployTrigger: "off"` in `render.yaml`, set 2026-11-17) and its database `ipAllowList` empty; report either as a blocker if it is not. Merges still carry `[skip render]` as a second guard.

## Report

| Gate | Result | Evidence | Level |
| --- | --- | --- | --- |
| e.g. CI | pass / fail / not run / blocked | SHA, run link, command output | local / CI / Staging / device / Production |

End with a verdict, **Ready** or **Not ready**, and the blockers in priority order. Anything not run is a gap to name, not a pass.
