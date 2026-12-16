package com.postdee.postdee_mobile

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsClient
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.videoplayer.VideoPlayerPlugin

class MainActivity : FlutterActivity() {
    private var clipPicker: ClipPicker? = null
    private var clipCutter: ClipCutter? = null
    private var mediaRenderer: MediaRenderer? = null
    private var fileDigest: FileDigest? = null
    private var resultSounds: ResultSounds? = null
    private var videoStills: VideoStills? = null
    private var reminderShare: ReminderShare? = null

    companion object {
        private const val SECURE_CUSTOM_TABS_CHANNEL =
            "com.postdee.postdee_mobile/secure_custom_tabs"
        private const val SCREEN_AWAKE_CHANNEL =
            "com.postdee.postdee_mobile/screen_awake"

        // Started for a result only so Chrome draws it as a partial tab; its
        // result carries nothing. Coming back refreshes the connections.
        private const val SOCIAL_CONNECT_TAB_REQUEST = 0x50D7

        // AppTheme.actionBackground (#087F5B).
        private const val SOCIAL_CONNECT_TOOLBAR_COLOR = 0xFF087F5B.toInt()

        // Custom Tabs accept up to 16 dp; matches AppTheme.radiusLg.
        private const val SOCIAL_CONNECT_SHEET_CORNER_DP = 16
    }

    @Deprecated("FlutterActivity still delivers picker results here.")
    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == SOCIAL_CONNECT_TAB_REQUEST) return
        if (clipPicker?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        clipPicker?.onRequestPermissionsResult(requestCode)
    }

    override fun onDestroy() {
        // Stop hardware clip cuts and renders before the Flutter engine goes
        // away; each pending one is answered as cancelled and its partial
        // file deleted.
        clipCutter?.cancelAll()
        mediaRenderer?.cancelAll()
        fileDigest?.dispose()
        clipPicker?.dispose()
        resultSounds?.dispose()
        videoStills?.dispose()
        reminderShare?.dispose()
        // The Flutter engine doing a send ends with this activity, so its
        // sending notification must not stay behind.
        BackgroundSendService.stop(this)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PushNotificationChannel.ensure(this)
        val clipPickerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ClipPicker.CHANNEL,
        )
        val picker = ClipPicker(this, clipPickerChannel)
        clipPicker = picker
        clipPickerChannel.setMethodCallHandler(picker::onMethodCall)
        val cutter = ClipCutter(this)
        clipCutter = cutter
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ClipCutter.CHANNEL,
        ).setMethodCallHandler(cutter::onMethodCall)
        val renderer = MediaRenderer(this)
        mediaRenderer = renderer
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MediaRenderer.CHANNEL,
        ).setMethodCallHandler(renderer::onMethodCall)
        val digest = FileDigest()
        fileDigest = digest
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FileDigest.CHANNEL,
        ).setMethodCallHandler(digest::onMethodCall)
        val stills = VideoStills(this)
        videoStills = stills
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VideoStills.CHANNEL,
        ).setMethodCallHandler(stills::onMethodCall)
        // ExoPlayer's scrubbing mode while a frame strip is dragged.
        val scrubbing = VideoScrubbing {
            flutterEngine.plugins.get(VideoPlayerPlugin::class.java)
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VideoScrubbing.CHANNEL,
        ).setMethodCallHandler(scrubbing::onMethodCall)
        val sounds = ResultSounds(this)
        resultSounds = sounds
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ResultSounds.CHANNEL,
        ).setMethodCallHandler(sounds::onMethodCall)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BackgroundSendService.CHANNEL,
        ).setMethodCallHandler { call, result ->
            BackgroundSendService.handle(this, call, result)
        }
        // Reminder posts: hands a clip to the Instagram or Facebook app.
        val share = ReminderShare(this)
        reminderShare = share
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ReminderShare.CHANNEL,
        ).setMethodCallHandler(share::onMethodCall)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TikTokAdMeasurement.CHANNEL,
        ).setMethodCallHandler(TikTokAdMeasurement(application)::onMethodCall)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SECURE_CUSTOM_TABS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "launchApp" -> result.success(launchExternalApp(call.argument<String>("url")))
                "launch" -> result.success(
                    launchSecureCustomTab(
                        call.argument<String>("url"),
                        call.argument<Double>("heightFraction"),
                    ),
                )
                // The Notifications screen's "turn on" button when the
                // member blocked notifications (notification_settings.dart).
                "openNotificationSettings" -> result.success(
                    try {
                        startActivity(
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            } else {
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null),
                                )
                            },
                        )
                        true
                    } catch (_: RuntimeException) {
                        false
                    },
                )
                else -> result.notImplemented()
            }
        }
        // Long on-device work (clip splitting) keeps the screen on so the app
        // is not sent to the background, where some Android skins pause it.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SCREEN_AWAKE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    if (call.argument<Boolean>("enabled") == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun readSocialConnectUri(rawUrl: String?): Uri? {
        if (rawUrl.isNullOrBlank() || rawUrl.contains("\\")) {
            return null
        }

        return try {
            val uri = Uri.parse(rawUrl)
            val host = uri.host?.lowercase() ?: return null
            if (!uri.scheme.equals("https", ignoreCase = true) ||
                host.isBlank() ||
                uri.encodedAuthority?.contains("@") == true
            ) {
                return null
            }
            // Keep in step with connections_screen.dart. Each entry matches
            // itself and its subdomains only, never a look-alike such as
            // postproxy.dev.evil.com or evilpostproxy.dev. postpeer.dev stays
            // for rollback to the previous publishing provider.
            val trustedDomains = listOf(
                "tiktok.com", "accounts.google.com", "instagram.com",
                "facebook.com", "postproxy.dev", "postpeer.dev",
            )
            if (!trustedDomains.any { host == it || host.endsWith(".$it") }) {
                return null
            }
            uri
        } catch (_: RuntimeException) {
            null
        }
    }

    private fun launchExternalApp(rawUrl: String?): Boolean {
        // Older Android versions cannot exclude browsers reliably. Retain
        // their existing Custom Tab path instead of guessing a native handler.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false
        val uri = readSocialConnectUri(rawUrl) ?: return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, uri)
                .addCategory(Intent.CATEGORY_BROWSABLE)
                .addFlags(Intent.FLAG_ACTIVITY_REQUIRE_NON_BROWSER)
            startActivity(intent)
            true
        } catch (_: RuntimeException) {
            // No app supports this exact URL, or the OS rejected the launch.
            // Dart can fall back without exposing credentials in a WebView.
            false
        }
    }

    /**
     * The Custom Tab height in pixels for [heightFraction] of the screen, or
     * null for a full-screen tab. Chrome raises anything under half the screen
     * to half, so the fraction is kept between 0.5 and 1.
     */
    private fun socialConnectSheetHeightPx(heightFraction: Double?): Int? {
        if (heightFraction == null || heightFraction.isNaN() || heightFraction >= 1.0) {
            return null
        }
        val fraction = heightFraction.coerceIn(0.5, 1.0)
        return (resources.displayMetrics.heightPixels * fraction).toInt()
    }

    private fun launchSecureCustomTab(rawUrl: String?, heightFraction: Double?): Boolean {
        val uri = readSocialConnectUri(rawUrl) ?: return false
        return try {
            val customTabsPackage =
                CustomTabsClient.getPackageName(this, emptyList()) ?: return false
            // The toolbar takes PostDee's action green so the page reads as
            // part of the app.
            val builder = CustomTabsIntent.Builder()
                .setShowTitle(true)
                .setDefaultColorSchemeParams(
                    CustomTabColorSchemeParams.Builder()
                        .setToolbarColor(SOCIAL_CONNECT_TOOLBAR_COLOR)
                        .build(),
                )
            val heightPx = socialConnectSheetHeightPx(heightFraction)
            if (heightPx != null) {
                // A partial tab: a resizable sheet over PostDee. While it is
                // open the app behind it takes no taps, so a second connect
                // cannot start under the first.
                builder
                    .setInitialActivityHeightPx(
                        heightPx,
                        CustomTabsIntent.ACTIVITY_HEIGHT_ADJUSTABLE,
                    )
                    .setToolbarCornerRadiusDp(SOCIAL_CONNECT_SHEET_CORNER_DP)
                    .setBackgroundInteractionEnabled(false)
            }
            val customTab = builder.build()
            customTab.intent.setPackage(customTabsPackage)
            if (heightPx != null) {
                // Chrome draws a partial tab only for a tab started for a
                // result (or with a bound session). Browsers without partial
                // tabs ignore the height and open the page full screen.
                customTab.intent.data = uri
                startActivityForResult(
                    customTab.intent,
                    SOCIAL_CONNECT_TAB_REQUEST,
                    customTab.startAnimationBundle,
                )
            } else {
                customTab.launchUrl(this, uri)
            }
            true
        } catch (_: RuntimeException) {
            // Discovery or launch can fail when a browser disappears or rejects
            // the intent. Dart then uses the external browser; never substitute
            // an embedded WebView for provider credentials.
            false
        }
    }
}
