# Measuring

How the numbers behind the budgets in [budgets.md](budgets.md) are taken. Every run uses the same content: the
**performance notebook**, 50 A4 pages with about 190 handwritten words each, made by the core
(`Library::seed_perf_notebook`) the first time a debug build starts with the flag below.

Simulator and emulator numbers are a baseline to compare against; they render on the Mac. The budgets are met
when the numbers hold on the reference devices: an iPad with Apple Pencil, an iPhone, an Android tablet with a pen,
an Android phone and a HarmonyOS tablet.

## What is measured

| Number | Apple | Android | HarmonyOS |
|---|---|---|---|
| Ink latency: touch event to the frame that shows the wet ink | `FrameClock`: `UITouch.timestamp` to the display link's `targetTimestamp` of the frame that carries the change | `PerfFrames`: `MotionEvent.eventTime` to the front-buffered layer drawn | Not yet: needs a device |
| Hitches while scrolling and zooming | UIKit's scrolling signposts (`XCTOSSignpostMetric.scrollingAndDecelerationMetric`: hitch time ratio) and `FrameClock` (frames later than 1.5 refresh intervals) | `dumpsys gfxinfo` (janky frames, frame time percentiles) and `PerfFrames` (frames over their deadline) | SmartPerf on a device |
| Open notebook | signpost interval `open notebook`, to the first frame of the editor | trace section `open notebook` | trace `open notebook` |
| Go to page | signpost interval `go to page`, to the first frame of that page | trace section `go to page` | not yet |
| Back | signpost interval `back`, from the tap to the first frame of the library | trace section `back` | not yet |
| Touch model call | `cargo test --release -p inkstead-core --test touch_recordings -- --nocapture` | same | same |
| Wet ink per event | `cargo test --release -p inkstead-core --test wet_ink -- --nocapture` | same | same |

The app's own numbers go to the log while the flag `perf.frames` is set: Apple under subsystem `org.inkstead.app`,
category `perf` (`log stream --predicate 'subsystem == "org.inkstead.app" AND category == "perf"'`), Android under
logcat tag `InksteadPerf`, HarmonyOS under hilog tag `InksteadPerf`.

## Build configuration

Budget numbers come from a Release build (on Apple `-configuration Release`, on Android a release or benchmark build
type). A Debug build runs unoptimized Swift and Kotlin: on the iPad simulator SwiftUI alone spent about a second of
main-thread time building the library and editor at launch in Debug. Debug numbers only compare one change with the
next on the same build.

On Apple, a Release build made with `xcodebuild build -scheme Inkstead` is instrumented for code coverage, because
the scheme's test action gathers coverage: the binary carries `__llvm_prf_*` counters (214 MB instead of 160 MB on the
simulator) and every function of the app counts its calls. The archive for TestFlight is not instrumented. Turn it off
for measuring, so the numbers match what testers run:

```sh
cd apple
xcodebuild build -project Inkstead.xcodeproj -scheme Inkstead -configuration Release \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M2)' -derivedDataPath build/DerivedDataReleaseNoCov \
  CLANG_COVERAGE_MAPPING=NO CLANG_ENABLE_CODE_COVERAGE=NO
size -arch arm64 -m build/DerivedDataReleaseNoCov/Build/Products/Release-iphonesimulator/Inkstead.app/Inkstead | grep -c llvm_prf   # 0
```

With `-perf.frames` the app logs the launch under the `perf` category: `first frame N ms after launch` when the first
frame starts, and `first screen shown N ms after launch` when the frame after it starts, which is when the first screen
is on the display. The app counts a launch as stuck when it ends within 10 seconds, and opens in safe mode after two (no
tabs restored); leave at least 12 seconds between cold starts.

On Android the launch extras (the performance notebook, the frame counter and the others below) work only in a debug
build: any app can start Inkstead's main activity and send them. Since 30 November 2026 that also holds for the release
build made for measuring, which used to answer them:

```sh
cd android
./gradlew assembleRelease -Pinkstead.signReleaseWithDebugKey=true -Pinkstead.perfHooks=true
adb install -r app/build/outputs/apk/release/app-release.apk
adb shell am start -n org.inkstead.app/.MainActivity
```

Make the performance notebook in the debug build first. The release build has no `InksteadPerf` frame and ink numbers.
`am start -W`, `dumpsys gfxinfo` and Perfetto don't need the extras. The extras are read through `DebugExtras`
(`perf/DebugExtras.kt`); `tools/design/check_android_launch_extras.py` fails when one is read another way.

Signed with the debug key, it installs over the debug build and keeps the library. Such a build is also profileable
from the shell, so argent's `native-profiler-start` (Perfetto) gets stacks from it. To measure as a store install does,
compile it with its baseline profile first: `adb shell cmd package compile -f -m speed-profile org.inkstead.app`.
Never ship either property.

## Input for frame numbers

Frame and hitch numbers must come from real touch input: a device, or a simulator or emulator driven by argent
(`gesture-swipe`, `gesture-custom`), which injects touches the way the system does. XCUITest's own gestures
(`press(forDuration:thenDragTo:)`, `pinch`) query the app's accessibility tree before and during each gesture, and
each query holds the app's main thread for about 170 ms on the editor; the frame counter then shows hitches that a
person never sees. `PerfUITests` therefore reports the signpost intervals (open notebook, back, go to page) and the
clock, not frames.

## Running it

**Apple** (iPad and iPhone simulators, or a device):

```sh
cd apple
xcodebuild test -project Inkstead.xcodeproj -scheme Inkstead -jobs 4 \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M2)' \
  -only-testing:InksteadUITests/PerfUITests -resultBundlePath build/perf.xcresult
```

The results show in Xcode's test report for each test; on a device, also record a trace in Instruments with the
Animation Hitches template while drawing with the pencil.

**Android** (emulator or device, debug build installed):

```sh
tools/perf/android-baseline.sh [serial]
```

The window's frames (`dumpsys gfxinfo`, `PerfFrames`) do not include the page: on Android the page is drawn
in a SurfaceView (`MultiBufferedLayer`, the front-buffered renderer's dry layer). Count the page's own frames
with SurfaceFlinger: find the layer with `adb shell dumpsys SurfaceFlinger --list | grep MultiBufferedLayer`,
clear it with `--latency-clear "MultiBufferedLayer#N"` before a gesture and read the present times with
`--latency "MultiBufferedLayer#N"` after it. Two traps on the emulator: on a fresh library Draw with finger is
on, so finger swipes write instead of scrolling (turn it off in the editor bar first), and argent's
`gesture-pinch` does not zoom; a two-finger `gesture-custom` does. Boot the emulator with the host's GPU for frame
numbers: `emulator -avd Inkstead_Tablet -gpu host`. argent's `boot-device` starts it with `-gpu auto -feature -Vulkan`,
which on this Mac gave window frames of 1 to 5 s at a load under 10 (24 November 2026). Wait until the emulator is
idle after installing a build (`adb shell top`) before measuring.

**HarmonyOS** (a device; there is no emulator for phone or tablet outside China):

```sh
hdc shell aa start -a EntryAbility -b org.inkstead.app --pb demo.perf true
```

then record with SmartPerf or `hitrace` while scrolling, writing and going back.

## Cold start phases (#258)

A launch trace shows these phases on every platform: signposts under Points of Interest on iPad and iPhone
(Instruments, App Launch template), trace sections on Android (Perfetto, `am start -W` for the total) and hiTrace
sections on HarmonyOS (SmartPerf).

| Phase | iPad and iPhone | Android | HarmonyOS |
|---|---|---|---|
| App set-up before the first screen | `launch: app init` | (Application.onCreate) | `launch: page setup` |
| The core opens the library | `launch: load library`, `launch: open library` | `launch: open library` | inside `launch: page setup` |
| The first frame | `launch: first frame` (event) | `launch: first frame` | `launch: first frame` |
| Work that waited for the screen | `launch: deferred work` | `launch: deferred work` | `launch: deferred work` |

The deferred work starts 3 s after the first frame (`StartupGate`): loading the local AI models and the system model
and updating the AI index (`launch: ai models`), the titles for Spotlight or system search (`launch: spotlight titles`,
`launch: system search titles`) and, on iPad, emptying old trash (`launch: purge trash`). None of it should show
before `launch: first frame`.

## Playback on Android (Phase 5 late frames, 28 Nov 2026)

Debug build, `--ez demo.perf true` (the performance notebook with its 90 s "Performance recording"), 20 s of playback
on page 1, `dumpsys gfxinfo` reset before and read after, 3 runs each. "Before" is `--ez perf.playerEveryFrame true`
(every reader follows every player tick), "after" is the default.

| Emulator | Slow UI-thread frames, before | after | Frames in 20 s |
|---|---|---|---|
| Inkstead_Phone | 75 / 22 / 14 (median 22) | 24 / 9 / 9 (median 9) | ~600 both (p50 17 ms, p90 32 ms) |
| Inkstead_Tablet | 121 / 84 / 39 (median 84) | 11 / 7 / 3 (median 7) | ~130 both (p50 250 → 200 ms) |

The window still draws each tick, because the player's timeline moves on purpose. Both emulators are bound by the GPU
(the tablet's 4K emulator draws about 7 frames a second), so frame times count only on a real device ("Before release").

## Flags

| Flag | Apple launch argument | Android extra | HarmonyOS parameter |
|---|---|---|---|
| Make the performance notebook | `-demo.perf` | `--ez demo.perf true` | `--pb demo.perf true` |
| Frame and ink latency counters | `-perf.frames` | `--ez perf.frames true` | (trace sections are always on) |
| Record touches | `-touch.record` | `--ez touch.record true` | `--pb touch.record true` |
| Open the performance notebook three times, 3 s apart, after the launch's deferred work (no test tool reading the screen, #183) | `-perf.openCycle` | — | — |
| Leave out the editor warm-up after launch (to compare the first open with and without it, #183) | `-perf.noWarmEditor` | — | — |
| The core's wet-ink path (#182) | (always) | (always) | `--pb coreWetInk true` or `false`; kept until set again |

All of them are read only in debug builds, except two of Apple's: release builds also read `-perf.frames` and
`-perf.noWarmEditor`, however the app is started. `-demo.perf` and `-perf.openCycle` write to or open the library,
so a release build ignores them: measure a release build without test options, on a performance notebook made
beforehand by a Debug run of the same commit, or with a profiling scheme ([budgets.md](budgets.md), Apple Release
numbers).
