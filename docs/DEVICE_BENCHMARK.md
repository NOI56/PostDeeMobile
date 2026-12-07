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
| 05 AI caption Smart | `CaptionVisualProxyExtractor.captionPreview` | The preview video sent for a Smart caption |
| 06 split, automatic points | `FastClipSegmenter` | Clip split into 2 parts (copy engine) |
| 07 split, exact points | `FastClipSegmenter` | Clip split into 3 parts at chosen points |
| 08 clip editor export | `FfmpegClipEditExporter` | Split, delete the middle, export |
| 09 files for posting | `planPublishVideos` + `FfmpegTikTokVideoPreparer` | A landscape clip sent to TikTok, YouTube, Instagram and Facebook |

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

## Results

Newest first. Times are seconds.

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
