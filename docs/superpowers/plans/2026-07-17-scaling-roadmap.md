# PostDee future capacity roadmap

Original proposal: 2026-07-17. Reconciled against the active product and source
integration `36dbacc` on main on 2026-10-08. **Future plan only:** this document enables no worker,
API replica, service subscription, provider, feature flag or database migration.
No customer-count capacity claim has been verified by this plan.
The source integration's exact API/Mobile CI `37754460435` passed; those results
verify source behavior, not any capacity tier or activated scaling infrastructure.

## Product and runtime baseline

Keep Flutter and the Express modular monolith, Prisma/PostgreSQL, direct signed
R2 media access, Firebase, RevenueCat, Gemini captions and guarded PostPeer
publishing. The active product is upload/caption/publish/schedule plus profile
links; AI video editing/Subtitle Studio are inactive compatibility modules.
Groq is rejected by runtime configuration. Social post analytics was retired
on 2026-11-01; cross-platform metric ingestion and paid analytics providers are
not scaling prerequisites or launch TODOs.

Useful foundations include persisted scheduled posts, managed uploads,
idempotency and target snapshots, owner-scoped routes, a BullMQ adapter and
worker runner, Firebase analytics/crash reporting, and current local lifecycle
hardening. Backend Sentry is still a proposal. See
`2026-10-08-integrate-pending-main-work.md` for implementation/test/delivery facts.

The deployed memory scheduler polls durable Prisma records, so a restart does
not inherently lose the scheduled post rows. Execution and owner/rate-limit
coordination are still local to one API process. Bounded `/ready`, shutdown and
complete-receipt recovery reduce failure ambiguity; they do not provide a
distributed owner barrier, worker heartbeat or proven provider crash recovery.
Keep the one-instance topology until those guarantees are implemented/tested.

Home media previews now opt in to a bounded latest-post list; that is not full
cursor pagination of post/template history. Existing expensive queries, media
buffering and provider limits must be measured before deciding what to optimize.

## Capacity gates

Distinguish registered accounts, monthly active users, peak concurrency, queued
jobs and provider pressure. Tier numbers below organize future work; they are
not automatic infrastructure triggers or supported-user promises.

| Planning tier | Evidence required before expanding |
| ---: | --- |
| Around 100 active users | Real auth/upload/caption/billing/publishing evidence, recovery drills, measured memory/latency/provider budgets and tested backup restore |
| Around 1,000 | Shared owner coordination/rate counters, bounded DB pool and history queries, worker drain/lease health, representative load/failure evidence |
| Around 10,000 | Measured need for isolated durable jobs, rollups/retention and autoscaling; safe retries/deletion across every active worker |
| Around 100,000 | Fresh architecture/operations review using sustained traffic, failure and cost evidence, staffed incident response and tested HA/DR |

## Measured evidence (2026-11-16 local load test)

Source main d087a1ab, on one Windows machine with the API capped to 0.5 CPU
and PostgreSQL to 0.1 CPU (Windows Job Object hard caps, like the Render
`starter` and `basic_256mb` plans), mock auth/publisher/storage, 20,000
synthetic members and 1,000,000 posts (1.6 GB). Render's own CPUs, the 256 MB
database memory and real providers were not reproduced, so treat these as
upper bounds.

- The scheduler's due-post read walked every finished post: 8.3 s per poll at
  1,000,000 posts. Fixed on 2026-11-17 by the `Post (status, scheduledAt, id)`
  index and a split read (0.03 ms on the same data); see
  `docs/history/API-history.md`.
- With that read fast, the app's normal read mix stayed fast up to 60
  requests/s (p95 11 ms), slowed at 80 (p95 0.4 s, database CPU at its cap) and
  collapsed at 100. The 0.1-CPU database was the first limit; the API used
  about 0.2 of its 0.5 CPU at 60 requests/s and 120–230 MB of memory.
- The publish path itself, with an instant mock provider, finished 400 due
  posts 16.6 s after they became due (about 13 s of publishing after the first
  poll); real throughput is set by the provider's time per post and
  `PUBLISH_MAX_CONCURRENT` (default 4).
- The public store page served 120 pages/s at p95 3 ms. Store images, the
  create-post write path, Firebase token checks and AI captions were not
  measured.

## Future tasks — not activated

- [ ] Measure CPU/RAM, p95/p99 latency, DB connections/slow queries, queue delay,
  provider limits/errors and recovery evidence. Define pass budgets from those
  results rather than from registered-user counts.
- [ ] Before enabling separate BullMQ workers or multiple APIs, implement a
  durable shared owner mutation/deletion barrier or equivalent outbox/claim and
  drain boundary spanning API writes, provider calls and deletion. Verify stale
  leases, in-flight account deletion, reschedule/idempotency and uncertain
  provider acceptance with no duplicate destination posts.
- [ ] Add shared production rate counters, bounded Prisma connections and
  worker heartbeat/health. Select Redis/worker settings only after observed
  backlog and provider concurrency justify them. Preserve local test adapters.
- [ ] Add stable owner-filtered cursor pagination and mobile backpressure where
  full history is still unbounded. Keep overlap compatibility for old clients;
  retries of safe reads must never silently repeat an uncertain publish.
- [ ] Bound caption media downloads and benchmark memory on small Android
  devices/server instances. Use a supported-model lifecycle process for active
  Gemini captions; do not restore Groq or the removed AI editor from this plan.
- [ ] Create load/soak/failure scenarios with synthetic accounts and mock/sandbox
  providers. Include authenticated reads, upload sessions, scheduling,
  cancel/reschedule, quota checks and webhook bursts. Record exact source,
  configuration and results without touching customer posts or generating real
  provider charges by default.
- [ ] Test backups/restore and define RTO/RPO, retention/account deletion and
  incident ownership. Add backend observability with sensitive-media/token
  redaction only through a separately scoped implementation.
- [ ] If measured caption load requires async jobs, write a narrower plan for
  persisted state, quota reservation/refund, cancellation, cleanup and restart
  recovery before adding schemas/workers. Active publishing takes priority;
  inactive editing workflows are not reintroduced.
- Social post analytics is retired. Do not buy metrics APIs or implement
  analytics workers under this capacity plan; restoring that product feature
  requires a new explicit user request.
- [ ] Review managed service cost/operational support from actual workload
  evidence. Preserve the modular monolith unless profiling justifies isolation;
  Kubernetes, sharding and broad microservices require their own demonstrated
  need and decision record.
- [ ] At each completed gate, synchronize README, ROADMAP, API, ARCHITECTURE,
  GO_LIVE and STAGING with exact test/live limitations. Refresh this proposal
  instead of treating an unchecked historical task as missing product behavior.

## Release boundaries

Source tests do not replace live PostgreSQL/Redis/provider/device checks. API
readiness is narrower than provider readiness and does not prove an independent
worker is running. Do not horizontally scale the memory scheduler or infer safe
account deletion across processes from local owner locks. Do not automatically
resend unknown provider outcomes. Service prices, provider capability and model
availability must be rechecked when a concrete implementation is approved;
this proposal assumes no current price or free unlimited quota.
