# Crash reports (M9, PLT-14)

Crash reports stay on the device until the person says they may go. The core
(`inkstead-core/src/crash/`) keeps them, cleans every text in them and sends
them; the apps catch the crashes and ask. No Sentry SDK and no tracking SDK:
the envelope is built by hand.

## Settings

Kept by each app on its own device (never synced):

| Key | Values | Default |
|---|---|---|
| `privacy.crashReports` | `never`, `ask`, `always` | `ask` |
| `privacy.crashReports.endpoint` | `inkstead`, `mailto:<address>` (empty address uses the build's `INKSTEAD_CRASH_EMAIL`, if set), or a DSN `https://<key>@<host>/<project>` | `inkstead` |

Anything unknown reads as `ask` and `inkstead`, so a damaged value never
sends on its own. With `ask`, a report goes only after a tap on Send. With
`always` and email, the app still asks, since the mail app has to open.

The Inkstead server's DSN and the default email address come from the build
(`INKSTEAD_CRASH_DSN`, `INKSTEAD_CRASH_EMAIL`). Neither has a hardcoded
fallback: when `INKSTEAD_CRASH_DSN` is unset, Send needs an email address
or a custom server; when `INKSTEAD_CRASH_EMAIL` is unset, email requires an
explicit `mailto:<address>` recipient.

## The folder

`<app cache>/crash-reports/` (iPad: Caches, Android: `cacheDir`, HarmonyOS:
`cacheDir`). Not in the library, not synced, not backed up.

```text
<created ms>-<n>.json   one report each, format inkstead-crash/1; at most 5, oldest dropped first
pending-<ms>.txt        a crash caught while the core couldn't take it; the next launch hands it over
log.txt, log.prev.txt   this run's and the last run's log: "+12.345s event CODE", 50 lines
launch.json             {"startedMs", "settled", "earlyCrashes"} for safe mode
```

Everything together stays under 5 MB.

## What a report holds

App version, channel (`appstore`, `testflight`, `play`, `fdroid`,
`appgallery`, `github`, `dev`; on Android the store that installed the app,
since one build serves them all), OS and version, device model, total memory, the kind
(`rust-panic`, `swift-exception`, `signal`, `metrickit`, `kotlin-exception`,
`exit-info`, `anr`, `arkts-error`, `app-crash`, `app-freeze`), the exception
type and message, up to 120 stack frames, the binaries those frames point into
(see "Debug ids" below), the last 50 log lines and the error codes in them
(UI-17), and whether it came within 10 seconds of launch.

Log lines are an event name (letters, digits, `.`, `_`, `-`, `:`; cut at
anything else) and an error code (`SYNC-003`); no other text can go in.

Messages and frames are cleaned by `crash::scrub` before they are stored:

- text in double quotes (straight, curly, guillemets) becomes `<text>`, or
  `<path:xxxxxxxx>` when it is a path;
- paths, also with spaces, become `<path:xxxxxxxx>` (eight hex digits of
  their BLAKE3 hash); a source file of ours keeps its name and line
  (`library.rs:120:5`);
- web addresses become `<url>`, email addresses `<email>`;
- identifiers become `<id>`: 16 or more letters and digits with at least two
  digits (ULIDs, UUIDs, hashes, keys) and Inkstead's prefixed ids (`d-01J…`).
  Hex addresses (`0x…`) and mangled symbols (`$s…`, `_ZN…`, `_R…`) stay, the
  server needs them to symbolicate.

Image lines (below) are taken out of the frames before this cleaning, and
only when every field holds what an id, an address or a base name can hold;
any other line that starts with `image ` is dropped.

There is no user, no device id, no server name and no IP address in the
event. The test `crash::tests::a_report_has_no_content_no_file_names_and_no_identifiers`
writes marked names and content into a test library and checks that none of
it reaches the view, the envelope, the email or the stored file.

## Sending

A Sentry-protocol envelope (GlitchTip speaks it) to
`<scheme>://<host>/api/<project>/envelope/` with
`X-Sentry-Auth: Sentry sentry_version=7, sentry_key=<key>, sentry_client=inkstead-core/<version>`.
The event's `event_id` is random per report. A report is deleted once the
server took it; a failure keeps it for the next try. View shows the event
JSON, exactly what is sent. By email the same JSON is the body.

The server should not store IP addresses (GlitchTip: turn off storing the
client IP) and keeps events 90 days.

## Safe mode

`launch_begin` at every launch reads `launch.json`: a last launch that never
settled counts as an early crash. Two in a row start this launch in safe
mode: no tab restore, no AI, sync paused for the run. `launch_settled` is
called after 10 seconds, or when the app leaves the screen sooner, and resets
the count.

UI tests with an injected crash: on iPad `SafeModeUITests` launches the app
twice with `-crash.injectAtLaunch` (debug builds only), where it crashes for
real a second after launch, and checks that the third launch opens in safe
mode with the prompt (it needs the core linked). On Android `SafeModeTest`
(instrumented, with the core) runs the launch steps three times in the test's
process with an injected exception through the app's own handler; only the
system's handler, which would end the test, is left out. HarmonyOS has no UI
test yet: it needs a device.

## Per platform

- iPad: `NSSetUncaughtExceptionHandler` and handlers for SIGABRT, SIGSEGV,
  SIGBUS, SIGILL, SIGTRAP (Swift traps) and SIGFPE that write a pending file
  with `backtrace_symbols_fd`, then let the system end the app; MetricKit
  crash and hang diagnostics on a later launch.
- Android: a default uncaught exception handler that writes a pending file;
  `ApplicationExitInfo` (Android 11+) for native crashes and ANRs of earlier
  runs (only the main thread of an ANR trace). The same in Play and F-Droid.
  Android 10 has no exit reasons, so there the core installs its own handler
  for SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT and SIGTRAP when the app hands
  it the folder (`crash/signals.rs`): it writes `pending-native.txt` (the
  signal, the fault address, up to 64 frames as `#00 pc 0x1234
  libinkstead_ffi.so (symbol+16)`, addresses relative to their library),
  allocating nothing, then puts back the handler it found (ART's chain,
  ending in debuggerd), so the system's tombstone is written as before. Our
  own code, no Breakpad or Crashpad. Freezes on Android 10: a watchdog thread
  (`crash/AnrWatchdog.kt`) posts a tick to the main thread; when it hasn't run
  after 5 seconds (uptime, so a sleeping device doesn't count, and not while a
  debugger holds the app) it writes a pending file of kind `anr` with the main
  thread's stack, offered on the next launch like a crash and sent with level
  `error`. One report per freeze: it checks again once the main thread
  answers.
- HarmonyOS: `errorManager.on('error')` for ArkTS errors; `hiAppEvent`
  `APP_CRASH` (native crashes; ArkTS ones come from errorManager) and
  `APP_FREEZE`, delivered on the next launch. Not the AGC Crash service.
- Rust panics, on every platform: the core's panic hook writes the report
  before the default hook runs.

## Crashes of the widgets

Each report says which process it came from: the kind can carry a prefix
(`widgets:signal`), which the event turns into the tag `process` (`app`
when there is none) and leaves out of the platform.

- iPad: the widget extension installs the same exception and signal
  handlers as the app (`InksteadWidgets/Shared/CrashShared.swift`, compiled
  into both), with kind `widgets:swift-exception` or `widgets:signal`, and
  writes into the app group's caches,
  `<group.org.inkstead.app>/Library/Caches/crash-reports/` (not backed up).
  The app's next launch hands those files to the core with its own; the
  prompt then offers them like any report. A widget crash is never early:
  it says nothing about the app's launch and doesn't count towards safe
  mode. There is no share extension yet; one would install the handlers the
  same way with `process: "share"`.
- Android: the capture widget is an `AppWidgetProvider` in the app's own
  process, and `Application.onCreate` installs the handler before any
  component runs, so its crashes are the app's (no prefix).
- HarmonyOS: the service card (`CaptureFormAbility`) runs in its own
  process, `org.inkstead.app:form`, where errorManager isn't watching. Its
  crashes, ArkTS errors included, come through `hiAppEvent` `APP_CRASH` on
  the app's next launch, with kind `widgets:app-crash` (`processPrefix` in
  `CrashModel.ets` reads `process_name`).

## Symbols per release

Reports carry raw frames: addresses, mangled names, R8's short names. To
read them later, every release keeps its symbols in a private folder,
`${INKSTEAD_SYMBOLS_DIR:-~/Inkstead-symbols}/<platform>/<version>-<build>/`,
outside the repository, for as long as that version is in use:

| Platform | Script | Kept |
|---|---|---|
| iPad | `apple/scripts/collect-symbols.sh <archive>` | every `.dSYM` of the archive (app with the core inside, widgets) and their UUIDs |
| Android | `android/scripts/collect-symbols.sh` after `assembleRelease` (one build for every store) | R8's `mapping.txt`, the native libraries before stripping, `native-debug-symbols.zip` |
| HarmonyOS | `harmony/scripts/collect-symbols.sh` after `assembleHap` | hvigor's `sourceMaps.map` (ArkTS), `libinkstead_ohos.so` before stripping |

The core's frames get file and line only when it was built with line tables
(`CARGO_PROFILE_RELEASE_DEBUG=line-tables-only` before the core's build
script); without them a frame still has its function.

Each script ends with `tools/symbols/upload.sh`, which uploads the folder to
the crash server when `INKSTEAD_SYMBOLS_URL`, `INKSTEAD_SYMBOLS_TOKEN`,
`INKSTEAD_SYMBOLS_ORG` and `INKSTEAD_SYMBOLS_PROJECT` are all set, and does
nothing else otherwise. It speaks the API of sentry-cli's older commands,
which GlitchTip implements, with curl alone: debug files and R8 mappings
(as `proguard/<uuid>.txt`) to `files/dsyms/`, source maps as files of the
release `inkstead@<version>`.

Each collect script also writes `debug-ids.txt`: every kept file's id in
the same image-line form the reports use, from `tools/symbols/debug_id.py`
(Mach-O UUIDs, ELF debug ids from GNU build ids, the R8 mapping's UUID, the
source maps' id). `upload.sh` prints it and files the mapping under that
UUID. The core's tests and `debug_id.py --self-test` check the two compute
the same ids.

Without a server the files are read locally: `atos -o <dSYM> -l <load
address> <address>` on iPad, R8's `retrace mapping.txt` and
`llvm-symbolizer -e <lib.so> <pc>` (or `ndk-stack`) on Android, DevEco's
`hstack` with the source maps and the library on HarmonyOS.

## Debug ids (`debug_meta`)

So a GlitchTip or Sentry server can turn frames back by itself, each event
carries `debug_meta.images`: the binaries of the crashed process that are
ours (not the system's), with the id the kept symbols are filed under and,
where known, where they were loaded in that run. A debug id is the same on
every device that runs the release; load addresses change every run. Neither
says anything about the person.

The apps put them among the frames as lines (`crash/images.rs`), so the
pending files written while a process dies carry them as they are:

```text
image type=macho debug_id=<UUID> addr=0x104a28000 size=0x2c4000 arch=arm64 file=Inkstead
image type=elf code_id=<GNU build id> addr=0x7a1c000000 size=0x1d000 file=libinkstead_ffi.so
image type=proguard uuid=<UUID of R8's mapping>
image type=sourcemap release=1.0.0+12 file=entry
```

| Platform | Images | Frames |
|---|---|---|
| iPad (app and widget extension) | the Mach-O UUID, load address and size of each binary in the app's bundle, read from dyld at launch (`CrashImages` in `CrashShared.swift`) and written after the frames by the signal and exception handlers; MetricKit's `binaryUUID` and load address per frame (size unknown) | absolute addresses (`backtrace_symbols`, `callStackSymbols`) |
| Android | the core's libraries with their GNU build ids and load addresses (`dl_iterate_phdr` in the core, for panics and Android 10's signal handler); the R8 mapping's UUID for Kotlin crashes and ANRs | relative to their library (`#00 pc 0x1a2b libinkstead_ffi.so`), placed by the image; Kotlin frames as class, method and line for the mapping |
| HarmonyOS | the core's library as above; `hiAppEvent`'s `buildId` per native frame (no load address: `addr_mode: rel:N`); the release's source-map id for ArkTS frames | native frames relative to their library; ArkTS frames as file, line and column |
| Every platform | Rust panics: the binaries of the process from the core, and when the standard backtrace names no function (a stripped release core) the raw frames from the unwinder, relative to their binary | |

- ELF debug ids follow Sentry: the first 16 bytes of the GNU build id as a
  little-endian GUID. The core's libraries are linked with
  `--build-id=sha1` (`build.rs` of `inkstead-ffi` and `inkstead-ohos`); the
  linker gives them none otherwise.
- The R8 mapping's UUID is sentry-cli's (version 5 over the mapping's
  content). The release build computes it after R8 (`inksteadProguardUuid*`
  in `app/build.gradle.kts`) and puts it into the APK as
  `assets/inkstead/proguard-uuid.txt`; it is deterministic, so a
  reproducible F-Droid build stays reproducible.
- hvigor's `sourceMaps.map` (one map per ArkTS file) is not a source map a
  server reads by debug id, so its id names the release instead: SHA-256
  over `inkstead-arkts:<version>+<code>`, the first 16 bytes as a version-8
  UUID. The collect script keeps and uploads the maps under that id; the
  server can't apply hvigor's format by itself, but the id says which maps a
  report needs.
- Tested against a local mock server that reads the envelope as a server
  would (header, item length, image and frame fields, `addr_mode` pointing at
  an image); that a real GlitchTip symbolicates with them is not tested yet.

## Store privacy forms

Reports go only with consent, hold nothing that identifies the person or
the device, and no SDK or tracker is in any build. What that means in each
store's form:

- App Store privacy label: Diagnostics, "Crash Data" and "Performance Data"
  (MetricKit hangs), collected, not linked to the person, not used for
  tracking, for App Functionality. The privacy manifest says the same
  (`apple/Inkstead/Resources/PrivacyInfo.xcprivacy`: `NSPrivacyTracking`
  false, no tracking domains, `CrashData` and `PerformanceData` with
  `Linked` and `Tracking` false), with the required reasons for
  UserDefaults (CA92.1, 1C8F.1), file dates (C617.1), free space (E174.1)
  and the system clock (35F9.1). The widget extension has its own manifest
  that collects nothing. Inkstead Sync's "User ID" and "Purchase History"
  join both when Inkstead Sync ships.
- Google Play Data safety: "App info and performance": "Crash logs" and
  "Diagnostics" (ANRs) collected, optional (the person chooses), not
  shared, not processed ephemerally, for App functionality and Analytics
  (how the app performs); encrypted in transit (the built-in server is
  HTTPS); deletion: reports can be deleted on the device before they go,
  and the server keeps them 90 days with nothing to tie one to a person.
  Android ships one build for every store (PLT-03); the server is built in
  only when the core is built with `INKSTEAD_CRASH_DSN`. F-Droid builds the
  same source itself, so whether its APK has the built-in server depends on
  its recipe setting that variable; without it, email or the person's own
  server only. The crash server is open source, so no anti-feature applies
  either way. The report's channel names the installing store.
- Huawei AppGallery: in the app's privacy information, crash logs and
  freeze logs collected, optional, not shared, no third-party SDK (not the
  AGC Crash service); the privacy statement names them. No permission
  beyond `ohos.permission.INTERNET`.
