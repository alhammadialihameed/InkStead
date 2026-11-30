# Which PDFium does a release build load?

The app must load only the PDFium in its own bundle, also when `INKSTEAD_PDFIUM` is set from outside. These steps
check that on a simulator. Opening a PDF isn't enough: PDFKit can show one without PDFium. Exporting one with notes
(**Flattened** or **Layers**) needs PDFium. **Original** only copies the file, so don't use it.

`loadlog.c` is a test library that writes one log line when it loads. It isn't PDFium, so the core rejects it, but
only after it has loaded. Keep it out of every target, and build it outside the repository.

Nothing here needs a debug build or anything extra in the app. Run the commands from the repository's top folder, in
one shell (the settings below are used throughout). The simulator must be the only booted one, and Apple silicon is
assumed. Use a simulator made for tests, with no real notes.

```sh
UDID=<the simulator>
NEW=<path to the release Inkstead.app with this change>
OLD=<path to the release Inkstead.app of main without this change, with PDFium>
NONE=<path to the release Inkstead.app with this change, without PDFium>
OUT=$(mktemp -d)
```

Check that all three are release builds. `NEW` and `OLD` must contain `Frameworks/PDFium.framework/PDFium`, and
`NONE` must not. For `NONE`, use a new worktree where `fetch-pdfium.sh` was never run: `generate.sh` then says
"PDFium missing". Don't delete a framework from another worktree.

## Build the test library

```sh
xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=18.0 -dynamiclib -Wall -Werror \
  -o "$OUT/loadlog.dylib" tools/pdfium-load-check/loadlog.c
codesign --force --sign - "$OUT/loadlog.dylib"
```

## Start the app, and look at it

Set `APP` and `VALUE` for each run. Each run starts a new process, because the core keeps the PDFium it loaded.

```sh
xcrun simctl terminate "$UDID" org.inkstead.app
xcrun simctl install "$UDID" "$APP"
START=$(date '+%Y-%m-%d %H:%M:%S')
SIMCTL_CHILD_INKSTEAD_PDFIUM="$VALUE" xcrun simctl launch "$UDID" org.inkstead.app
```

The first command may say that the app isn't running. For a run without a value, leave `SIMCTL_CHILD_INKSTEAD_PDFIUM=…`
out; an empty value isn't the same. `launch` prints the process id. Import a small PDF, highlight a word, and choose
Export as PDF, **Flattened**, with Save next to the original. Open the result and check that the highlight is there.
Then, before quitting the app, with `PID` set to the process id:

```sh
vmmap "$PID" | grep -i pdfium
xcrun simctl spawn "$UDID" log show --start "$START" --style compact \
  --predicate 'processID == '"$PID"' AND eventMessage CONTAINS "inkstead-pdfium-load-check: loaded"'
```

`vmmap` shows the files the process has loaded, so it shows which PDFium a release build uses. `log show` also prints
a header, which doesn't count as a log line.

## The runs

| Run | `APP` | `VALUE` | Expected |
|---|---|---|---|
| 1. Control | `OLD` | `$OUT/loadlog.dylib` | Exactly one log line. |
| 2. Normal | `NEW` | none | The export works. `vmmap` shows PDFium only inside this app's `Inkstead.app/Frameworks/PDFium.framework`. No log line. |
| 3. Missing file | `NEW` | `$OUT/missing.dylib` | The same as run 2. |
| 4. Test library | `NEW` | `$OUT/loadlog.dylib` | The same as run 2, with no log line. |
| 5. No PDFium, normal | `NONE` | none | No crash. The PDF doesn't open, or its export fails with an error. No PDFium in `vmmap`, and no log line. |
| 6. No PDFium, test library | `NONE` | `$OUT/loadlog.dylib` | The same as run 5. |

**Run 1 must write its line first.** It shows that the value reaches a release app, that the library can load there,
and that the log shows it. If it doesn't, "no log line" proves nothing in the other runs: stop and report it. In run 1
the core may go on to another PDFium after rejecting the test library, so ignore whether the export works.

If `vmmap` shows no PDFium in runs 2 to 4, the run failed, even if the export worked. If it can't read the process,
report that too. In runs 5 and 6, try both opening the PDF and, if it opens, the export.

Keep the output of each run. These runs don't cover a real iPhone or iPad, or the app on a Mac.
