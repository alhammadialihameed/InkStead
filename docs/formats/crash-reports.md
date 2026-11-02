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
- HarmonyOS: `errorManager.on('error')` for ArkTS errors; `hiAppEvent`
  `APP_CRASH` (native crashes; ArkTS ones come from errorManager) and
  `APP_FREEZE`, delivered on the next launch. Not the AGC Crash service.
- Rust panics, on every platform: the core's panic hook writes the report
  before the default hook runs.
