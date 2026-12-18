import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
android {
    namespace = "com.postdee.postdee_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
            excludes += "META-INF/DEPENDENCIES"
            excludes += "META-INF/LICENSE"
            excludes += "META-INF/LICENSE.txt"
            excludes += "META-INF/license.txt"
            excludes += "META-INF/NOTICE"
            excludes += "META-INF/NOTICE.txt"
            excludes += "META-INF/notice.txt"
            excludes += "META-INF/ASL2.0"
            excludes += "META-INF/*.kotlin_module"
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.postdee.postdee_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["socialConnectScheme"] = "postdee"
        // Runs integration_test/ on a phone or in Firebase Test Lab
        // (src/androidTest, docs/DEVICE_BENCHMARK.md). Store builds are not
        // affected: the test APK is built only by assembleAndroidTest.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storePassword = keystoreProperties.getProperty("storePassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let {
                rootProject.file(it)
            }
        }
    }
    // PostDee's own clip picker needs the video permission, which Google Play
    // allows only after it approves a permission declaration. Staging builds
    // always ask for it (src/debug, src/profile); a store build asks only
    // when built with ORG_GRADLE_PROJECT_postdeeClipGallery=true. Without it
    // the app keeps the phone's own picker.
    if (providers.gradleProperty("postdeeClipGallery").orNull == "true") {
        sourceSets.getByName("release").manifest.srcFile("src/clipGallery/AndroidManifest.xml")
    }

    buildTypes {
        // Debug and profile are both Staging builds of the same app: one
        // package, debug signing, Firebase Staging and the postdee-staging
        // social-connect scheme, so a profile APK installs as an update over
        // an installed debug Staging app. Release keeps the production
        // application ID. Flutter's Gradle plugin creates "profile" with
        // initWith(debug) when it is applied, before this block runs, so
        // profile inherits debug signing but not the values set here.
        listOf("debug", "profile").forEach { name ->
            getByName(name).apply {
                applicationIdSuffix = ".staging"
                versionNameSuffix = "-staging"
                manifestPlaceholders["socialConnectScheme"] = "postdee-staging"
            }
        }
        release {
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // RevenueCat's Amazon Appstore module (a dependency of
            // purchases_flutter) ships a global -dontoptimize in its consumer
            // keep rules. That one line turned R8 optimization off for the
            // whole app: Play Console showed DEX optimization 0% up to build
            // 2019. PostDee does not sell through the Amazon Appstore, so its
            // rules are ignored here and proguard-rules.pro repeats the rest
            // of them. tool/postdee-production.ps1 refuses a store build whose
            // merged R8 rules contain -dontoptimize again.
            optimization {
                keepRules {
                    ignoreFrom("com.revenuecat.purchases:purchases-store-amazon")
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.browser:browser:1.9.0")
    // Media3 Transformer cuts clip parts with the phone's hardware codecs
    // (ClipCutter.kt). All Media3 modules in one app must share one version:
    // keep this equal to the Media3/ExoPlayer version of the video_player_android
    // plugin (currently 1.9.2, see
    // apps/mobile/third_party/video_player_android) and bump both together.
    val media3Version = "1.9.2"
    implementation("androidx.media3:media3-transformer:$media3Version")
    implementation("androidx.media3:media3-effect:$media3Version")
    implementation("androidx.media3:media3-common:$media3Version")
    // FrameExtractor for the frame strips' stills (VideoStills.kt). The
    // Transformer already ships it as a runtime dependency; this only makes
    // it visible to the app's own code.
    implementation("androidx.media3:media3-inspector:$media3Version")
    // reCAPTCHA SMS defense: lets the sign-in system score each phone
    // verification SMS request for toll fraud before it sends the code
    // (FIREBASE_SETUP.md, "SMS fraud check"). Needs 18.5.1 or later with
    // Firebase Auth Android 23.1.0 or later. 18.7.1 is the newest release
    // that needs no core library desugaring (18.8.0 requires it) and no
    // bundled network library or Kotlin 2.4 standard library (18.9.x).
    implementation("com.google.android.recaptcha:recaptcha:18.7.1")
    // TikTok App Events SDK: tells TikTok which of PostDee's ads led to an
    // install, a sign-up or a purchase (TikTokAdMeasurement.kt). Off unless a
    // store build sets TIKTOK_APP_ID. The SDK reads the Play install referrer
    // only when the app ships the library, so it is added here.
    implementation("com.github.tiktok:tiktok-business-android-sdk:1.7.1")
    implementation("com.android.installreferrer:installreferrer:2.2")
    testImplementation("junit:junit:4.13.2")
    // SpareDecoderTest.java plays clips with the player video_player uses.
    androidTestImplementation("androidx.media3:media3-exoplayer:$media3Version")
    // The instrumentation runner and ActivityTestRule used by
    // src/androidTest come with the integration_test plugin.
}
