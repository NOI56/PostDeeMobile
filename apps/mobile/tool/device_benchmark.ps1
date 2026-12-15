<#
.SYNOPSIS
  Runs the PostDee device benchmark (integration_test/device_benchmark_test.dart)
  on real phones in Firebase Test Lab and prints the seconds per step.

.DESCRIPTION
  Builds a debug Staging app with the benchmark as its entry point plus the
  instrumentation test APK, pushes the two benchmark clips to every phone,
  runs the test on the phones given in -Devices, then downloads each phone's
  log from the results bucket and writes a table to -OutputFolder.

  Nothing is uploaded to PostDee, posted, or charged: the test makes local
  files on the test phone and deletes them. Test Lab runs under the Staging
  Firebase project, which has no billing account, so only its free daily
  quota can be used (5 physical and 10 virtual phones a day).

  Needs Google Cloud CLI signed in (`gcloud auth login`). See
  docs/DEVICE_BENCHMARK.md for the clips, the phone list and past results.

.EXAMPLE
  .\tool\device_benchmark.ps1 -Devices 'a06:35','RE58C2:35','a15:34'

.EXAMPLE
  .\tool\device_benchmark.ps1 -Devices 'MediumPhone.arm:34' -SkipBuild

.EXAMPLE
  .\tool\device_benchmark.ps1 -Benchmark strips -Devices 'a15:34'
  Times the frame strip stills (integration_test/frame_strip_benchmark_test.dart)
  and saves the clip-shape matrix's stills to compare.

.EXAMPLE
  .\tool\device_benchmark.ps1 -Benchmark scrub -Devices 'a15:34'
  Times a drag's seeks with and without the player's scrubbing mode
  (integration_test/frame_scrub_benchmark_test.dart).
#>
param(
  # Test Lab model ids with an Android API level, as `model:version`
  # (`gcloud firebase test android models list`).
  [Parameter(Mandatory = $true)]
  [string[]]$Devices,
  [string]$ClipFolder = 'E:\PostDeeWork\device-benchmark-clips',
  [string]$OutputFolder = 'E:\PostDeeWork\device-benchmark-results',
  [string]$Project = 'project-798caf7e-85b8-45e3-af7',
  [string]$Gcloud = 'E:\tools\google-cloud-sdk\bin\gcloud.cmd',
  # `device`: device_benchmark_test.dart; `strips`: frame_strip_benchmark_test.dart,
  # which also reads every clip of -MatrixFolder; `scrub`:
  # frame_scrub_benchmark_test.dart, with the same clips.
  [ValidateSet('device', 'strips', 'scrub')]
  [string]$Benchmark = 'device',
  [string]$MatrixFolder = 'E:\PostDeeWork\clip-shape-matrix',
  [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$mobile = Split-Path -Parent $PSScriptRoot
$clipNames = @('postdee-bench-portrait-60s.mp4', 'postdee-bench-landscape-30s.mp4')
$target = 'integration_test/device_benchmark_test.dart'
if ($Benchmark -ne 'device') {
  $clipNames = @('postdee-bench-portrait-60s.mp4', 'postdee-bench-4k-20s.mp4',
    'postdee-bench-hevc-30s.mp4')
  $target = @{
    strips = 'integration_test/frame_strip_benchmark_test.dart'
    scrub = 'integration_test/frame_scrub_benchmark_test.dart'
  }[$Benchmark]
}
$appApk = Join-Path $mobile 'build\app\outputs\flutter-apk\app-debug.apk'
$testApk = Join-Path $mobile 'build\app\outputs\apk\androidTest\debug\app-debug-androidTest.apk'

foreach ($name in $clipNames) {
  if (-not (Test-Path (Join-Path $ClipFolder $name))) {
    throw "Missing clip $name in $ClipFolder (docs/DEVICE_BENCHMARK.md shows how to make it)."
  }
}

if (-not $SkipBuild) {
  $root = (& git -C $mobile rev-parse --path-format=absolute --git-common-dir).Trim()
  $flutter = Join-Path (Split-Path -Parent $root) '.tools\flutter\bin\flutter.bat'
  Push-Location $mobile
  try {
    # About 300 MB: debug code plus the video engine for every chip type.
    & $flutter build apk --debug --target $target
    if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed' }
    Push-Location android
    try {
      # Gradle needs Java 17 or later: use the one Android Studio bundles
      # when JAVA_HOME is not set (Flutter finds it on its own; gradlew not).
      if (-not $env:JAVA_HOME) {
        $jbr = Join-Path $env:ProgramFiles 'Android\Android Studio\jbr'
        if (Test-Path $jbr) { $env:JAVA_HOME = $jbr }
      }
      & .\gradlew.bat app:assembleAndroidTest --console=plain
      if ($LASTEXITCODE -ne 0) { throw 'assembleAndroidTest failed' }
    } finally { Pop-Location }
  } finally { Pop-Location }
}
foreach ($apk in @($appApk, $testApk)) {
  if (-not (Test-Path $apk)) { throw "Missing $apk; run without -SkipBuild." }
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$resultsDir = "postdee-$(if ($Benchmark -eq 'device') { 'bench' } else { $Benchmark })-$stamp"
$otherFiles = @($clipNames | ForEach-Object {
    "/data/local/tmp/postdee-bench/$_=$(Join-Path $ClipFolder $_)"
  })
if ($Benchmark -ne 'device' -and (Test-Path $MatrixFolder)) {
  $otherFiles += @(Get-ChildItem $MatrixFolder -Filter '*.mp4' | ForEach-Object {
      "/data/local/tmp/postdee-bench/$($_.Name)=$($_.FullName)"
    })
}
$arguments = @(
  'firebase', 'test', 'android', 'run',
  # Never wait on a question nobody can see (gcloud asks, for example, to
  # switch on a missing Google service; switch those on by hand instead).
  '--quiet',
  '--project', $Project,
  '--type', 'instrumentation',
  '--app', $appApk,
  '--test', $testApk,
  '--timeout', '25m',
  '--results-dir', $resultsDir,
  '--num-flaky-test-attempts', '0',
  '--no-record-video',
  '--directories-to-pull', '/sdcard/Android/data/com.postdee.postdee_mobile.staging/files',
  '--other-files', ($otherFiles -join ',')
)
# `powershell -File` passes 'a:1','b:2' as one string, so split on commas too.
$Devices = @($Devices | ForEach-Object { $_ -split ',' } |
    ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($device in $Devices) {
  $model, $version = $device.Split(':')
  if (-not $model -or -not $version) { throw "Use model:version, not '$device'." }
  $arguments += @('--device', "model=$model,version=$version,locale=en,orientation=portrait")
}

Write-Host "Running on $($Devices -join ', ') (results dir $resultsDir)..."
$log = Join-Path $env:TEMP "postdee-bench-$stamp.log"
# gcloud reports progress on stderr; keep it in a file to find the bucket.
# Windows PowerShell turns each stderr line into an error record, which must
# not stop the script.
$ErrorActionPreference = 'Continue'
& $Gcloud @arguments 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log
$ErrorActionPreference = 'Stop'
$found = Select-String -Path $log -Pattern 'storage/browser/([^/]+)/' |
    Select-Object -First 1
if (-not $found) { throw "Test Lab did not start; see $log" }
$bucket = $found.Matches[0].Groups[1].Value

$local = Join-Path $OutputFolder $resultsDir
New-Item -ItemType Directory -Force $local | Out-Null
$ErrorActionPreference = 'Continue'
& $Gcloud storage cp --recursive "gs://$bucket/$resultsDir/*" $local 2>&1 | Out-Null
$ErrorActionPreference = 'Stop'

$rows = @()
foreach ($logcat in Get-ChildItem $local -Recurse -Filter 'logcat') {
  $phone = $logcat.Directory.Name
  foreach ($line in Get-Content $logcat.FullName -Encoding UTF8) {
    $at = $line.IndexOf('POSTDEE_BENCH {')
    if ($at -lt 0) { continue }
    $entry = $line.Substring($at + 'POSTDEE_BENCH '.Length) | ConvertFrom-Json
    $rows += [pscustomobject]@{
      Phone = $phone
      Step = $entry.step
      Ok = $entry.ok
      Seconds = $entry.seconds
      PeakMemoryMb = $entry.peakRssMb
      Detail = (($entry.PSObject.Properties |
            Where-Object { $_.Name -notin @('step', 'ok', 'seconds', 'rssMb', 'peakRssMb') } |
            ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' ')
    }
  }
}
$rows | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $local 'results.csv')
$rows | Format-Table -AutoSize Phone, Step, Ok, Seconds, PeakMemoryMb | Out-String -Width 220
Write-Host "Results: $local (results.csv, each phone's logcat and test_result XML)"
