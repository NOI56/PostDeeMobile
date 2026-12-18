package com.postdee.postdee_mobile;

import android.content.Context;
import android.graphics.ImageFormat;
import android.media.Image;
import android.media.ImageReader;
import android.media.MediaCodecInfo;
import android.media.MediaCodecList;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.exoplayer.DecoderCounters;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.analytics.AnalyticsListener;
import androidx.test.platform.app.InstrumentationRegistry;
import io.flutter.plugins.videoplayer.SpareDecoderRenderersFactory;
import java.io.File;
import java.util.Arrays;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.json.JSONObject;
import org.junit.Test;

/**
 * Plays the pushed p*.mp4 clips a video chip may refuse (docs/DEVICE_BENCHMARK.md, "Clips an older
 * phone cannot open") three ways and logs how each went as POSTDEE_DECODER lines: "chip" is the
 * published video_player, "app" is PostDee's patched one, "any" also lets software play pictures
 * of any size. Frames shown and dropped say whether the picture really moves.
 */
public class SpareDecoderTest {
  private static final String TAG = "POSTDEE_DECODER";

  @Test
  public void playsClipsTheChipMayRefuse() throws Exception {
    Class.forName("com.postdee.postdee_mobile.MainActivityTest");
    Log.i(TAG, "{\"phone\":\"" + Build.MANUFACTURER + " " + Build.MODEL + "\",\"hardware\":\""
        + Build.HARDWARE + "\",\"sdk\":" + Build.VERSION.SDK_INT + "}");
    logDecoders();
    Context app = InstrumentationRegistry.getInstrumentation().getTargetContext();
    File[] clips = new File(app.getFilesDir(), "postdee-bench")
        .listFiles((dir, name) -> name.matches("p\\d\\d-.*(2400|2560|3840|hevc10|av1).*\\.mp4"));
    if (clips == null) return;
    Arrays.sort(clips);
    for (File clip : clips) {
      boolean tenBit = clip.getName().contains("hevc10");
      for (String way : tenBit ? new String[] {"app"} : new String[] {"chip", "app", "any"}) {
        play(app, clip, way);
      }
    }
  }

  private static void logDecoders() throws Exception {
    int[][] sizes = {{1080, 1920}, {1080, 2400}, {1440, 2560}, {2160, 3840}};
    for (MediaCodecInfo info : new MediaCodecList(MediaCodecList.REGULAR_CODECS).getCodecInfos()) {
      if (info.isEncoder()) continue;
      for (String type : info.getSupportedTypes()) {
        if (!type.equals("video/avc") && !type.equals("video/hevc") && !type.equals("video/av01")) {
          continue;
        }
        MediaCodecInfo.VideoCapabilities video =
            info.getCapabilitiesForType(type).getVideoCapabilities();
        StringBuilder fits = new StringBuilder();
        for (int[] size : sizes) {
          fits.append(size[0]).append('x').append(size[1])
              .append(video.isSizeSupported(size[0], size[1]) ? "=y " : "=n ");
        }
        Log.i(TAG, new JSONObject().put("decoder", info.getName()).put("type", type)
            .put("max", info.getCapabilitiesForType(type).getMaxSupportedInstances())
            .put("sizes", fits.toString()).toString());
      }
    }
  }

  private static void play(Context app, File clip, String way) throws Exception {
    Handler main = new Handler(Looper.getMainLooper());
    HandlerThread frames = new HandlerThread("frames");
    frames.start();
    // Frames go to an ImageReader that lets them go at once, like Flutter's own texture.
    ImageReader reader = ImageReader.newInstance(1080, 1920, ImageFormat.PRIVATE, 4);
    reader.setOnImageAvailableListener(from -> {
      try (Image image = from.acquireLatestImage()) {
        // Shown.
      } catch (RuntimeException ignored) {
        // A frame that cannot be read is still counted by the player.
      }
    }, new Handler(frames.getLooper()));
    CountDownLatch done = new CountDownLatch(1);
    JSONObject result = new JSONObject().put("clip", clip.getName()).put("way", way);
    ExoPlayer[] player = new ExoPlayer[1];
    long started = SystemClock.elapsedRealtime();
    main.post(() -> {
      DefaultRenderersFactory factory = way.equals("app")
          ? new SpareDecoderRenderersFactory(app)
          : new DefaultRenderersFactory(app).setEnableDecoderFallback(way.equals("any"));
      ExoPlayer exo = new ExoPlayer.Builder(app, factory).build();
      player[0] = exo;
      exo.setVideoSurface(reader.getSurface());
      exo.addAnalyticsListener(new AnalyticsListener() {
        @Override
        public void onVideoDecoderInitialized(EventTime time, String name, long at, long took) {
          put(result, "decoder", name);
        }

        @Override
        public void onRenderedFirstFrame(EventTime time, Object output, long at) {
          put(result, "picture", true);
          put(result, "firstMs", SystemClock.elapsedRealtime() - started);
        }
      });
      exo.addListener(new Player.Listener() {
        @Override
        public void onPlaybackStateChanged(int state) {
          if (state == Player.STATE_ENDED) done.countDown();
        }

        @Override
        public void onPlayerError(PlaybackException error) {
          put(result, "error", error.getErrorCodeName());
          put(result, "why", error.toString());
          done.countDown();
        }
      });
      exo.setMediaItem(MediaItem.fromUri(Uri.fromFile(clip)));
      exo.prepare();
      exo.play();
    });
    if (!done.await(8, TimeUnit.SECONDS)) put(result, "cut", true);
    result.put("ms", SystemClock.elapsedRealtime() - started);
    CountDownLatch released = new CountDownLatch(1);
    main.post(() -> {
      DecoderCounters counters = player[0].getVideoDecoderCounters();
      if (counters != null) {
        counters.ensureUpdated();
        put(result, "shown", counters.renderedOutputBufferCount);
        put(result, "dropped", counters.droppedBufferCount);
      }
      player[0].release();
      released.countDown();
    });
    released.await(8, TimeUnit.SECONDS);
    reader.close();
    frames.quitSafely();
    Log.i(TAG, result.toString());
  }

  private static synchronized void put(JSONObject target, String key, Object value) {
    try {
      target.put(key, value);
    } catch (Exception ignored) {
      // A missing detail only makes the log line shorter.
    }
  }
}
