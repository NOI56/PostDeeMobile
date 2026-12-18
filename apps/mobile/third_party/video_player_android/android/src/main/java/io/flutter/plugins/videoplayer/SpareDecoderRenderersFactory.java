// PostDee patch, not part of the published plugin. See POSTDEE_PATCH.md.

package io.flutter.plugins.videoplayer;

import android.content.Context;
import android.os.Handler;
import androidx.annotation.NonNull;
import androidx.annotation.VisibleForTesting;
import androidx.media3.common.Format;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.Renderer;
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo;
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector;
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil;
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer;
import androidx.media3.exoplayer.video.VideoRendererEventListener;
import java.util.ArrayList;
import java.util.List;

/**
 * The player's default renderers, plus the phone's spare decoders.
 *
 * <p>The published plugin uses only the first decoder a phone lists. On older phones that is the
 * video chip, which refuses a clip larger than it was built for (a 1080x2400 screen recording on a
 * Helio P35), and the clip does not open although Android's own software decoder plays it.
 */
@UnstableApi
public final class SpareDecoderRenderersFactory extends DefaultRenderersFactory {
  /**
   * The largest picture the software decoder may stand in for the chip on: a 1080x2400 screen
   * recording, whose stored height may be rounded up. A bigger one would open but play as a
   * slideshow, so it fails as before and the app shows it another way.
   */
  @VisibleForTesting static final int MAX_SPARE_PIXELS = 1088 * 2416;

  public SpareDecoderRenderersFactory(@NonNull Context context) {
    super(context);
    setEnableDecoderFallback(true);
  }

  @Override
  protected void buildVideoRenderers(
      @NonNull Context context,
      int extensionRendererMode,
      @NonNull MediaCodecSelector mediaCodecSelector,
      boolean enableDecoderFallback,
      @NonNull Handler eventHandler,
      @NonNull VideoRendererEventListener eventListener,
      long allowedVideoJoiningTimeMs,
      @NonNull ArrayList<Renderer> out) {
    out.add(
        new SpareDecoderVideoRenderer(
            new MediaCodecVideoRenderer.Builder(context)
                .setCodecAdapterFactory(getCodecAdapterFactory())
                .setMediaCodecSelector(mediaCodecSelector)
                .setAllowedJoiningTimeMs(allowedVideoJoiningTimeMs)
                .setEnableDecoderFallback(enableDecoderFallback)
                .setEventHandler(eventHandler)
                .setEventListener(eventListener)
                .setMaxDroppedFramesToNotify(MAX_DROPPED_VIDEO_FRAME_COUNT_TO_NOTIFY)));
  }

  /**
   * The decoders to try for a {@code width} x {@code height} picture, in order. A phone with no
   * video chip for the clip keeps its software decoders, as the published plugin does.
   */
  @NonNull
  @VisibleForTesting
  static List<MediaCodecInfo> decodersToTry(
      @NonNull List<MediaCodecInfo> decoders, int width, int height) {
    if (width == Format.NO_VALUE
        || height == Format.NO_VALUE
        || (long) width * height <= MAX_SPARE_PIXELS) {
      return decoders;
    }
    List<MediaCodecInfo> chips = new ArrayList<>();
    for (MediaCodecInfo decoder : decoders) {
      if (!decoder.softwareOnly) {
        chips.add(decoder);
      }
    }
    return chips.isEmpty() ? decoders : chips;
  }

  private static final class SpareDecoderVideoRenderer extends MediaCodecVideoRenderer {
    SpareDecoderVideoRenderer(@NonNull Builder builder) {
      super(builder);
    }

    @NonNull
    @Override
    protected List<MediaCodecInfo> getDecoderInfos(
        @NonNull MediaCodecSelector mediaCodecSelector,
        @NonNull Format format,
        boolean requiresSecureDecoder)
        throws MediaCodecUtil.DecoderQueryException {
      return decodersToTry(
          super.getDecoderInfos(mediaCodecSelector, format, requiresSecureDecoder),
          format.width,
          format.height);
    }
  }
}
