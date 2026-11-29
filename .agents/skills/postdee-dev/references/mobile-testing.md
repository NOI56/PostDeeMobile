# Running the Mobile test suite

Facts from many sessions on the owner's Windows machine. `<root>` is the root checkout (see `postdee-dev` SKILL.md, "Flutter SDK").

## Size and time

- The full `flutter test` in `apps/mobile` is about nine thousand tests and takes 8 to 34 minutes on the owner's machine, depending on what else is running.
- Do not run it at the same time as an APK build or an emulator session; they starve each other.
- A tool call that runs longer than about 10 minutes can be killed by the assistant's harness: the log simply stops mid-run. That is a cut-off run, not a failure and not a pass.

## Run it detached

Write a small `.cmd` file that changes to `apps\mobile` and runs:

```bat
<root>\.tools\flutter\bin\flutter.bat test --no-pub --reporter expanded > <log> 2>&1
```

Start it with:

```powershell
powershell -NoProfile -Command "Start-Process -WindowStyle Hidden -FilePath cmd.exe -ArgumentList '/c','<script>'"
```

- The run is over when the log contains `All tests passed!` or `Some tests failed`. Match only those two lines; test names and logs contain "Error:".
- `flutter.bat` ends the `cmd` process, so a command placed after it in the script never runs.

## Disk

Each full run leaves `flutter_tools.*` folders in the system temp folder, roughly 500 MB per run; the system drive has filled up from them. Check free space before a full run and remove only stale `flutter_tools.*` folders from earlier runs.

## Known flakes under load

- `test/calendar_legacy_cover_frame_test.dart`: the timed-out native task case.
- `test/uploader_clip_split_test.dart`: one or two random `enterText` failures per run.

When a full run fails, rerun the failing file alone before blaming the change, and report both results.

## Targeted checks

- After changing a label or row in the uploader cards, run the large-text footer tests in `test/uploader_screen_test.dart` (360/393 dp at 1.45x and 2.0x text); they catch horizontal overflow.
- Run the affected tests locally before pushing: a `ci.yml` run takes about 32 minutes and Actions minutes are limited (see `postdee-pr-delivery`).
- Widget tests do not see paint order: a widget hidden under another still "exists" for a finder, so a layering change needs a look on a device or in a browser.
