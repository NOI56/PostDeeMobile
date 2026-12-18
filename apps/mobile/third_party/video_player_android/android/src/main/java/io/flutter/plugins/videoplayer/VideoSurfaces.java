// PostDee patch, not part of the published plugin. See POSTDEE_PATCH.md.

package io.flutter.plugins.videoplayer;

import android.annotation.SuppressLint;
import android.os.Build;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import io.flutter.embedding.engine.renderer.FlutterRenderer;
import io.flutter.view.TextureRegistry;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;

/**
 * Chooses what a texture player draws on.
 *
 * <p>From Android 10 Flutter draws on an ImageReader that holds many frames. Some Android 10 phones
 * cannot start their video chip on one: Flutter itself goes around it on Huawei phones
 * (flutter/flutter#166481). An OPPO A15 (MediaTek, Android 10) refused every clip the same way,
 * small ones too, though the chip said it supports them (error reports of 2026-12-18), and Android's
 * software decoder then played them with a stutter. Those phones get the older SurfaceTexture, which
 * every phone before Android 10 uses.
 */
public final class VideoSurfaces {
  /** MediaTek chips whose PowerVR graphics Flutter never draws with Vulkan. */
  private static final Set<String> POWERVR_MEDIATEK =
      new HashSet<>(Arrays.asList("mt6739", "mt6761", "mt6762", "mt6765", "mt6779"));

  private VideoSurfaces() {}

  @NonNull
  static TextureRegistry.SurfaceProducer create(@NonNull TextureRegistry registry) {
    if (!needsSurfaceTexture(Build.VERSION.SDK_INT, Build.HARDWARE, mediaTekPlatform())) {
      return registry.createSurfaceProducer();
    }
    // Flutter's own switch for this, on only while this one surface is made.
    boolean before = FlutterRenderer.debugForceSurfaceProducerGlTextures;
    FlutterRenderer.debugForceSurfaceProducerGlTextures = true;
    try {
      return registry.createSurfaceProducer();
    } finally {
      FlutterRenderer.debugForceSurfaceProducerGlTextures = before;
    }
  }

  /**
   * Whether this is a MediaTek phone on Android 10. A SurfaceTexture cannot be drawn with Vulkan, so
   * this must only say yes where Flutter uses OpenGL: it does before Android 12 on every phone that
   * names its MediaTek platform, and on every older PowerVR chip.
   */
  public static boolean needsSurfaceTexture(
      int sdk, @Nullable String hardware, @Nullable String mediaTekPlatform) {
    if (sdk != Build.VERSION_CODES.Q) {
      return false;
    }
    return (mediaTekPlatform != null && !mediaTekPlatform.isEmpty())
        || (hardware != null && POWERVR_MEDIATEK.contains(hardware.toLowerCase(Locale.ROOT)));
  }

  /** The property Flutter's engine reads to keep these phones off Vulkan; null when unreadable. */
  @SuppressLint("PrivateApi")
  @Nullable
  private static String mediaTekPlatform() {
    try {
      return (String)
          Class.forName("android.os.SystemProperties")
              .getMethod("get", String.class)
              .invoke(null, "ro.vendor.mediatek.platform");
    } catch (ReflectiveOperationException | RuntimeException error) {
      return null;
    }
  }
}
