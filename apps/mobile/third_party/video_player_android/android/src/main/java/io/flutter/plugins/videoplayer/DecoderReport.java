// PostDee patch, not part of the published plugin. See POSTDEE_PATCH.md.

package io.flutter.plugins.videoplayer;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.analytics.AnalyticsListener;
import androidx.media3.exoplayer.mediacodec.MediaCodecRenderer.DecoderInitializationException;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;

/** Remembers which decoder shows a clip and what the phone's video chip said when it would not. */
@UnstableApi
public final class DecoderReport implements AnalyticsListener {
  @Nullable private String decoder;
  @Nullable private String refused;
  @Nullable private String refusal;

  @Override
  public void onVideoDecoderInitialized(
      @NonNull EventTime eventTime,
      @NonNull String decoderName,
      long initializedTimestampMs,
      long initializationDurationMs) {
    decoder = decoderName;
  }

  @Override
  public void onVideoCodecError(@NonNull EventTime eventTime, @NonNull Exception videoCodecError) {
    if (refused != null || !(videoCodecError instanceof DecoderInitializationException)) {
      return;
    }
    DecoderInitializationException error = (DecoderInitializationException) videoCodecError;
    refused = error.codecInfo == null ? null : error.codecInfo.name;
    refusal = error.diagnosticInfo;
  }

  @NonNull
  Map<String, Object> read(@NonNull String surface) {
    Map<String, Object> report = new HashMap<>();
    report.put("surface", surface);
    report.put("software", isSoftware(decoder));
    if (decoder != null) report.put("decoder", decoder);
    if (refused != null) report.put("refused", refused);
    if (refusal != null) report.put("refusal", refusal);
    return report;
  }

  /** Whether a decoder of this name runs on the phone's processor instead of its video chip. */
  public static boolean isSoftware(@Nullable String name) {
    if (name == null) {
      return false;
    }
    String lower = name.toLowerCase(Locale.ROOT);
    return lower.startsWith("omx.google.")
        || lower.startsWith("c2.android.")
        || lower.startsWith("omx.ffmpeg.")
        || lower.contains(".sw.");
  }
}
