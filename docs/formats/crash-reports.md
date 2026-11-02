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
| `privacy.crashReports.endpoint` | `inkstead`, `mailto:<address>` (empty address: `crashes@inkstead.app`), or a DSN `https://<key>@<host>/<project>` | `inkstead` |

Anything unknown reads as `ask` and `inkstead`, so a damaged value never
sends on its own. With `ask`, a report goes only after a tap on Send. With
`always` and email, the app still asks, since the mail app has to open.

The Inkstead server's DSN and the email address come from the build
(`INKSTEAD_CRASH_DSN`, `INKSTEAD_CRASH_EMAIL`). Development builds have no
DSN: Send then needs email or a custom server.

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
`appgallery`, `dev`), OS and version, device model, total memory, the kind
(`rust-panic`, `swift-exception`, `signal`, `metrickit`, `kotlin-exception`,
`exit-info`, `arkts-error`, `app-crash`, `app-freeze`), the exception type and
message, up to 120 stack frames, the last 50 log lines and the error codes in
them (UI-17), and whether it came within 10 seconds of launch.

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
  own code, no Breakpad or Crashpad. ANRs on Android 10 stay uncaught: they
  need the system's trace, which only `ApplicationExitInfo` hands over.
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
| Android | `android/scripts/collect-symbols.sh play` (or `fdroid`) after `assembleRelease` | R8's `mapping.txt`, the native libraries before stripping, `native-debug-symbols.zip` |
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

Until the events carry `debug_meta` (image UUIDs and load addresses, the
R8 mapping's UUID), a server can't match frames to these files by itself;
read them locally: `atos -o <dSYM> -l <load address> <address>` on iPad,
R8's `retrace mapping.txt` and `llvm-symbolizer -e <lib.so> <pc>` (or
`ndk-stack`) on Android, DevEco's `hstack` with the source maps and the
library on HarmonyOS.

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
  The F-Droid build has no built-in server (its build sets no
  `INKSTEAD_CRASH_DSN`): email or the person's own server only, and no
  anti-feature applies.
- Huawei AppGallery: in the app's privacy information, crash logs and
  freeze logs collected, optional, not shared, no third-party SDK (not the
  AGC Crash service); the privacy statement names them. No permission
  beyond `ohos.permission.INTERNET`.
