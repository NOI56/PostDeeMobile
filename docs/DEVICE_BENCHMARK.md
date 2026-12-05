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
