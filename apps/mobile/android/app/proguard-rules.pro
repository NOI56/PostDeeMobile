# FFmpegKit rules
-keep class com.antonkarpenko.ffmpegkit.** { *; }
-dontwarn com.antonkarpenko.ffmpegkit.**

# Keep all FFmpegKit native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep FFmpegKit Config
-keep class com.antonkarpenko.ffmpegkit.FFmpegKitConfig {
    *;
}

# Keep ABI Detection
-keep class com.antonkarpenko.ffmpegkit.AbiDetect {
    *;
}

# Keep all FFmpegKit sessions
-keep class com.antonkarpenko.ffmpegkit.*Session {
    *;
}

# Keep FFmpegKit callbacks
-keep class com.antonkarpenko.ffmpegkit.*Callback {
    *;
}

# Preserve all public classes in ffmpegkit
-keep public class com.antonkarpenko.ffmpegkit.** {
    public *;
}

# Keep reflection-based access
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses

# RevenueCat Amazon Appstore module. build.gradle.kts ignores that module's
# consumer rules because they end with a global -dontoptimize, which turned
# R8 optimization off for the whole app. These are its other rules, from
# purchases-store-amazon 10.9.1. Never add -dontoptimize here.
-dontwarn com.amazon.**
-keep class com.amazon.** {*;}

# VideoScrubbing.kt reads video_player_android's private player map by name
# to switch ExoPlayer's scrubbing mode while a frame strip is dragged. Keep
# that field's name in store builds, or scrubbing silently stays off.
-keepclassmembers class io.flutter.plugins.videoplayer.VideoPlayerPlugin {
    private final android.util.LongSparseArray videoPlayers;
}
