# Performance budgets

**Status: approved by the owner on 16 November 2026 (Phase 0 gate).** Numbers marked "baseline" were measured on
simulators and emulators on 15 November 2026 on main `160fe448`; see [measuring.md](measuring.md) for how.

A budget is met when it holds on the reference devices in [00-overview.md](../spec/00-overview.md#reference-tablets)
and on the high-end devices for the 120 Hz rows. Simulator numbers only show whether a change made things better or
worse. The pen latency targets of PEN-01 in [01-pen-and-ink.md](../spec/01-pen-and-ink.md) stay as they are; this page
adds the rest of what "fast and solid under the pen" means and how each number is taken.

**Apple Release numbers, from 3 December 2026.** A Release build no longer reads `-demo.perf` or `-perf.openCycle`
(they write to or open the library), so Release is measured without test options. Make the performance notebook
first with a Debug run of the same commit on the same simulator (`-demo.perf`), then install the Release build over it,
which keeps the library, and measure. Or use a profiling scheme (Instruments on the Profile action), which needs the
notebook made first in the same way. The Apple rounds
below that name `-demo.perf` or `-perf.openCycle` on a Release build were measured before that date, while Release
still read those switches; they are marked "(Debug switch, before 3 December)".

## Ink

| Budget | iPad | Android | HarmonyOS | How |
|---|---|---|---|---|
| Touch event to the frame showing the wet ink, median | ≤ 1 frame (8.3 ms at 120 Hz, 16.7 ms at 60 Hz) | ≤ 1 frame | ≤ 1 frame | `FrameClock` / `PerfFrames`; on a device also Instruments (Apple) and Perfetto (Android) |
| Same, 95th percentile | ≤ 2 frames | ≤ 2 frames | ≤ 2 frames | as above |
| Tip to pixel with prediction (PEN-01, unchanged) | ≤ 12 ms median, ≤ 20 ms p95 | ≤ 20 ms, ≤ 30 ms | ≤ 25 ms, ≤ 35 ms | 240 fps camera, 50 strokes |
| Dropped frames while writing a full page | < 1 % | < 1 % | < 2 % | frame counters while the pen writes |
| Pen-up to dry stroke on screen | ≤ 1 frame | ≤ 1 frame | ≤ 1 frame | signpost / trace |
| Core work per touch event while writing (wet ink) | ≤ 0.5 ms, flat over the stroke's length | same | same | `cargo test --release --test wet_ink` |
| Touch model call (what a touch means) | ≤ 20 µs median | same | same | `cargo test --release --test touch_recordings` |

## Scrolling and zooming

| Budget | All platforms | How |
|---|---|---|
| Dropped frames while scrolling the 50-page performance notebook from the first page to the last and back | 0 hitches longer than 1 frame; hitch time ratio < 1 ms/s (Apple's "good" threshold is 5 ms/s) | `PerfUITests.testScrollingTheNotebook`, `android-baseline.sh` (janky frames), SmartPerf |
| Dropped frames while pinch zooming a full page from 50 % to 400 % and back | as above | `PerfUITests.testZoomingAPage`, Perfetto |
| A finger that scrolls never draws, never taps an object and never shows "Straight line" | 0 in every recorded sequence | `touch_recordings` (core) and the UI tests per platform |
| Ink sharp again after a zoom ends | ≤ 150 ms | signpost / trace |

## Navigation

| Budget | All platforms | How |
|---|---|---|
| Any button: tap to the first changed frame | ≤ 100 ms | hang watch (Apple), `PerfFrames` (Android) |
| Back: tap to the first frame of the screen behind | ≤ 100 ms | signpost `back` |
| Open a notebook from the library: to the first frame with the page's ink | ≤ 200 ms (warm), ≤ 400 ms (first time after launch) | signpost `open notebook` |
| Go to another page (page panel, page number, a long flick): to the first frame of that page, sharp | ≤ 200 ms | signpost `go to page` |
| Main thread blocked | never more than 100 ms while the app is in use; never more than 250 ms ever | hang watch (Apple, debug), StrictMode and ANR traces (Android) |
| Cold start to a usable library | ≤ 1.5 s on a reference tablet | Instruments App Launch, `am start -W` |

## The designs each budget touches

The budgets hold on the screens as each platform draws them: Apple (Liquid Glass) for iPad, iPhone and iPhone Duo,
Android (Material 3 Expressive) for tablet and phone, HarmonyOS (HDS) for phone, tablet and foldable. Screen ids are
those of "Inkstead app" v7 and canvas "Inkstead screens" v54; an id is the same under each platform switch unless a
platform has its own drawing.

| Budget | Screens |
|---|---|
| Ink and pen-up | `e2-write` (tablets), `e2-phone-write` (phones), each platform's pen tray (Apple: glass pen tray, P5); flow 12 tools (`e2-laser`, `e2-ruler`, `e2-tape`, `f12-*`) |
| Scrolling and zooming | `e2-vertical`, `e2-horizontal`, `e2-zoom` (tablets); `e2-phone-vertical`, `e2-phone-horizontal` (phones) |
| Touch meaning | the same screens, plus the held-finger screens of flow 12 and ADR 0001 |
| Back and any button | every screen with Back; Apple back per P7 (the pen never triggers back), Android system back, the HarmonyOS trailing-edge back (`h-back-end-folder-phone`) |
| Open a notebook | from `library` (Apple, Android and HarmonyOS tablet drawings), `library-phone` (Android phone), the iPhone and HarmonyOS phone Notes tabs, to `e2-write` / `e2-phone-write` |
| Go to another page | `e2-page-menu`, the page panel in `e2-write`, `e2-phone-page-menu` |
| Cold start | onboarding (flow 11) on first launch, `library` after |

## Baseline (simulators and emulators)

Measured on 15 November 2026 on the Phase 0 branch (main `160fe448` plus the measuring code), with the performance
notebook. The simulators run at 60 Hz on the Mac's GPU; the Android emulators use the Mac's GPU (`-gpu host`). They
show where the app is slow, not the numbers a device will give. HarmonyOS has no emulator here; its numbers wait for a
device.

| Measurement | iPad Air 11 (M2) simulator | iPhone 17 simulator | Android tablet emulator | Android phone emulator |
|---|---|---|---|---|
| Ink: touch event to the frame (finger; median of 2 s windows) | 2 to 19 ms, mostly 10 to 17 ms | 3 to 18 ms, mostly 7 to 15 ms | 2 ms to the front buffer (p95 3 ms) | 2 ms (p95 3 to 7 ms) |
| Late frames while writing | 4 to 10 per 2 s, worst about 180 ms: one at every pen-up | 6 to 12 per 2 s, worst 110 to 125 ms: one at every pen-up | not counted (front buffer) | not counted (front buffer) |
| Scrolling the notebook | 47 to 66 frames per 2 s (25 to 33 fps), 6 to 9 late frames per 2 s, worst 165 to 265 ms | every page change 165 ms on the main thread; 6 to 8 late frames per 2 s, main thread stuck 260 to 780 ms at times | Compose frames 3.4 % janky, p90 29 ms; the page surface itself is not in these numbers | page turns of 81 to 88 ms |
| Pinch zoom | 3 to 7 late frames per 2 s, worst about 170 ms | 1 to 4 per 2 s, worst about 105 ms | not scripted yet | not scripted yet |
| Open a notebook, first after launch | 500 to 780 ms | 390 to 790 ms | 728 ms | 338 ms |
| Open a notebook again | 169 to 204 ms (mean 190) | 137 to 152 ms (mean 139) | 71 to 78 ms | 63 to 82 ms |
| Go to another page | 99 to 199 ms | 66 to 218 ms (mostly 165 ms) | not measured | 81 to 88 ms |
| Back | 15 to 32 ms (mean 19) | 16 ms | 90 to 145 ms | 139 to 158 ms |
| Main thread stuck over 250 ms | at every first open (490 to 800 ms) | at every first open and while scrolling | not measured | not measured |
| Touch model call (core, debug build) | 42 ns median, 8 µs max over 973 touches | same core | same core | same core |

**Correction (16 November 2026).** The late frames while writing and scrolling on the Apple simulators in the table
above were caused by the measuring itself: XCUITest's gestures read the app's accessibility tree and hold its main
thread for about 170 ms each time. Measured again with real touch input (argent) on the iPad simulator:

| Measurement | iPad Air 11 (M2) simulator, real touch input |
|---|---|
| Writing | 120 frames per 2 s, 0 to 3 late frames, worst 33 to 50 ms; the stroke's commit takes 2 to 4 ms |
| Ink: touch event to the frame | median 7 to 8 ms |
| Scrolling the notebook | 120 frames per 2 s, except when the page being edited changes: one frame of 130 to 150 ms |
| Go to another page | 133 to 149 ms: the backlinks query 25 to 30 ms, the strokes 15 ms, drawing 10 ms, and UIKit's focus update and the next frame about 80 ms |
| Open a notebook, first after launch | 670 to 750 ms, the main thread stuck up to 870 ms |

What stands out, to start Phase 1 with (corrected):

1. The page being edited changes at the end of a scroll (iPad) and at every page turn (iPhone), and that costs 115
   to 165 ms on the main thread: the hitch when scrolling (#180). The pen-up stall of the first table was the
   measuring (see the correction); writing itself still needs checking on a device with the Apple Pencil (#182).
2. Pinch zoom still has to be measured with real touch input (#181).
3. The first open of a notebook takes 0.4 to 0.8 s and blocks the main thread on every platform.
4. Back takes 90 to 160 ms on Android (#183); on Apple it is fast once the tap arrives.

## Phase 1: iPad simulator, Release build, real touch input

Measured on 16 November 2026 with a Release build and argent's touch input, on the performance notebook, after the
backlinks moved off the main thread (#260) and the page flow reads the page it is heading for ahead (#180).

| Measurement | Budget | iPad Air 11 (M2) simulator | Met? |
|---|---|---|---|
| Scrolling, between page changes | 0 hitches longer than 1 frame | 120 frames per 2 s, no hitches; while fingers touch, a focus pass of UIKit (see below) | yes, apart from the focus pass |
| Go to another page (end of a scroll) | ≤ 200 ms | 49 to 93 ms; the main thread works 12 to 17 ms on it (was 18 to 26 ms) | yes |
| The frames when the page being edited changes | 1 frame | split over two frames: opening the page 4 to 12 ms with SwiftUI 5 to 12 ms, then drawing it 7 to 8 ms (was one frame of 55 to 90 ms, with SwiftUI rebuilding the whole editor 16 to 41 ms); UIKit's focus pass, 18 to 25 ms, lands in the first | not yet: the focus pass |
| Pinch zoom | 0 hitches longer than 1 frame | no work while the fingers move; after the zoom, one piece per frame: UIKit's focus pass 18 ms, the page at the new scale 8 to 17 ms, its sharp part 7 to 8 ms (were all in one frame) | not yet: the focus pass, and 17 ms at a large zoom |
| Ink sharp again after a zoom ends | ≤ 150 ms | 3 frames, about 50 ms | yes |
| Back | ≤ 100 ms | 45 ms | yes |
| Open a notebook again | ≤ 200 ms | 110 ms; one late frame while SwiftUI builds the editor (about 47 ms) and Core Animation commits it (about 16 ms) | yes, apart from that frame |
| Open a notebook, first after launch | ≤ 400 ms | 557 to 676 ms (the cold start, #258) | no |

**iPhone 17 simulator, Release build (argent touch input).** Scrolling 120 frames per 2 s with no hitches between
page changes; go to another page 32 ms (the main thread 12 to 13 ms, one late frame of 43 to 47 ms; the baseline had
165 ms); Back 15 to 48 ms; open a notebook 372 ms first after launch and 94 ms again, with one late frame of 123 to
127 ms while it opens. Within the budgets except the late frames.

**Android, Release build (emulators on the Mac's GPU, argent touch input).** Until 16 November the release build
crashed at launch: R8 removed the constructor WorkManager makes its database with. Fixed with a keep rule.

| Measurement | Budget | Tablet emulator | Phone emulator (Pixel 8) | Met? |
|---|---|---|---|---|
| Back | ≤ 100 ms | 30 to 39 ms (debug build: 90 to 145 ms) | 51 to 99 ms (debug build: 139 to 158 ms) | yes, the phone only just |
| Open a notebook, first after launch | ≤ 400 ms | 168 ms | 353 ms | yes |
| Open a notebook again | ≤ 200 ms | 44 to 92 ms | 41 to 127 ms | yes |
| Go to another page | ≤ 200 ms | 56 ms | 54 to 119 ms | yes |
| Frames around opening a notebook | 1 frame | the first open after launch: 4 to 6 late frames, worst 77 ms once compiled with the baseline profile as a store install is (100 ms without); later opens one late frame of 20 to 57 ms | late frames of 120 to 400 ms | no |

**Opening a notebook, what is left (16 November).** On every platform the late frame while a notebook opens is the
editor's interface being built for the first time in that process: on Android, loading and compiling the editor's
classes (the trace shows class loading and JIT on the main thread; a later open costs 20 to 57 ms); on the iPad, SwiftUI
building the editor (about 47 ms) and Core Animation committing it (about 16 ms); on the iPhone one frame of 123 to
127 ms. The first open on the iPad after launch (557 to 676 ms) is part of the cold start (#258), mostly SwiftUI building
the bars. These are the screens Phases 3 and 4 rebuild to the designs (fewer controls in the bars); they are measured
again then, the same way.

**Where the focus pass comes from.** It is UIKit's own: when a scroll or zoom ends, the scroll view unlocks the focus
system, which looks for the item to focus after the next commit, and then again from a timer about once a second for
a few seconds. It happens in the simulator with the hardware keyboard connected or not, and with the app started
without argent; the app asks for no focus updates (#261).

**UIKit's focus pass.** While a finger touches the screen and for about a second after, UIKit's focus system walks
the editor's views about once a second, 20 to 38 ms each time, also with the simulator's hardware keyboard
disconnected. Only a trace on a device shows whether a person sees them (#261).

## Phase 2 check: iPad simulator and Android tablet emulator, 18 November 2026

Measured again on main `7475a741`, after the design work of Phase 2 (the Android Notes home, tablet rail and editor bar; the iPhone tray; Settings), for #183, #180 and #181. Nothing in the pen, scroll or zoom code changed since the Phase 1 numbers; those wait for the iPad Pencil test (the Phase 1 gate).

How it was measured:
- **Release builds with real touch input (argent),** on the performance notebook.
- **iPad Air 11 (M2) simulator,** iOS 18.2.
- **Android tablet emulator** on the Mac's GPU (`-gpu host`), with the release build made for measuring (`-Pinkstead.perfHooks=true`), compiled with its baseline profile.
- **Load:** another session was compiling at times. The Android numbers come from a run with a load of about 6.

One trap: argent's `boot-device` starts the emulator with `-gpu auto`, which here picked SwiftShader (software). Every frame then took hundreds of milliseconds, and Back took 4.2 s. Boot the emulator with `-gpu host` for frame numbers.

| Measurement | Budget | iPad Air 11 (M2) simulator | Android tablet emulator | Met? |
|---|---|---|---|---|
| Back (#183) | ≤ 100 ms | 15 to 32 ms | 26 to 82 ms (the first 82 ms, then 26 to 34) | yes |
| Open a notebook again | ≤ 200 ms | 129 to 147 ms | 43 to 50 ms (first after launch 142 ms) | yes |
| Frames while it opens | 1 frame | one late frame of 150 to 169 ms, the same as the 16 November build (see below) | 2 to 5 late frames of 36 to 46 ms | no |
| Scrolling, between page changes (#180) | 0 hitches longer than 1 frame | 120 frames per 2 s, no hitches | 117 to 120 frames per 2 s, 1 to 4 of 33 to 36 ms per 2 s | iPad yes, Android no |
| The page being edited changes at the end of a scroll | 1 frame | one frame of 51 to 53 ms (16 November: the focus pass, 18 to 25 ms, in a split frame) | not counted apart | no |
| Go to another page | ≤ 200 ms | 32 to 49 ms | 50 ms | yes |
| Pinch zoom (#181) | 0 hitches longer than 1 frame | 1 or 2 late frames of 33 to 49 ms after each zoom; then one of 33 ms about every 2 s for a few seconds (UIKit's focus pass, #261) | 3 or 4 late frames of about 34 ms per 2 s | no |
| Ink sharp again after a zoom | ≤ 150 ms | the frame after the zoom (draw 9 to 13 ms, sharp 6 ms) | not timed apart | iPad yes |

What changed since 16 November:
1. **iPad, opening a notebook: not a regression.** The "about 47 ms" of 16 November was the SwiftUI part of that frame, not the whole frame. Built again from the 16 November main (`d45e1dde`) and measured right after main, with the same steps on the same simulator:

   | Build | Open a notebook again | Worst frame while it opens |
   |---|---|---|
   | 16 November main `d45e1dde` | 124 to 125 ms | 152 to 156 ms |
   | 18 November main `7475a741` | 123 to 125 ms | 154 to 156 ms |

   A trace of the open frame on main: the page (`showCurrentPage`, 25 to 29 ms, with the stroke read 15 to 18 ms and the drawing 16 ms), the canvas view being made (18 to 20 ms), the editor model (10 to 13 ms), the title bar's layout (21 to 23 ms) and the rest SwiftUI's graph. Laying out the title bar once instead of twice was tried; it gained at most 10 ms, within the noise, so it was left out. What is left is the editor being built, which Phases 3 and 4 rebuild to the designs, and the page's own loading and drawing, which belong to the ink core and wait for the iPad Pencil test.
2. **iPad, the frame at a page change** is now 51 to 53 ms. It was split into pieces of at most 25 ms. The page work is unchanged (show 2 ms, position 3 to 4 ms, draw 6 to 7 ms), so the rest is again the interface around the page.
3. **Back** stays well within its budget on both, so #183 is not Back's own time on these builds. What a person feels as slow and glitchy is more likely the late frames around opening and changing pages above. Only a trace on a device can tell.

The pen, scroll and zoom code is not changed for these: they are measured again on the device after the iPad Pencil test.

## #180 and #181: Android tablet emulator, 23 November 2026

After Ali's Pencil test the pen, scroll and zoom code could change. Measured on the Android tablet emulator
(Inkstead_Tablet, API 36, `-gpu host`) with Release builds made for measuring, compiled with the baseline profile,
on the performance notebook. Scrolling is `adb shell input touchscreen swipe` (four swipes of 700 px, 500 ms each);
pinching is a two-finger argent `gesture-custom`. The page's own frames come from SurfaceFlinger (see
`measuring.md`): until now only the window's frames were counted, and the page is not in them.

**What made the late frames.**
1. **Dry frames every second vsync at most.** The page's dry layer keeps one frame in flight. When a frame was
   committed, the next one also waited for the following animation frame, so a scroll or zoom could show at most
   30 page frames a second.
2. **The whole editor recomposed on every scroll and zoom event.** It read the page's transform (for the
   overlays that follow the page) and the page flow's number in one large composition scope, so the window drew
   a frame for every event too, on the same RenderThread as the page.
3. **Every page frame drew all of the page's strokes again** (Skia path stencil and cover for each stroke).

**What changed** (PR for #180/#181): the next dry frame starts when the last one is committed; only the
overlays that follow the page read its transform, each in a small scope; a page that fits a texture (up to
4,096 px a side) is kept as one at screen resolution while it only scrolls, and is scaled during a pinch until the
zoom ends. A page over a PDF, a turned page (PAG-28) and a whiteboard keep drawing their strokes.

**Numbers, main against the change, same steps, alternating.** The Mac was shared with other builds and the iOS
simulators all day (load 9 to 28, and over 100 at times); the emulator's GPU is the Mac's, so absolute numbers are
far from what a tablet does. Per run of four swipes (about 2 s of movement), page frames presented and the median
interval between them:

| Run | Load | main | With the change |
|---|---|---|---|
| Scroll, 19:00 | 10 to 20 | 14 to 35 frames, median 75 to 128 ms | 38 to 91 frames, median 35 to 60 ms |
| Pinch, four pinches, 19:10 | 11 to 14 | 23 frames, median 139 ms | 44 frames, median 35 ms |
| Scroll, 20:30 (the Mac's GPU busy with the iOS simulators) | 10 to 17 | 15 to 25 frames, median 96 to 207 ms | 24 to 40 frames, median 74 to 127 ms |

On main the window drew a frame for every scroll event (120 frames per 2 s in a quiet run); with the change
it drew 4 to 16 per 2 s in the 19:00 runs, for the page number, the page strip and its thumbnails as pages come
into view. A Perfetto trace of
the change while scrolling shows the RenderThread mostly idle (its share of samples in the emulator's GPU pipe went
from 29 % to 5 %); the remaining main-thread bursts are the page change at the end of a scroll (Compose rebuilding
the bars, "go to page"), which has its own budget. The neighbouring pages' pictures are made on a background thread
when they come into view.

**Not shown yet: the budget itself** (0 hitches longer than a frame). It needs the emulator on a quiet Mac, the phone
emulator, and in the end an Android tablet with a pen.

## Cold start again (#258), iPad simulator, 18 November 2026

Release build of main `6809c183` without coverage counters (see `measuring.md`, Build configuration), iPad Air 11 (M2)
simulator, the performance notebook's tab restored at launch, six cold starts 14 seconds apart, the first right after
installing:

| Measurement | Budget | Without coverage | With coverage (how earlier Release numbers were built) |
|---|---|---|---|
| First frame starts | | 372 to 381 ms (first after installing 575 ms) | 376 to 435 ms (418 ms) |
| First screen shown | ≤ 1.5 s to a usable library | 611 to 924 ms, mostly about 620 ms (1,026 ms) | 622 to 739 ms (1,038 ms) |
| The restored notebook's ink on screen | | 24 to 256 ms after its open began | 28 to 423 ms |

So the 2.5 s of Phase 1 (#258) does not show any more: the first screen is on the display in about 0.6 to 0.7 s, and
the restored notebook's ink by about 0.9 s. The coverage counters cost about 10 % here. These are simulator numbers on
the Mac; the budget is for a reference tablet, so it is measured again on Ali's iPad.

## Late frames on iOS after the Pencil test (#180, #181), 23 November 2026

Release build of main `b9312051` without coverage counters, iPad Air 11 (M2) and iPhone 17 simulators, the performance
notebook, real touch input (argent). Other sessions were compiling: the load was 7 to 14 while measuring, and runs
taken above that were dropped.

`-perf.frames` now also logs each late frame (`late frame N ms`) and each pass of the main run loop that kept the thread
busy for longer than a frame (`main thread busy N ms`), so a late frame can be told apart as work on the main thread or
elsewhere.

What was found:
1. **The work put off to the next frame came back into the same frame.** When the main thread runs past a frame's
   start, the display link fires as soon as it is free, in the same pass of the run loop, so `afterNextFrame` work
   lands in the late frame. New `FrameClock.inFrameAfterNext` waits one more tick. The page drawn after the flow's
   picture (#180) and the bitmap drawn after a zoom (#181) use it.
2. **The layout after a page change drew the page at once.** `layoutSubviews` calls `updateResolution`, and with the
   flow's picture still showing there was no bitmap, so it drew the page straight away, in the page change's frame.
   It now leaves the drawing to the frame after next.
3. **The end of a zoom-in drew the sharp part twice.** `viewportDidChange` drew the visible part sharp at the old
   scale, 12 to 14 ms, and the redraw at the new scale followed. It now waits for that redraw.

| Measurement | Before (main `b9312051`) | After |
|---|---|---|
| iPad, the page being edited changes at the end of a scroll | one pass of 25 to 29 ms with the page drawn in it; one late frame of 33 to 47 ms | the page drawn in its own pass (6 to 9 ms); the page change's pass 17 to 28 ms, one late frame of 34 to 45 ms |
| iPad, pinch zoom (moderate zoom, in and out) | one late frame of 36 to 45 ms after each zoom-in, the redraw in it | no late frames in six pinches; at the strongest zoom one of 33 ms (the 4096-pixel bitmap, 14 ms) |
| iPad, ink sharp again after a zoom | the frame after the zoom | the frame after next (sharp part 6 ms) |
| iPhone, page change | | the page change's pass 16 to 18 ms, one late frame of 33 to 35 ms; the page drawn in its own pass (13 to 19 ms at 3× pixels) |
| iPhone, pinch zoom | | the redraw after a zoom 14 to 21 ms in its own pass: one late frame of 33 to 39 ms |

Still over budget: the page change's own pass on both (the page opens in 4 to 10 ms; the rest is the interface
following the new page), and on the iPhone the redraw after a zoom, which is larger than a frame by itself. A trace
with stacks needs a device: the simulator's Instruments traces here could not be symbolicated.

A measuring trap: argent reads the accessibility tree after each gesture sequence, and that read keeps the main thread
busy for 70 to 300 ms (the page's accessibility value includes its recognized handwriting). Those late frames come at
the end of each sequence, not at a page change; leave them out.

## UIKit's focus pass (#261) and opening a notebook (#183), iPad simulator, 24 November 2026

Release build of main `744ba421` without coverage counters, iPad Air 11 (M2) simulator, real touch input (argent).
`-perf.frames` now also times UIKit's focus updates (`uikit: focus update`, when longer than 2 ms). Each run below was
taken while the 1-minute load stayed under 12; a first run at a load of 17 to 22 was left out.

| Measurement | Load (1 min) | Result |
|---|---|---|
| The page being edited changes at the end of a scroll (performance notebook, 6 scrolls) | 5.9 to 7.9 | the page change's pass 16 to 25 ms (the page opens in 4 to 9 ms): one late frame of 33 to 42 ms each time; a focus update of 6 to 11 ms right after, in a pass of its own |
| Focus updates while nothing is touched, after a scroll or a navigation | 5.9 to 8.4 | about one a second for a few seconds, 5 to 16 ms each; those of 14 ms or more are a late frame (33 ms) by themselves |
| Back (#183), 4 times | 6.5 to 8.4 | 32 ms (budget 100 ms); its frame 43 to 48 ms, and another late frame of 34 to 38 ms about 0.9 s later |
| Open a notebook again (#183), 3 times (the sample notebook) | 6.5 to 7.7 | 35 to 37 ms (budget 200 ms); worst frame 67 to 90 ms, then one of 27 to 44 ms |

What this says:
1. **The focus pass is in every navigation, not only scrolling.** After a scroll, Back or opening a notebook, UIKit
   re-evaluates focus and then keeps doing so from its throttle timer about once a second for a few seconds. Each pass
   walks the editor's views; many are SwiftUI's, whose focusable items it asks for. Most of the late frames left on
   these paths with nothing else going on are these passes.
2. **Back and opening a notebook are within their budgets** in time. What can feel glitchy is the frame they leave
   late (43 to 90 ms) and the focus passes after them.
3. **Whether the passes happen on a device is still open.** The simulator has a hardware keyboard connected, which
   turns keyboard focus on; #261 found the passes also with it disconnected. Keeping the editor out of the focus
   search would also take it away from keyboard navigation (Full Keyboard Access), so nothing is changed until a
   Time Profiler trace on a real iPad (without a keyboard, and with one) shows the passes there.

## Opening a notebook without double work, and where the focus pass comes from (#183, #261), 24 November 2026

Release build of main `5ba8948f` plus this change, iPad Air 11 (M2) simulator, real touch input, 1-minute load 2.6 to 8.4.

**Opening a notebook did two things twice:**
- The model read the page's strokes while no canvas was attached yet, then again when the canvas was attached (7 to
  10 ms each on the performance notebook). The first read is now kept for the canvas.
- The page was drawn at the starting zoom and drawn again right after, when the first layout set the zoom to page
  width (6 to 7 ms each). Before the first fit, the page is now drawn once, by that layout, at its scale.

After the change, opening the performance notebook reads its strokes once (9 ms) and draws the page once (9 ms). The
open still takes 100 to 133 ms, with a main-thread pass of 133 to 173 ms. Most of that is SwiftUI building the editor,
which Phases 3 and 4 rebuild.

**Where UIKit's focus pass comes from.** `-perf.frames` now also times the canvas's part of the focus search
(`uikit: focus items in the canvas`, logged when longer than 2 ms). It never reached 2 ms. The pass costs 9 to 17 ms,
in the SwiftUI views around the canvas.

| State | Focus updates after a scroll |
|---|---|
| The editor | about once a second, 14 to 17 ms each, still going after 10 s |
| The editor in focus mode (no page strip, no title bar) | 11 to 15 ms each, stopping after about 3 s |
| The library alone | one of 7 ms |

The library stays under the workspace's full-screen cover, and its views are likely still part of the editor's focus
search: their accessibility elements show next to the editor's. Keeping the library out of the focus and
accessibility search while the workspace covers it is the next step. It needs a check that Back, the zoom to the
tile and keyboard navigation in the library still work.

## Writing with pen and finger stutters (#182), Android tablet emulator and the core, 24 November 2026

Android: Release builds of main `5dfbe7fa` on the tablet emulator (Inkstead_Tablet, `-gpu host`), straight stylus
strokes injected with `adb shell input`, 2 strokes each of 0.4, 1.5 and 6 s, load 5 to 8. Ink latency is
`InksteadPerf` from the touch event to the wet frame. The core: `cargo test --release -p inkstead-core --test wet_ink
-- --include-ignored --nocapture` on main `fbe9a839`, Apple silicon Mac, load 5 to 9; 2 samples and 2 predicted points
per touch event.

| Measurement | Result |
|---|---|
| Android ink latency, the whole outline per event (as shipped) | p50 1 ms, p95 2 to 3 ms at 0.4, 1.5 and 6 s; no growth with the stroke's length |
| Android ink latency, a sketch on the core's WetStroke (pieces kept as separate paths, all drawn each frame) | p50 5 ms, p95 15 to 25 ms, more late window frames: worse, not kept |
| Core, the whole outline per event | 9 to 13 µs at 200 samples (a written word), 87 to 116 µs at 2,000 (an 8 s stroke): 9 times as much |
| Core, `WetOutline` per event | 1.0 to 1.6 µs, the same at any length |
| Android late frames while writing | at pen-up and Undo, not while the pen moves: Compose work on the main thread (about 18 ms of CPU) plus the emulator's GPU wait |

What this says:
1. **The per-event outline is not the stutter.** Even on a CPU four times slower than this Mac, the whole outline of an
   8 s stroke stays under half a millisecond an event. Not measured here: copying all the points over JNA or N-API and
   building the whole platform path, which also grow with the stroke; only very long strokes could feel them.
2. **Pen-up recomposed the whole editor.** The editor screen read the stroke count in its own body, so every stroke
   restarted the screen, and every autosave half a second later did it again because the saved versions were part of
   its state. `EditorRecompositionTest` counts the screen's, its body's and the title bar's compositions over three
   strokes and their saves: 6 for the screen before the fix (two per stroke), 0 for all three after it.
3. **What that is worth in frame time needs a device.** One icon read from XML at the first pen-up after launch was a
   first-use cost, not a per-stroke one.

## Opening a notebook and Back (#183), Android tablet emulator, 24 November 2026

Release build of main `84e290d7` with `-Pinkstead.perfHooks=true`, tablet emulator (Inkstead_Tablet, Android 16,
`-gpu host`), 1-minute load 3 to 6, the performance notebook (50 pages) opened from its tile in All notes and closed
with the bar's Library button, 4 times after a cold start. `first page` runs from the tap's composition to the first
dry frame committed to the screen; `open editor` is the controller's setup on the main thread (opening the notebook,
its pages, papers, presets and the first page's strokes); both are new in this change.

| Measurement | Result |
|---|---|
| Open, to the first page on the screen | 152 ms the first time after launch, then 66 to 78 ms (budget 200 ms) |
| `open editor` | 5 to 12 ms (115 ms once right after a cold start of the emulator) |
| Back | 40 to 75 ms (budget 100 ms) |
| Worst window frame within 2 s of an open or a Back | 50 to 182 ms; 1 to 6 late frames of about 35 |

What this says:
1. **Opening and Back are within their budgets** on the emulator, and the editor's setup on the main thread is small.
2. **An open on a page read two pages.** A search hit, a reminder, a handoff or an ink link opened the first page
   (strokes, objects, undo state) and then the requested one. The editor now opens on that page directly; the first
   page's read cost at most what `open editor` takes, 5 to 12 ms here. A plain open does not change (80 to 248 ms to
   the first page in the same runs with the change: the emulator's spread).
3. **The late frames around an open or a Back are not broken down yet.** They need a Perfetto trace, ideally on a
   device; the emulator's GPU makes them longer than they would be there.

## Page thumbnails' SVG previews (#183), Android tablet emulator, 24 November 2026

A Perfetto trace of three opens and Backs of the performance notebook (tablet emulator, `-gpu host`, load 13 to 20)
had half of the app's CPU samples on a Default dispatcher thread right after each open: 0.5 to 1 s each time, in
`SvgPreview.parse` for the page thumbnails. It read the preview with Kotlin's `Regex.findAll`, which on Android hands
the whole text to ICU again for every match, so a page cost its preview's length times its shapes. It now uses one
`java.util.regex.Matcher` per text. `SvgPreviewCostTest` (instrumented; the JVM's regex engine does not copy, so a JVM
test cannot show it) reads a page of 800 and of 3200 paths:

| Preview | Before | After |
|---|---|---|
| 800 paths, 273,000 characters | 680 to 721 ms | 54 to 75 ms |
| 1600 paths, 548,000 characters | 1,437 ms | 54 ms |
| 3200 paths, 1.1 million characters | 14.8 to 17.8 s | 77 ms |
| The Default dispatcher thread over 3 opens and Backs (Perfetto samples) | 485 | 128 |

What it does not show yet: a shorter time to the first page. The open frame itself (up to 255 ms on the emulator) is
the editor's setup inside composition (the page's strokes and objects over JNA) and composing the editor, and the
thumbnails, now ready at once, are drawn in the same frames. An A/B of two builds from the same commit, and a device,
are needed before a frame-time number goes here. `NotebookPictures.inSvg` also uses `findAll` on the previews, but
only for their few groups and pictures, so its cost stays small. HarmonyOS shows thumbnails through an image URI and
has no such parser.

## The first page after an open, the same commit with and without changes (#183), 24 November 2026

After #465 the first page seemed slower (247 to 510 ms against 101 to 194 ms), but those builds came from different
main commits and were measured right after installing. Four release builds with perf hooks were measured one after
the other on the tablet emulator (`-gpu host`): main `8cc7f5e8`; the same with `SvgPreview` reading through
`Regex.findAll` again; the same with `StartupGate.DELAY_MS` at 60 s instead of 3 s (no start-up work during the
opens); and main `84e290d7` from before both. Each run is one open of the performance notebook from its tile per
cold start, 4 s or 20 s after launch.

| Build | First page, 4 s after launch | First page, 20 s after launch | 1-minute load |
|---|---|---|---|
| main `8cc7f5e8` | 134 to 292 ms | 159 to 273 ms | 4 to 10 |
| the same, `SvgPreview` through `findAll` | 133 to 237 ms | 149 to 252 ms | 5 to 9 |
| the same, start-up work after 60 s | 126 to 178 ms | 146 to 194 ms | 3 to 5 |
| main `84e290d7` | 138 to 213 ms | 170 to 206 ms | 3 to 4 |

What this says:
1. **Main did not get slower, and the start-up work (#440) is not in the way.** Interleaved at the same load, main
   took 134 to 199 ms and the build with the start-up work after 60 s took 136 to 194 ms. The earlier difference came
   from the load and from measuring right after installing.
2. **The emulator spreads about 100 ms either way around the 200 ms budget**, with rare outliers (one round of 0.7 to
   1.2 s at a load of 5 that could not be explained). A device is needed for a closer number.

## The library under the open notebooks, out of the accessibility and focus search (#261), 24 November 2026

Release builds of main `8b860e20` with a launch switch for each way tried, iPad Air 11 (M2) simulator, the same steps
each run: open the performance notebook, scroll twice, Back, open, scroll, Back, open, Back.

| Way | Library out of reach (UI test) | Focus pass after a scroll | Back | Reopen | Zoom back to the tile | 1-minute load |
|---|---|---|---|---|---|---|
| Today: the library stays as it is | no | 8 to 12 ms | 32, 32, 15 ms | 58 to 83 ms | yes | 5.5 to 6.4 |
| SwiftUI `accessibilityHidden`, `.isModal`, opacity 0 | no | — | — | — | — | — |
| The library's views removed while covered | yes | 5 to 7 ms | 66 to 88 ms, late frame up to 99 ms | 84 to 92 ms | no | 3.3 to 4.3 |
| UIKit: the window's root view `accessibilityElementsHidden`, the cover `accessibilityViewIsModal` | yes | 6 to 8 ms | 15, 16, 16 ms | 46, 47 ms | yes | 4.4 to 8.8 |

The UIKit way is kept: the library's views stay, so Back and the zoom are as before, and VoiceOver, Full Keyboard
Access and the focus search no longer go through the library while the notebooks cover it. Each window hides only
its own library (M9). Whether VoiceOver behaves the same on an iPad is on the device list.

## Cold start and opening a notebook after #438 and #554 (#258, #183), iPad simulator, 24 November 2026

Release build of main `46714b69` without coverage counters, iPad Air 11 (M2) simulator, the performance notebook's tab
restored at launch, five cold starts 17 seconds apart, then five opens of the notebook from the library.

**Cold start (#258).** The 2.5 s of Phase 1 stays gone:

| Run | 1-minute load | First frame starts | First screen shown | `launch: open library` | Restored notebook opened in | Worst late frame in the first 2 s |
|---|---|---|---|---|---|---|
| 1 | 6.3 | 381 ms | 407 ms | 24 ms | 25 ms | 286 ms |
| 2 | 5.3 | 372 ms | 607 ms | 20 ms | 211 ms | 261 ms |
| 3 | 5.4 | 412 ms | 708 ms | 22 ms | 249 ms | 301 ms |
| 4 | 4.8 | 396 ms | 427 ms | 23 ms | 38 ms | 517 ms |
| 5 | 7.8 | 603 ms | 881 ms | 73 ms | 320 ms | 400 ms |

- **The library is usable in 0.4 to 0.9 s**, against the budget of 1.5 s.
- **Restoring the notebook takes 25 to 320 ms**, against the budget of 400 ms for a first open after launch.
- **No other launch phase reached 2 ms before the first frame.** The deferred work starts 3 s later and does not show.
- **Still left:** one or two late frames of 257 to 517 ms while the restored notebook appears. The main thread is busy
  for only 23 to 27 ms at that point, so the time is not in the app's own work on the main thread. Whether this is
  the simulator's first render of the editor or Core Animation needs a trace on a device. It is in the iPad trace
  guide (`ipad-check.md`).

**Opening the notebook from the library (#183)**, 1-minute load 5.1 to 6.4:

| Open | Open took | Main thread busy | Worst late frame | Back before it |
|---|---|---|---|---|
| 1st after the launch's restore | 89 ms | 127 ms | 143 ms | 32 ms |
| 2nd | 86 ms | 149 ms | 165 ms | 32 ms |
| 3rd | 37 ms | 32 + 37 ms | 67 ms, then 49 ms | 15 ms |
| 4th | 34 ms | 33 + 38 ms | 67 ms, then 47 ms | 32 ms |
| 5th | 35 ms | 33 + 38 ms | 67 ms, then 49 ms | 16 ms |

- **Within budget:** opening again stays well under 200 ms, and Back under 100 ms.
- **The worst frame of a warm open is now a steady 67 ms**, down from 67 to 90 ms before #438 and #554.
- **The first two opens after a launch are slower:** one main-thread pass of 127 to 149 ms. That is SwiftUI building
  the editor while its caches are cold. Phases 3 and 4 rebuild the editor's chrome; until then there is no obvious
  single cause to fix.

## Phase 1 budget list on the Android phone emulator, 24 November 2026

Release build made for measuring (`-Pinkstead.perfHooks=true`, the native core, compiled with its baseline profile) of
main `3328a697` on the phone emulator (Inkstead_Phone, Pixel 8 size, 1080 × 2400, Android 16, `-gpu host`), 1-minute
load 3 to 6, the performance notebook (50 pages). Pen strokes are `adb shell input stylus swipe` (2 strokes each of
0.4, 1.5 and 4 s); scrolling is four finger swipes of 1,380 px in 500 ms, a fling two swipes of 100 ms; the page's own
frames come from SurfaceFlinger (`measuring.md`). Open and Back from the Notes home's Continue card, 4 times after a
cold start; cold start is `am start -W`, 4 times.

| Measurement | Budget | Phone emulator | Met? |
|---|---|---|---|
| Ink: touch event to the wet frame | ≤ 1 frame median, ≤ 2 frames p95 | p50 2 to 5 ms, p95 8 to 17 ms (the first stroke after launch 61 and 75 ms) | yes |
| Window frames while writing | < 1 % dropped | 10 to 13 window frames per stroke, 55 to 70 % late (p50 32 to 81 ms); the page itself is drawn on the front buffer | not on the emulator |
| Scrolling the notebook | 0 hitches longer than 1 frame | the page layer 42 to 59 frames per four swipes, median 50 to 69 ms between them, p90 135 ms | no |
| A fling | as scrolling | 6 to 8 page frames for two flings, median 82 to 96 ms | no |
| Go to another page (end of a scroll) | ≤ 200 ms | 104 to 206 ms | just |
| Pinch zoom | 0 hitches longer than 1 frame | not measured: argent's two-finger input zoomed the tablet on 23 November but gave no page frame on the phone | — |
| Open a notebook, to the first page, first after launch | ≤ 400 ms | 407 ms (`open notebook` 293 ms, `open editor` 29 ms) | just over |
| Open a notebook again | ≤ 200 ms | 96 to 234 ms to the first page (`open notebook` 76 to 170 ms) | mostly |
| Back | ≤ 100 ms | 54 to 78 ms | yes |
| Cold start | ≤ 1.5 s | 303 to 528 ms (`am start -W`) | yes |

What this says:
1. **Ink, Back and cold start are within their budgets** on the phone emulator, as on the tablet.
2. **Scrolling is far over** on the emulator. A Perfetto trace of four swipes: RenderThread 41 % of the samples, mostly
   `writel`, the emulator's GPU pipe (QEMU), which a phone doesn't have; the main thread 31 %, in Compose frames during
   the scroll (the recomposer running app-level composables of `InksteadApp`, the workspace and the canvas sidebar, and
   drawing vector icons); the neighbouring pages' pictures 12.5 % on their own thread. The emulator's GPU pipe makes the
   page frames' own numbers meaningless here; the main-thread part is a lead: on the phone something above the editor
   may still recompose while the page scrolls (#180 moved the editor's own reads into small scopes). A composition
   counter while scrolling, as `EditorRecompositionTest` does for strokes, shows it; that needs the next emulator
   window.
3. **Opening and going to another page sit at their budgets** (407 ms against 400, 104 to 206 ms against 200) on the
   emulator, where the tablet had room to spare (152 and 50 ms). The phone emulator draws with the same Mac GPU at a
   higher pixel density; only a phone can say whether these hold.

**The same day, a second window: what a page change costs (phone emulator).** A trace of the scroll showed the app's
own composables (the tabs, the document host) running while the page scrolled. Every page change wrote the page into
the tab's saved place, which was Compose state the whole app reads; it is now kept apart (`WorkspaceState`, as the
iPad's `followedPages` already is; HarmonyOS only tells the core). On the phone emulator, three runs each, alternating:

| Build | Page layer, median interval | p90 | Go to another page |
|---|---|---|---|
| main `3328a697` | 41 to 56 ms | 80 to 147 ms | 94 to 293 ms |
| With the change | 38 to 46 ms | 75 to 141 ms | 157 to 233 ms |

Within the spread: the larger part of a page change is the editor screen itself, which runs again once per page
change because it reads the editor's state as one value (`PageChangeRecompositionTest`: two page changes, two
compositions, with and without the change). Narrowing that belongs to the editor's rebuild in Phases 3 and 4. Two
more things from this window: pinch zoom does not work on the phone (the system's own two-finger input, in a test,
leaves the scale as it is), a bug of the app, not of argent's input; and the title's page number for the screen reader
was right after all (argent's `describe` had shown an old tree).

**Then the editor screen itself (phone emulator, the same day).** The screen read the editor's state as one value,
so every page change composed the whole screen and its body again (`PageScrollRecompositionTest`: 6 of 6 on main). The
open page now lives apart from the rest of the editor's state and only small scopes read it, and the screen reads the
canvas's read mode, notice and editing through derived states; a page change composes neither the screen nor its
body (0 of 6). Scrolling, six runs each, alternating, load 3 to 4.5:

| Build | Page layer frames per run | Median interval | Late window frames |
|---|---|---|---|
| main | 43 to 58 | 34 to 55 ms | 40 to 62 % |
| With the change | 47 to 83 | 36 to 52 ms | 30 to 52 % |

More page frames reach the screen and fewer window frames are late, but the emulator's GPU pipe still sets the
interval; a phone shows what is left.

## The first notebook opened after a launch, warmed up (#183), iPad simulator, 24 November 2026

The first notebook opened after a launch took about 200 ms more than the next ones.
- **Cause.** A native profile of that first open, with no test tool reading the screen, shows the main-thread pass of
  about 230 ms. About half of it is the Swift runtime looking up protocol conformances and generic type metadata of
  the editor's SwiftUI views for the first time in the process (`swift_conformsToProtocol`,
  `swift_getTypeByMangledName`, `_checkGenericRequirements`).
- **The change.** Once the launch's deferred work is done, the editor is built once, out of sight. It uses an empty
  notebook of an in-memory stub library, with a `LibraryStore` of its own, and is taken down two frames later
  (`EditorWarmUp`). The `isEditorWarmUp` environment value keeps that editor from showing a tip or doing the work of
  closing a notebook. It does not run when the launch brought a notebook back.

**How it was measured.**
- Release build without coverage counters, iPad Air 11 (M2) simulator, 1-minute load 2.5 to 4.3.
- Cold launches into the library, with `-perf.openCycle`, so the opens come from the app and no tool reads the screen
  (Debug switch, before 3 December).
- The same build each time, with and without `-perf.noWarmEditor`, back to back.

| | Without the warm-up (4 launches) | With the warm-up (5 launches) |
|---|---|---|
| First open after launch: `open notebook` | 182 to 237 ms | 43 to 85 ms |
| First open: worst late frame | 178 to 228 ms | 75 to 112 ms |
| First open: main thread busy | 227 to 289 ms | 65 to 139 ms |
| Second and third opens: worst late frame | 61 to 89 ms | 69 to 83 ms |
| The warm-up itself, about 3 s after the first frame | — | 132 to 149 ms on the main thread, while the library is idle |

- **The first open is now as fast as the next ones.** Its worst frame drops from about 200 ms to about 80 ms.
- **The launch is unchanged.** The warm-up runs after the deferred work, well after the library is usable.
- **Its one long frame comes while nothing moves.** That frame is about 150 ms, around 3 s after the launch.

**Not from this change, and not in the code.** In these runs, about 0.6 s went from the programmatic open to the
editor's first frame: 0.63 to 0.86 s, the same with and without the warm-up. The build of main without the change gave
0.65 to 0.91 s at 10:30, and 0.1 to 0.27 s at 09:52, on the same simulator. That build is the same binary, so something
in the simulator's or the library's state changed in between. It needs a look on a device.

## The Phase 1 budget list on the iPhone simulator, 24 November 2026

Release build of main `2774e6bf` without coverage counters, iPhone 17 simulator (iOS 26.5), the performance notebook.
- **Touch input:** argent (real touches).
- **Opening:** `-perf.openCycle`, so no tool reads the screen during the opens (Debug switch, before 3 December).
- **1-minute load:** 1.4 to 4.4 unless stated.

| Measurement | Budget | iPhone 17 simulator | Met? |
|---|---|---|---|
| Touch to wet ink, median / 95th percentile (handwriting-like strokes) | ≤ 1 frame / ≤ 2 frames | 3.3 to 4.3 ms / 7.1 to 7.7 ms | yes |
| Dropped frames while writing | < 1 % | none in 10 strokes | yes |
| Pen-up to dry stroke | ≤ 1 frame | 2 to 3 ms on the main thread; a pen-up that came during the page save waited up to 21 to 30 ms (late frames of 50 to 59 ms), fixed by #586 | yes since #586 |
| Scrolling, between page changes | 0 hitches longer than 1 frame | 120 frames per 2 s, no hitches (one of 35 ms as the first swipe began) | yes |
| Go to another page | ≤ 200 ms | 15 to 27 ms | yes |
| Pinch zoom | 0 hitches longer than 1 frame | none; the page zooms (checked on screen), then one draw of 10 to 12 ms | yes |
| Back | ≤ 100 ms | 32, 65 and 99 ms | yes |
| Open a notebook again | ≤ 200 ms | 55 to 59 ms, worst frame 71 to 77 ms | yes |
| Open a notebook, first after launch | ≤ 400 ms | 73 to 105 ms, worst frame 160 to 218 ms (with the warm-up of #562) | yes |
| Cold start to a usable library | ≤ 1.5 s on a reference device | first frame 1.19 to 1.38 s, first screen 1.82 to 2.28 s | no, on the simulator |

What is over budget, or was:
1. **The cold start.** Between the first frame and the first screen there is a late frame of about 640 ms, and the app's main thread is not busy during it. The iPad simulator on iOS 18.2 takes 0.4 to 0.9 s with the same code, so this is probably the iOS 26 simulator's rendering. It needs a real iPhone, and is on the device list.
2. **Pen-up during a save (fixed, #586).** The page save, 500 ms after the last stroke, held the page editor for about 15 to 19 ms, and a pen-up waited for it. The save now holds the editor for 1.3 ms; the core benchmark `pen_up_on_a_full_page` checks it.
3. **The warm-up** costs 240 to 282 ms on this simulator. Since #575 it waits until nobody has touched the screen for 2 s. Since #581 it runs once per process, and not with VoiceOver or Switch Control on.
4. **Background work after the performance notebook is seeded.** The app reads its 50 pages of handwriting for search at about 250 % CPU for about 90 s. This goes to the smart-notes work.

Found while measuring and fixed:
- **A page turn in split view re-evaluated both editors** (#572). The tabs' save set the split ratio again.
- **Every VoiceOver read of a page laid out its text boxes again**, about 70 ms per read on the welcome notebook (#573).

## Changing a budget

A budget changes only with the owner's approval, in its own pull request, with the measurement that shows why.
