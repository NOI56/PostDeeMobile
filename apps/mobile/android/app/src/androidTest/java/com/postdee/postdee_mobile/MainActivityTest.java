package com.postdee.postdee_mobile;

import android.app.UiAutomation;
import android.content.Context;
import android.os.ParcelFileDescriptor;
import android.util.Log;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.rule.ActivityTestRule;
import dev.flutter.plugins.integration_test.FlutterTestRunner;
import io.flutter.embedding.engine.renderer.FlutterRenderer;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;
import org.junit.Rule;
import org.junit.runner.RunWith;

/**
 * Runs the Dart tests in integration_test/ (for example the device benchmark,
 * docs/DEVICE_BENCHMARK.md) on a phone or in Firebase Test Lab.
 *
 * <p>Before they start, the benchmark clips pushed to {@link #PUSHED_CLIPS} are
 * copied into the app's own files folder. The app cannot read that folder
 * itself, but the test's shell can, so each file is streamed through it.
 *
 * <p>With the argument {@code surfaceTexture=true} every player draws on the older surface that
 * PostDee gives MediaTek phones on Android 10 (VideoSurfaces), to check it on a phone that is not
 * one. Only for phones Flutter draws with OpenGL.
 */
@RunWith(FlutterTestRunner.class)
public class MainActivityTest {
  private static final String TAG = "POSTDEE_BENCH";
  private static final String PUSHED_CLIPS = "/data/local/tmp/postdee-bench";
  private static final String CLIP_FOLDER = "postdee-bench";

  static {
    if ("true".equals(InstrumentationRegistry.getArguments().getString("surfaceTexture"))) {
      FlutterRenderer.debugForceSurfaceProducerGlTextures = true;
    }
    copyPushedClips();
  }

  @Rule
  public ActivityTestRule<MainActivity> rule =
      new ActivityTestRule<>(MainActivity.class, true, false);

  private static void copyPushedClips() {
    try {
      UiAutomation shell = InstrumentationRegistry.getInstrumentation().getUiAutomation();
      Context app = InstrumentationRegistry.getInstrumentation().getTargetContext();
      File target = new File(app.getFilesDir(), CLIP_FOLDER);
      if (!target.isDirectory() && !target.mkdirs()) {
        Log.w(TAG, "Could not create " + target);
        return;
      }
      List<String> names = new ArrayList<>();
      try (InputStream listing = run(shell, "ls " + PUSHED_CLIPS);
          BufferedReader reader = new BufferedReader(new InputStreamReader(listing))) {
        String line;
        while ((line = reader.readLine()) != null) {
          String name = line.trim();
          if (name.endsWith(".mp4") && !name.contains("/")) names.add(name);
        }
      }
      for (String name : names) {
        File out = new File(target, name);
        try (InputStream in = run(shell, "cat " + PUSHED_CLIPS + "/" + name);
            OutputStream file = new FileOutputStream(out)) {
          byte[] buffer = new byte[1 << 16];
          int read;
          while ((read = in.read(buffer)) != -1) file.write(buffer, 0, read);
        }
        Log.i(TAG, "Copied " + name + " (" + out.length() + " bytes)");
      }
      if (names.isEmpty()) Log.i(TAG, "No clips in " + PUSHED_CLIPS);
    } catch (IOException | RuntimeException error) {
      Log.w(TAG, "Copying the benchmark clips failed", error);
    }
  }

  private static InputStream run(UiAutomation shell, String command) {
    ParcelFileDescriptor output = shell.executeShellCommand(command);
    return new ParcelFileDescriptor.AutoCloseInputStream(output);
  }
}
