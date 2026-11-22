# Any-orientation posting with quality-preserving video files

Status: local candidate (2026-11-22). Branch `claude/landscape-quality`, based on
`origin/main` d0a22919. That commit is PR #253, which reverted the earlier
landscape work from PR #249 and PR #252.

## Owner decision

On 2026-11-22 the owner asked that customers can post any clip, landscape or
vertical, as if they posted it in TikTok or Instagram themselves. When a clip
exceeds what a destination accepts, it is reduced only to that destination's
highest accepted quality. It is never downgraded across the board.

Two other choices were confirmed:

- YouTube gets a black-bar 9:16 copy of a landscape clip, so it stays a Short.
- Quality fixes ship in the same change as orientation support.

## Problems in the baseline

- Mobile blocked every non-9:16 clip, including 1080x2400 screen recordings and
  square clips.
- When TikTok was selected, Mobile re-encoded the clip to a fixed 30 FPS at a
  fixed 6 Mbps. It then sent that one file to every destination:
  - 60 and 120 FPS clips lost their smoothness.
  - 4K clips kept their 4K size at only 6 Mbps.
- A 4K clip sent to Instagram was blocked ("width at most 1,920 px") instead
  of being scaled down.
- Clip-split parts were fixed at 30 FPS and 1–6 Mbps.
- The watermark used the old mpeg4 encoder.
- HDR sources were converted without tone-mapping, so colours could wash out.

## Design

The rules live in `ARCHITECTURE.md`, under "Per-destination video files", and in
`API.md` under `POST /posts`, field `platformVideoS3Keys`.

Each post has at most three files:

- **Main** (`videoS3Key`): the untouched original, a compliant original passed
  through, or a constant-frame-rate H.264 file prepared for TikTok.
- **Compact:** a 1080p-class copy for Instagram or Facebook.
- **Portrait:** a 1080x1920 black-bar canvas for Facebook when the clip is not
  9:16, and for YouTube when the clip is landscape. Facebook and YouTube share
  this one file.

Encoding rules:

- The source frame rate is kept up to 60 FPS.
- The bitrate follows the source within caps for size and frame rate.
- The file stays within the upload limit and Instagram's limits.
- HDR is tone-mapped, with a retry without tone-mapping if that fails.
- A failed hardware encode above 1080p retries at 1080p class.

The server does no transcoding.

Trim to fit (PR #261) is integrated:

- Each trimmed channel's cut is planned as its own source, so trimmed parts
  get the same per-platform treatment. A landscape YouTube cut gets a
  black-bar copy. An Instagram file over Instagram's limits gets a compact
  copy.
- Receipts record copies per uploaded file, so a retry reuses them.
- The two known #261 send-time issues are out of scope:
  - a range ending exactly at the clip end is validated against the
    watermarked file;
  - TikTok Direct parts are recomputed from a guide value that can be null.

## Compatibility and deploy order

1. Deploy the API first. Migration `20261122120000_post_platform_video_keys`
   adds the nullable `Post.platformVideoS3Keys` JSONB column.
   - Old clients are unchanged.
   - Generic video uploads now accept any orientation. Generic images keep 9:16.
2. Then ship Mobile. A new build talking to an old API would send the
   unknown field. Facebook or YouTube would then receive the unpadded main
   file, so Mobile must not ship before the API.

Other compatibility points:

- Draft receipts gain an optional map and per-copy metadata. Older receipts
  stay readable. A legacy `tiktok-cfr30-h264-aac-v2` receipt is still accepted
  for TikTok reuse.
- `Post.portraitVideoS3Key`, from the reverted PR #249, stays unused.

## Verification

- **API:**
  - full `npm.cmd run test`, plus build, typecheck, prisma generate/validate and
    the tsc check;
  - opt-in DB suites `postMediaRetention.database`, `postClaim.database`,
    `duePostRead.database` and `monthlyAddonQuota.database` on a throwaway
    Postgres 18 fixture.
- **Mobile:** `flutter analyze` is clean. These tests pass:
  - `publish_video_plan_test.dart` (planning scenarios);
  - preparer, segmenter, watermark, probe and preflight tests;
  - `uploader_platform_videos_test.dart` (end-to-end submit wiring with fakes);
  - the related uploader, draft, review and localization suites.
- Full-suite results are recorded in the pull request.

## Not verified yet

- A real device: hardware encoding of 4K, 60 FPS, HDR tone-mapping, and the
  speed of the extra files on the owner's POCO M6 Pro.
- Real-account publishing:
  - a Facebook Reel and a YouTube Short from the black-bar copy;
  - Instagram from the compact copy.
- Whether Instagram's 25 Mbps limit is real: it comes from third-party guides,
  not Meta's current API page.
- iOS: `h264_videotoolbox` availability in the bundled ffmpeg-kit build.
