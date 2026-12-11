# 10: Platforms

What differs per platform and what must be identical everywhere: minimum OS versions, devices and pens, platform-specific capabilities, feature parity, files, widgets, sharing, phones, desktop, builds, publishing, older Huawei tablets, privacy labels and crash reporting.

The ground rule from [00-overview.md](00-overview.md): anyone can move between iPad, Android and HarmonyOS at any time. No feature and no format is tied to one platform. This file makes that rule testable.

Background: older Huawei tablets (HarmonyOS 2 to 4) run Android apps from AppGallery; new tablets on HarmonyOS NEXT do not. So Inkstead builds a separate ArkTS app for HarmonyOS NEXT and also ships the Android app to older Huawei tablets. Flutter was considered; we chose fully native UI on a shared Rust core instead (see [ARCHITECTURE.md](../../ARCHITECTURE.md)).

## Contents

- [Basics](#basics)
  - [PLT-01 Minimum OS versions](#plt-01-minimum-os-versions)
  - [PLT-02 Devices and pens](#plt-02-devices-and-pens)
  - [PLT-03 Feature parity and platform-specific capabilities](#plt-03-feature-parity-and-platform-specific-capabilities)
  - [Feature parity matrix](#feature-parity-matrix)
- [System integration](#system-integration)
  - [PLT-04 Files integration](#plt-04-files-integration)
  - [PLT-05 Widgets and shortcuts](#plt-05-widgets-and-shortcuts)
  - [PLT-06 Sharing and share extensions](#plt-06-sharing-and-share-extensions)
- [Form factors](#form-factors)
  - [PLT-07 Phone versions](#plt-07-phone-versions)
  - [PLT-08 Desktop later](#plt-08-desktop-later)
  - [PLT-09 Older Huawei tablets via the Android APK](#plt-09-older-huawei-tablets-via-the-android-apk)
- [Build and release](#build-and-release)
  - [PLT-10 Builds and CI per platform](#plt-10-builds-and-ci-per-platform)
  - [PLT-11 Publishing and signing](#plt-11-publishing-and-signing)
  - [PLT-12 Versions and rollout](#plt-12-versions-and-rollout)
- [Privacy and quality](#privacy-and-quality)
  - [PLT-13 Privacy labels and permissions](#plt-13-privacy-labels-and-permissions)
  - [PLT-14 Crash reporting without tracking](#plt-14-crash-reporting-without-tracking)
- [Decisions](#decisions)

---

## Basics

### PLT-01 Minimum OS versions

**Goal:** a clear floor per platform, low enough to reach most pen tablets and high enough to use modern APIs.
**Milestone:** M0 (set), M9 (review before launch)

**Behavior**
1. Each platform has a minimum version and a target version (the latest SDK).
2. Versions:

| Platform | Minimum | Target SDK | Why |
|---|---|---|---|
| iPadOS and iOS | iPadOS 18 | Latest Xcode and SDK (iPadOS 27 in fall 2026) | Covers three major versions at a 2027 launch (18, 26, 27). Gives us `@Observable` (17+), `.inspector` (17+), `ContentUnavailableView` (17+), Apple Pencil Pro squeeze and barrel roll (`UIPencilInteraction` squeeze and `UITouch.rollAngle`, 17.5+) and String Catalogs. iPadOS 18 runs on every iPad with an A12 or newer plus the 7th-generation iPad, so on every Pencil-capable iPad from the last seven years. |
| Android | Android 10 (API 29) | API 36 (what Google Play requires in 2026) | Front-buffer rendering (`androidx.graphics` lowlatency) only works well from API 29. Older Huawei tablets on HarmonyOS 2 are based on Android 10; BOOX tablets run Android 11 to 13. Going lower costs a lot of work for very few pen tablets. |
| HarmonyOS NEXT | HarmonyOS 5.0.0 (API 12) | Latest HarmonyOS SDK | API 12 is the first public HarmonyOS NEXT release, and every NEXT device supports it. Newer APIs go behind `canIUse('SystemCapability.…')` with a fallback. |

3. A newer API may only be used behind an availability check (`if #available` on iPad, `Build.VERSION.SDK_INT` on Android, `canIUse` on HarmonyOS) with an equivalent fallback, so the feature works on every supported version.
4. Every year after the major OS release (September/June) we review the floor. It only goes up in a major Inkstead version, announced in the app at least three months ahead.

**Settings:** none for users.

**Edge cases:**
- Device below the floor: the store doesn't offer the app. An APK install on Android gets a clear system message.
- A device that falls below a future floor: the last compatible version keeps working, and the stores deliver it automatically (App Store "last compatible version"; Play does this on its own). Sync keeps working as long as the protocol is compatible (PLT-12).
- RTL: every supported version handles per-app language and RTL (iPadOS 18 yes; Android 13+ per-app language through the system, Android 10 to 12 through AppCompat; HarmonyOS API 12 yes).

**Data:** in the build files: `IPHONEOS_DEPLOYMENT_TARGET = 18.0` in the Xcode project, `minSdk = 29` and `targetSdk = 36` in `android/app/build.gradle.kts`, `compatibleSdkVersion` and `targetSdkVersion` in `harmony/build-profile.json5`.

**Platform notes**
- iPad: deployment target 18.0. On iPadOS 26 and later the app gets Liquid Glass and the new windowing system automatically, as long as we use system components.
- Android: `minSdk 29`, `targetSdk 36`, `compileSdk` latest. No dependency on Google Play services, Firebase or ML Kit, so one build serves Google Play, F-Droid, BOOX and Huawei (PLT-03).
- HarmonyOS: `compatibleSdkVersion "5.0.0(12)"`, `targetSdkVersion` latest. Every API above 12 goes behind `canIUse`.

**Done when:**
- The app builds and all UI tests pass on the minimum and the latest version of each platform (simulator/emulator in CI; HarmonyOS on a real device).
- A lint rule blocks APIs above the floor without an availability check (Xcode warnings as errors, Android Lint `NewApi` as error, ArkTS Code Linter with the SDK check).

### PLT-02 Devices and pens

**Goal:** record which tablets and pens we support, what each pen can do, and which devices we test on.
**Milestone:** M1 (pen support), M9 (full list and device lab)

**Behavior**
1. Inkstead supports any pen the platform reports as a stylus. The app reads capabilities (pressure, tilt, hover, buttons) from the input itself; there is no allowlist of pens.
2. Pens and their capabilities:

| Pen | Platform | Pressure | Tilt | Hover | Extras | Notes |
|---|---|---|---|---|---|---|
| Apple Pencil (1st gen) | iPad | yes | yes | no | none | No double tap. |
| Apple Pencil (2nd gen) | iPad | yes | yes | yes (M2 iPad Pro and later) | double tap | |
| Apple Pencil (USB-C) | iPad | no | yes | yes (M2+ models) | none | No pressure, so the app uses speed or a fixed width (see 01). |
| Apple Pencil Pro | iPad | yes | yes | yes | squeeze, double tap, barrel roll, haptics | |
| Logitech Crayon | iPad | no | yes | no | none | Behaves like an Apple Pencil without pressure. |
| Samsung S Pen (Tab S series, Galaxy S Ultra) | Android | yes | yes | yes | side button | Wacom EMR, no battery. |
| Lenovo Precision Pen 2/3, Tab Pen Plus | Android | yes | yes (Pen 3) | yes | buttons | |
| Xiaomi Smart Pen (1st/2nd gen), Focus Pen | Android | yes | yes | yes | buttons | |
| OnePlus Stylo, Honor Magic-Pencil | Android | yes | yes | varies | buttons | |
| USI 2.0 pens | Android (and ChromeOS) | yes | yes | yes | button, sometimes eraser end | |
| Huawei M-Pencil (2nd/3rd gen, Pro) | HarmonyOS NEXT and Android (older Huawei) | yes | yes | varies | double tap | |
| BOOX pen (Pen Plus, Pen2 Pro, InkSense) | Android (BOOX) | yes | varies | yes | button, sometimes eraser end | Wacom EMR. |
| Finger | all | no | no | no | | Only when finger drawing is on (UI-19). |

3. Every pen feature has an equivalent action without that hardware (PLT-03). No double tap means a toolbar button. No squeeze means long-pressing the pen button or a Quick palette button.
4. Device lab (reference devices for tests and latency measurements):

| Class | iPad | Android | HarmonyOS |
|---|---|---|---|
| Entry | iPad (A16) with Pencil USB-C | Samsung Galaxy Tab S9 FE or S10 FE | Huawei MatePad 11.5 (NEXT) |
| Mid | iPad Air (M2 or later) with Pencil Pro | Xiaomi Pad 7, Lenovo Tab P12 | Huawei MatePad Air |
| Top | iPad Pro (M4 or later) with Pencil Pro | Samsung Galaxy Tab S10 Ultra | Huawei MatePad Pro 13.2 |
| Small | iPad mini (A17 Pro) | n/a | n/a |
| Oldest supported | iPad 7th gen (iPadOS 18) with Pencil 1 | Tablet with Android 10 | Device with API 12 |
| E-ink | n/a | BOOX Note Air or Tab Ultra C | n/a |
| Older Huawei (Android) | n/a | MatePad 11 (2021) or MatePad Pro on HarmonyOS 2 to 4 | n/a |
| Phone | iPhone (newest and oldest supported) | Pixel, Galaxy S Ultra (S Pen) | Huawei Mate or Pura phone (NEXT) |

**Settings:** per-pen settings are in 01 (pressure curve, double-tap action). Here only `pen.detected.<type>`, stored locally, so the app knows which pen controls to show.

**Edge cases:**
- Pen reports pressure 0 or 1 for every point (USB-C Pencil, Crayon, cheap pens): the app switches to "no pressure" automatically and says so once.
- Two inputs at once (rare, for example S Pen and finger): the pen wins, the finger scrolls.
- Eraser end (`TOOL_TYPE_ERASER`): becomes the eraser automatically, whatever tool is selected.
- Pen not paired (Apple Pencil 2/Pro, M-Pencil without Bluetooth): drawing works, extras don't. No error; pen settings just say "Double tap unavailable: pair your pen".

**Data:** per-stroke pen data (pressure, tilt, time) is stored in `.inkj` per the ink format (01 and `docs/ink-format.md`). The pen type is not stored per stroke (privacy and simplicity), but whether the stroke had pressure is (`hasPressure`), so other apps render it correctly.

**Platform notes**
- iPad: `UITouch.type == .pencil`, `force`/`maximumPossibleForce`, `altitudeAngle`, `azimuthAngle(in:)`, `rollAngle` (17.5+), `estimatedProperties` and `coalescedTouches`/`predictedTouches`. Double tap and squeeze via `UIPencilInteraction` (`didReceiveTap`, `didReceiveSqueeze`, `preferredTapAction`, `preferredSqueezeAction`, `UIPencilInteraction.prefersPencilOnlyDrawing`). Hover via `UIHoverGestureRecognizer` with `zOffset` and `altitudeAngle` (16.1+, 16.4+). Haptics via `UICanvasFeedbackGenerator`.
- Android: `MotionEvent.getToolType()` with `TOOL_TYPE_STYLUS` and `TOOL_TYPE_ERASER`, `AXIS_PRESSURE`, `AXIS_TILT`, `AXIS_ORIENTATION`, `AXIS_DISTANCE` (hover), `getHistoricalX/Y` for all intermediate points, `BUTTON_STYLUS_PRIMARY`/`SECONDARY`. Prediction with `androidx.input.motionprediction.MotionEventPredictor`. Rendering with `androidx.ink` and `CanvasFrontBufferedRenderer`. Unbuffered input with `View.requestUnbufferedDispatch`.
- HarmonyOS: `TouchEvent` with `sourceTool === SourceTool.Pen`, `touches[i].pressure`, `tiltX`/`tiltY`. Pen Kit (`@kit.Penkit`) for point prediction and pen events; M-Pencil double tap through the stylus event the system provides (exact API to verify in the SDK version we pick). Rendering in `XComponent` with native code.

**Done when:**
- Every pen in the table is tested on a real device: drawing, pressure and tilt (where present), extra buttons or gestures, and the equivalent action without that hardware.
- Pen latency (touch to visible ink) is measured on every reference device with a 240 fps camera and meets the target from 01.
- A pressure stroke drawn on an iPad with Pencil Pro looks the same on a Galaxy Tab with S Pen and a MatePad with M-Pencil (compare the core's SVG output, zero difference).

### PLT-03 Feature parity and platform-specific capabilities

**Goal:** each platform may use its strengths, but no feature may be locked to one platform. The rule: no feature is platform-specific, only the interaction is.
**Milestone:** M0 (rule and process), every milestone (check)

**Behavior**
1. The rule. A feature is something the user can reach ("switch to the eraser quickly", "open a note from the home screen"). Every feature exists on iPad, Android and HarmonyOS. How you reach it may differ.
2. Platform-specific capabilities are added as an extra path to an existing feature, never the only path. Examples:

| Capability | Platform | Feature | Path on other platforms |
|---|---|---|---|
| Apple Pencil Pro squeeze | iPad | Quick palette at the pen tip | Android: pen side button or long press with the pen. HarmonyOS: M-Pencil double tap (configurable) or a button. Everywhere: Quick palette button. |
| Barrel roll (Pencil Pro) | iPad | Rotate fountain pen and highlighter nib | Tilt/orientation where the pen reports it (`AXIS_ORIENTATION`, `tiltX/Y`); otherwise a configurable fixed angle. |
| Pen hover preview | iPad, Android (S Pen, USI), HarmonyOS (where supported) | Preview of nib and color | Without hover there's no preview, but the toolbar shows the width. This is interaction, not a feature. |
| Scribble (handwriting in text fields) | iPad | Enter text in a search or title field with the pen | Android 14+: system stylus handwriting in text fields. HarmonyOS: system handwriting input or Pen Kit. Everywhere: convert a handwriting block to text (05). |
| Notes role and lock screen note | Android 14+ (`ROLE_NOTES`) | Quick note from the lock screen or pen button | iPad: lock screen widget and Control Center button (PLT-05). HarmonyOS: service widget and shortcut. |
| Handoff | iPad (and iPhone, Mac) | Resume on another device | Everywhere via "resume where you left off" in the sync core (08), which works across all platforms. Handoff is an extra path between Apple devices. |
| App continuity (Continue) and Super Device | HarmonyOS | Resume on another Huawei device | Everywhere via the sync core. |
| Samsung DeX, desktop windows | Android | Mouse and keyboard work in windows | iPad: Stage Manager. HarmonyOS: freeform windows and 2in1. |
| Dynamic color (Material You) | Android | None | Not a feature, only appearance (Q-UI-1). |
| System OCR (Vision, Core Vision Kit) | iPad, HarmonyOS | Text recognition | The default is the core's local OCR (05), for identical results. System OCR may be offered as an option if its output is stored in the same format. Android has no system OCR without Google code: it waits for the core's engine (DOC-13, AUD-12). |

3. Keeping parity:
   - Every feature in this spec has a "Platform notes" section. It describes how, not whether.
   - The feature parity matrix below is the source of truth. A feature is only marked done when all three platform columns say yes.
   - Shared acceptance tests: each feature has scenarios in `docs/acceptance/<ID>.md` in a fixed Given/When/Then format. Each platform implements them as UI tests (XCUITest, Compose UI test/Espresso, HarmonyOS arkxtest/Hypium). CI shows green or red per scenario per platform.
   - Golden files: the core supplies test files (`.inkj`, `.md`, `.pdf.md`). Each platform renders them and the screenshots are compared with a tolerance (for example 0.5% pixel difference for ink).
   - The pull request template asks: "Does this touch a feature? If so, which platforms? Link issues for the other platforms."
   - Exceptions are temporary only. Within a milestone one platform may run ahead (the roadmap lets HarmonyOS trail by one milestone); the matrix then says "planned M…". At the 1.0 release no exceptions remain open.
   - Feature flags in the core (`core/features.toml`): a feature not ready on one platform is switched off there, but its data stays readable and editable by the other platforms. A note using a feature a platform doesn't know yet opens read-only there, never broken.
4. Format parity is stricter than feature parity. The core writes everything that goes into a file. No platform writes its own fields into `.inkj`, `.md`, `book.json` or `.pdf.md`.
5. One Android build (decided 11 December 2026). The same APK and bundle go to Google Play, F-Droid, BOOX and older Huawei tablets. It contains no Google Play services, Firebase, ML Kit or Google's data transport library (`com.google.android.gms`, `com.google.firebase`, `com.google.mlkit`, `com.google.android.datatransport`), not even through another library. There is no build flag or flavor that adds them. What that costs on Android until the core has its own engines:
   - Handwriting recognition (AUD-12): deferred until the core's handwriting engine exists. Handwriting search, "Recognize this page", live math and Math from handwriting stay hidden; Math works with the downloaded math model (AUD-18), and recognized text that syncs in from another device is found and read aloud.
   - Text recognition of scans and pictures (DOC-13): deferred until the core's OCR engine exists. Scans save without text and Recognize text stays hidden. The seam (`PictureReaders`, `NativeOcr`) is ready for it.
   - Document scanner (DOC-01): Inkstead's own camera (CameraX) with the crop fixed in review; no system scanner.
   - System model (AUD-23): none. The local model (llama.cpp in the core), the person's own key and the person's own server work as before.
   - Translate (UI-28): the selection goes to the person's own translation app (`ACTION_PROCESS_TEXT`).

**Settings:** none for users.

**Edge cases:**
- A platform technically can't do something (e-ink doesn't exist on iPad): the feature still exists (the setting is there) without the hardware-specific parts. See UI-10.
- System features outside our app on one platform (Apple Quick Note, Circle to Search): we build no dependency on them.
- RTL: the matrix applies to RTL too; every feature is tested in Arabic on every platform.

**Data:** the matrix lives in this file and, machine-readable, in `docs/parity.yaml`, from which CI builds a report. Acceptance tests in `docs/acceptance/`.

**Platform notes**
- iPad: XCUITest implements the shared scenarios; results go to CI as JUnit XML.
- Android: Compose UI tests and Espresso implement the same scenarios; JUnit XML to CI.
- HarmonyOS: arkxtest (UiTest) and Hypium; results go from the device lab to CI via `hdc`.

**Done when:**
- `checkNoGoogleServices` (android/app/build.gradle.kts) passes: it fails `assemble`, `bundle` and `testDebugUnitTest` when a module of the four groups above is on the release runtime classpath.
- Every feature ID from 01 through 10 is in `docs/parity.yaml` with a status per platform.
- At the 1.0 release every row says yes for iPad, Android and HarmonyOS.
- Every row with a platform-specific capability has a documented and tested equivalent path on the other platforms.
- CI fails a release build if a feature is marked yes in the matrix without a green acceptance test on that platform.

### Feature parity matrix

"yes" means the feature works completely. The last column says where the path to it differs. The columns for older Huawei tablets, BOOX and phones use the Android app, or the iPad/HarmonyOS app in compact layout.

| Area | Feature (IDs) | iPad | Android | HarmonyOS NEXT | Older Huawei (APK) | BOOX (e-ink) | Phone | Interaction differs in |
|---|---|---|---|---|---|---|---|---|
| Pen | Ink with pressure and tilt (01) | yes | yes | yes | yes | yes | yes (finger or pen) | Hardware: no pressure on Pencil USB-C and Crayon |
| Pen | Quick palette at the pen tip (01) | yes | yes | yes | yes | yes | yes | Squeeze (Pencil Pro), side button (S Pen and others), double tap (M-Pencil), button |
| Pen | Double tap to eraser (01) | yes | yes | yes | yes | yes | n/a without pen | Pen gesture or pen button; otherwise a toolbar button |
| Pen | Shape recognition, layers, ruler, tape, laser (01) | yes | yes | yes | yes | yes | yes | None |
| Pages | Notebooks, templates, page overview (02) | yes | yes | yes | yes | yes | yes | None |
| Pages | Infinite whiteboard, objects, diagrams (02) | yes | yes | yes | yes | yes | yes | Smaller screen on phones |
| Markdown | Editor, wikilinks, backlinks, tags, properties (03) | yes | yes | yes | yes | yes | yes | None |
| Markdown | KaTeX, Mermaid, callouts, columns, Bases (03) | yes | yes | yes | yes | yes | yes | None |
| PDF/ePub | PDF annotation, text highlighting, Excerpt Pen (04) | yes | yes | yes | yes | yes | yes | Native PDF engine differs (PDFKit, pdfium, PDF Kit); same result |
| PDF/ePub | ePub reader with highlights (04) | yes | yes | yes | yes | yes | yes | None |
| Audio and AI | Audio with ink sync, voice notes (05) | yes | yes | yes | yes | yes | yes | None |
| Audio and AI | Local transcription, OCR, handwriting recognition (05) | yes | transcription yes; OCR and handwriting deferred until the core engine (AUD-12, DOC-13) | yes | as Android | as Android (slower) | yes | Speed per chip |
| Audio and AI | Local language model, own API key (05) | yes | yes | yes | yes | yes (own key recommended) | yes | Model size per memory |
| Study | Flashcards, quizzes, timer, focus mode (06) | yes | yes | yes | yes | yes | yes | None |
| Productivity | Checklists, reminders, todo.txt, calendar.txt (06) | yes | yes | yes | yes | yes | yes | Notifications via the system |
| Productivity | Presentation mode with screen sharing (06) | yes | yes | yes | yes | no (no second screen) | yes | AirPlay/external display, Cast/HDMI, Huawei Cast+ |
| Library | Library as folder, search, version history (07) | yes | yes | yes | yes | yes | yes | Folder picker differs (PLT-04) |
| Sync | Live sync, QR pairing, Wi-Fi Direct (08) | yes | yes | yes | yes | yes | yes | None |
| Sync | WebDAV, cloud folders, export, encryption (08) | yes | yes | yes | yes | yes | yes | Which cloud folders the system offers |
| Interface | Themes, toolbar, handedness (09) | yes | yes | yes | yes | yes | yes | Toolbar at the bottom on phones |
| Interface | Dutch, English, Arabic with RTL (09) | yes | yes | yes | yes | yes | yes | None |
| Interface | Tabs, side by side (09) | yes | yes | yes | yes | yes | tab overview; no side by side | Phone: compact |
| Interface | Multiple windows (09) | yes | yes | yes | yes | yes (limited) | varies | Split View/Stage Manager, multi-window, floating window |
| Interface | Picture-in-picture (09) | yes | yes | yes | yes | no (e-ink) | yes | None |
| Interface | Eye comfort and e-ink mode (09) | yes | yes | yes | yes | yes (auto) | yes | E-ink mode only really matters on e-ink |
| Interface | Shortcuts, gestures, screen reader (09) | yes | yes | yes | yes | yes | yes | ⌘ or Ctrl; VoiceOver, TalkBack, Screen Reader |
| Platform | Widgets and shortcuts (PLT-05) | yes | yes | yes | yes | yes | yes | WidgetKit, Glance, service widgets |
| Platform | Share to Inkstead (PLT-06) | yes | yes | yes | yes | yes | yes | Share extension, intent, Share Kit |
| Platform | Files app integration (PLT-04) | yes | yes | yes | yes | yes | yes | Files app, SAF, picker |

---

## System integration

### PLT-04 Files integration

**Goal:** the library is a normal folder you can see in the system's files app, and any folder (including an Obsidian vault in a cloud folder) can be opened as a library. Files from elsewhere open directly in Inkstead.
**Milestone:** M2 (library), M8 (cloud folders)

**Behavior**
1. A new library lives in the app's own storage but is visible in the files app ("On My iPad > Inkstead", or the Inkstead entry in the Android and HarmonyOS files apps).
2. Open an existing folder through the system folder picker. The app keeps persistent access so you don't pick the folder again every time.
3. Open with Inkstead: `.md`, `.pdf`, `.epub`, `.inkj`, `.ink` notebooks and `.zip` exports can be opened from other apps. The app asks "Open in library (copy)" or "Edit in place" (where the system allows it).
4. Notebook as one file: an `.ink` folder shows in the files app as a single document with a thumbnail where the system supports it (iPad). Elsewhere it's a folder with `book.json` and `.svg` previews.
5. Previews and thumbnails in the files app: Inkstead provides a preview for `.ink` notebooks (the first page, from `p001.svg`).
6. Outside changes (another app edits a `.md`): the core notices and updates the index (07 and 08).

**Settings:**
- `lib.location`: path or bookmark of the current library (local per device).
- `lib.openExternalAs`: copy or in place. Default ask.

**Edge cases:**
- Persistent access lost (folder moved, cloud app removed, system revoked permission): banner `LIB-001` with "Grant access again" (UI-17). Nothing gets deleted.
- Cloud folder with files not yet downloaded (iCloud "cloud only", Google Drive): the app asks the system to download and shows progress; search marks them "not available yet".
- Very large folder through the Storage Access Framework (slow with thousands of files): the core reads the folder once with bulk `DocumentsContract` queries and keeps a cache in `.inkstead/`; after that only changes.
- File names with characters a system doesn't allow (`:` on some cloud folders): the core replaces them per the rules in 07.
- Offline: a local folder is always available; a cloud folder only for downloaded files.
- RTL: Arabic file names work everywhere; the core normalizes to NFC.

**Data:** the bookmark or URI permission is stored locally in the app (not in the library, since it's per device). File types are declared in the app metadata. Nothing extra goes in the library.

**Platform notes**
- iPad: `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` set to `YES` so the app folder shows in Files. Folder picking with `UIDocumentPickerViewController(forOpeningContentTypes: [.folder])`, access via `startAccessingSecurityScopedResource()` and a bookmark via `URL.bookmarkData()`. Coordinate with iCloud Drive and other providers through `NSFileCoordinator` and `NSFilePresenter`. Custom types in `Info.plist`: `UTExportedTypeDeclarations` for `org.inkstead.notebook` (`.ink`, conforms to `com.apple.package`) and `org.inkstead.ink-page` (`.inkj`, conforms to `public.json`); `CFBundleDocumentTypes` for markdown (`net.daringfireball.markdown`), `com.adobe.pdf` and `org.idpf.epub-container`. Previews with a Quick Look Preview Extension (`QLPreviewingController`) and thumbnails with a Thumbnail Extension (`QLThumbnailProvider`). A File Provider extension (`NSFileProviderReplicatedExtension`) isn't needed for 1.0 (Q-PLT-9).
- Android: default library in app storage, exposed through our own `DocumentsProvider` (shows up in the system file picker and Files app). Folder picking with `ACTION_OPEN_DOCUMENT_TREE` and `takePersistableUriPermission`. Bulk reads with `DocumentsContract.buildChildDocumentsUriUsingTree` and `ContentResolver.query` (not `DocumentFile`, which is slow). Open-with through `intent-filter`s for `ACTION_VIEW` with MIME types `text/markdown`, `application/pdf`, `application/epub+zip`, `application/zip` and file extensions. No `MANAGE_EXTERNAL_STORAGE` (Q-PLT-10).
- HarmonyOS: default library in the app sandbox, visible and shareable in the Files app via the shared public folder where possible. Folder and file picking with `picker.DocumentViewPicker`, persistent access with `fileShare.persistPermission` and `activatePermission` (permission `ohos.permission.FILE_ACCESS_PERSIST`). File operations with `@ohos.file.fs`. Custom types through Uniform Type Descriptors (`utd.json5`), for example `org.inkstead.notebook`, and `skills` in `module.json5` to open `general.markdown`, `general.pdf` and `general.epub`.

**Done when:**
- A library created in Inkstead is visible and readable in the files app on all three platforms.
- An Obsidian vault of 10,000 notes in a cloud folder opens as a library on all three platforms; the first list appears within 3 seconds and full indexing finishes within 2 minutes on a mid-range reference tablet.
- Persistent access survives a device restart and an app update (tested on all three).
- On iPad the Files app shows an `.ink` notebook as one document with a thumbnail.

### PLT-05 Widgets and shortcuts

**Goal:** capture or find something from the home screen, lock screen or a shortcut without opening the app and navigating first.
**Milestone:** M6 (basics), M9 (complete)

**Behavior**
1. Widgets (same set on all platforms):
   - Quick capture: buttons for new notebook, markdown note, voice note and photo/scan.
   - Recent: the last 4 to 8 notes with thumbnails.
   - Today: today's tasks from todo.txt and events from calendar.txt.
   - Flashcards: number of cards due; tap to start.
   - Pinned note: one chosen note with its thumbnail.
2. App icon shortcuts (long press): new note, new voice note, search, last opened.
3. System actions and automation: "New note", "Append text to daily note", "Open note", "Search Inkstead", "Start flashcard review". Available to the system's automation app and voice assistant.
4. Quick note from the lock screen or pen button where the system offers it.
5. Widgets never show content of encrypted notes (only the title "Encrypted"), and show no content on the lock screen unless you turn that on.

**Settings:**
- `widgets.showContentOnLockScreen`: show content on the lock screen. Default off.
- Per widget: which folder or note (in the system's widget configuration).

**Edge cases:**
- Library unreachable (access lost): the widget shows "Open Inkstead to restore access".
- Many changes in a row: widgets refresh at most every 15 minutes (system limits), and right after a change in the app where the system allows.
- RTL: widgets mirror with the system language.
- E-ink: widgets without color or animation.

**Data:** widgets read a small snapshot the app writes (`widgets.json` in a shared container, with titles, paths and thumbnails). Nothing stored in the library. Doesn't sync (rebuilt on each device).

**Platform notes**
- iPad: WidgetKit (`StaticConfiguration` and `AppIntentConfiguration`), home screen and lock screen widgets (iPadOS 17+), interactive buttons with `Button(intent:)` (17+), a Control Center button with `ControlWidget` (18+). Actions via App Intents (`AppIntent`, `AppShortcutsProvider`) for Shortcuts and Siri. Spotlight through Core Spotlight (`CSSearchableItem`, indexed locally only, titles only, nothing from encrypted notes). Icon shortcuts via `UIApplicationShortcutItem`. Shared container via an App Group.
- Android: Jetpack Glance (`GlanceAppWidget`) for widgets. Shortcuts with `ShortcutManagerCompat` (static in `shortcuts.xml`, dynamic, pinned). A Quick Settings tile with `TileService` ("Quick note"). Notes role on Android 14+: `RoleManager.ROLE_NOTES` with an activity for `Intent.ACTION_CREATE_NOTE`, so the pen button or lock screen writes straight into Inkstead (with `EXTRA_USE_STYLUS_MODE`). Assistant actions via App Actions where they work without Google Play services; otherwise shortcuts only.
- HarmonyOS: service widgets (ArkTS widgets with `FormExtensionAbility`, configured in `form_config.json`), shortcuts via `shortcuts` in `module.json5`, and system assistant actions via Intents Kit (`InsightIntent`). Shared data via `@ohos.data.preferences` in a shared group or via `formProvider.updateForm`.

**Done when:**
- All five widgets exist on all three platforms, in two sizes (small and medium) and three languages.
- Quick capture opens an empty note ready for the pen within 1 second (cold start on a reference tablet).
- On Android 14+ the pen button or lock screen opens Inkstead when it's set as the notes app.
- No widget shows content on the lock screen with default settings (manual check and UI test).

### PLT-06 Sharing and share extensions

**Goal:** send anything to Inkstead from any app (text, link, image, PDF, audio), and share notes from Inkstead to other apps.
**Milestone:** M3 (share to Inkstead), M8 (share from Inkstead and export)

**Behavior**
1. To Inkstead: pick Inkstead in the system share sheet. A small sheet appears with:
   - destination: Inbox (default), a folder, or **Add to note** (pick a note; text and links go at the end, images as an object on a new page or as a markdown image);
   - optional title and tags;
   - a **Save** button.
2. A shared PDF or ePub becomes a file in the chosen folder, ready to annotate. A shared web link becomes a markdown note with title and URL (fetching the page itself happens in the app later, if you choose to; see 04).
3. From Inkstead: the share button on a note or selection offers PDF, PNG (current page), markdown, original file (`.ink` folder as `.zip`), or a link to Inkstead (only within shared libraries, see 08).
4. Dragging works like sharing and offers the same formats.

**Settings:**
- `share.inboxFolder`: folder for shared items. Default `Inbox/`.
- `share.defaultExport`: default share format. Default PDF.

**Edge cases:**
- Inkstead never opened (no library yet): the share sheet says "Open Inkstead first to choose a library" and holds the item; on first launch it lands in the Inbox.
- Share extensions get little memory (iPad: about 120 MB): for large files the extension only copies them to a queue in the shared container, and the main app processes them on open.
- Library in an external folder: the extension writes to the queue, not directly to the external folder (the access bookmark belongs to the main app).
- Password-protected PDF: saving works; opening asks for the password.
- Offline: works; sync follows later.
- RTL: the share sheet mirrors; Arabic file names stay correct.

**Data:** a queue in the shared container (`share-queue/`, one file per item plus a JSON with destination and title). Once the app processes them, items are ordinary library files and sync as usual.

**Platform notes**
- iPad: Share Extension (`NSExtensionPointIdentifier` `com.apple.share-services`) with a SwiftUI sheet in a `UIHostingController`, `NSExtensionActivationRule` for text, URLs, images, PDF and audio. Shared container via an App Group. Sharing out with `ShareLink` and `UIActivityViewController`; dragging with `NSItemProvider`/`Transferable`.
- Android: `intent-filter` for `ACTION_SEND` and `ACTION_SEND_MULTIPLE` with the relevant MIME types, on a lightweight activity with a Compose sheet. Direct share targets (for example "Inbox" and the last note) as sharing shortcuts via `ShortcutManagerCompat`, with the category in `shortcuts.xml`. Sharing out with `ShareCompat.IntentBuilder` and a `FileProvider` URI.
- HarmonyOS: receive through a `ShareExtensionAbility` (Share Kit, `@kit.ShareKit`) and `skills` for `ohos.want.action.sendData`. Share out with `systemShare.SharedData` and `ShareController`. Huawei Share (tap to share between Huawei devices) goes through the same Share Kit.

**Done when:**
- Sharing text, a link, an image, a PDF and an audio file to Inkstead works from the default browser and photo app on each platform.
- Sharing a 200 MB PDF to Inkstead doesn't crash the extension (iPad), and the file is in the Inbox after the app opens.
- Sharing from Inkstead as PDF produces the same file as export (content byte comparison; metadata dates may differ).

---

## Form factors

### PLT-07 Phone versions

**Goal:** the same app works on phones with a compact layout, for reading on the go, recording a voice note, reviewing flashcards or writing something down quickly.
**Milestone:** M2 (build the compact layout alongside), M9 (polish)

**Behavior**
1. One app per platform, one download for tablet and phone (universal app on Apple, one AAB on Android, one HAP bundle with multiple device types on HarmonyOS).
2. At compact width (below 600 pt/dp/vp):
   - stack navigation: library → folder → note;
   - toolbar docked at the bottom within thumb reach, fewer visible items, the rest in "More";
   - inspectors as bottom sheets;
   - tabs as an overview grid instead of a tab bar;
   - no side by side (top and bottom on tall screens, UI-12).
3. Every feature is available. Finger drawing is on by default on phones without a pen (UI-19). Phones with a pen (Galaxy S Ultra with S Pen) behave like a small tablet.
4. A4 notebooks default to "fit width" on a phone, with easy zoom.
5. Phone-friendly features (voice notes, photo scan to PDF, flashcards, checklists, todo.txt, reading markdown and ePub) get more prominence on the phone home screen (configurable).

**Settings:**
- `ui.phone.homeSections`: sections on the phone home screen. Default Recent, Quick capture, Today, Flashcards.
- Everything else is shared, with a separate toolbar per device class (UI-04).

**Edge cases:**
- Foldables (Galaxy Z Fold, Pixel Fold, Huawei Mate X): compact when closed, tablet layout when open, switching without losing position. A note across the fold keeps content away from the hinge where the layout allows (`FoldingFeature`).
- Phone in landscape: tablet layout from 600 pt width, but with limited height (toolbar on the side).
- Small screen at the largest text size: everything stays reachable (UI-21).
- RTL: same as tablet.

**Data:** no difference. Settings per device class as in UI-04.

**Platform notes**
- iPad: universal app (`TARGETED_DEVICE_FAMILY = 1,2`), layout driven by `horizontalSizeClass`, and `NavigationSplitView` collapses to a stack at compact width on its own.
- Android: one AAB; `WindowSizeClass` drives the layout; foldables via Jetpack WindowManager.
- HarmonyOS: `deviceTypes: ["phone", "tablet"]` in `module.json5` (later `"2in1"`, PLT-08); breakpoints via `GridRow` and `@ohos.mediaquery`; foldables via `display.getFoldStatus()`.

**Done when:**
- All PLT-03 acceptance tests also pass on one reference phone per platform.
- No screen scrolls horizontally or clips buttons at 360 pt width.
- Folding and unfolding keeps the open note, page and scroll position.

### PLT-08 Desktop later

**Goal:** a plan for computers that doesn't delay 1.0. The library is already a folder, so desktop users can use Obsidian or a text editor for the markdown parts in the meantime.
**Milestone:** M11, after 1.0, with one exception (the iPad app on Mac, step 2)

**Behavior**
1. Out of scope for 1.0: a full app for macOS, Windows and Linux.
2. Mac in 1.0 at no extra cost: the iPad app is offered on Apple silicon Macs ("Designed for iPad"). We test the main flows and turn it off if there are big problems.
3. Mac after 1.0, in two steps. First Mac Catalyst (same code, with Mac menus, windows and shortcuts). Then, where needed, native macOS screens in SwiftUI (much SwiftUI code works on both). The Rust core already runs on macOS.
4. Windows and Linux after 1.0: reuse the Android UI (Kotlin and Compose) with Compose Multiplatform for desktop, calling the Rust core through UniFFI's Kotlin bindings. Pen support (pressure, tilt) needs a thin native layer: Windows Pointer Input (`WM_POINTER`) and, on Linux, libinput/the Wayland tablet protocol.
5. HarmonyOS PC (2in1): HarmonyOS PCs (such as MateBook models running HarmonyOS) run HarmonyOS apps with device type `2in1`. Adding it is relatively little work, so it comes shortly after 1.0, or in 1.0 if the tablet layout works well there unchanged.
6. ChromeOS: the Android app runs on Chromebooks. Best-effort support, tested on one device with a USI pen.

**Settings:** none.

**Edge cases:**
- "Designed for iPad" on Mac: no Apple Pencil, but mouse and trackpad. Drawing with the mouse works (like finger drawing) without pressure. Features that need the camera or pen show a notice.
- Windows pens without pressure in Compose Desktop without the native layer: don't ship until the native layer delivers pressure.
- RTL: applies to desktop versions too.

**Data:** same library, same sync. No desktop-specific data.

**Platform notes**
- iPad: enable "Designed for iPad" in App Store Connect for Apple silicon Macs. Later a Mac Catalyst target in the same Xcode project (`SUPPORTS_MACCATALYST`).
- Android: ChromeOS through the same AAB (`<uses-feature android:name="android.hardware.touchscreen" android:required="false"/>`). Later Compose Multiplatform desktop.
- HarmonyOS: later add `"2in1"` to `deviceTypes`, with freeform windows and shortcuts.

**Done when:**
- (1.0) The iPad app runs on an Apple silicon Mac: opening the library, editing markdown, reading a PDF and viewing a handwritten page work without crashing.
- (after 1.0) There is a decision on Mac Catalyst and Compose Multiplatform desktop, backed by a two-week prototype of each option.

### PLT-09 Older Huawei tablets via the Android APK

**Goal:** users of older Huawei tablets on HarmonyOS 2, 3 or 4 (or EMUI) can use Inkstead. These tablets run Android apps but have no Google Play services.
**Milestone:** M1 (no Google dependency from day one), M9 (publishing and tests)

**Behavior**
1. The same Android app runs on these tablets. No separate build is needed because the app never uses Google Play services.
2. Available from Huawei AppGallery (as an Android app), F-Droid, and as an APK from the project website and GitHub Releases.
3. The M-Pencil works through standard Android pen input (`TOOL_TYPE_STYLUS`, pressure and tilt).
4. Moving to HarmonyOS NEXT: once a user updates the tablet to HarmonyOS NEXT, Android apps stop working, and the library only survives if it was synced or exported. So:
   - the app detects that it's running on a Huawei device with HarmonyOS 4 or older;
   - Settings > About then shows a "Moving to HarmonyOS NEXT" guide: set up sync or export as `.zip`, update, install the HarmonyOS version of Inkstead, pair or import;
   - if the library has no sync and no recent export, the app shows this guide once without being asked.
5. Huawei MatePad Paper (e-ink, HarmonyOS 2/3 with Android apps) gets e-ink mode (UI-10).

**Settings:** nothing extra.

**Edge cases:**
- No Google services means no Firebase, no Google push and no ML Kit, in the one Android build every channel gets (PLT-03). Live sync runs over our own WebSocket while the app is active, and in the background through WorkManager within system limits.
- Huawei power management kills background work aggressively. The app doesn't ask for exemptions; it syncs on open and in the foreground. The help page explains how to exempt Inkstead if you want to.
- QR scanning without ML Kit: CameraX with ZXing (as in UI-15).
- RTL: per-app language through AppCompat (Android 10 to 12).

**Data:** same as Android. Huawei system detection (via `Build.MANUFACTURER` and the system property for the HarmonyOS version) stays local and is never sent anywhere.

**Platform notes**
- iPad: n/a.
- Android: this is the Android app. Test on a MatePad with HarmonyOS 2 (Android 10 base) and one with HarmonyOS 3 or 4. A CI check blocks any dependency on `com.google.android.gms` and `com.google.firebase` (Gradle dependency rule).
- HarmonyOS: the NEXT app reads the same library and pairs through the same QR flow. A `.zip` exported from the Android app imports directly.

**Done when:**
- The Android app installs and runs on a Huawei tablet without Google services, including pen, PDF, audio, local AI and live sync.
- The Gradle check for Google dependencies is on and fails on a violation.
- A test user can move a library from a MatePad on HarmonyOS 4 to a MatePad on HarmonyOS NEXT using the guide from step 4, without loss (manual test with a 500-note library).

---

## Build and release

### PLT-10 Builds and CI per platform

**Goal:** every change is built and tested automatically on all platforms, so no platform falls behind or breaks quietly.
**Milestone:** M0 (basic CI), M2b (sync tests), M9 (release pipelines)

**Behavior**
1. GitHub Actions runs on every pull request and every merge to `main`:

| Job | Runner | What |
|---|---|---|
| Core | Linux | `cargo fmt --check`, `cargo clippy -D warnings`, `cargo test`, `cargo deny check` (licenses and vulnerabilities), coverage with `cargo llvm-cov` |
| Core for Apple | macOS | Cross-compile to `aarch64-apple-ios` and `aarch64-apple-ios-sim`, generate UniFFI bindings, build the XCFramework |
| Core for Android | Linux | `cargo ndk` to `aarch64-linux-android`, `x86_64-linux-android` (emulator), optionally `armv7-linux-androideabi` |
| Core for HarmonyOS | Linux | Cross-compile to `aarch64-unknown-linux-ohos` with the OpenHarmony NDK and `ohrs` (ohos-rs) |
| Apple app | macOS | `xcodebuild build test` on an iPad simulator (minimum and latest iPadOS), snapshot tests, `performAccessibilityAudit` |
| Android app | Linux | Gradle `assemble`, `lint`, `detekt`, unit tests, Compose UI tests on an emulator (`reactivecircus/android-emulator-runner` with KVM), Roborazzi snapshots |
| HarmonyOS app | Linux or macOS | Command Line Tools for HarmonyOS: `ohpm install`, `hvigorw assembleHap`, ArkTS Code Linter, unit tests. UI tests on a real device through a self-hosted runner with `hdc` (step 4) |
| Sync server | Linux | `cargo test`, build the Docker image, integration test with two core clients |
| Translations and tokens | Linux | Run the generators, check for missing keys and contrast (UI-08, UI-25) |

2. A pull request goes green or red within 20 minutes. Caches for Cargo (`Swatinem/rust-cache`), Gradle and SwiftPM.
3. Pinned toolchains: `rust-toolchain.toml` (Rust version), a fixed Xcode version per runner, pinned Gradle wrapper and Android Gradle Plugin, and the HarmonyOS SDK version pinned in `build-profile.json5`.
4. Device lab: a self-hosted runner (a Mac mini, for example) with the PLT-02 reference devices attached. It runs the UI tests nightly on real iPads, Android tablets and HarmonyOS tablets, plus pen latency measurements on demand. We need it because HarmonyOS emulators don't run on Linux runners and emulators can't simulate pen input.
5. Release pipelines (on a tag like `v1.2.3`): sign and upload per store (PLT-11) using fastlane for Apple and Google Play, the AppGallery Connect Publishing API for Huawei, and a GitHub Release with APK, checksums and an SBOM (CycloneDX).
6. Reproducible Android builds, so F-Droid can ship our own signature (Q-PLT-11).
7. Secrets (certificates, keys, API tokens) live only in GitHub Environments, with required approval for release jobs. Never in the repository.

**Settings:** none for users.

**Edge cases:**
- A platform job fails because of the environment (runner, store API): one automatic retry, then red with a clear message.
- Apple runners are expensive and scarce: on pull requests, Apple UI tests run only on the minimum and latest versions; the full matrix runs nightly.
- The HarmonyOS toolchain changes fast: one pinned SDK version per milestone, updated in its own pull request.
- RTL: snapshot tests also run in `ar` (UI-08).

**Data:** workflows in `.github/workflows/`, fastlane config in `apple/fastlane/` and `android/fastlane/`, store metadata in `fastlane/metadata/` (also used by F-Droid).

**Platform notes**
- iPad: `xcodebuild` with an `.xcodeproj` or Tuist; the core's XCFramework built by a script in `apple/scripts/`; fastlane `match` for certificates (encrypted storage) or manual certificates in GitHub secrets; upload with `fastlane pilot` (TestFlight) and `deliver` (App Store) using an App Store Connect API key.
- Android: Gradle with a version catalog (`libs.versions.toml`); Rust through `android/scripts/build-core.sh` (`cargo ndk`); one build for every channel, no flavors (PLT-03); fastlane `supply` for Google Play.
- HarmonyOS: `hvigorw` with `build-profile.json5`; the Rust core as a `.so` in `libs/arm64-v8a`; signing with `.p12`, `.cer` and `.p7b` from AppGallery Connect; upload with the AppGallery Connect Publishing API.

**Done when:**
- Every pull request runs all jobs in the table, with a median run time under 20 minutes.
- A tag produces builds for every store and a GitHub Release with no manual steps.
- The device lab runs nightly and posts results to a fixed channel.
- The Android release is reproducible: two builds of the same tag on different machines produce an identical APK (apart from the signature).

### PLT-11 Publishing and signing

**Goal:** Inkstead ships in the App Store, Google Play, F-Droid and Huawei AppGallery, signed securely and following each store's rules.
**Milestone:** M1 (test channels), M9 (public release)

**Behavior**
1. Channels:

| Channel | What | Test channel | Paying for Inkstead Sync |
|---|---|---|---|
| App Store (iPadOS, iOS, Mac "Designed for iPad") | Universal app | TestFlight (internal and external, up to 10,000 testers) | StoreKit 2 (in-app subscription) |
| Google Play | AAB of the one Android build (PLT-03) | Internal, closed and open testing | Google Play Billing |
| F-Droid | APK of the same build, built from source by F-Droid | F-Droid test versions (`CurrentVersion` with suffix) | Not in the app; subscribe on the website (Paddle), or self-host |
| Huawei AppGallery (HarmonyOS NEXT) | `.app` bundle of the ArkTS app | Open testing in AppGallery Connect | IAP Kit (HarmonyOS) |
| Huawei AppGallery (Android, older Huawei) | APK of the same build | Open testing | The website (Paddle) if AppGallery rules allow it, otherwise HMS IAP (Q-PLT-4) |
| GitHub Releases and website | APK of the same build | Beta tags | Website (Paddle) |

   Web payments go through Paddle as merchant of record, so Paddle handles VAT and invoices in every country. Mollie is the fallback for Benelux payment methods (iDEAL, Bancontact). Inkstead Sync costs the same on every channel: Sync at 3.99 EUR/month or 34.99 EUR/year, Sync Plus at 7.99 EUR/month or 69.99 EUR/year, and the optional yearly Supporter contribution (SYN-16).
2. Signing:
   - Apple: Distribution certificate and provisioning profiles from the Apple Developer account. App Store Connect API key for uploads.
   - Google Play: Play App Signing with our own app signing key, uploaded via PEPK, so APKs from Play, F-Droid (reproducible) and GitHub carry the same signature and users can switch without reinstalling (Q-PLT-11). A separate upload key for CI.
   - F-Droid: reproducible build with our signature (F-Droid verifies that their build matches ours and then publishes our signed APK).
   - Huawei: certificate and profile (`.p12`, `.cer`, `.p7b`) from AppGallery Connect for the HarmonyOS app; the Android APK uses the same key as Play/F-Droid.
   - Key management: all keys encrypted in GitHub Environments, with offline backups held by the project owner and one trusted second person. A lost Android key can't be replaced, hence the double backup.
3. Review rules to watch:
   - App Store Review Guidelines 3.1.1 (digital subscriptions through in-app purchase; some regions allow a link to external payment), 3.1.3(f) (free companion to a paid service), 5.1.1(v) (if users can create an account, they must be able to delete it in the app), 2.5.2 (no downloaded code that adds features; local AI models are data, not code), 4.2 (the iPad app must be more than a website).
   - Export compliance: the app uses standard encryption (E2E). Fill in `ITSAppUsesNonExemptEncryption` under the exemption for standard algorithms, and file the annual BIS self-classification where required.
   - Google Play: Data safety form, account deletion in the app and on a web page, targetSdk requirement, no `MANAGE_EXTERNAL_STORAGE`, foreground service types (`microphone` for recording), justification for `SCHEDULE_EXACT_ALARM` or inexact reminders instead. New personal developer accounts must first run a closed test with at least 12 testers for 14 days.
   - F-Droid: free dependencies only, metadata through a merge request to `fdroiddata`, metadata and screenshots in `fastlane/metadata/android/`. Declare any anti-features honestly (for example `NonFreeNet` only applies if a default service isn't free; our sync server is open source, so we don't expect it to apply).
   - Huawei AppGallery: privacy statement, permissions with reasons in `module.json5`, review by Huawei. The HarmonyOS NEXT app ships in 1.0 wherever AppGallery distributes NEXT apps outside mainland China; M0 verifies those regions. Mainland China comes after 1.0: it needs the MIIT app filing through a local partner, and Simplified Chinese, which is also added after 1.0 (Q-PLT-5).
4. Store listings and screenshots in three languages, from one source in `fastlane/metadata/`, with screenshots generated by UI tests (fastlane `snapshot`/`screengrab`, HarmonyOS via arkxtest).
5. Developer accounts start as personal accounts in the owner's name, so test channels open early. Before Inkstead Sync launches, they move to an organization account (Apple and Google support app transfers) (Q-PLT-12).
6. License: the apps and core are GPL-3.0-or-later with an additional permission (GPLv3 section 7) that allows distribution through the App Store, Google Play and AppGallery. `sync-server/` is AGPL-3.0. Store listings link to the source code.

**Settings:** none for users. Settings > About shows the channel ("App Store", "Google Play", "F-Droid", "AppGallery", "GitHub").

**Edge cases:**
- Rejected in one store: the other stores proceed and release notes are adjusted per store. The version number stays the same once the fix is in (PLT-12).
- User switches channel (F-Droid to Play): works without reinstalling if the signature matches; otherwise sync or export first, then reinstall.
- Subscription bought in one store, used on another platform: the Inkstead Sync entitlement lives on the sync server, tied to the library or account, not the store (08). Our server validates every store purchase (App Store Server API, Google Play Developer API, Huawei IAP server API).
- RTL: Arabic store listings and screenshots in RTL.

**Data:** store metadata in `fastlane/metadata/` (Apple and Android) and `harmony/AppScope/` plus AppGallery Connect. No user data.

**Platform notes**
- iPad: App Store Connect, TestFlight, privacy labels (PLT-13), age rating, "Designed for iPad" for Mac enabled (PLT-08).
- Android: Google Play Console with tracks; F-Droid via `fdroiddata`, building the same source with no extra Gradle property. One build, no `productFlavors` (PLT-03): how each channel pays for Inkstead Sync is chosen at run time from the store that installed the app, and no billing library may bring in Google Play services.
- HarmonyOS: AppGallery Connect, app ID and certificates, `.app` bundle, open testing, review.

**Done when:**
- Inkstead 1.0 lands in all five channels in the table on the same day (within 7 days if review is delayed).
- Every key has a documented offline backup held by two people, and a restore drill has been done once.
- APKs from Google Play, F-Droid and GitHub carry the same signature (check with `apksigner verify --print-certs`).
- A subscription bought on iPad enables sync on Android and HarmonyOS within 1 minute.

### PLT-12 Versions and rollout

**Goal:** the same version on every platform at the same time, rolled out safely, with devices on different versions still working together.
**Milestone:** M2b (protocol version), M9 (rollout policy)

**Behavior**
1. One version number for all platforms (semver: `1.4.2`). Build numbers may differ per platform (`CFBundleVersion`, `versionCode`, `versionCode` in `app.json5`), all derived from one CI counter.
2. Simultaneous release: a version only goes live once it's ready on every platform. If one store's review is delayed, the others wait at most 7 days.
3. Staged rollout: App Store phased release (7 days), Google Play staged rollout (1% → 10% → 50% → 100%), AppGallery phased release. F-Droid and GitHub have no staging; they get the version when Play hits 100%.
4. Compatibility between versions:
   - The sync protocol and file formats have their own version numbers (08 and `docs/ink-format.md`).
   - A newer app reads everything older versions wrote.
   - An older app opens a file with a newer format version read-only (UI-17, `FMT-002`) and asks you to update.
   - The sync server accepts older clients as long as the protocol is less than one major version apart; otherwise it returns a clear message.
5. What's new: after an update, one short summary (at most 5 points, can be turned off), in the app language.

**Settings:**
- `ui.whatsNew.enabled`: show what's new. Default on.

**Edge cases:**
- Critical bug after rollout: pause the rollout in every store (Play halt rollout, pause App Store phased release) and ship a patch version.
- A device that can no longer update (OS too old): it keeps reading and writing the last supported format version; newer features are read-only on that device.
- RTL: what's new in RTL.

**Data:** version in the build files; protocol version in the core (`core/src/sync/protocol.rs`); format version in every file (`formatVersion` in `book.json` and `.inkj`).

**Platform notes**
- iPad: `CFBundleShortVersionString` = semver, `CFBundleVersion` = CI counter. Phased release in App Store Connect.
- Android: `versionName` = semver, `versionCode` = CI counter (one build for every channel). Staged rollout via fastlane `supply --rollout`.
- HarmonyOS: `versionName` = semver, `versionCode` = CI counter in `AppScope/app.json5`. Phased release in AppGallery Connect.

**Done when:**
- Every release has the same `versionName` on every platform (CI check).
- An automated test syncs a library between the current version and the previous major version without loss.
- An older app opens a newer file read-only and never corrupts it (test with golden files in a future format version).

---

## Privacy and quality

### PLT-13 Privacy labels and permissions

**Goal:** honest privacy labels in every store and as few permissions as possible, each with a clear reason. Inkstead collects no data for tracking or advertising.
**Milestone:** M1 (permissions), M9 (labels)

**Behavior**
1. Starting point: the app collects nothing. No analytics SDK, no ad SDK, no tracking. All AI runs locally unless you enter your own API key.
2. What does leave the device, and only if you choose it:
   - sync data, end-to-end encrypted (we can't read it);
   - with Inkstead Sync, an account ID and subscription status (payment goes through the store, or Paddle on the web; we never see card details);
   - requests to an AI service with your own API key (straight from your device to that service);
   - a crash report, only with your consent each time or in general (PLT-14).
3. Permissions are requested only when you first use the feature, with an explanation beforehand:

| Permission | For | iPad | Android | HarmonyOS |
|---|---|---|---|---|
| Microphone | Audio recording, voice notes | `NSMicrophoneUsageDescription` | `RECORD_AUDIO` | `ohos.permission.MICROPHONE` |
| Camera | QR pairing, document scanning | `NSCameraUsageDescription` (or the `DataScannerViewController`/VisionKit scanner) | `CAMERA` | Scan Kit and camera picker (no permission needed) or `ohos.permission.CAMERA` |
| Local network | Direct sync over Wi-Fi | `NSLocalNetworkUsageDescription` and `NSBonjourServices` | `INTERNET`, `CHANGE_WIFI_MULTICAST_STATE`, NSD; `NEARBY_WIFI_DEVICES` only if needed (Android 13+) | `ohos.permission.INTERNET`, `ohos.permission.GET_NETWORK_INFO` |
| Notifications | Reminders, flashcards | `UNUserNotificationCenter` authorization | `POST_NOTIFICATIONS` (Android 13+) | `notificationManager.requestEnableNotification` |
| Background recording | Recording continues with the screen off | `audio` background mode | `FOREGROUND_SERVICE_MICROPHONE` | Continuous task (`backgroundTaskManager`, type `AUDIO_RECORDING`), `ohos.permission.KEEP_BACKGROUND_RUNNING` |
| Photos | Insert an image | None (`PHPickerViewController`) | None (Photo Picker) | None (`PhotoViewPicker`) |
| Files | Pick a folder | None (document picker) | None (SAF) | `ohos.permission.FILE_ACCESS_PERSIST` for persistent access |

4. Privacy labels:
   - App Store privacy label: "Data Not Collected" for the app without Inkstead Sync. With Inkstead Sync: "Identifiers: User ID" and "Purchases: Purchase History", not linked to tracking. Encrypted content we can't read: see Q-PLT-14. Crash reports (opt-in): "Diagnostics: Crash Data", not linked to identity.
   - Privacy manifest (`PrivacyInfo.xcprivacy`) with `NSPrivacyTracking = false`, empty tracking domains, and reasons for required-reason APIs: `UserDefaults` (CA92.1), file timestamps (C617.1), free disk space (E174.1) and system boot time (35F9.1) where used.
   - Google Play Data safety: no data shared with third parties; data collected only for Inkstead Sync and crash reports; encrypted in transit; deletion on request (in the app and through a web page).
   - F-Droid: no tracking anti-features. The description says "No tracking, no ads".
   - Huawei AppGallery: privacy statement, and permissions with `reason` and `usedScene` in `module.json5`.
5. A privacy page in the app (Settings > Privacy) shows exactly what leaves the device, per feature, with a switch where possible.

**Settings:**
- `privacy.crashReports`: never, ask each time, always send. Default ask each time.
- Other privacy settings per feature (sync, AI key) live in their own parts (05, 08).

**Edge cases:**
- Permission denied: the feature explains why it needs it and offers a button to system settings (`PERM-001`, UI-17). The rest of the app works.
- Permission revoked later: the app notices on use and responds the same way.
- AI with your own API key: a clear "Leaves your device" label next to the button. The store labels don't list it as collection by us (we receive nothing), but the privacy page mentions it.
- RTL: explanation screens in RTL.

**Data:** permission state belongs to the system. Privacy choices are stored locally (crash reports) or in the synced `settings` document (SYN-10) (per feature, see 05 and 08).

**Platform notes**
- iPad: `Info.plist` strings in three languages (`InfoPlist.xcstrings`), `PrivacyInfo.xcprivacy` in the app and every extension, privacy label in App Store Connect.
- Android: permissions in `AndroidManifest.xml` (one build for every channel, PLT-03); runtime requests with `ActivityResultContracts.RequestPermission`; Data safety in the Play Console; a lint check that flags new permissions in a pull request.
- HarmonyOS: `requestPermissions` in `module.json5` with `reason` (translated via `$string:`) and `usedScene`; runtime requests with `abilityAccessCtrl.createAtManager().requestPermissionsFromUser`.

**Done when:**
- A network capture (for example with mitmproxy) of a week of normal use without sync and without an AI key shows zero outgoing connections from the app.
- With sync on, the only connections go to the chosen sync server, and the payload is encrypted (traffic check).
- Every permission in the table is requested only on first use of its feature (UI test that counts zero dialogs at install).
- The privacy labels in all four stores match the in-app privacy page (checklist at every release).

### PLT-14 Crash reporting without tracking

**Goal:** we hear about crashes so we can fix them, without a tracking SDK and without note content or personal data in the report.
**Milestone:** M1 (local crash log), M9 (sending with consent)

**Behavior**
1. Local first: on a crash (Swift, Kotlin, ArkTS, or a panic in the Rust core) the app writes a report on the device.
2. On the next launch, a calm prompt: "Inkstead quit unexpectedly last time. Send a report to help?". Buttons: **View**, **Send**, **Not now**, and a checkbox "Always send from now on".
3. View shows the full report as text, exactly what would be sent.
4. A report contains: app version, channel, OS version, device model, memory, stack trace (symbolicated on our server), the last 50 lines of the local log (no content) and the error codes (UI-17). It does not contain note content, file names (paths are replaced by a hash), IP address (not stored), user ID or device ID.
5. Destination: our own crash server (GlitchTip, open source and compatible with the Sentry protocol, hosted by us in the EU), or email as an alternative. Self-hosters can set their own address.
6. Alongside that, each platform's built-in reporting, with no extra SDK:
   - Apple: crash logs from users who have "Share with App Developers" on (App Store Connect / Xcode Organizer), and MetricKit (`MXCrashDiagnostic`, `MXHangDiagnostic`) on the device.
   - Google Play: Android vitals (crashes and ANRs) in the Play Console.
   - HarmonyOS: `hiAppEvent` for crash and freeze events on the device (not the AGC Crash service, which is tied to Huawei analytics).
7. Retention: reports are kept on the server for 90 days, then deleted. Symbols (dSYM, R8 mapping, Rust debug symbols, ArkTS source maps) are kept privately per release.

**Settings:**
- `privacy.crashReports`: never, ask each time, always. Default ask each time.
- `privacy.crashReports.endpoint`: Inkstead server, email, custom address. Default Inkstead server.

**Edge cases:**
- Crash on every launch (boot loop): after two crashes within 10 seconds of launch, the app starts in safe mode (no tab restore, no plug-ins or AI loaded, sync paused) and offers the report.
- Crash in the share extension or a widget: the report goes into the shared container and is offered on the next launch of the main app.
- No network: the report waits for a connection (queue of at most 5 reports, oldest dropped first).
- F-Droid: the same build, identical behavior. The crash server is open source and replaceable, so no anti-feature. The report's channel comes from the store that installed the app.
- RTL: the dialog is RTL; the report itself is English technical text in an LTR block.

**Data:** local reports in the app cache (not in the library, not synced), 5 MB at most. The server stores only the fields from step 4.

**Platform notes**
- iPad: signal and exception capture with a small custom handler, or PLCrashReporter (open source, MIT) for reliable native crash reports; MetricKit `MXMetricManager.shared.add(_:)` for diagnostic payloads on the next launch. Rust panics through a `std::panic::set_hook` in the core that writes a report before aborting; UniFFI turns a panic during a call into a Swift error where it can.
- Android: ACRA (open source, Apache 2.0, also used by F-Droid apps) with the dialog plugin and HTTP or email delivery; `ApplicationExitInfo` (API 30+) for the causes of earlier exits (crash, ANR, system); Rust panics through the same core hook; native crashes through ACRA's support or a custom signal handler.
- HarmonyOS: `hiAppEvent.addWatcher` for `hiAppEvent.event.APP_CRASH` and `APP_FREEZE` (data arrives on the next launch), `errorManager.on('error')` for ArkTS errors, and the same Rust hook.

**Done when:**
- A deliberate crash in Swift, Kotlin, ArkTS and Rust produces a report on all three platforms that's offered on the next launch.
- An automated test verifies that a report contains no note content, no file names and no identifiers (searching for test markers from a test library).
- With default settings, the app never sends a report unless the user taps Send.
- Safe mode starts after two consecutive launch crashes (UI test with an injected crash).

---

## Decisions

**Q-PLT-1 Minimum iPadOS version: 18?**
Decision: yes, iPadOS 18. At a 2027 launch that covers three major versions (18, 26, 27) and every Pencil-capable iPad from the last seven years. At the M9 review, consider moving to 26 if the iPadOS 18 share drops below 10% of our audience.

**Q-PLT-2 Minimum Android version: API 29 (Android 10)?**
Decision: yes. It covers older Huawei tablets (HarmonyOS 2 is based on Android 10) and BOOX, and it's the floor for good front-buffer rendering.

**Q-PLT-3 Minimum HarmonyOS version: API 12?**
Decision: yes, HarmonyOS 5.0.0 (API 12), with `canIUse` for newer APIs. Review in M9: if every NEXT tablet is on a much newer version by then, raise the floor to simplify the code.

**Q-PLT-4 How to pay for Inkstead Sync per channel?**
Apple, Google and Huawei require their own billing for in-app digital subscriptions (with regional exceptions).
Decision: StoreKit 2 in the App Store, Play Billing for Android installs from Google Play, IAP Kit in the HarmonyOS app. On the web, Paddle as merchant of record, with Mollie as fallback for Benelux payment methods. Installs from F-Droid and GitHub have no in-app payment, just a link to the website (or self-hosting). The sync entitlement lives on our server, so one subscription works on every platform. For the Android APK in AppGallery: no HMS dependency and payment through the website if AppGallery rules allow it. Since 11 December 2026 there is one Android build (PLT-03): the payment path is chosen at run time from the installing store, and a billing library is only allowed if `checkNoGoogleServices` stays green (open: Play Billing for 1.0 still has to be checked against that).

**Q-PLT-5 HarmonyOS NEXT: international only, or China too?**
HarmonyOS NEXT devices sell mostly in China. Publishing there takes extra steps (MIIT/ICP app registration, Chinese developer verification, and in practice a Chinese translation).
Decision: build the NEXT app for 1.0 and publish it wherever AppGallery distributes NEXT apps outside mainland China; M0 verifies those regions. Mainland China comes after 1.0, through the required app filing with a local partner, and Simplified Chinese comes after 1.0 too. The filing takes time and a partner, and it shouldn't block 1.0.

**Q-PLT-6 Mac in 1.0?**
Decision: only "Designed for iPad" on Apple silicon Macs, with light testing. Mac Catalyst and native macOS screens after 1.0.

**Q-PLT-7 Windows and Linux: when and how?**
Decision: after 1.0, through Compose Multiplatform desktop reusing the Android UI and the Rust core, plus a thin native layer for pen pressure. HarmonyOS PC (2in1) earlier, since it's little work.

**Q-PLT-8 Which crash server?**
Decision: GlitchTip (open source, Sentry protocol), hosted by us in the EU, with opt-in per report as the default. Plus the built-in reporting from App Store Connect, Play Console and `hiAppEvent`. No Firebase Crashlytics or AGC Crash.

**Q-PLT-9 File Provider extension on iPad in 1.0?**
A File Provider would show the library as its own location in Files, even when it lives on our sync server.
Decision: not in 1.0. The library is already a real folder in "On My iPad > Inkstead" or a folder you picked. Reconsider after 1.0 if users ask for it.

**Q-PLT-10 All-files access on Android for speed?**
`MANAGE_EXTERNAL_STORAGE` makes large folders faster than the Storage Access Framework, but Google Play usually doesn't allow it for note apps.
Decision: no. Use SAF with bulk queries and a cache in the core. Only reconsider (for every channel, since there is one Android build) if the benchmark (10,000 notes visible within 3 seconds) isn't met.

**Q-PLT-11 One Android signature for Play, F-Droid and GitHub?**
Decision: yes. Upload our own app signing key to Play App Signing, use reproducible builds for F-Droid with the same key, and the same key for GitHub APKs and AppGallery. Users can then switch channels without reinstalling. The key is backed up offline twice.

**Q-PLT-12 Developer accounts in a personal name or as an organization?**
An organization account needs a legal entity and a D-U-N-S number (Apple and Google). A personal account lists the owner's name as the seller.
Decision: start with personal developer accounts so testing isn't blocked by setting up a legal entity and a D-U-N-S number. Move to an organization account before Inkstead Sync launches (Apple and Google both support app transfers).

**Q-PLT-13 Phone version from 1.0 on all three platforms?**
Decision: yes. It's the same app with a compact layout built alongside from M2. One reference phone per platform in the device lab.

**Q-PLT-14 List encrypted sync content in the App Store privacy label?**
Content that is end-to-end encrypted and unreadable to us may not count as "collected" under Apple's definition.
Decision: list it anyway as "User Content: Other", not linked to tracking, with "end-to-end encrypted" explained in the description. Better too honest than too little, and it fits the project's open nature.
