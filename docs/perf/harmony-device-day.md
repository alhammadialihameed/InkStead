<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# HarmonyOS device day

The Phase 2 gate on a real HarmonyOS tablet and phone. HarmonyOS has no emulator that runs here (the phone and
tablet images are China-only), so the gate's HarmonyOS column has only local tests until this day. The device
tests in `harmony/entry/src/ohosTest/` cover the most important gate rules, the same ones the Android tablet and
phone lists cover, and `tools/gate/run-harmony.sh` runs them and records the results as evidence. The hand checks
in [device-checks.md](device-checks.md) (H1–H4) follow on the same device.

**Time:** about 1 h 15 min for both devices the first time: 25 min of setup, then about 25 min per device. A
second day takes about 20 min per device: the signing and the core are already there.

## In order

| # | Step | Who | Time |
|---|---|---|---|
| 1 | Signing, once | Ali | 10 min |
| 2 | Device ready | Ali | 5 min per device |
| 3 | The native core | a session | 10–20 min, once |
| 4 | `tools/gate/run-harmony.sh tablet` | a session | 12–15 min |
| 5 | Hand checks on the tablet | Ali | 10 min |
| 6 | `tools/gate/run-harmony.sh phone` | a session | 10–13 min |
| 7 | Hand checks on the phone | Ali | 10 min |
| 8 | Commit the evidence | a session | 5 min |

### 1. Signing (Ali, once)

A device installs only signed HAPs, and the repo has no signing (`signingConfigs` is empty in
`harmony/build-profile.json5`). In DevEco Studio, open `harmony/`, then **File › Project Structure › Signing
Configs**, tick **Automatically generate signature** and sign in with your Huawei ID. DevEco Studio writes the
signing into `harmony/build-profile.json5`, with paths to files on this Mac.

- Never commit that change: the signing is yours and stays on this Mac. A session leaves `build-profile.json5`
  out of every commit on the day.
- The automatic signature is for debug builds on devices signed in with the same Huawei ID. That is all this day
  needs.

### 2. Device ready (Ali, per device)

- **Settings › About › Software version**, tap seven times; then **Settings › System › Developer options**: turn
  on **USB debugging**. Connect by USB and allow this Mac.
- `hdc list targets` shows exactly one device. Unplug the other device: the script refuses with two.
- Set a lock screen PIN: the App lock asks for the device's own unlock (step 5).
- Close every iOS simulator and Android emulator on the Mac: the script refuses while one runs (load).
- The Mac on power, lid open: on battery with the lid closed, Maintenance Sleep stalls the runs (`pmset -g`).

### 3. The native core (a session, once)

```bash
harmony/scripts/build-core.sh release
```

It builds `libinkstead_ohos.so` into `harmony/entry/libs/arm64-v8a/` (10–20 min the first time; llama.cpp and
whisper.cpp from source). Without it the app runs on the stub core: `run-harmony.sh` warns, records `core: false`
with the results, and LiveMath fails (the stub has no math model).

### 4 and 6. The device tests (a session)

```bash
tools/gate/run-harmony.sh tablet
```

```bash
tools/gate/run-harmony.sh phone
```

Each run builds the app and the test HAP (debug: the page-change counter is only in debug builds), installs
both, runs one class at a time and records the results in `docs/spec/tools/evidence/` (files named
`<date>-HarmonyTablet-<commit>.json`). The build takes 2–4 min, the install under a minute, the classes:

| Class | Gate rule | Checks | About |
|---|---|---|---|
| PenWriting | pen writes | A stroke lands (Undo comes on), Undo takes it back | 30 s |
| ScrollGlide | finger scroll + glide | A finger drag writes nothing; a flick goes further than a drag of the same way | 45 s |
| Pinch | pinch | Two fingers apart and together: no stroke, the page stays | 30 s |
| PageMenu | page menu by long press | Holding a page in the strip opens its menu | 30 s |
| Tape | tape (tablet only) | The tape pill takes the tape out and back, and says which | 30 s |
| LiveMath | live math answers | "2 + 3 =" written with strokes gets its answer card | 1–2 min |
| ScreenReaderLabels | screen-reader labels | The library's and the editor's controls have a label | 30 s |
| AppLock | App lock | It is in Settings, with a label | 30 s |
| PageChangeBuilds | builds per page change | Turning pages hands the page list to the strip and the overview again 0 times | 1 min |
| DesignGallery | Phase 3: the component gallery | Every element in the six themes; a settings row flips its switch, a button takes a tap, a task's box checks; the width follows phone, foldable and tablet | 1 min |

About 6–8 min of tests per device, plus about 10 s per class to start `aa test`.

- A class that stops halfway (the cable, a crash) goes on where it stopped: run the same command again.
- `--retry-failed` runs only the classes that failed. A test that fails and then passes on its own is listed as
  flaky (`harmony/build/gate-runs/<Device>/flaky-found.txt`).
- `--plan` lists what would run and checks nothing.

### 5 and 7. Hand checks (Ali)

- **The App lock, turned on:** Settings › App lock on, confirm with the device PIN; leave the app, come back:
  it asks for the PIN; turn it off again. UiTest can't answer the device's own unlock, so this half is by hand.
- **The design system with the screen reader on:** open the gallery (Settings › Crash reports › Design
  gallery) and go through each element whose ladder step is own-control or none, with the screen reader:
  Width picker, Stepper, Swatch, Tool button, Calendar, Composer, Choice card and the rest in the "Check on a
  device" column of [harmony/inkdesign/README.md](../../harmony/inkdesign/README.md). Each should read its
  name, its state (selected, on or off, unavailable) and its role where the system has one, and the arrow keys
  should reach it.
- **H1–H4 in [device-checks.md](device-checks.md):** writing beside the page, the lasso and the eraser from the
  grey, the video, and the wet ink (H4 needs a session with a trace).

Note the results in the table there, as for the other devices.

### 8. Commit the evidence (a session)

The new files in `docs/spec/tools/evidence/` in one small PR, without `harmony/build-profile.json5`.

## When a test is red

| Red | First look |
|---|---|
| Every class, at the start | The install (`harmony/build/gate-runs/<Device>/install.log`) or the language: the tests find controls by id, not by text, but `startApp` waits for the library |
| PenWriting, LiveMath | The mouse stands in for the pen (UiTest has no pen); a mouse draws per `canvas/PageTouch.ets`. If the page reads it as a finger, the touch rules changed |
| ScrollGlide | The glide (`canvas/` scroll physics) or the page counter (`pageCounter`) |
| PageChangeBuilds | The strip or the overview took the page list again on a page change: in ArkUI a child's `@Prop` is set again whenever the parent passes it anything that changed (`currentIndex`). Fix: let them read the index themselves (`@StorageProp` or `@ObjectLink`), not take the list again |
| LiveMath | The core (`core: false` in the evidence: step 3), or the handwriting reading on this device |

## Not checked without a device

Written and built without a HarmonyOS device, so the first run checks these too:

- The status lines of `aa test` (`OHOS_REPORT_STATUS`, codes as Android's runner); `tools/gate/hypium2junit.py`
  reads them. If the first run records nothing, its `.raw` files show what came instead.
- `bm install -p` of the two HAPs together from `/data/local/tmp/inkstead-gate/` (the script leaves the copies
  there; the next run writes over them).
- The gestures' sizes (pinch distance, flick speed) on a real screen.
