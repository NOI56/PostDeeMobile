param(
  [ValidateSet('run', 'build-apk', 'build-appbundle', 'test')]
  [string]$Command = 'run',

  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$FlutterArgs = @()
)

$ErrorActionPreference = 'Stop'

$mobileRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent (Split-Path -Parent $mobileRoot)
$flutter = Join-Path $workspaceRoot '.tools\flutter\bin\flutter.bat'
$productionDefines = Join-Path $mobileRoot 'production.local.json'
$mergedDefines = Join-Path $mobileRoot '.dart_tool\postdee_production.dartdefine.json'

if (-not (Test-Path $productionDefines)) {
  throw "Missing production.local.json. Copy production.local.example.json to production.local.json first."
}

if (-not (Test-Path $flutter)) {
  throw "Flutter SDK was not found at $flutter"
}

$merged = [ordered]@{}

function Merge-DartDefines($path) {
  if (-not (Test-Path $path)) {
    return
  }

  $json = Get-Content -Raw $path | ConvertFrom-Json

  foreach ($property in $json.PSObject.Properties) {
    $merged[$property.Name] = $property.Value
  }
}

function Assert-ProductionRevenueCatKey {
  param(
    [string]$Name,
    [AllowNull()]
    [object]$Value
  )

  $normalizedValue = ([string]$Value).Trim()

  if ([string]::IsNullOrWhiteSpace($normalizedValue)) {
    throw "$Name must contain a production RevenueCat SDK key."
  }

  if ($normalizedValue.StartsWith('test_', [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "$Name uses a RevenueCat Test Store key. Test Store keys are not allowed by the production helper."
  }

  if ($normalizedValue.StartsWith('replace_with_', [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "$Name still contains a placeholder RevenueCat SDK key. Add the real platform SDK key before using the production helper."
  }
}

Merge-DartDefines $productionDefines

foreach ($blockedKey in @(
    'POSTDEE_MOCK_USER_ID',
    'POSTDEE_MOCK_SUBSCRIPTION_PLAN',
    'GEMINI_API_KEY',
    'GROQ_API_KEY',
    'ELEVENLABS_API_KEY',
    'REVENUECAT_WEBHOOK_AUTH_TOKEN',
    'APP_CHECK_DEBUG_TOKEN'
  )) {
  if ($merged.Contains($blockedKey)) {
    throw "$blockedKey must not be passed to the mobile app."
  }
}

if ([string]$merged['API_BASE_URL'] -ne 'https://postdee-api.onrender.com') {
  throw "API_BASE_URL must point to https://postdee-api.onrender.com for production runs."
}

if ($merged['ENABLE_FIREBASE_AUTH'] -ne $true) {
  throw "ENABLE_FIREBASE_AUTH must be true for production runs."
}

if ($merged['ALLOW_LOCAL_MOCK_AUTH'] -ne $false) {
  throw "ALLOW_LOCAL_MOCK_AUTH must be false for production runs."
}

# Plans are sold only through the stores; a store build without billing
# cannot sell or restore them.
if ($merged['ENABLE_REVENUECAT_BILLING'] -ne $true) {
  throw "ENABLE_REVENUECAT_BILLING must be true for production runs."
}

# Google sign-in needs the Web OAuth client id. Only presence and shape are
# checked here; the value is never printed.
$googleServerClientId = ([string]$merged['GOOGLE_SERVER_CLIENT_ID']).Trim()
if (
  -not $merged.Contains('GOOGLE_SERVER_CLIENT_ID') -or
  [string]::IsNullOrWhiteSpace($googleServerClientId) -or
  -not $googleServerClientId.EndsWith('.apps.googleusercontent.com', [System.StringComparison]::Ordinal) -or
  $googleServerClientId -eq '.apps.googleusercontent.com'
) {
  throw "GOOGLE_SERVER_CLIENT_ID must be set to the Google Web OAuth client id (ending in .apps.googleusercontent.com) for production runs."
}

# The Staging switch picks the Staging Firebase web app and shows the STAGING
# strip; it never belongs in a production run, from the file or the command.
$stagingBuildArguments = @($FlutterArgs | Where-Object { $_ -match 'POSTDEE_STAGING_BUILD=true' })
if (([string]$merged['POSTDEE_STAGING_BUILD']).Trim() -ieq 'true' -or $stagingBuildArguments.Count -gt 0) {
  throw "POSTDEE_STAGING_BUILD must not be true for production runs."
}

# Store builds need an explicit version code above every one already built
# for Google Play (2020 was the last before this check). Flutter takes both
# --build-number=<n> and --build-number <n>.
$minimumStoreBuildNumber = 2022
if ($Command -in @('build-apk', 'build-appbundle')) {
  $buildNumberText = $null
  for ($index = 0; $index -lt $FlutterArgs.Count; $index++) {
    $argument = [string]$FlutterArgs[$index]
    if ($argument.StartsWith('--build-number=', [System.StringComparison]::Ordinal)) {
      $buildNumberText = $argument.Substring('--build-number='.Length)
    } elseif ($argument -ceq '--build-number') {
      $buildNumberText = if ($index + 1 -lt $FlutterArgs.Count) { [string]$FlutterArgs[$index + 1] } else { '' }
    }
  }

  if ($null -eq $buildNumberText) {
    throw "--build-number=<n> is required for production Android APK/AAB builds (at least $minimumStoreBuildNumber, above the last build)."
  }

  if ($buildNumberText -notmatch '^[0-9]{1,10}\z') {
    throw "--build-number must be a whole number for production Android APK/AAB builds."
  }

  if ([int64]$buildNumberText -lt $minimumStoreBuildNumber) {
    throw "--build-number must be at least $minimumStoreBuildNumber for production Android APK/AAB builds."
  }
}

# TikTok ad measurement stays off while TIKTOK_APP_ID is missing or empty.
# A typo would quietly keep it off, so anything else must be the digits of
# the TikTok App ID from TikTok Ads Manager (several are comma separated).
if ($merged.Contains('TIKTOK_APP_ID')) {
  $tiktokAppId = ([string]$merged['TIKTOK_APP_ID']).Trim()
  if ($tiktokAppId -ne '' -and $tiktokAppId -notmatch '^\d{1,32}(,\d{1,32}){0,4}$') {
    throw 'TIKTOK_APP_ID must be the TikTok App ID from TikTok Ads Manager (digits only), or empty to keep TikTok ad measurement off.'
  }
  $merged['TIKTOK_APP_ID'] = $tiktokAppId
}

# TikTok's SDK signs every event upload with the App Secret that Events
# Manager shows once, so a TikTok App ID needs it too. The message never
# repeats the value.
$tiktokAppIdSet = $merged.Contains('TIKTOK_APP_ID') -and $merged['TIKTOK_APP_ID'] -ne ''
$tiktokAppSecret = if ($merged.Contains('TIKTOK_APP_SECRET')) { ([string]$merged['TIKTOK_APP_SECRET']).Trim() } else { '' }
if ($tiktokAppIdSet -and $tiktokAppSecret -notmatch '^[A-Za-z0-9_-]{16,128}$') {
  throw 'TIKTOK_APP_SECRET must be the App Secret from TikTok Events Manager (letters and digits) whenever TIKTOK_APP_ID is set.'
}
if ($merged.Contains('TIKTOK_APP_SECRET') -or $tiktokAppIdSet) {
  $merged['TIKTOK_APP_SECRET'] = if ($tiktokAppIdSet) { $tiktokAppSecret } else { '' }
}

if ($merged['ENABLE_REVENUECAT_BILLING'] -eq $true) {
  $revenueCatKeyNames = @(
    'REVENUECAT_API_KEY',
    'REVENUECAT_ANDROID_API_KEY',
    'REVENUECAT_IOS_API_KEY'
  )
  $configuredRevenueCatKeyNames = @(
    $revenueCatKeyNames | Where-Object { $merged.Contains($_) }
  )

  if (
    $Command -in @('build-apk', 'build-appbundle') -and
    -not $merged.Contains('REVENUECAT_ANDROID_API_KEY')
  ) {
    throw 'REVENUECAT_ANDROID_API_KEY is required for production Android APK/AAB builds.'
  }

  if ($configuredRevenueCatKeyNames.Count -eq 0) {
    throw "RevenueCat billing is enabled, but no RevenueCat SDK key was found. Add the platform SDK key to production.local.json."
  }

  foreach ($keyName in $configuredRevenueCatKeyNames) {
    Assert-ProductionRevenueCatKey -Name $keyName -Value $merged[$keyName]
  }
}

New-Item -ItemType Directory -Force (Split-Path -Parent $mergedDefines) | Out-Null
$merged | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 $mergedDefines

$flutterCommand = @(
  switch ($Command) {
    'run' { 'run' }
    'build-apk' {
      'build'
      'apk'
      '--release'
    }
    'build-appbundle' {
      'build'
      'appbundle'
      '--release'
    }
    'test' { 'test' }
  }
)

# Store builds hide Dart class and function names. Flutter writes the symbol
# files that turn an obfuscated crash trace back into readable names to
# build\symbols\android. Keep that folder with each release, outside Git.
$obfuscationArgs = @()

if ($Command -in @('build-apk', 'build-appbundle')) {
  if ($FlutterArgs -contains '--no-obfuscate') {
    throw '--no-obfuscate is not allowed: production Android builds are always obfuscated.'
  }

  $symbolsDirectory = Join-Path $mobileRoot 'build\symbols\android'
  $obfuscationArgs = @('--obfuscate', "--split-debug-info=$symbolsDirectory")
}

& $flutter @flutterCommand "--dart-define-from-file=$mergedDefines" @obfuscationArgs @FlutterArgs
$flutterExitCode = $LASTEXITCODE

# Store builds keep R8 optimization on. One library keep rule with a global
# -dontoptimize turns it off for the whole app (RevenueCat's Amazon module did
# until build 2020, and Play Console showed DEX optimization 0%). R8 writes
# every merged rule to configuration.txt, so refuse the build when the line is
# back. Fix it in android/app/build.gradle.kts (ignore that library's rules)
# and repeat its other rules in android/app/proguard-rules.pro.
if ($flutterExitCode -eq 0 -and $Command -in @('build-apk', 'build-appbundle')) {
  $r8Configuration = Join-Path $mobileRoot 'build\app\outputs\mapping\release\configuration.txt'

  if (-not (Test-Path $r8Configuration)) {
    throw "R8 configuration was not found at $r8Configuration, so release code optimization cannot be confirmed."
  }

  $dontOptimize = @(Select-String -Path $r8Configuration -Pattern '^\s*-dontoptimize\b')

  if ($dontOptimize.Count -gt 0) {
    throw "A keep rule turns R8 optimization off: -dontoptimize at line $($dontOptimize[0].LineNumber) of $r8Configuration."
  }
}

exit $flutterExitCode
