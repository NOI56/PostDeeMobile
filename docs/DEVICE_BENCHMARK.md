# Device benchmark (other phones without owning them)

PostDee is tested by hand on one real phone (the owner's POCO M6 Pro). The
device benchmark times the heavy work the app does on the phone itself on many
other real phones, through Firebase Test Lab, so slow or failing models show
up before customers find them.

It calls the same code the app uses and makes local files only, which it
deletes. Nothing is uploaded to PostDee, posted, or charged, and no account is
needed.

## What it measures

`apps/mobile/integration_test/device_benchmark_test.dart`, one test per step:

| Step | App code | What it stands for |
| --- | --- | --- |
| 01 copy a picked clip | `File.copy` | Picking a clip from the gallery |
| 02 read the clip | `FfmpegPublishMediaProbe` | Reading size and length after picking |
| 03 still pictures | `FfmpegClipFrameExtractor` | Pictures for AI captions |
| 04 AI caption Standard | `CaptionAudioExtractor` | The sound file sent for a Standard caption |
| 04b Standard, encoded | `CaptionAudioExtractor(hasAudioStream: ...)` | The sound file the way builds before 2026-12-12 made it |
| 05 AI caption Smart | `CaptionVisualProxyExtractor.captionPreview` | The preview video sent for a Smart caption |
| 05a-05c Smart parts | `probeCaptionPreviewKeyframes`, preview with keyframes forced | The keyframe probe, keyframes-only (copied or encoded sound) and every-frame previews |
| 05d-05e split set | `extract(windows:)`, `NativeCaptionWindowMedia` | Ten 3 s windows of the clip: sound copied or encoded, then Smart's preview and stills as the app makes them; each logs the media's length (30 s expected) |
| 06 split, automatic points | `FastClipSegmenter` | Clip split into 2 parts (copy engine) |
| 07 split, exact points | `FastClipSegmenter` | Clip split into 3 parts at chosen points |
| 08 clip editor export | `FfmpegClipEditExporter` | Split, delete the middle, export |
| 09 files for posting | `planPublishVideos` + `FfmpegTikTokVideoPreparer` | A landscape clip sent to TikTok, YouTube, Instagram and Facebook |
| 10a-10e 4K | the same, on `postdee-bench-4k-20s.mp4` when pushed | Split, post file, stills, Smart preview, and preview with stills together |

Each step writes one `POSTDEE_BENCH {json}` line to the phone log with its
seconds, the app's memory (`rssMb`, `peakRssMb`) and details such as which
engine made a split (`copy`, `transcode` or `ffmpeg`) or how many renders a
post file needed (`renders` above 1 means the phone's hardware engine failed
and FFmpeg took over). The first line describes the phone (model, chip,
Android version, cores, RAM).

The portrait clip is about 12 Mbps, like phone camera footage, which is above
the rate a split may copy at (`skip=copy_bitrate`). So the splits in steps
06 and 07 re-encode on the video hardware (`transcode`), the slower path a
seller with a camera clip gets; an edited, lower-rate clip copies in seconds.

The build is a debug Staging build. The video work runs in native engines
(Media3 and FFmpeg), so its times are close to a store build; the Dart
around it is slower in debug mode, which matters little here.

## Clips

The clips are not in git (130 MB). Make them with FFmpeg on the computer:

```powershell
ffmpeg -f lavfi -i "testsrc2=size=1080x1920:rate=30,noise=alls=14:allf=t+u" -f lavfi -i "sine=frequency=330:sample_rate=48000,aformat=channel_layouts=stereo" -t 60 -c:v libx264 -preset veryfast -profile:v high -pix_fmt yuv420p -b:v 12M -maxrate 14M -bufsize 24M -g 30 -keyint_min 30 -sc_threshold 0 -c:a aac -b:a 128k -movflags +faststart postdee-bench-portrait-60s.mp4
```

```powershell
ffmpeg -f lavfi -i "testsrc2=size=1920x1080:rate=30,noise=alls=14:allf=t+u" -f lavfi -i "sine=frequency=440:sample_rate=48000,aformat=channel_layouts=stereo" -t 30 -c:v libx264 -preset veryfast -profile:v high -pix_fmt yuv420p -b:v 10M -maxrate 12M -bufsize 20M -g 30 -keyint_min 30 -sc_threshold 0 -c:a aac -b:a 128k -movflags +faststart postdee-bench-landscape-30s.mp4
```

The noise keeps the picture as hard to compress as camera footage; a keyframe
every second matches what phone cameras record. The script pushes them to
`/data/local/tmp/postdee-bench` on each phone, and
`android/app/src/androidTest/.../MainActivityTest.java` copies them into the
app's files folder before the Dart test starts.

## Running it

Needs Google Cloud CLI signed in with an account that can use the Staging
Firebase project (`gcloud auth login`).

```powershell
cd apps/mobile
.\tool\device_benchmark.ps1 -Devices 'a06:35','RE58C2:35','a15:34'
```

`-Benchmark scrub` times a drag's seeks with and without the player's
scrubbing mode (`integration_test/frame_scrub_benchmark_test.dart`), with the
same clips as `-Benchmark strips` (it uses the bench clips and the screen
recordings).

`-Benchmark strips` runs the frame strip benchmark instead
(`integration_test/frame_strip_benchmark_test.dart`): it needs
`postdee-bench-4k-20s.mp4` and `postdee-bench-hevc-30s.mp4` beside the
portrait clip, reads every clip of `E:\PostDeeWork\clip-shape-matrix` as
well, and saves each reader's stills of those clips on the phone (pulled with
the results) to compare by eye.

`-Devices` takes Test Lab model ids with an Android API level; list them with
`gcloud firebase test android models list --filter="form=PHYSICAL"`. The
Staging project has no billing account, so Test Lab cannot charge anything: it
allows 5 physical and 10 virtual phones a day. A virtual phone
(`MediumPhone.arm:34`) checks that the test runs before physical phones are
used; its times mean nothing.

Results go to `E:\PostDeeWork\device-benchmark-results\<run>` (each phone's
logcat, test XML and `results.csv`), and the table is printed.

Never run the benchmark with `flutter test` or `gradlew connectedAndroidTest`
on the shared Pixel_8 emulator or the owner's phone: it installs a debug
Staging app over the one there, and `connectedAndroidTest` uninstalls it
afterwards, which deletes the signed-in session and drafts.

Google has announced that Firebase Test Lab shuts down on 30 September 2027
and moves to the Developer Device Platform on Google Cloud; the test itself
(an Android instrumentation test) carries over.

## Clips an older phone cannot open

`integration_test/preview_open_test.dart` opens every pushed `pNN-*.mp4` in the
app's own preview and logs `POSTDEE_PREVIEW` lines: shown or not, whether a
small copy was needed, and how long it took. Include a short, playable
`p03-h264-1080x1920.mp4` to test a missing preview copy. That test simulates
software decoding and supplies a missing file, then checks that the native
player advances on the original and only one copy was requested. Its
`POSTDEE_PREVIEW` entry has a `fallback` field.
`android/app/src/androidTest/.../SpareDecoderTest.java` plays the demanding
ones with the published player, PostDee's patched one and one that lets
software play any size, and logs the decoder and the frames shown and dropped
(`POSTDEE_DECODER`). Make the clips with FFmpeg in the sizes and formats to
check (H.264 and HEVC from 576x1024 to 2160x3840, 1080x2400, 10-bit, HLG,
AV1), build with `--target integration_test/preview_open_test.dart`, and push
them with `--other-files` as the benchmark does.

## Results

Newest first. Times are seconds.

### 2026-12-19: SurfaceTexture on Android 10

The Staging runs `postdee-surface-20261219-005457-a10` and
`postdee-surface-20261219-005457-MediumPhone.arm` forced the older surface.
The Galaxy A10 played all three H.264 clips (1080x1920, 1080x2400 and
1920x1080 rotated 90 degrees) with its Exynos decoder. The ARM emulator
played small copies of all three. Playback position advanced on both.
These runs preceded the missing-copy fix. Neither used an OPPO A15 or
measured its frame rate.

### 2026-12-18: clips an OPPO A15's chip refuses

Branch `claude/preview-old-phones`, debug build, Staging project (free
quota), Galaxy A12 (SM-A125F, MT6765, Android 12; the OPPO A15 has the same
chip with Android 10). Before: run `postdee-preview-20261218-205640`. After:
run `postdee-preview-20261218-211059` (commit 5d7a38a2, before the HDR
clip's second try in a texture was put back). Times are from opening the
preview to seeing the clip.

| Clip | Before | After | How |
| --- | --- | ---: | --- |
| H.264 1080x1920 | opens | 8.2 (first clip, cold start) | chip |
| H.264 1080x2400, 4 s | does not open | 2.2 | Android's software decoder |
| H.264 1440x2560, 4 s | does not open | 8.3 | small copy |
| HEVC 10-bit 1080x1920, 4 s | does not open | 6.7 | small copy |
| HEVC 10-bit HLG 1080x1920, 4 s | does not open | 7.0 | small copy |
| HEVC 2160x3840, 4 s | does not open | 8.1 | small copy |
| H.264 10-bit, 4 s | does not open | 6.4 | small copy |
| HEVC 10-bit HLG 1080x1920, 20 s | not tried | 20.0 | small copy |
| H.264 2160x3840, 10 s | not tried | 9.6 | small copy |

- Clips up to 1080x1920 in 8-bit H.264, HEVC, VP9 and AV1 opened before.
- Software plays the 1080x2400 clip, but not smoothly: 41 of 120 frames were
  shown. The clip is noise at 23 Mbps, much heavier than a real screen
  recording, which has not been measured.
- Galaxy A10 (Android 10) before the change: 4K and 10-bit HEVC did not open,
  and an AV1 clip played sound only, or stopped the app in a platform view.

### 2026-12-16: dragging the frames, plain seeks against scrubbing mode

Branch `claude/smooth-frame-scrub`, `.\tool\device_benchmark.ps1 -Benchmark
scrub` (`integration_test/frame_scrub_benchmark_test.dart`), run
`postdee-scrub-20261216-043502` on the virtual phone (`MediumPhone.arm:34`),
Staging project. Each drag is 59 seeks across 40 % of the clip and back, one
at a time as `ClipEditSeekQueue` sends them (each waits for its picture), with
the player on screen. "Plain" is how drags seeked before; "scrubbing mode"
switches ExoPlayer's scrubbing mode on through `VideoScrubbing.kt`. Fewer
milliseconds a picture means more pictures behind the finger.

| Clip | Plain (ms a picture) | Scrubbing mode | Plain again |
| --- | ---: | ---: | ---: |
| Screen recording, 720x1600 | 277 | 116 | 258 |
| 4K 20 s | 866 | 555 | 826 |
| HEVC 30 s | 400 | 282 | 322 |
| 1080p 60 s, keyframe every second | 259 | 238 | 238 |

- The switch reached the plugin's own player on every clip, on and off.
- The gain is largest where keyframes are far apart (screen recordings):
  scrubbing mode keeps decoding forward instead of starting again from the
  keyframe for every seek. The last, exact seek after the drag took
  0.03-0.13 s.
- A virtual phone decodes in software; real phones have not run it yet.

### 2026-12-16: frame strip stills, FFmpeg against the phone's own pipeline

Branch `claude/fast-frame-strips`, `.\tool\device_benchmark.ps1 -Benchmark
strips` (`integration_test/frame_strip_benchmark_test.dart`), Staging
project. Each row reads a whole strip: the clip editor's (one still per 3 s,
72x128) or the cover picker's (ten stills, 108x192). "FFmpeg" is how the app
read them before (exact frames, three at a time for the editor, one at a
time for the cover); "phone" is Media3's `FrameExtractor` alone (software
decoders, a keyframe within half the gap between stills).

Run `postdee-strips-20261216-012428` (commit b83bad1a), four real phones:

| Strip (seconds) | Galaxy A06 | realme C53 | Galaxy A15 | Galaxy A23 5G |
| --- | ---: | ---: | ---: | ---: |
| 4K 20 s, editor 7, FFmpeg | 8.04 | 5.81 | 6.55 | 4.00 |
| 4K 20 s, editor 7, phone | 6.79 | 5.87 | 6.33 | 5.01 |
| 4K 20 s, cover 10, FFmpeg | 8.60 | 9.22 | 7.39 | 5.75 |
| 4K 20 s, cover 10, phone | 6.25 | 6.06 | 5.77 | 4.69 |
| HEVC 30 s, editor 10, FFmpeg | 3.60 | 3.33 | 2.90 | 2.08 |
| HEVC 30 s, editor 10, phone | 1.97 | 1.82 | 2.06 | 1.58 |
| HEVC 30 s, cover 10, FFmpeg | 7.06 | 7.25 | 6.18 | 3.89 |
| HEVC 30 s, cover 10, phone | 1.70 | 1.59 | 2.37 | 1.30 |
| 1080p 60 s, editor 20, FFmpeg | 4.80 | 4.99 | 5.01 | 3.31 |
| 1080p 60 s, editor 20, phone | 4.51 | 4.31 | 4.89 | 4.47 |
| 1080p 60 s, cover 10, FFmpeg | 2.68 | 2.93 | 2.72 | 1.76 |
| 1080p 60 s, cover 10, phone | 2.07 | 2.11 | 1.98 | 2.16 |

- Neither reader wins everywhere: each took about 0.2-0.3 s a still. So the
  app uses both side by side (a still asked for while the phone's reader is
  busy goes to FFmpeg), reads strips three at a time from the middle
  outwards, lets FFmpeg stop at the keyframe before the time too, and
  remembers stills already read.
- Run `postdee-strips-20261216-014749` (Galaxy A15 only): the phone's
  hardware decoders were slower for single stills (1080p editor strip
  7.66 s) and read none of the 4K stills, so the app keeps the software
  decoders.
- Shapes (the clip-shape matrix, `E:\PostDeeWork\clip-shape-matrix`): the
  phone's stills match FFmpeg's size and orientation for rotated camera
  clips, upside-down landscape, squeezed pixels (SAR 400:81 and an H.264
  header-only SAR), screen recordings and clips that turn mid-way. It
  ignores a front-camera mirror flag, and reads nothing from an HDR (HLG)
  clip, which then goes to FFmpeg. It did read `08c-portrait-track-first`,
  where FFmpeg reads nothing.

Run `postdee-strips-20261216-031649` (commit 33426b1f), the virtual phone
(`MediumPhone.arm:34`), checks the app's final path; its Media3 reader is
slow there, so the times only compare the readers on one machine:

| Strip (seconds) | FFmpeg before | FFmpeg, keyframe | App now | App, opened again |
| --- | ---: | ---: | ---: | ---: |
| 4K 20 s, editor 7 | 1.76 | 1.68 | 2.63 | 0.00 |
| 4K 20 s, cover 10 | 3.61 | | 2.10 | |
| HEVC 30 s, editor 10 | 0.79 | 0.74 | 1.03 | 0.00 |
| HEVC 30 s, cover 10 | 2.25 | | 0.96 | |
| 1080p 60 s, editor 20 | 1.63 | 1.58 | 2.08 | 0.00 |
| 1080p 60 s, cover 10 | 1.14 | | 0.84 | |

- The cover strip fills in about half the time; a strip opened again shows
  at once. The editor strip was slower here only because this machine's
  Media3 reader is about twice as slow as its FFmpeg; on the four real
  phones above they were about even. The final path has not run on real
  phones yet (the day's five were used up).

### 2026-12-12: split sets show the AI the start of every part

Branch `claude/caption-part-starts` (commit 9a27bcba), debug build, run
`postdee-bench-20261212-054634`, billed to the Production Firebase project
with the owner's approval. All 22 steps passed on all four phones. Ten 3 s
windows, 6 s apart, stand in for ten parts of the 60 s clip; every result was
30.0 s long, so each window was cut where it should be.

| Step (seconds) | realme C11 | Galaxy A10 | Galaxy A06 | Galaxy A25 5G |
| --- | ---: | ---: | ---: | ---: |
| 05d sound, copied and cut (477 KB) | 1.1 | 1.1 | 1.2 | 0.6 |
| 05d2 sound, encoded window by window (195 KB) | 7.8 | 4.8 | 4.2 | 1.7 |
| 05e Smart: sound, then preview and 10 stills (794 KB) | 13.3 | 13.1 | 18.0 | 6.0 |
| For comparison, 05 Smart preview of the first 60 s | 17.6 | 16.9 | 7.7 | 5.5 |

- Every phone decoded keyframes only and copied the windows' sound
  (`PostDee caption preview: keyframesOnly=true copyAudio=true windows=10`).
- On the Galaxy A06 the keyframe probe took 4.1 s while the stills ran beside
  it, so its step 05e was slower than its plain preview.

### 2026-12-12: faster AI caption media

Branch `claude/caption-prep-speed`, debug build, billed to the Production
Firebase project with the owner's approval. Before: run
`postdee-bench-20261212-020033` (main code of the day). After: run
`postdee-bench-20261212-033702` (commit e763f5aa), 19/19 steps on all four
phones. The 4K clip (`postdee-bench-4k-20s.mp4`, 2160x3840, 35 Mbps, 20 s)
was pushed with `--other-files`.

| Step (seconds; before in brackets) | realme C11 | Galaxy A10 | Galaxy A06 | Galaxy A25 5G |
| --- | ---: | ---: | ---: | ---: |
| 04 Standard sound (copied) | 2.6 (15.4) | 2.6 (6.8) | 1.2 (4.2) | 0.5 (2.0) |
| 05 Smart preview | 17.2 (43.6) | 17.6 (36.6) | 9.6 (13.3) | 5.6 (8.0) |
| 05a keyframe probe | 2.1 (4.5) | 1.7 (5.0, gave up) | 1.2 (5.0, gave up) | 0.9 (2.3) |
| 10c 4K stills | 34.1 (17.2) | 24.3 (app closed) | 13.6 (12.6) | 8.9 (7.6) |
| 10e 4K preview and stills together | 35.5 | 26.5 | 15.1 | 10.9 |

- The sound copy carries the clip's own track (949 KB for this 60 s clip
  instead of 390 KB).
- Inside one run the copied preview beat the encoded one by 1-7 s (05b and
  05b2).
- 4K stills are slower one at a time, but the Galaxy A10 (1.7 GB) no longer
  runs out of memory, also with the preview running beside them.
- A first version that wrote the keyframe listing with `-o` (run
  `postdee-bench-20261212-025404`) had the fastest probe (0.2-0.7 s) but broke
  later FFprobe checks in steps 06-10 on every phone; see ARCHITECTURE.md.

### 2026-12-12: Media3 asks the encoder for the full size

Branch `claude/media3-full-size-encode` (main 1269848e plus
`Media3EncoderSize.kt`), debug build, Test Lab run
`postdee-bench-20261211-234320`. The Staging project's free quota was used
up by the run below, so the owner had this run billed to the Production
Firebase project (Test Lab results switched on there; no app setting
changed). All 9 steps passed on all five phones. On the four phones whose
encoders do not list 1080x1920, the app logged "No encoder lists 1080x1920;
asking for it exactly" and Media3 then made every split part, the clip
editor export and the portrait post file at 1080x1920 on the video hardware
(`transcodeParts` all, `ffmpegParts 0`, `renders 1`, SSIM 0.955-0.968). The
Galaxy A06 lists the size, kept today's path and stayed on Media3.

| Step (seconds; before the fix in brackets) | OPPO A79 5G | Galaxy A10 | OPPO A38 | realme C11 | Galaxy A06 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 06 split, automatic | 40.2 (51.8) | 53.6 (68.5) | 44.8 (crashed) | 72.3 | 37.1 |
| 07 split, exact cuts | 44.0 (44.2) | 58.0 (57.0) | 46.0 | 79.0 | 39.8 |
| 08 clip editor export | 26.3 (22.9) | 37.5 (59.0) | 27.6 | 49.8 | 26.8 |
| 09 post file "portrait" | 19.3 (30.4) | 26.1 (59.2) | 20.4 | 36.3 | 17.7 |
| App memory at its peak | 760 MB | 513 MB | 786 MB | 590 MB | 746 MB |

- The OPPO A38 no longer crashes; its times match the Galaxy A06 with the
  same chip.
- Steps 06-09 together: Galaxy A10 244 s to 175 s, OPPO A79 5G 149 s to
  130 s. The exact-cut split takes as long as FFmpeg did on these two
  phones, and the OPPO A79 5G's clip editor export is about 3 s slower than
  its FFmpeg export (FFmpeg's hardware encode is quick there); every other
  step is faster or unchanged.
- The realme C11's log was cut short in the run before the fix, so it has no
  "before" times.
- The Galaxy A06 was 1-5 s slower than on 2026-12-07 with the same code path;
  runs vary by a few seconds.

### 2026-12-11: more brands, and Media3 shrinking the picture

The owner asked how often Media3 falls back to FFmpeg. Google Analytics is
not switched on in either Firebase project, so the `media3_render` and
`clip_split_engine` events had never been stored. This run (main fbbd8ee1,
debug build, Test Lab run `postdee-bench-20261211-223619`) tried brands the
earlier runs had not. Test Lab has no vivo phone, and its only Xiaomi phone is
the Xiaomi 14.

| Phone | Chip, RAM, Android | Result |
| --- | --- | --- |
| OPPO A79 5G (CPH2557) | MediaTek MT6833, 4 GB, 14 | 9/9 passed; every Media3 job fell back to FFmpeg |
| Galaxy A10 (SM-A105FN) | Exynos 7884B, 2 GB, 10 | 9/9 passed; every Media3 job fell back to FFmpeg |
| realme C11 2021 (RMX3231) | Unisoc SC9863A, 2 GB, 11 | 9/9 passed; its log ends after step 05, where Media3 was encoding at 592x1056 |
| OPPO A38 (CPH2579) | MediaTek MT6769V, 4 GB, 14 | the app process crashed in step 06 (a Media3 split part) |
| Xiaomi 14 | Snapdragon 8 Gen 3, 15 | inconclusive: HyperOS install prompts, the test never started |

| Step (seconds; in brackets the Media3 work thrown away) | OPPO A79 5G | Galaxy A10 |
| --- | ---: | ---: |
| 05 AI caption Smart (preview) | 14.8 | 42.4 |
| 06 split 60 s into 2 parts, automatic | 51.8 (15.6) | 68.5 (22.1) |
| 07 split 60 s into 3 parts, exact cuts | 44.2 (9.4) | 57.0 (13.6) |
| 08 clip editor export (40 s) | 22.9 (refused at once) | 59.0 (30.0) |
| 09 post file "portrait" (30 s to 9:16) | 30.4 (refused at once) | 59.2 (19.3) |

Findings:

- **Media3 shrank the picture.** `MediaRenderer.kt` and `ClipCutter.kt`
  encode portrait frames upright (`setPortraitEncodingEnabled(true)`) with
  Media3's encoder fallback on. These phones' H.264 encoders list only
  landscape sizes or a 16-pixel grid, so for 1080x1920 the fallback picked
  816x1440 (OPPO A79 5G and A38), 594x1056 (Galaxy A10) or 592x1056
  (realme C11). The checks rejected every such file (`check_failed`,
  `check_size`) and FFmpeg made it again. FFmpeg asked the same encoders
  (`c2.mtk.avc.encoder`, `OMX.Exynos.AVC.Encoder`) for 1088x1920 and got
  it, so the hardware can do the full size.
- On the OPPO A79 5G the clip editor and portrait renders were refused before
  starting (`unsupported_format` within 0.1 s): the size check did not round
  1080 up to the encoder's grid.
- On the OPPO A38 the encoder ran at 816x1440 while its output buffers piled
  up (464 waiting) and the phone's free memory fell to about 12 MB; the log
  ends 30 s before Test Lab reported the crash, so the exact cause is not
  known. The Galaxy A06 (same chip family) passed on 2026-12-06 and 12-07.
- Every phone that finished gave correct files, through FFmpeg.
- Fixed by `Media3EncoderSize.kt` (run above): Media3's size fallback stays
  on only when an encoder keeps the exact size, and the render size check
  rounds sizes up to the codec's grid.

### 2026-12-07: the B-frame exact-cut fix on real phones

Branch `claude/exact-cut-bframes` (PR #511) merged with main 97950f75,
debug build, Test Lab run `postdee-bench-20261207-211056`. All 9 steps
passed on the four phones of the first run. Step 07 now makes its three
parts on the video hardware on every phone (`transcodeParts 3`,
`ffmpegParts 0`, `fallback none`). The TECNO POP 7 was inconclusive again
("Infrastructure failure" from Test Lab before the test ran).

| Step (seconds) | Galaxy A06 | Galaxy A15 | Galaxy A23 5G | realme C53 |
| --- | ---: | ---: | ---: | ---: |
| 07 split, exact cuts, before the fix (FFmpeg fallback) | 53.2 | 53.2 | 59.4 | 57.5 |
| 07 split, exact cuts, after the fix (video hardware) | 36.8 | 47.2 | 46.2 | 60.0 |
| 06 split, automatic, same run (for comparison) | 33.1 | 43.2 | 43.4 | 57.1 |
| 08 clip editor export, same run | 22.0 | 28.5 | 28.8 | 37.3 |

The exact-cut split saves 6-16 s on the Samsung phones and now takes about
as long as the automatic split. The realme C53's Unisoc hardware encoder is
about as slow as FFmpeg on that phone, so it gains nothing there (60.0 s
against 57.5 s, within the 2-3 s these runs vary by).

### 2026-12-06: the B-frame exact-cut fix on the virtual phone

Branch `claude/exact-cut-bframes` (PR #511, main 107ee4db plus the fix),
Test Lab run `postdee-bench-20261206-014335` on `MediumPhone.arm:34`. All
9 steps passed. Step 07 made its three parts on the video hardware
(`transcodeParts 3`, `ffmpegParts 0`, `fallback none`). The parts were
20.400, 20.300 and 19.300 s long; the first two were "made 0.500 s past
its cut and cut back". The same virtual phone fell back to FFmpeg
(`ffmpegParts 3`, `check_failed`) on both runs before the fix. A virtual
phone encodes in software, so its times are not compared. The real phones
ran on 2026-12-07 (above).

### 2026-12-06: first run on four low and mid-range phones

Branch `claude/device-benchmark` (main a041561f plus the benchmark), debug
build, Test Lab run `postdee-bench-20261206-000640`. All 9 steps passed on
every phone; none crashed or ran out of memory. A TECNO POP 7 (API 31) was in
the same run but Test Lab reported "An unexpected problem arose" before the
test started (0 s, inconclusive): a Test Lab fault, not the app. Try it again
on another day.

| Step (seconds) | Galaxy A06 | Galaxy A15 | Galaxy A23 5G | realme C53 |
| --- | ---: | ---: | ---: | ---: |
| Chip | MediaTek MT6769 (Helio G85) | MediaTek MT6789 (Helio G99) | Qualcomm SM6375 (Snapdragon 695) | Unisoc UMS9230 (T612) |
| RAM, Android | 4 GB, 15 | 6 GB, 14 | 4 GB, 14 | 6 GB, 15 |
| 01 copy picked clip (92 MB) | 0.2 | 0.3 | 0.2 | 0.3 |
| 02 read the clip | 0.4 | 0.4 | 0.3 | 0.4 |
| 03 10 still pictures | 4.0 | 4.9 | 3.5 | 4.1 |
| 04 AI caption Standard (sound) | 3.9 | 4.7 | 2.6 | 4.1 |
| 05 AI caption Smart (preview) | 12.2 | 13.9 | 7.3 | 12.0 |
| 06 split 60 s into 2 parts, automatic | 31.2 | 41.4 | 41.9 | 54.4 |
| 07 split 60 s into 3 parts, exact cuts | 53.2 | 53.2 | 59.4 | 57.5 |
| 08 clip editor export (40 s) | 22.0 | 28.5 | 28.8 | 37.3 |
| 09 post file "main" (landscape kept as is) | 1.1 | 1.1 | 0.8 | 0.8 |
| 09 post file "portrait" (30 s to 9:16) | 16.2 | 21.5 | 21.3 | 27.7 |
| App memory at its peak | 827 MB | 759 MB | 711 MB | 773 MB |

Findings:

- Hardware video encoding decides the times, not the price of the phone: the
  cheapest phone (A06) encoded fastest and the Unisoc phone slowest (about
  1.75x the A06 for the same work).
- **Exact-cut splits always fell back to FFmpeg (step 07, `check_failed`).**
  The first Media3 part (0-20.4 s) came out 20.300 s long, and the length
  check allows about 0.058 s, so that part was thrown away and all three
  parts were made again with FFmpeg (about 12-15 s lost per split on these
  phones). The virtual phone's diagnostics show the cause: the clip has
  B-frames (H.264 High, three B-frames between P-frames), and 20.4 s falls
  right after a run of three B-frames whose next reference frame is the frame
  at 20.4 s itself. Media3 drops those three frames when the clip ends there.
  Phone camera recordings usually have no B-frames, but clips exported by
  editing apps or saved from social platforms often do, so sellers who choose
  their own cut points on such clips get the slow path. Fixed in PR #511
  (see the run above): such parts are now encoded 0.5 s past the cut and cut
  back by a stream copy.
- Automatic split points (step 06) and every other hardware step passed their
  checks on every phone.
