# Phase 2 gate: every tool, every platform

The ROADMAP gate for Phase 2: *green on iPad, iPhone and Android, the tool feedback closed with evidence*. This file
lists, per tool behaviour of [the tool specs](README.md), which test proves it on each platform, what that test runs
against, and the latest green run there is evidence of. HarmonyOS is listed but is not part of this gate (see
[README.md](README.md): its screens need a device); its column shows the local ArkTS tests.

Audited on 24 Nov 2026 against main `589f00b9`. The tables come from `tools/gate/` (see the end of this
file): it reads the test tables of the specs, finds each named test in the code, and looks up its runs.

## How to read a cell

- **✅ date**: the latest run of every test in the cell was green on that date. `✅ 2/3` means some of the
  tests in the cell have a green run and the rest none.
- **✅† date**: green in this audit's first read on 24 Nov; the run's record was cleaned up from this Mac since
  (old simulator results, 01:22 that night), so it is kept from that read.
- **📝 #PR date**: no run kept on this Mac; the merged PR's description says the test ran: it names the test
  on a line or under a heading that says it passed, outside a "still to run" list. Weaker evidence than ✅.
- **🟡 n not run**: the tests exist and compile, but there is no evidence of a run on that platform.
- **◽ core**: the behaviour is the core's; the apps call the core and draw what it returns, so the core test
  covers it. **🖥 sim** adds a simulator check of how the app shows it.
- **📱 device**: needs a real Pencil, pen, palm or frame timing on hardware: the steps of
  [device-checks.md](../../perf/device-checks.md). Its results show here as **✅ date · device check** (or ❌), and
  as **📱✅ date** after a cell whose tests already ran.
- **⏳ later**: waits for another phase (new controls after the design system #308–#341, Phase 3 screenshot
  comparison, Phase 4 collaboration).
- **❌ gap**: no test where there should be one.

What a test runs against: **core**: the Rust core, `cargo test`; **app**: the running app (XCUITest, or an
Android instrumented test), with the core linked; **stub**: an app unit test on the in-memory stub core;
**core** in an Apple column: an app unit test that calls the linked core; **logic**: app code alone; **JVM**:
an Android unit test on the stub. iPad and iPhone run the same Apple suites; a run on one is no run on the other.
A UI test that skips itself on one device (most editor UI tests are iPad-only, `XCTSkipUnless(... == .pad)`) does not
count there: **— iPad only** means the row has only such tests, so on the iPhone it rests on the unit tests of other
rows and on the phone's own UI tests.

## Summary

| Tool | Behaviours | Core ✅ | iPad ✅ or 📝 | iPhone ✅ | Android JVM ✅ | Android tablet ✅ or 📝 | Gaps |
|---|---|---|---|---|---|---|---|
| [Pen](pen.md) | 9 | 5 | 5 | 2 | 3 | 1 |  |
| [Pencil](pencil.md) | 4 | 3 | 1 | 0 | 3 | 0 |  |
| [Highlighter](highlighter.md) | 7 | 6 | 4 | 0 | 2 | 0 |  |
| [Eraser](eraser.md) | 10 | 4 | 0 | 0 | 5 | 1 |  |
| [Lasso (incl. circle to lasso)](lasso.md) | 15 | 8 | 5 | 0 | 13 | 0 |  |
| [Shapes (incl. new shapes)](shapes.md) | 15 | 14 | 3 | 0 | 9 | 0 |  |
| [Ruler](ruler.md) | 7 | 3 | 2 | 0 | 6 | 0 |  |
| [Laser](laser.md) | 7 | 0 | 2 | 0 | 5 | 0 |  |
| [Tape](tape.md) | 8 | 3 | 0 | 0 | 6 | 0 |  |
| [Text box](text.md) | 8 | 3 | 6 | 0 | 3 | 2 |  |
| [Table](table.md) | 9 | 6 | 3 | 0 | 4 | 0 |  |
| [Formula](formula.md) | 7 | 5 | 4 | 0 | 5 | 0 |  |
| [Live math](live-math.md) | 9 | 8 | 3 | 0 | 2 | 0 |  |
| [Held finger](held-finger.md) | 8 | 6 | 3 | 0 | 6 | 1 |  |
| [Note menu](note-menu.md) | 7 | 1 | 3 | 1 | 1 | 0 |  |
| [Sticky notes](sticky-notes.md) | 8 | 8 | 4 | 0 | 4 | 0 |  |
| [Videos](videos.md) | 5 | 4 | 3 | 0 | 3 | 0 |  |
| [Watercolor](watercolor.md) | 9 | 8 | 0 | 0 | 6 | 0 |  |
| [Rotate pages](rotate-pages.md) | 6 | 6 | 4 | 0 | 4 | 0 |  |
| [Fonts](fonts.md) | 4 | 3 | 0 | 0 | 1 | 0 |  |

## Pen ([pen.md](pen.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 latency | ✅ 1 24 Nov | ✅ 5/10 24 Nov · app/logic | ✅ 5/10 15 Nov† · app/logic | — | 📱 device | 📱 device | — |
| T2 no hitch at pen-up | — | ✅ 16 Nov† · app | ✅ 15 Nov† · app | — | 📱 device | 📱 device | — |
| T3 pens | ✅ 3 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 2 24 Nov · local |
| T4 pen only, palms | ✅ 3 24 Nov | ✅ 24 Nov · app | — iPad only | ✅ 2 24 Nov · logic/stub | 🟡 2 not run · app | ✅ 1/2 23 Nov† · app | ✅ 3 24 Nov · local |
| T5 pen gestures | — | 🟡 2 not run · stub | 🟡 2 not run · stub | — | 🟡 2 not run · app | 🟡 2 not run · app | — |
| T6 hover | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · logic | — (JVM only) | — (JVM only) | — |
| T7 hold to shape | ✅ 2 24 Nov | ✅ 1/2 24 Nov · app/logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T8 tray images | — | 📝 #379 21 Nov · stub | 🟡 2 not run · app/stub | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T9 undo, redo | ✅ 1 24 Nov | 🟡 1 not run · app | 🟡 1 not run · app | — | 📝 #269 16 Nov · app | ✅ 23 Nov† · app | ✅ 2 24 Nov · local |

## Pencil ([pencil.md](pencil.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 width and opacity | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T2 tilt | ✅ 1 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 2 24 Nov · logic | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T3 same grain | ✅ 10 24 Nov | 📝 #385 23 Nov · stub | 🟡 9 not run · stub | ✅ 5 24 Nov · logic/stub | 🟡 3 not run · app | 🟡 3 not run · app | ✅ 2 24 Nov · local |
| T4 hover width | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · logic | — (JVM only) | — (JVM only) | — |

## Highlighter ([highlighter.md](highlighter.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 under the ink | ✅ 2 24 Nov | ✅ 1/2 16 Nov† · logic/stub | 🟡 2 not run · logic/stub | ✅ 1 24 Nov · logic | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 one color | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T3 dark page | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · logic | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T4 two ways in | ✅ 1 24 Nov | ✅ 18 Nov† · app/logic | 🟡 1 not run · logic | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T5 stays inside | ✅ 6 24 Nov | ✅ 16 Nov† · logic | 🟡 2 not run · logic | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T6 fill object | ✅ 3 24 Nov | ✅ 16 Nov† · logic | 🟡 1 not run · logic | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T7 speed | ✅ 1 24 Nov (1 release-only) | 📱 device | 📱 device | — | 📱 device | 📱 device | — |

## Eraser ([eraser.md](eraser.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 precise cut | ✅ 3 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | ✅ 1 24 Nov · local |
| T2 whole stroke toggle | — | 🟡 2 not run · app/stub | 🟡 1 not run · stub | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T3 one undo | — | 🟡 2 not run · app/stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T4 what it erases | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | ✅ 2 24 Nov · local |
| T5 paper-scale size | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · logic | — (JVM only) | — (JVM only) | — |
| T6 filters | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T7 confirm, one undo | — | 🟡 2 not run · app/stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | 📝 #380 21 Nov · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T8 scribble | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T9 eraser end, button | — | 🟡 1 not run · stub | 🟡 1 not run · stub | — | 🟡 3 not run · app | 🟡 3 not run · app | — |
| T10 big page | ✅ 2 24 Nov (1 release-only) | ◽ core | ◽ core | — | ◽ core | ◽ core | — |

## Lasso (incl. circle to lasso) ([lasso.md](lasso.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 loop selects | ✅ 1 24 Nov | ✅ 23 Nov† · app | 🟡 1 not run · app | — | 🟡 1 not run · app | ✅ 23 Nov† · app | ✅ 2 24 Nov · local |
| T2 tap one item | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 move, scale, rotate | ✅ 1 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 2 24 Nov · logic | — (JVM only) | — (JVM only) | ✅ 5 24 Nov · local |
| T4 across pages | ✅ 1 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 2 24 Nov · logic/stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 actions | — | ✅ 2/5 23 Nov† · app/stub | 🟡 3 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T6 paste | ✅ 1 24 Nov | ✅ 24 Nov · app | 🟡 1 not run · app | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T7 smooth move | — | 📱 device | 📱 device | — | 📱 device | 📱 device | — |
| T8 locked left out | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T9 rectangle | — | ✅ 1/2 23 Nov† · app/stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | 🟡 2 not run · app | ✅ 23 Nov† · app | — |
| T10 held finger | — | ✅ 16 Nov† · logic | 🟡 1 not run · logic | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T11 loop and hold | ✅ 3 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 5 24 Nov · local |
| T12 only real loops | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T13 never while filling | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T14 nothing to undo | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T15 tip and setting | — | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |

## Shapes (incl. new shapes) ([shapes.md](shapes.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 hold to shape | ✅ 2 24 Nov | ✅ 2/3 16 Nov† · logic/stub | 🟡 3 not run · logic/stub | ✅ 3 24 Nov · logic/stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 2 24 Nov · local |
| T2 the five | ✅ 2 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T3 never by accident | ✅ 3 24 Nov | ✅ 24 Nov · app | 🟡 1 not run · app | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T4 snapping | ✅ 2 24 Nov | ✅ 16 Nov† · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 shape tool | ✅ 1 24 Nov | 🟡 2 not run · app/stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 2 24 Nov · local |
| T6 styling | ✅ 2 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T7 same everywhere | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T8 convert | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T9 three groups | ✅ 2 24 Nov | 🟡 3 not run · stub | 🟡 3 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 3 24 Nov · local |
| T10 point by point | ✅ 3 24 Nov | 🟡 4 not run · stub | 🟡 4 not run · stub | ✅ 4 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 5 24 Nov · local |
| T11 handles | ✅ 7 24 Nov | 🟡 4 not run · stub | 🟡 4 not run · stub | ✅ 3 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T12 corners | ✅ 2 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T13 wave on axes | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T14 recognition | ✅ 5 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T15 golden | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |

## Ruler ([ruler.md](ruler.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 straight along the edge | ✅ 1 24 Nov | ✅ 2/3 16 Nov† · app/stub | 🟡 2 not run · stub | ✅ 1 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T2 away unaffected | — | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 every edge, after rotating | ✅ 1 24 Nov | ✅ 16 Nov† · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T4 fingers move, palm doesn't | — | 🟡 2 not run · app/stub | 🟡 1 not run · stub | — | 🟡 2 not run · app | 🟡 2 not run · app | — |
| T5 angle snap, typed angle | — | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 3 24 Nov · logic/stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T6 paper scale | ✅ 2 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T7 reachable | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 3 24 Nov · logic/stub | — (JVM only) | — (JVM only) | — |

## Laser ([laser.md](laser.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 marks nothing | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T2 thin trail that fades | — | ✅ 16 Nov† · logic | 🟡 2 not run · logic | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 dot | — | ✅ 16 Nov† · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T4 latency | — | 📱 device | 📱 device | — | 📱 device | 📱 device | — |
| T5 hover | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T6 others see it | — | ⏳ later | ⏳ later | — | ⏳ later | ⏳ later | — |
| T7 dark page | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |

## Tape ([tape.md](tape.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 covers | ✅ 1 24 Nov | 🟡 2 not run · app/logic | 🟡 1 not run · logic | — | 🟡 2 not run · app | 🟡 2 not run · app | ✅ 1 24 Nov · local |
| T2 tap toggles | — | 🟡 2 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 show all | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T4 not saved | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 straight / freehand | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T6 remove | ✅ 1 24 Nov | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T7 export | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| Accessibility | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |

## Text box ([text.md](text.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 make a box | — | ✅ 1/2 24 Nov · app | 🟡 2 not run · app | ✅ 2 24 Nov · stub | 🟡 2 not run · app | ✅ 1/2 23 Nov† · app | ✅ 1 24 Nov · local |
| T2 tap to edit | ✅ 2 24 Nov | ✅ 24 Nov · app/core | 🟡 2 not run · core | ✅ 2 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 2 24 Nov · local |
| T3 format bar, Done | — | — iPhone only | 🟡 1 not run · app | — | 📝 #387 23 Nov · app | ✅ 23 Nov† · app | — |
| T4 handwriting | — | ✅ 24 Nov · core | 🟡 1 not run · core | — | 📝 #387 23 Nov · app | 🟡 1 not run · app | — |
| T5 shortcuts | — | ✅ 24 Nov · core | 🟡 1 not run · core | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T6 right to left | ✅ 1 24 Nov | ✅ 16 Nov† · core | 🟡 1 not run · core | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T7 same render | ✅ 1 24 Nov | ✅ 16 Nov† · core | 🟡 2 not run · core | — | ⏳ later | ⏳ later | — |
| T8 large text | — | 🟡 1 not run · app | 🟡 1 not run · app | — | 🟡 1 not run · app | 🟡 1 not run · app | — |

## Table ([table.md](table.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 insert | — | ⏳ later | ⏳ later | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T2 finger edits | ✅ 1 24 Nov | ✅ 24 Nov · app/logic | 🟡 1 not run · logic | ✅ 2 24 Nov · stub | 🟡 1 not run · app | ✅ 23 Nov† · app | ✅ 2 24 Nov · local |
| T3 scroll from a table | ✅ 1 24 Nov | 🟡 1 not run · app | 🟡 1 not run · app | — | 🟡 1 not run · app | ✅ 23 Nov† · app | ✅ 1 24 Nov · local |
| T4 keyboard | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | 🟡 1 not run · app | ✅ 23 Nov† · app | — |
| T5 structure | ✅ 1 24 Nov | ⏳ later | ⏳ later | — | ⏳ later | ⏳ later | — |
| T6 ink in a cell | ✅ 3 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T7 right to left | — | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T8 copy | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T9 smooth | — | 📱 device | 📱 device | — | 📱 device | 📱 device | — |

## Formula ([formula.md](formula.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 lasso › Math | — | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T2 reading | ✅ 2 24 Nov | ✅ 16 Nov† · stub | 🟡 2 not run · stub | ✅ 3 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T3 clean preview | — | 📝 #370 18 Nov · logic | 🟡 2 not run · logic | ✅ 1 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 2 24 Nov · local |
| T4 edit and act | ✅ 2 24 Nov | ✅ 2/3 16 Nov† · app/stub | 🟡 2 not run · stub | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T5 unreadable | ✅ 2 24 Nov | ✅ 16 Nov† · stub | 🟡 1 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T6 back to ink | ✅ 1 24 Nov | 🟡 3 not run · app/logic | 🟡 2 not run · logic | ✅ 2 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T7 Arabic | ✅ 2 24 Nov | ◽ core, 🖥 sim | ◽ core, 🖥 sim | — | ◽ core, 🖥 sim | ◽ core, 🖥 sim | — |

## Live math ([live-math.md](live-math.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 switch | ✅ 1 24 Nov | ✅ 2/3 18 Nov† · app/logic | 🟡 2 not run · logic | ✅ 2 24 Nov · stub | 🟡 1 not run · app | 🟡 1 not run · app | ✅ 1 24 Nov · local |
| T2 answer appears | ✅ 3 24 Nov | ✅ 1/2 16 Nov† · logic | 🟡 2 not run · logic | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T3 variables | ✅ 4 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T4 recompute | ✅ 3 24 Nov | 🟡 1 not run · app | 🟡 1 not run · app | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T5 trace card | — | ✅ 1/2 16 Nov† · app/logic | 🟡 1 not run · logic | ✅ 3 24 Nov · logic/stub | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T6 errors | ✅ 6 24 Nov | 🟡 1 not run · app | 🟡 1 not run · app | — | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T7 over other ink | ✅ 3 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T8 not every `=` | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T9 Arabic | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |

## Held finger ([held-finger.md](held-finger.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 only with the pen | ✅ 4 24 Nov | ✅ 1/2 24 Nov · app/logic | 🟡 1 not run · logic | ✅ 2 24 Nov · stub | 🟡 1 not run · app | ✅ 23 Nov† · app | ✅ 3 24 Nov · local |
| T2 chip | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 2 24 Nov · logic | 🟡 2 not run · app | 🟡 2 not run · app | — |
| T3 per tool | ✅ 2 24 Nov | ✅ 16 Nov† · logic | 🟡 2 not run · logic | ✅ 2 24 Nov · stub | 📝 #387 23 Nov · app | 🟡 4 not run · app | ✅ 3 24 Nov · local |
| T4 mid-stroke | ✅ 2 24 Nov | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 2 24 Nov · local |
| T5 stay still | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T6 palms, two fingers | ✅ 3 24 Nov | 📱 device | 📱 device | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | — |
| T7 settings | ✅ 1 24 Nov | ✅ 16 Nov† · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T8 98 of 100 | — | 📱 device | 📱 device | — | 📱 device | 📱 device | — |

## Note menu ([note-menu.md](note-menu.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 groups, fits | — | ✅ 1/2 18 Nov† · app | ✅ 1/2 18 Nov† · app | — | 🟡 3 not run · app | 🟡 3 not run · app | — |
| T2 page menu | — | ✅ 18 Nov† · app | 🟡 1 not run · app | — | 🟡 2 not run · app | 🟡 2 not run · app | — |
| T3 each item works | — | 🟡 2 not run · app | 🟡 1 not run · app | — | 🟡 2 not run · app | 🟡 2 not run · app | — |
| T4 targets | — | 🟡 1 not run · app | 🟡 1 not run · app | — | 🟡 3 not run · app | 🟡 3 not run · app | — |
| T5 dimmed | — | 🟡 2 not run · app/logic | 🟡 2 not run · app/logic | ✅ 1 24 Nov · logic | 🟡 1 not run · app | 🟡 1 not run · app | — |
| T6 delete with Undo | ✅ 2 24 Nov | ✅ 18 Nov† · app | 🟡 1 not run · app | — | 🟡 2 not run · app | 🟡 2 not run · app | ✅ 1 24 Nov · local |
| T7 phone sheet | — | — iPhone only | 🟡 1 not run · app | — | 🟡 1 not run · app | 🟡 1 not run · app | — |

## Sticky notes ([sticky-notes.md](sticky-notes.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 insert, defaults | ✅ 2 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 text grows, scrolls | ✅ 2 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 pen ink joins the note | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T3 one piece | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T4 fold, open | ✅ 2 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 ungroup, delete | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T7 preview and export | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T8 screen readers | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |

## Videos ([videos.md](videos.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 insert, size, shape | ✅ 3 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 play, pause, never by itself | — | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 ink tied to the time | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T4 preview, export | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T5 screen readers | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |

## Watercolor ([watercolor.md](watercolor.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 pen box and panel | — | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 2 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 layers, build up | ✅ 2 24 Nov | 🟡 3 not run · stub | 🟡 3 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 pressure and tilt | ✅ 1 24 Nov | 📱 device | 📱 device | — | 📱 device | 📱 device | — |
| T4 wetness | ✅ 1 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 same everywhere | ✅ 3 24 Nov | 🟡 2 not run · stub | 🟡 2 not run · stub | ✅ 2 24 Nov · stub | 🟡 2 not run · app | 🟡 2 not run · app | ✅ 3 24 Nov · local |
| T6 latency | ✅ 1 24 Nov | 📱 device | 📱 device | — | 📱 device | 📱 device | — |
| T7 e-ink, dark pages | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T8 export | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T9 preset | ✅ 1 24 Nov | 🟡 1 not run · stub | 🟡 1 not run · stub | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |

## Rotate pages ([rotate-pages.md](rotate-pages.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 rotate, several pages | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T2 page keeps its ink, landscape outline | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T3 touches through the turn | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T4 undo | ✅ 1 24 Nov | ✅ 24 Nov · logic | 🟡 1 not run · logic | ✅ 1 24 Nov · stub | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T5 reopen, sync, preview, PDF | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T6 whiteboards | ✅ 2 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |

## Fonts ([fonts.md](fonts.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 signed, open catalog; search, groups | ✅ 3 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T2 download once, checked, kept | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |
| T3 text in a kept font | — | 🟡 1 not run · logic | 🟡 1 not run · logic | ✅ 2 24 Nov · logic | — (JVM only) | — (JVM only) | ✅ 1 24 Nov · local |
| T4 kept, used, remove unused | ✅ 1 24 Nov | ◽ core | ◽ core | — | ◽ core | ◽ core | — |

## Runs still needed

Simulator and emulator runs that would turn the 🟡 and 📝 cells green. Run whole classes; the counts are the tests
the specs name.

**iPad simulator (iPad Air 11-inch)**, `xcodebuild test -scheme Inkstead` with the core linked:

- `InksteadTests`: `CatalogFontsTests` (1), `CircleToLassoTests` (7), `EraserToolTests` (6), `FormulaToolTests` (4), `HighlighterToolTests` (3), `InkToolsTests` (15), `LaserTests` (5), `LassoToolTests` (10), `MathTests` (5), `MoreShapesTests` (11), `NoteMenuTests` (1), `PenToolTests` (5), `PencilGrainTests` (6), `PencilToolTests` (3), `RulerTests` (10), `ShapeToolTests` (4), `TapeToolTests` (6), `TextBoxRenderTests` (3), `WatercolorTests` (8)
- `InksteadUITests`: `AppOnlyScreensUITests` (1), `DrawingUITests` (2), `EraserToolUITests` (3), `FormulaUITests` (3), `InkToolsUITests` (3), `LaserUITests` (1), `LassoToolUITests` (4), `LiveMathUITests` (3), `NoteMenuUITests` (4), `PenToolUITests` (1), `PerfUITests` (5), `RulerUITests` (2), `ShapeToolUITests` (2), `TableUITests` (1), `TapeUITests` (2), `TextBoxUITests` (2)

**iPhone simulator**, `xcodebuild test -scheme Inkstead` with the core linked:

- `InksteadTests`: `CatalogFontsTests` (1), `CircleToLassoTests` (7), `EraserToolTests` (6), `FormulaToolTests` (4), `HighlighterToolTests` (3), `InkToolsTests` (15), `LaserTests` (5), `LassoToolTests` (10), `MathTests` (5), `MoreShapesTests` (11), `NoteMenuTests` (1), `PageRotateTests` (4), `PenToolTests` (5), `PencilGrainTests` (6), `PencilToolTests` (3), `RulerTests` (10), `ShapeToolTests` (4), `StickyNoteTests` (4), `TableToolTests` (3), `TapeToolTests` (6), `TextBoxRenderTests` (3), `TextBoxToolTests` (4), `VideoTests` (3), `WatercolorTests` (8), `WetInkTests` (5)
- `InksteadUITests`: `DrawingUITests` (1), `NoteMenuUITests` (4), `PerfUITests` (5), `PhoneGateUITests` (11), `PhoneUITests` (3), `TextBoxUITests` (2)

**Android tablet emulator (`Inkstead_Tablet`)**, `connectedDebugAndroidTest` with the native core:

- `DeletedPagesTest` (2), `EraserToolTest` (4), `FormulaToolTest` (2), `HeldFingerTest` (4), `HighlighterFillTest` (2), `InkImageTest` (4), `LassoToolTest` (3), `LiveMathTest` (5), `MathHandwritingTest` (1), `MoreMenuTest` (3), `NoteMenuTest` (5), `PenToolTest` (4), `PencilGrainShaderTest` (3), `RulerToolTest` (3), `ShapeFingerTest` (1), `ShapeToolTest` (3), `StraightLineFingerTest` (1), `TableToolTest` (3), `TapeCoversTest` (2), `TextBoxToolTest` (5), `TouchRulesTest` (8), `WatercolorRenderTest` (2)

**Android phone emulator (`Inkstead_Phone`)**, `connectedDebugAndroidTest` with the native core:

- `DeletedPagesTest` (2), `EraserToolTest` (4), `FormulaToolTest` (2), `HeldFingerTest` (4), `HighlighterFillTest` (2), `InkImageTest` (4), `LassoToolTest` (3), `LiveMathTest` (5), `MathHandwritingTest` (1), `MoreMenuTest` (3), `NoteMenuTest` (5), `PenToolTest` (4), `PencilGrainShaderTest` (3), `RulerToolTest` (3), `ShapeFingerTest` (1), `ShapeToolTest` (3), `StraightLineFingerTest` (1), `TableToolTest` (3), `TapeCoversTest` (2), `TextBoxToolTest` (5), `TouchRulesTest` (8), `WatercolorRenderTest` (2)

`tools/gate/run-ios.sh ipad|iphone` and `tools/gate/run-android.sh tablet|phone` run exactly these lists on the one
booted simulator or emulator, resumably, and remake this file (see "How this file is made").

**On a device** (the 📱 cells, with what each needs):

- Pen T1 latency: a UI test that writes a line with argent-recorded pen input and asserts the frame counter's ink latency against the budget, iPad and Android tablet
- Pen T2 no hitch at pen-up: assert 0 late frames > 1 frame at pen-up in a Release build (iPad, iPhone, Android)
- Highlighter T7 speed
- Lasso (incl. circle to lasso) T7 smooth move: frame counter while moving a 1,000-stroke selection (Release build)
- Laser T4 latency: with pen.md T1
- Table T9 smooth: frame counter while editing a 20 × 10 table (Release)
- Held finger T6 palms, two fingers
- Held finger T8 98 of 100: device check with the owner's iPad and a pen tablet (Before release)
- Watercolor T3 pressure and tilt: a tilted Pencil and Android pen on a device
- Watercolor T6 latency: frame times while painting on a device

**Still a gap after this audit** (the ❌ cells):

None: every behaviour has a test on iPad and Android, or is the core's, a device check or a later phase.

## How this file is made

**After a device run** the runner scripts do it themselves. In a device window, with only that simulator or emulator
running (the scripts refuse otherwise):

```bash
tools/gate/run-ios.sh ipad        # or iphone; --plan shows the list, --no-build reuses the last build
tools/gate/run-android.sh tablet  # or phone
```

Each runs one test class at a time from `tools/gate/runs.json` (the lists above), keeps each finished class, so a
run that stops halfway goes on where it stopped (`--fresh` starts over), retries a failed test once and lists those
that pass then in `flaky-found.txt` (confirmed ones go in `tools/gate/flaky.txt`, marked ⚠️ here), prints the time
per class and list, and ends with `tools/gate/regen.sh`. That remakes this file from the new runs and keeps the
Core, Android JVM and HarmonyOS columns as they were. Commit `docs/spec/tools/gate.md` and `tools/gate/runs.json`.

**After test or spec changes**, the whole file (from the repo root; the JSON files are scratch):

```bash
gh pr list --state merged --limit 400 --json number,title,body,mergedAt > prs.json
python3 tools/gate/evidence.py evidence.json
python3 tools/gate/inventory.py . evidence.json prs.json <cargo-test-log> android/app/build/test-results/testDebugUnitTest harmony/entry/.test/default/intermediates/test/coverage_data/test_result.txt inventory.json
python3 tools/gate/render.py inventory.json docs/spec/tools/gate.md "$(git rev-parse --short HEAD)" "$(date +%F)" --previous <the committed gate.md> --runs tools/gate/runs.json --flaky tools/gate/flaky.txt --devices docs/perf/device-checks.md
```

`evidence.py` reads the xcresult bundles and Android test results kept under `~/Documents/Inkstead/*` on this Mac
(30 days) and adds them to its JSON, never dropping one; `inventory.py` reads each spec's Tests table, finds every
named test in the code, and joins the runs; `render.py` writes this file. The `KIND` table in `render.py` says which
rows wait for a device or a later phase.
