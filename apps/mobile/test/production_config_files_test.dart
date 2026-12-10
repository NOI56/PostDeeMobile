import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android social app launch excludes browsers below a guarded API check',
      () async {
    final source = await File(
      'android/app/src/main/kotlin/com/postdee/postdee_mobile/MainActivity.kt',
    ).readAsString();
    expect(source, contains('"launchApp"'));
    expect(source, contains('Build.VERSION.SDK_INT < Build.VERSION_CODES.R'));
    expect(source, contains('Intent.ACTION_VIEW'));
    expect(source, contains('Intent.CATEGORY_BROWSABLE'));
    expect(source, contains('Intent.FLAG_ACTIVITY_REQUIRE_NON_BROWSER'));
    expect(source, isNot(contains('WebViewActivity')));
  });

  test('Android social OAuth uses a native Custom Tab with no WebView fallback',
      () async {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    final mainActivity = File(
      'android/app/src/main/kotlin/com/postdee/postdee_mobile/MainActivity.kt',
    );
    final appGradle = File('android/app/build.gradle.kts');

    expect(manifest.existsSync(), isTrue);
    expect(mainActivity.existsSync(), isTrue);
    expect(appGradle.existsSync(), isTrue);
    expect(
      await manifest.readAsString(),
      contains('android.support.customtabs.action.CustomTabsService'),
    );
    final activitySource = await mainActivity.readAsString();
    expect(activitySource, contains('MethodChannel'));
    expect(activitySource, contains('CustomTabsIntent'));
    expect(activitySource, contains('CustomTabsClient.getPackageName'));
    expect(activitySource, contains('setPackage'));
    expect(activitySource, contains('rawUrl.contains("\\\\")'));
    expect(activitySource, contains('encodedAuthority?.contains("@")'));
    expect(activitySource, isNot(contains('WebViewActivity')));
    expect(
      await appGradle.readAsString(),
      contains('androidx.browser:browser:1.9.0'),
    );
  });

  test('production dart defines point to Render and block local mock auth',
      () async {
    final file = File('production.local.example.json');

    expect(file.existsSync(), isTrue);

    final defines =
        jsonDecode(await file.readAsString()) as Map<String, Object?>;

    expect(defines['API_BASE_URL'], 'https://postdee-api.onrender.com');
    expect(defines['ENABLE_FIREBASE_AUTH'], isTrue);
    expect(defines['ALLOW_LOCAL_MOCK_AUTH'], isFalse);
    expect(defines['ENABLE_EXPERIMENTAL_BEAT_SYNC'], isFalse);
    expect(defines['ENABLE_EXPERIMENTAL_AI_HOOK'], isFalse);
    expect(defines['ENABLE_REVENUECAT_BILLING'], isTrue);
    expect(defines['GOOGLE_SERVER_CLIENT_ID'], isNot(isEmpty));
    expect(
        defines['STORE_STARTER_MONTHLY_PRODUCT_ID'], 'postdee_starter_monthly');
    expect(defines['STORE_PRO_MONTHLY_PRODUCT_ID'], 'postdee_pro_monthly');

    expect(defines.containsKey('POSTDEE_MOCK_USER_ID'), isFalse);
    expect(defines.containsKey('POSTDEE_MOCK_SUBSCRIPTION_PLAN'), isFalse);
    expect(defines.containsKey('GEMINI_API_KEY'), isFalse);
    expect(defines.containsKey('GROQ_API_KEY'), isFalse);
    expect(defines.containsKey('ELEVENLABS_API_KEY'), isFalse);
    expect(defines.containsKey('REVENUECAT_WEBHOOK_AUTH_TOKEN'), isFalse);
    // The App Check debug token is registered for Staging only.
    expect(defines.containsKey('APP_CHECK_DEBUG_TOKEN'), isFalse);
    // TikTok ad measurement stays off until the owner fills in the ID.
    expect(defines['TIKTOK_APP_ID'], '');
    expect(defines['TIKTOK_APP_SECRET'], '');
  });
  test('production helper refuses a TikTok App ID that is not digits',
      () async {
    final contents =
        await File('tool/postdee-production.ps1').readAsString();
    expect(contents, contains(r"$merged.Contains('TIKTOK_APP_ID')"));
    expect(contents, contains(r"-notmatch '^\d{1,32}(,\d{1,32}){0,4}$'"));
    expect(contents, contains('TIKTOK_APP_ID must be the TikTok App ID'));
  });
  test('production helper needs the TikTok App Secret with a TikTok App ID',
      () async {
    final contents =
        await File('tool/postdee-production.ps1').readAsString();
    expect(contents, contains(r"-notmatch '^[A-Za-z0-9_-]{16,128}$'"));
    expect(contents,
        contains('TIKTOK_APP_SECRET must be the App Secret from TikTok'));
  });
  test('production helper blocks non-production RevenueCat SDK keys', () async {
    final helper = File('tool/postdee-production.ps1');

    expect(helper.existsSync(), isTrue);

    final contents = await helper.readAsString();

    expect(contents, contains('Assert-ProductionRevenueCatKey'));
    expect(contents, contains('IsNullOrWhiteSpace'));
    expect(contents, contains("StartsWith('test_'"));
    expect(contents, contains("StartsWith('replace_with_'"));
    expect(
      contents,
      contains(
        r'Assert-ProductionRevenueCatKey -Name $keyName -Value $merged[$keyName]',
      ),
    );
    expect(
      contents,
      contains(
        r"$Command -in @('build-apk', 'build-appbundle')",
      ),
    );
    expect(
      contents,
      contains(
        r"-not $merged.Contains('REVENUECAT_ANDROID_API_KEY')",
      ),
    );
    expect(
      contents,
      contains(
        'REVENUECAT_ANDROID_API_KEY is required for production Android APK/AAB builds.',
      ),
    );
  });
  // Release review 2026-12-10: the helper also refuses a store build without
  // billing, without the Google sign-in client id, with the Staging switch, or
  // without a version code above the last build (2020).
  test('production helper refuses unsafe store-build settings', () async {
    final contents =
        await File('tool/postdee-production.ps1').readAsString();

    expect(contents,
        contains(r"if ($merged['ENABLE_REVENUECAT_BILLING'] -ne $true) {"));
    expect(contents,
        contains('ENABLE_REVENUECAT_BILLING must be true for production runs.'));

    expect(contents, contains(r"-not $merged.Contains('GOOGLE_SERVER_CLIENT_ID')"));
    expect(contents,
        contains(r'[string]::IsNullOrWhiteSpace($googleServerClientId)'));
    expect(contents, contains("EndsWith('.apps.googleusercontent.com'"));
    expect(contents, contains('GOOGLE_SERVER_CLIENT_ID must be set'));

    expect(contents,
        contains(r"([string]$merged['POSTDEE_STAGING_BUILD']).Trim() -ieq 'true'"));
    expect(contents, contains("-match 'POSTDEE_STAGING_BUILD=true'"));
    expect(contents,
        contains('POSTDEE_STAGING_BUILD must not be true for production runs.'));

    expect(contents, contains(r'$minimumStoreBuildNumber = 2022'));
    expect(contents, contains("StartsWith('--build-number='"));
    expect(contents, contains(r"$argument -ceq '--build-number'"));
    expect(contents, contains(r"$buildNumberText -notmatch '^[0-9]{1,10}\z'"));
    expect(contents,
        contains(r'[int64]$buildNumberText -lt $minimumStoreBuildNumber'));
    expect(contents, contains('--build-number=<n> is required'));

    // Values are never printed: no message interpolates a define's value.
    for (final line in contents.split('\n')) {
      if (!line.trimLeft().startsWith('throw')) continue;
      expect(line, isNot(contains(r'$googleServerClientId')), reason: line);
      expect(line, isNot(contains(r'$merged[')), reason: line);
    }

    // Every refusal comes before Flutter starts.
    final flutterCall = contents.indexOf(r'& $flutter @flutterCommand');
    for (final marker in [
      'ENABLE_REVENUECAT_BILLING must be true',
      'GOOGLE_SERVER_CLIENT_ID must be set',
      'POSTDEE_STAGING_BUILD must not be true',
      '--build-number must be at least',
    ]) {
      expect(contents.indexOf(marker), lessThan(flutterCall), reason: marker);
    }
  });
  test('production helper builds app bundles from production defines only',
      () async {
    final helper = File('tool/postdee-production.ps1');

    expect(helper.existsSync(), isTrue);

    final contents = await helper.readAsString();

    expect(
      contents,
      contains(
        "[ValidateSet('run', 'build-apk', 'build-appbundle', 'test')]",
      ),
    );
    expect(
      contents,
      contains(
        RegExp(
          r"'build-appbundle'\s*\{\s*'build'\s*'appbundle'\s*'--release'\s*\}",
        ),
      ),
    );
    expect(contents, contains(r'Merge-DartDefines $productionDefines'));
    expect(contents, contains("'APP_CHECK_DEBUG_TOKEN'"));
    expect(contents, isNot(contains(r'$revenueCatDefines')));
    expect(contents, isNot(contains('revenuecat.local.json')));
    expect(
      contents,
      contains(
        'Add the platform SDK key to production.local.json.',
      ),
    );
  });
  test('staging helper always builds Debug with validated staging defines',
      () async {
    final helper = File('tool/postdee-staging.ps1');

    expect(helper.existsSync(), isTrue);

    final contents = await helper.readAsString();

    expect(
      contents,
      contains("[ValidateSet('run', 'build-apk', 'build-profile-apk', 'test')]"),
    );
    expect(contents, contains("'staging.local.json'"));
    expect(contents, contains("'staging.local.example.json'"));
    expect(
      contents,
      contains(
        'API_BASE_URL must point to https://postdee-api-staging.onrender.com for staging runs.',
      ),
    );
    expect(
      contents,
      contains('ENABLE_FIREBASE_AUTH must be true for staging runs.'),
    );
    expect(
      contents,
      contains('ALLOW_LOCAL_MOCK_AUTH must be false for staging runs.'),
    );
    expect(
      contents,
      contains('GOOGLE_SERVER_CLIENT_ID is required for staging runs.'),
    );
    expect(
      contents,
      contains(
        RegExp(
          r"'build-apk'\s*\{\s*'build'\s*'apk'\s*'--debug'\s*\}",
        ),
      ),
    );
    expect(
      contents,
      contains(r'"--dart-define-from-file=$stagingDefines"'),
    );
    expect(
      contents,
      contains(
        'Build mode and Dart define overrides are not allowed by the staging helper.',
      ),
    );

    final readme = await File('README.md').readAsString();
    expect(
      readme,
      contains(r'.\tool\postdee-staging.ps1 -Command build-apk'),
    );
  });
  test(
      'staging device builds require a validated RevenueCat Test Store overlay',
      () async {
    final helper = File('tool/postdee-staging.ps1');
    final stagingExample = File('staging.local.example.json');
    final mobileReadme = File('README.md');
    final stagingGuide = File('../../docs/STAGING.md');

    expect(helper.existsSync(), isTrue);
    expect(stagingExample.existsSync(), isTrue);
    expect(mobileReadme.existsSync(), isTrue);
    expect(stagingGuide.existsSync(), isTrue);

    final contents = await helper.readAsString();
    final stagingDefines =
        jsonDecode(await stagingExample.readAsString()) as Map<String, Object?>;
    final readmeContents = await mobileReadme.readAsString();
    final stagingGuideContents = await stagingGuide.readAsString();

    expect(stagingDefines['ENABLE_REVENUECAT_BILLING'], isFalse);
    expect(stagingDefines.containsKey('REVENUECAT_API_KEY'), isFalse);
    expect(stagingDefines.containsKey('REVENUECAT_ANDROID_API_KEY'), isFalse);
    expect(contents, contains('Resolve-RevenueCatTestStoreDefines'));
    expect(contents, contains("'revenuecat.local.json'"));
    expect(
      contents,
      contains(r"Join-Path $searchRoot 'apps\mobile\revenuecat.local.json'"),
    );
    expect(
      contents,
      contains(r"Join-Path $searchRoot '.git'"),
    );
    expect(
      contents,
      contains(r"$Command -in @('run', 'build-apk', 'build-profile-apk')"),
    );
    expect(
      contents,
      contains(
        'RevenueCat Test Store config is required for Staging device builds.',
      ),
    );
    expect(
      contents,
      contains(
          'ENABLE_REVENUECAT_BILLING must be true in revenuecat.local.json.'),
    );
    expect(contents, contains('REVENUECAT_API_KEY'));
    expect(contents, contains('REVENUECAT_ANDROID_API_KEY'));
    expect(contents, contains(r'$allowedKeys -cnotcontains $keyName'));
    expect(contents, contains("StartsWith('test_'"));
    expect(contents, contains('REVENUECAT_WEBHOOK_AUTH_TOKEN'));
    expect(contents, contains('REVENUECAT_REST_API_V1_KEY'));
    expect(
      contents,
      contains(r'"--dart-define-from-file=$revenueCatDefines"'),
    );
    expect(contents, contains(r'& $flutter @flutterCommand @dartDefineArgs'));
    expect(
      contents,
      contains(
        'ENABLE_REVENUECAT_BILLING must remain false in the base Staging configuration.',
      ),
    );
    expect(readmeContents, contains('searches ancestor workspaces'));
    expect(readmeContents, contains('public Test Store SDK key beginning'));
    expect(
      stagingGuideContents,
      contains('แทนการ fallback ไป direct Google Play ที่ใช้ไม่ได้'),
    );
  });
  test('Android production build applies Google services plugin', () async {
    final settingsGradle = File('android/settings.gradle.kts');
    final appGradle = File('android/app/build.gradle.kts');

    expect(settingsGradle.existsSync(), isTrue);
    expect(appGradle.existsSync(), isTrue);

    expect(
      await settingsGradle.readAsString(),
      contains(
          'id("com.google.gms.google-services") version "4.5.0" apply false'),
    );
    expect(
      await appGradle.readAsString(),
      contains('id("com.google.gms.google-services")'),
    );
  });
  test('Android Firebase config includes the release OAuth client', () async {
    final googleServicesFile = File('android/app/google-services.json');

    expect(googleServicesFile.existsSync(), isTrue);

    final config = jsonDecode(await googleServicesFile.readAsString())
        as Map<String, Object?>;
    final clients = config['client'] as List<dynamic>;
    final firstClient = clients.first as Map<String, Object?>;
    final oauthClients = firstClient['oauth_client'] as List<dynamic>;
    final androidOAuthClients = oauthClients
        .where(
          (client) =>
              client is Map<String, Object?> &&
              client['client_type'] == 1 &&
              client['android_info'] is Map<String, Object?>,
        )
        .toList();

    expect(androidOAuthClients, hasLength(greaterThanOrEqualTo(3)));

    final releaseOAuthClient = androidOAuthClients.singleWhere(
      (client) {
        final androidInfo = (client as Map<String, Object?>)['android_info']
            as Map<String, Object?>;
        return androidInfo['certificate_hash'] ==
            '421e228a13035cd15f5483076976bbbd25446807';
      },
    ) as Map<String, Object?>;
    final releaseAndroidInfo =
        releaseOAuthClient['android_info'] as Map<String, Object?>;

    expect(
      releaseOAuthClient['client_id'],
      '121898224944-6rcv02n4mq2a33tbem8leeptvoisb1ir.apps.googleusercontent.com',
    );
    expect(
      releaseAndroidInfo['package_name'],
      'com.postdee.postdee_mobile',
    );
  });
  test('Android Firebase config knows every Play App Signing certificate',
      () async {
    final config =
        jsonDecode(await File('android/app/google-services.json').readAsString())
            as Map<String, Object?>;
    final firstClient =
        (config['client'] as List<dynamic>).first as Map<String, Object?>;
    final registeredHashes = (firstClient['oauth_client'] as List<dynamic>)
        .whereType<Map<String, Object?>>()
        .where((client) => client['client_type'] == 1)
        .map((client) => client['android_info'])
        .whereType<Map<String, Object?>>()
        .where(
          (androidInfo) =>
              androidInfo['package_name'] == 'com.postdee.postdee_mobile',
        )
        .map((androidInfo) => androidInfo['certificate_hash'])
        .toSet();

    // Play re-signs store installs. On 2026-11-25 Android 12-16 phones got
    // the previous app signing key, while the active quantum-ready key only
    // signs for Android 17+. A missing certificate makes Google sign-in fail
    // with "[16] Account reauth failed" after the account picker.
    expect(
      registeredHashes,
      containsAll(<String>[
        // Previous Play app signing key (v3.0 signer for Android 12-16).
        '2a28fd18feb6a1053e133145ba827222c3e05e86',
        // Active Play app signing key, classic certificate.
        'a075ca72f7720392351dde0f47cf42a13d98d5e5',
        // Active Play app signing key, post-quantum certificate.
        '3db9a0f2e83a3ae2227d98769f34d3e0db1de923',
        // Upload key, used by sideloaded release builds.
        '421e228a13035cd15f5483076976bbbd25446807',
      ]),
    );
  });
  test('Android debug builds use the isolated Firebase Staging app', () async {
    final appGradle = File('android/app/build.gradle.kts');
    final stagingGoogleServicesFile =
        File('android/app/src/debug/google-services.json');
    final productionGoogleServicesFile =
        File('android/app/google-services.json');
    final stagingDefinesFile = File('staging.local.example.json');

    expect(appGradle.existsSync(), isTrue);
    expect(stagingGoogleServicesFile.existsSync(), isTrue);
    expect(productionGoogleServicesFile.existsSync(), isTrue);
    expect(stagingDefinesFile.existsSync(), isTrue);

    final gradleContents = await appGradle.readAsString();
    expect(
      gradleContents,
      contains('applicationIdSuffix = ".staging"'),
    );
    expect(
      gradleContents,
      contains('versionNameSuffix = "-staging"'),
    );

    final config = jsonDecode(await stagingGoogleServicesFile.readAsString())
        as Map<String, Object?>;
    final projectInfo = config['project_info'] as Map<String, Object?>;
    final clients = config['client'] as List<dynamic>;
    final stagingClient = clients.singleWhere(
      (client) =>
          client is Map<String, Object?> &&
          (client['client_info'] as Map<String, Object?>)['android_client_info']
              is Map<String, Object?> &&
          ((client['client_info']
                      as Map<String, Object?>)['android_client_info']
                  as Map<String, Object?>)['package_name'] ==
              'com.postdee.postdee_mobile.staging',
    ) as Map<String, Object?>;
    final oauthClients = stagingClient['oauth_client'] as List<dynamic>;
    final stagingWebClient = oauthClients.singleWhere(
      (client) => client is Map<String, Object?> && client['client_type'] == 3,
    ) as Map<String, Object?>;
    final stagingDefines = jsonDecode(await stagingDefinesFile.readAsString())
        as Map<String, Object?>;
    final productionConfig =
        jsonDecode(await productionGoogleServicesFile.readAsString())
            as Map<String, Object?>;
    final productionProjectInfo =
        productionConfig['project_info'] as Map<String, Object?>;

    expect(projectInfo['project_id'], 'project-798caf7e-85b8-45e3-af7');
    expect(
      stagingDefines['API_BASE_URL'],
      'https://postdee-api-staging.onrender.com',
    );
    expect(stagingDefines['ENABLE_FIREBASE_AUTH'], isTrue);
    expect(stagingDefines['ALLOW_LOCAL_MOCK_AUTH'], isFalse);
    expect(
      stagingDefines['GOOGLE_SERVER_CLIENT_ID'],
      stagingWebClient['client_id'],
    );
    expect(productionProjectInfo['project_id'], 'postdee-3c163');
    expect(
      await productionGoogleServicesFile.readAsString(),
      isNot(contains('com.postdee.postdee_mobile.staging')),
    );
    expect(
      oauthClients.where(
        (client) =>
            client is Map<String, Object?> &&
            client['client_type'] == 1 &&
            (client['android_info']
                    as Map<String, Object?>)['certificate_hash'] ==
                'fca0c22ed78e82053a3b77bf7171e9f6789e45bb',
      ),
      isNotEmpty,
    );
  });
  test('Android profile builds carry the same Staging identity as debug',
      () async {
    final appGradle = File('android/app/build.gradle.kts');
    final profileManifest = File('android/app/src/profile/AndroidManifest.xml');
    final debugManifest = File('android/app/src/debug/AndroidManifest.xml');

    expect(appGradle.existsSync(), isTrue);
    expect(profileManifest.existsSync(), isTrue);
    expect(debugManifest.existsSync(), isTrue);

    final gradleContents = await appGradle.readAsString();
    // Flutter's Gradle plugin creates "profile" with initWith(debug) before
    // this file's buildTypes block runs, so the Staging identity has to be
    // applied to both build types by name in one place.
    final stagingIdentity = RegExp(
      r'listOf\("debug", "profile"\)\.forEach \{ name ->\s*'
      r'getByName\(name\)\.apply \{\s*'
      r'applicationIdSuffix = "\.staging"\s*'
      r'versionNameSuffix = "-staging"\s*'
      r'manifestPlaceholders\["socialConnectScheme"\] = "postdee-staging"\s*'
      r'\}\s*\}',
    );
    expect(gradleContents, contains(stagingIdentity));
    expect(gradleContents, isNot(contains('create("profile")')));
    expect(
      RegExp('applicationIdSuffix').allMatches(gradleContents),
      hasLength(1),
    );
    final releaseBlock = RegExp(r'release \{[^}]*\}').firstMatch(
      gradleContents,
    )!;
    expect(releaseBlock.group(0), isNot(contains('staging')));
    expect(
      gradleContents,
      contains(
        RegExp(r'manifestPlaceholders\["socialConnectScheme"\] = "postdee"\r?\n'),
      ),
    );

    for (final manifest in [profileManifest, debugManifest]) {
      final contents = await manifest.readAsString();
      expect(contents, contains('android:label="PostDee Staging"'));
      expect(contents, contains('tools:replace="android:label"'));
    }
  });
  test('Android profile builds embed the same Firebase Staging config as debug',
      () async {
    final debugConfig = File('android/app/src/debug/google-services.json');
    final profileConfig = File('android/app/src/profile/google-services.json');
    final productionConfig = File('android/app/google-services.json');

    expect(debugConfig.existsSync(), isTrue);
    expect(profileConfig.existsSync(), isTrue);
    expect(productionConfig.existsSync(), isTrue);

    // The google-services plugin reads src/<buildType>/google-services.json
    // and otherwise falls back to the Production file, so profile keeps its
    // own copy. It must never drift from the debug Staging config.
    expect(
      await profileConfig.readAsBytes(),
      orderedEquals(await debugConfig.readAsBytes()),
      reason: 'src/profile/google-services.json must be a byte-identical copy '
          'of src/debug/google-services.json.',
    );
    final profile = jsonDecode(await profileConfig.readAsString())
        as Map<String, Object?>;
    final production = jsonDecode(await productionConfig.readAsString())
        as Map<String, Object?>;
    expect(
      (profile['project_info'] as Map<String, Object?>)['project_id'],
      isNot((production['project_info'] as Map<String, Object?>)['project_id']),
    );
  });
  test('staging helper builds a profile APK through the same Staging checks',
      () async {
    final helper = File('tool/postdee-staging.ps1');

    expect(helper.existsSync(), isTrue);

    final contents = await helper.readAsString();

    // ValidateSet and the RevenueCat overlay list are pinned by the tests
    // above; this pins the profile command and its Firebase check.
    expect(
      contents,
      contains(
        RegExp(
          r"'build-profile-apk'\s*\{\s*'build'\s*'apk'\s*'--profile'\s*\}",
        ),
      ),
    );
    // run stays a debug-only command; profile is a build-only path.
    expect(
      contents,
      contains(RegExp(r"'run'\s*\{\s*'run'\s*'--debug'\s*\}")),
    );
    expect(
      contents,
      contains(r"'android\app\src\profile\google-services.json'"),
    );
    expect(contents, contains(r"if ($Command -eq 'build-profile-apk')"));
    expect(
      contents,
      contains(
        'android/app/src/profile/google-services.json must be identical to the Firebase Staging config in android/app/src/debug.',
      ),
    );
    expect(
      contents,
      contains(r'Get-Content -Raw -LiteralPath $variantGoogleServices'),
    );
    expect(contents, contains("'--dart-define=POSTDEE_STAGING_BUILD=true'"));

    final readme = await File('README.md').readAsString();
    expect(
      readme,
      contains(r'.\tool\postdee-staging.ps1 -Command build-profile-apk'),
    );
  });
  test('social connect return target follows the release build mode',
      () async {
    final screen = File('lib/features/platforms/connections_screen.dart');
    final socialConnectReturn = File(
      'android/app/src/main/kotlin/com/postdee/postdee_mobile/SocialConnectReturn.kt',
    );

    expect(screen.existsSync(), isTrue);
    expect(socialConnectReturn.existsSync(), isTrue);

    final contents = await screen.readAsString();
    // Debug and profile are both the Staging package (postdee-staging), so
    // the return target must follow kReleaseMode, never kDebugMode.
    expect(contents, contains('bool isReleaseMode = kReleaseMode'));
    expect(contents, contains("isReleaseMode ? 'android' : 'android-staging'"));
    expect(contents, contains("isReleaseMode ? 'ios' : 'ios-staging'"));
    // The screen passes only the website flag (so web tests can override
    // it); the build mode keeps its kReleaseMode default.
    expect(contents, contains('socialConnectReturnTarget(isWeb: isWeb)'));
    expect(contents, isNot(contains('isReleaseMode: ')));
    expect(contents, isNot(contains('kDebugMode')));

    final kotlin = await socialConnectReturn.readAsString();
    expect(kotlin, contains('"com.postdee.postdee_mobile" -> "postdee"'));
    expect(
      kotlin,
      contains('"com.postdee.postdee_mobile.staging" -> "postdee-staging"'),
    );
  });
  test('Android release builds use release signing properties', () async {
    final appGradle = File('android/app/build.gradle.kts');

    expect(appGradle.existsSync(), isTrue);

    final contents = await appGradle.readAsString();

    expect(contents, contains('rootProject.file("key.properties")'));
    expect(contents, contains('create("release")'));
    expect(contents, contains('signingConfigs.getByName("release")'));
    expect(contents, isNot(contains('signingConfigs.getByName("debug")')));
  });
  test('Android release builds keep FFmpegKit native methods', () async {
    final appGradle = File('android/app/build.gradle.kts');
    final proguardRules = File('android/app/proguard-rules.pro');

    expect(appGradle.existsSync(), isTrue);
    expect(proguardRules.existsSync(), isTrue);

    final gradleContents = await appGradle.readAsString();
    final rulesContents = await proguardRules.readAsString();

    expect(
      gradleContents,
      contains(
        'proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
      ),
    );
    expect(rulesContents,
        contains('-keep class com.antonkarpenko.ffmpegkit.** { *; }'));
    expect(rulesContents, contains('native <methods>;'));
  });
}
