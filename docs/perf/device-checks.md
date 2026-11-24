<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# Device checks for the Phase 2 gate

What only a real device can show: the rows of [the gate](../spec/tools/gate.md) marked 📱 (a real pen, a palm, frame
timing), and the device checks that piled up on 23–24 November (#182, #401, #392, #415, #416, the HarmonyOS video).
About 15 minutes per device. The simulator and emulator runs are separate (`tools/gate/run-ios.sh`,
`run-android.sh`); this file is only what they cannot do.

Each step says what to do and what good looks like. Note each result in the table under [Results](#results):
`good` or `not good`, the date, and a word on what you saw when it isn't good. When you're done, a session runs
`tools/gate/regen.sh`: every `good` row with a gate rule turns that 📱 cell of `docs/spec/tools/gate.md` into ✅ with
the date and the device, and every `not good` row into ❌.

Something felt wrong but you're not sure? Write `not good` and what you saw: a step that is too strict is easier to
fix than one that hid a problem. A screen recording helps (Control Centre on iPad and iPhone, the quick settings'
screen recorder on Android and HarmonyOS).

## The builds

- **iPad and iPhone:** the latest TestFlight build (`Inkstead intern`). Settings › About › For testers › Add the
  performance notebook adds the 50 pages of handwriting.
- **Android tablet and phone:** a debug build installed over USB by a session (`./gradlew installDebug`, or
  Android Studio's Run with the device chosen), started with the performance notebook and the frame counters:

  ```sh
  adb shell am start -n org.inkstead.app/.MainActivity --ez demo.perf true --ez perf.frames true
  ```

- **HarmonyOS phone or tablet:** a debug build installed by a session from DevEco Studio (with your signing), started
  with the performance notebook:

  ```sh
  hdc shell aa start -a EntryAbility -b org.inkstead.app --pb demo.perf true
  ```

Every device: open **Performance notebook** from the library before you start. Its pages are full of handwriting.

## iPad with the Apple Pencil (15 minutes)

| # | Do | Good | Gate |
|---|---|---|---|
| I1 | On a full page, write ten lines quickly with the ballpoint, lifting the Pencil between words | The ink stays right under the tip all the time; no pause or jump when the Pencil lifts | pen T1, T2 (#182) |
| I2 | Switch on the laser pointer and move it quickly in circles | The dot stays under the tip, as close as the ink did | laser T4 |
| I3 | Highlighter, then hold a finger on the page and paint with the Pencil inside a drawn box (fill within lines) | The fill follows the Pencil without lagging behind, also on a full page | highlighter T7 |
| I4 | Lasso a whole page of handwriting and drag it slowly around, then quickly | It follows the Pencil smoothly, no stutter | lasso T7 |
| I5 | Insert a table, add rows (Tab in the last cell) until it has about 20, type in a few cells, then move the table with the lasso | Typing and moving stay smooth, no stutter | table T9 |
| I6 | Rest your palm on the screen while you write a line; then, while writing, touch the page with a second finger | The palm does nothing (no menu, no chip, no scroll); the second finger does nothing either | held finger T6 |
| I7 | Watercolor, Medium wetness: paint a line pressing lightly, then one pressing hard, then one with the Pencil almost flat | Harder is wider and wetter; flat is up to twice as wide | watercolor T3 |
| I8 | Watercolor: paint quickly across the page several times | The wet line keeps up with the Pencil like the ballpoint; the full paint (rim, pools) appears when the Pencil lifts | watercolor T6 |
| I9 | Optional, a few minutes: with the ballpoint, hold a finger on the page and draw 20 lines with the Pencil (a held finger makes them straight) | All 20 come out straight; the page never scrolls or zooms | held finger T8 (20 of the 100 tries) |

## iPhone (10 minutes)

| # | Do | Good | Gate |
|---|---|---|---|
| P1 | On a full page, write five lines quickly with a finger (Draw with finger on), lifting between words | The ink stays under the finger; no pause when it lifts | pen T2 |
| P2 | Lasso a few lines and drag them around | Smooth, no stutter | lasso T7 |
| P3 | Rest the side of your hand on the screen while writing with a finger | Nothing happens from the hand | held finger T6 |

## Android tablet with a pen (15 minutes)

| # | Do | Good | Gate |
|---|---|---|---|
| AT1 | On a full page, write ten lines quickly with the ballpoint, lifting the pen between words | The ink stays under the tip; no pause or jump at pen-up. **#182:** compare with how the build before #439 felt; say whether pen-up is smoother | pen T1, T2 (#182) |
| AT2 | Laser pointer in quick circles | The dot keeps up with the pen | laser T4 |
| AT3 | Highlighter with a held finger: paint inside a drawn box | The fill follows the pen without lagging | highlighter T7 |
| AT4 | Lasso a whole page and drag it slowly, then quickly | Smooth | lasso T7 |
| AT5 | A table of about 20 rows (Tab in the last cell adds one): type in a few cells, move it | Smooth | table T9 |
| AT6 | Palm on the screen while writing; a second finger while writing | Nothing happens from either | held finger T6 |
| AT7 | Watercolor: light, hard and tilted lines, then quick painting | Harder and tilted are wider; the wet line keeps up | watercolor T3, T6 |
| AT8 | Insert › Video, pick a short clip, tap it to play; while it plays, pinch to zoom in and out and scroll | **#401:** the picture stays exactly on its frame on the page while you zoom and scroll, and never shows over the grey outside the page | |
| AT9 | Turn on TalkBack (Settings › Accessibility). Insert › Sticky note, type "Shopping", tap outside to fold it, then touch the folded note | **#392:** TalkBack says "Sticky note: Shopping, folded" and offers to open it; turn TalkBack off again | sticky notes T8 |
| AT10 | Optional, for #182's numbers: with the tablet on USB, run `adb logcat -s InksteadPerf` while you do AT1 and paste the lines into the issue | Lines like `ink latency p50 … p95 …` and janky frames under 1 % | |

## Android phone (10 minutes)

| # | Do | Good | Gate |
|---|---|---|---|
| AP1 | On a full page, write five lines quickly with a finger, lifting between words | No pause at lift | pen T2 |
| AP2 | Insert a table, zoom in on it with two fingers, then drag with one finger starting on the table | **#415:** the page scrolls under your finger and stays zoomed in; no cell opens; the zoom never jumps back to the whole page width | |
| AP3 | Same as AP2 with the keyboard open (tap a cell, then drag elsewhere on the table) | The zoom stays when the keyboard shows and hides | |
| AP4 | TalkBack on a folded sticky note, as AT9 | Same as AT9 | sticky notes T8 |

## HarmonyOS phone or tablet (15 minutes)

On the HarmonyOS device day these follow the device tests: [harmony-device-day.md](harmony-device-day.md).

| # | Do | Good | Gate |
|---|---|---|---|
| H1 | With the pen (or a finger), write on the grey below the page (phone) or beside it (tablet) | **#416:** nothing is written there; writing on the page works as always | |
| H2 | From the grey, draw a lasso loop around some ink on the page; then erase across from the grey | The lasso still selects and the eraser still erases | |
| H3 | Insert › Video, pick a clip from the gallery, tap it to play; while it plays, write a word next to it; pause, tap that word | The clip plays in place and pauses on a tap; tapping the word plays the clip from the moment it was written | |
| H4 | **#182, the wet ink, with a session and the device on USB.** Start with `hdc shell aa start -a EntryAbility -b org.inkstead.app --pb demo.perf true --pb coreWetInk false`, start a trace (`hitrace` or SmartPerf), write a full page quickly; stop. Then the same with `--pb coreWetInk true` | Which one feels smoother, and the two traces for the session (ink latency, frame times, dropped frames). Afterwards start once with `--pb coreWetInk false` again unless the session says to keep it on | |

## Results

Fill in `Result` (`good` or `not good`), `Date` (YYYY-MM-DD) and a note when it isn't good. The `Gate` column is what
`tools/gate/regen.sh` reads: a rule there (`pen.md T1`) gets this device's result in `gate.md`.

| Step | Device | Gate | Result | Date | Note |
|---|---|---|---|---|---|
| I1 | iPad | pen.md T1, pen.md T2 | | | |
| I2 | iPad | laser.md T4 | | | |
| I3 | iPad | highlighter.md T7 | | | |
| I4 | iPad | lasso.md T7 | | | |
| I5 | iPad | table.md T9 | | | |
| I6 | iPad | held-finger.md T6 | | | |
| I7 | iPad | watercolor.md T3 | | | |
| I8 | iPad | watercolor.md T6 | | | |
| I9 | iPad | | | | |
| P1 | iPhone | pen.md T2 | | | |
| P2 | iPhone | lasso.md T7 | | | |
| P3 | iPhone | held-finger.md T6 | | | |
| AT1 | Android tablet | pen.md T1, pen.md T2 | | | |
| AT2 | Android tablet | laser.md T4 | | | |
| AT3 | Android tablet | highlighter.md T7 | | | |
| AT4 | Android tablet | lasso.md T7 | | | |
| AT5 | Android tablet | table.md T9 | | | |
| AT6 | Android tablet | held-finger.md T6 | | | |
| AT7 | Android tablet | watercolor.md T3, watercolor.md T6 | | | |
| AT8 | Android tablet | | | | |
| AT9 | Android tablet | sticky-notes.md T8 | | | |
| AT10 | Android tablet | | | | |
| AP1 | Android phone | pen.md T2 | | | |
| AP2 | Android phone | | | | |
| AP3 | Android phone | | | | |
| AP4 | Android phone | sticky-notes.md T8 | | | |
| H1 | HarmonyOS | | | | |
| H2 | HarmonyOS | | | | |
| H3 | HarmonyOS | videos.md T1, videos.md T2, videos.md T3 | | | |
| H4 | HarmonyOS | | | | |

Held finger T8 asks for 98 of 100 tries; I9's 20 are a first look, the full 100 is a check before release.
