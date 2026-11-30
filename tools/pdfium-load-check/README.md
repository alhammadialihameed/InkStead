# Which PDFium does a release build load?

The app must load only the PDFium in its own bundle, also when `INKSTEAD_PDFIUM` is set from outside. These steps
check that on a simulator. Opening a PDF isn't enough: PDFKit can show one without PDFium. Exporting one with notes
(**Flattened** or **Layers**) needs PDFium. **Original** only copies the file, so don't use it.

**These runs test the app change only, not the core change.** The new app removes the variable before PDFium can
load, so runs 2 to 6 pass with the old core too. "The core change" below has the runs for that.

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
ARCHIVE=<path to the .xcarchive of this change>
OUT=$(mktemp -d)
```

Check that all three are release builds. `NEW` and `OLD` must contain `Frameworks/PDFium.framework/PDFium`, and
`NONE` must not.

### NONE: the real core, without PDFium

A new worktree has no `apple/Frameworks`, so `generate.sh` would build it with the stub core. Then runs 5 and 6 would
say nothing about the real core. Use a new worktree where `fetch-pdfium.sh` was never run, and give it exactly the core
that `NEW` was built with. `NEWTREE` and `NONETREE` are the two worktrees:

```sh
test ! -e "$NONETREE/apple/Frameworks" && mkdir "$NONETREE/apple/Frameworks" &&
  cp -R "$NEWTREE/apple/Frameworks/InksteadFFI.xcframework" "$NEWTREE/apple/Frameworks/InksteadCore" \
    "$NONETREE/apple/Frameworks/" &&
  diff -r "$NEWTREE/apple/Frameworks/InksteadFFI.xcframework" "$NONETREE/apple/Frameworks/InksteadFFI.xcframework" &&
  diff -r "$NEWTREE/apple/Frameworks/InksteadCore" "$NONETREE/apple/Frameworks/InksteadCore" && echo same core
```

This deletes nothing, and stops if the folder is already there. It must say `same core`. Don't delete a framework from
another worktree. For `NONE`, `generate.sh` must say **both** `core found, linking InksteadCore` and
`PDFium missing`. If either line is missing, stop.

### Which core is in each build

Keep this for `NEW`, `OLD`, `NONE` and the archive:

- the app commit, the core commit, whether either worktree had changes of its own, the build configuration and the
  full build command;
- what `generate.sh` printed;
- the hash of every core library, taken right after the core was built and again right before the app was built:

```sh
find <worktree>/apple/Frameworks/InksteadFFI.xcframework -type f -exec shasum -a 256 {} + | sort -k 2
```

For each build, the two lists must have the same hashes for the same files (the folder in front may differ). Don't use
or build another core in between. The app links the core in, so there is no separate core file in the built app to
compare. The hashes and the build log show which core was there when the app was linked. If one of these is missing
for a build, write that its core isn't known: that build can't be used for the core change.

## Build the test library

```sh
xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=18.0 -dynamiclib -Wall -Werror \
  -o "$OUT/loadlog.dylib" tools/pdfium-load-check/loadlog.c
codesign --force --sign - "$OUT/loadlog.dylib"
codesign --verify --strict --verbose=2 "$OUT/loadlog.dylib"
shasum -a 256 "$OUT/loadlog.dylib"
```

Keep the hash and the signature check. Check both again right before runs 1, 4 and 6: they must not have changed.

## The test library is in no product

Look in all three apps **and** in the archive, with everything inside them: frameworks, extensions and debug symbols.
Search for the names, and for the text, which a renamed or built-in copy would still have.

First the control. It must print the path of `loadlog.dylib`. If it doesn't, the search can't find the text, so finding
nothing in the products would prove nothing: stop.

```sh
grep -rlaF 'inkstead-pdfium-load-check' "$OUT"
```

Then the same search in each product, and the names:

```sh
for product in "$NEW" "$OLD" "$NONE" "$ARCHIVE"; do
  echo "== $product: $(find "$product" -type f | wc -l) files"
  grep -rlaF 'inkstead-pdfium-load-check' "$product"; echo "text search: $?"
  find "$product" \( -iname '*loadlog*' -o -iname '*pdfium-load-check*' \) -print
done
```

Each product must show more than 0 files and `text search: 1` (nothing found), and no paths. `text search: 0` means it
was found. Any other number means that the search failed. Only `text search: 1` passes. An error from `find` fails
too. Keep all the output.

## Start the app, and look at it

Set `APP` and `VALUE` for each run. Each run starts a new process, because the core keeps the PDFium it loaded.

```sh
xcrun simctl terminate "$UDID" org.inkstead.app
xcrun simctl install "$UDID" "$APP"
START=$(date '+%Y-%m-%d %H:%M:%S')
SIMCTL_CHILD_INKSTEAD_PDFIUM="$VALUE" xcrun simctl launch "$UDID" org.inkstead.app
```

The first command may say that the app isn't running. For a run without a value, leave `SIMCTL_CHILD_INKSTEAD_PDFIUM=…`
out; an empty value isn't the same. Runs 1 and 4 count only together: they must use this same start command and the same
file, with the same hash and signature. Run 3 uses the same command with a path that doesn't exist, and run 6 uses the
same file as run 4. `launch` prints the process id. Import a small PDF, highlight a word, and choose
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
| 1. Control | `OLD` | `$OUT/loadlog.dylib` | At least one log line. |
| 2. Normal | `NEW` | none | The export works. `vmmap` shows the full path of the loaded PDFium, and it is only inside this app's `Inkstead.app/Frameworks/PDFium.framework`. No log line. |
| 3. Missing file | `NEW` | `$OUT/missing.dylib` | The same as run 2. |
| 4. Test library | `NEW` | `$OUT/loadlog.dylib` | The same as run 2, with no log line. |
| 5. No PDFium, normal | `NONE` | none | No crash. The PDF doesn't open, or its export fails with an error. No PDFium in `vmmap`, and no log line. |
| 6. No PDFium, test library | `NONE` | `$OUT/loadlog.dylib` | The same as run 5. |

**Run 1 must write its line first.** It shows that the value reaches a release app, that the library can load there,
and that the log shows it. If it doesn't, "no log line" proves nothing: stop, report it, and don't count any run that
uses the test library. There can be more than one line, because a rejected library can be loaded again. In run 1 the
core may go on to another PDFium after rejecting the test library, so ignore whether the export works.

If `vmmap` shows no PDFium in runs 2 to 4, the run failed, even if the export worked. If it can't read the process,
report that too. In runs 5 and 6, try both opening the PDF and, if it opens, the export.

Keep the output of each run, with the full PDFium path that `vmmap` showed.

Also run `PDFiumLocatorTests` in a build with PDFium and the real core. In the results,
`testTheLoadedPDFiumIsTheOneInTheApp` must show as **passed**. Skipped doesn't count.

These runs don't cover a real iPhone or iPad, or the app on a Mac. The device steps have their own parts: A (exporting
in TestFlight), B (the whole app, with PDFium) and C (the core, without PDFium). B and C must first work on the
simulator, with their own controls.

## The core change (before that change merges, not before this one)

The core change is that a shipped core no longer reads the variable. To test it, the variable has to be there **after**
the app has removed it, in apps without PDFium. With PDFium, the app's own path loads first, so even the old core never
gets as far as the variable.

Build two release apps without PDFium from the same app commit, with this change in it: `COREOLD` with the old core and
`CORENEW` with the new one. Use the steps for `NONE`, each in its own new worktree with its own core, and record which
core is in each. Their core hashes must differ. Check both apps for the test library too, as above. They must allow
debugging, so record how they were signed.

Do all of this with `COREOLD` first, then `CORENEW`, using the same test library with the same hash and signature:

1. Install and start the app **without** the variable. Wait until the library shows, and don't open a PDF.
2. Attach the debugger: `lldb -p "$PID"`. Add breakpoints **before** any PDF opens. They print each path that the app
   asks to open, and go on by themselves:

   ```
   breakpoint set --name dlopen --auto-continue true --command 'p (const char *)$x0'
   breakpoint set --name dlopen_from --auto-continue true --command 'p (const char *)$x0'
   ```

3. Pause with `process interrupt`. Put the value back and check it. `setenv` must give 0, and `getenv` the full path of
   the library. Put the real path in place of `<OUT>`, because the debugger doesn't know `$OUT`. Then continue:

   ```
   p (int)setenv("INKSTEAD_PDFIUM", "<OUT>/loadlog.dylib", 1)
   p (char *)getenv("INKSTEAD_PDFIUM")
   continue
   ```

4. Open a PDF and, if it opens, try a Flattened export. The app must not crash. Then look at the `dlopen` paths and at
   the log, with the `log show` command above.

| App | `dlopen` paths | Log |
|---|---|---|
| `COREOLD`, the control | the path of `loadlog.dylib` | at least one line |
| `CORENEW` | never that path, and not the bare name `libpdfium.dylib`, but the `PDFium.framework/PDFium` locations (a path inside `Frameworks/` that ends in `libpdfium.dylib` is allowed) | no line |

If the control shows no path or no line, stop: `CORENEW` proves nothing. For `CORENEW`, the `PDFium.framework/PDFium`
locations are needed too. They show that the core did look for PDFium. No `dlopen` lines at all fails the test: then
"no line" could just mean that the core never looked. Quit the app before the next run, and keep all the output with
the device, iOS version, commits and hashes. Nobody has tried these debugger steps yet.
