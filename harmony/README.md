# Inkstead for HarmonyOS NEXT

An ArkTS stage-model project in DevEco Studio layout. At the large breakpoint (840vp and wider)
it shows the sidebar from `design/app-frame.md` in a `SideBarContainer`, next to the "All notes"
grid. Narrower windows get `Tabs` at the bottom with Today, Notes, Study, Tasks and Voice.
Settings › About shows the version of the Rust core.

M1 adds the notebook editor (flow 2 prototype): "All notes" lists the notebooks in the library
(a first one is created when it is empty) and a tap opens the editor with the title bar, the
page, the floating pen tray, the pen box, the eraser options, the lasso, the page overview with
SVG thumbnails and bookmarks, and the paper picker for new pages.

M2 adds the library and Markdown notes:

- Library: folders, notes, notebooks and imported files in a list or grid, with a breadcrumb,
  new folder / note / notebook, rename, move (folder picker), trash with a 10 s undo bar, and
  import of single `.md`, `.txt` and image files. Sort by name, modified, created, size or kind,
  ascending or descending, folders first or mixed; view and sort are remembered per folder.
- Trash: restore, delete permanently, empty; items older than 30 days are purged on start.
- Markdown editor: source and live views in a `RichEditor` (live view fades the syntax markers
  away from the cursor line), and a reading view in a `Web` component from the core's HTML.
  Formatting bar, `[[` link picker, undo and redo, Ctrl+E to switch views. Front matter shows
  as a properties block. Wikilinks and embeds open on tap and create the note when it is missing.
- Info panel: properties, outline, backlinks, unlinked mentions with a Link button, file path.
- Note views in a Markdown note (AUD-23, as Apple #871 and Android #914): Views in the title bar (under More on a
  phone) while AI and its Note views switch are on. Beside the text at lg, sharing the place with the info panel
  (opening one closes the other), a sheet when the pane is narrower (`NoteSide`). Copy to notes puts the view at the
  end of the note, one undo step, and the editor takes it in; a source in another note opens it.
- Listen in a Markdown note (AUD-26, as Apple #873 and Android #915): More › Listen reads the note beside the text at
  lg (sharing the place with Note info and Views) or in a sheet; Listen in the Views panel reads the view in a sheet
  over it. Save as recording keeps the spoken version next to the note (`ListenPanel` with no notebook id).
- Make cards from this note in a Markdown note (LRN-16, as Apple #873 and Android #915): More, behind AI and its card
  switch; in the same place beside the text or a sheet. Copy to notes there shows "… copied to the note." with Undo
  (the note's own undo) until the next edit (Apple #871, Android #914).
- PDF reader More › Listen and Make cards from this note (Apple #873; Android plans the same): sheets over the reader,
  which has no side slot. Listen reads the PDF's recognized text; Save as recording keeps it next to the PDF.
- Make cards from this view (LRN-16 from a note view, HarmonyOS first): the Views panel's More, in a notebook and a
  Markdown note, behind AI and its card switch. The cards panel or sheet opens on the view's file, so its text is the
  source and the cards come as drafts first; the deck is still the one named like the note's folder.
- Tags, nested ones included, in the sidebar and a Tags place; search with filters
  (`tag:`, `kind:`, `path:`, `title:`, `-word`) and kind chips; the quick switcher (Ctrl+O);
  Recent.
- Settings: theme (system, light, dark), pages in the dark theme (paper or tinted, PAG-23),
  language (system, English, Nederlands, العربية) with right-to-left layout for Arabic, and the
  default Markdown view.

M2b adds live sync through an inkstead-sync server (flow 7, style A):

- Settings › Sync and devices: turn on sync with your own server (address and device name), the
  recovery code shown once with Copy and "I saved it", "Add a device" with a QR code and the
  typed code (five-minute countdown, new code when it runs out), "I use Inkstead on another
  tablet" (scan with Scan Kit or type the code) and "I don't have another device" (recovery
  code), the device list with Revoke, Sync now, Diagnostics, and Turn off sync.
- The sidebar's footer card shows the sync status (up to date, syncing, offline, needs
  attention, or "On this tablet, saved as files" with sync off); a tap opens Sync and devices.
- Remote changes: lists reload, an open notebook takes the strokes and pages from other devices
  (`takeRemoteChange`), and an open note applies `takeRemoteEdits` with the cursor and
  selection kept on the same text.
- The network monitor (`@kit.NetworkKit`) feeds `setOnline`; going to the background pauses
  sync and coming back resumes it (which also rescans the folder).
- "Continue where you left off": positions go to the core on open and page change, and a bar
  offers the item another device had open in the last 24 hours.
- Theme, language, pages in the dark theme and the default note view are synced settings
  (JSON strings under `theme`, `language`, `darkPages`, `editor.mode`); the local preferences
  stay as the fallback. Pen presets go through `penPresets`/`setPenPresets` as before and are
  reloaded when another device changes settings.

M2b part 2 adds LAN sync and free sync through your own cloud (flow 7, style A):

- "Choose how to sync" replaces the server form while sync is off: Inkstead Sync (shown, not
  offered yet), your own cloud (OneDrive, Dropbox, then Google Drive; OneDrive since M8), your
  own server, or the same Wi-Fi only. A provider without an OAuth client id in this build is shown disabled with "Not
  configured in this build".
- LAN sync (SYN-09): `core/LanMdns.ets` is the core's `LanAdapter` on `@ohos.net.mdns`. It
  advertises `_inkstead._tcp` with the port and TXT record the core gives it (only the
  discovery tag, never a name), browses for the same type, resolves what it finds and passes
  host, port and TXT to `lanServiceFound`; `serviceLost` goes to `lanServiceLost`. The core does
  the rest (recognizing its own devices, Noise over TCP, the sync itself).
- Sync and devices with sync on: the status card lists the transports in use, "Ways to sync"
  has the "Sync over the same Wi-Fi" switch (`setLanEnabled`, remembered per device) with the
  devices nearby (`lanPeers`), and Add or Disconnect for each cloud. The sidebar card shows the
  transports as small labels.
- Own cloud (SYN-29): the core builds the sign-in URL (`cloudAuthStart`, OAuth 2 with PKCE),
  the app opens it in the system browser, and the redirect (`org.inkstead.app:/oauth`, routed to
  EntryAbility by `module.json5`) goes back to `cloudAuthFinish`, which exchanges the code and
  starts cloud sync (and creates the keys when sync was off). A new device can join through the
  cloud from "I use Inkstead on another tablet": `cloudAuthStartForJoin`, then
  `startJoinFromCloud`, which shows the same 6-digit code as a QR join until the other device
  adds this one. That device asks about the request wherever the app is.

| | |
|---|---|
| Bundle name | `org.inkstead.app` (placeholder, set in `AppScope/app.json5`) |
| SDK | compatibleSdkVersion `5.0.0(12)`, runtimeOS HarmonyOS |
| Devices | phone, tablet |

## Layout

```
AppScope/                     app.json5 and app-level resources
build-profile.json5           products, signing, modules
hvigorfile.ts, hvigor/        build scripts
oh-package.json5              project dependencies (@ohos/hypium for tests)
entry/
  libs/<abi>/                 libinkstead_ohos.so goes here (built, ignored by git)
  src/main/module.json5
  src/main/ets/
    entryability/EntryAbility.ets   settings, color mode and breakpoint into AppStorage
    windowability/WindowAbility.ets M9: an extra window (tablets, 2-in-1), launch type "specified"
    abilitystage/AppStage.ets       picks the WindowAbility instance for a window id
    pages/WindowPage.ets            the extra window: its own tabs, lock screen, tint and study timer
    common/WindowSync.ets           edits in one window shown at once in the others
    pages/Index.ets                 frame, open items as tabs, language rebuild, back handling
    components/                     the app frame and library screens:
      TabletFrame, PhoneFrame, FrameHeader, Sidebar   frame, sidebar with folder tree and tags
      PlaceContent.ets                picks the view for the selected place
      LibraryView.ets                 breadcrumb, sort and view menus, list and grid, item actions
      Places.ets                      Recent, Tags and Trash
      SearchView.ets                  search with source tabs and filters, quick switcher
      Overlays.ets                    name prompt, folder picker, undo bar, empty states
      ItemSource.ets, InkIcon.ets, SettingsView.ets
    common/
      AppSettings.ets                 theme, dark pages, language, per-folder view (Preferences)
      Breakpoints.ets                 breakpoints and AppStorage keys
      Format.ets                      dates and sizes in the app language, localized padding
      TextUtil.ets                    pure text helpers (natural order, tag tree, bidi)
      Destinations.ets, DeviceSettings.ets
    core/CoreBridge.ets             the only code that calls the Rust core
    core/LibraryApi.ets             library calls with normalized records and error handling
    core/StubCore.ets               in-memory stand-in for the core when the .so is missing
    core/StubTree.ets, StubMarkdown.ets   the stub's library tree, search, links and Markdown
    core/SyncCenter.ets             observer, network monitor, lifecycle, synced settings, handoff
    core/SyncModel.ets              sync records, status kinds, caret shifting (pure, tested)
    core/LanModel.ets               transports, peers, TXT bytes, providers, OAuth redirects (pure, tested)
    core/LanMdns.ets                the LanAdapter on @ohos.net.mdns
    core/CloudAuth.ets              cloud sign-in: browser, redirect, finish or join
    common/BuildConfig.ets          OAuth client ids and the redirect URI for this build
    sync/                           Sync and devices, join and recover, pairing, recovery code,
                                    diagnostics, the sidebar status card and the handoff bar
    markdown/                       the Markdown editor:
      MarkdownEditor.ets              screen: title bar, RichEditor, reading view, info panel
      MdRuns.ets                      core spans to styled runs, line edits, link helpers (pure)
      NoteSession.ets                 open note with debounced save
      NoteInfo.ets                    properties, outline, backlinks, unlinked mentions
      ReadingPage.ets                 HTML page with token CSS for the reading view
    editor/                         the notebook editor:
      NotebookEditor.ets              screen: title bar, panels, sheets, tool state
      EditorController.ets            open notebook and page, edits, undo, debounced save, thumbnails
      PageCanvas.ets                  dry and wet canvases, pen and finger input, eraser, lasso
      ToolTray.ets                    pen tray, pen box, eraser options
      PageOverview.ets                page thumbnails, bookmarks, paper picker
      TemplateRenderer.ets            blank, lined, dotted, grid (and a few more) from the name
      InkGeometry.ets, PenState.ets   helpers and pen constants
      DarkPages.ets                   tinted pages and ink display colors (PAG-23)
    search/SearchModel.ets          M5 search tabs, grouping, places, jumps and marks (pure, tested)
    math/MathModel.ets              M5 math settings, core wrappers, graph fields, graph drawing
    math/MathReader.ets             "Math" on a selection through Core Vision Kit
    math/MathSheets.ets             the math sheet and the graph sheet
    design/Tokens.ets               generated by tools/tokens, never edit (forwards to inkdesign)
    design/TokensAPI.md             what the app expects from Tokens.ets
    design/Theme.ets, IconPaths.ets
    speech/                         voice notes, the transcription queue, transcripts, speech models (M5)

    ai/                             summaries, questions and the AI log (M5):
      AiPanel.ets                     the sheet: summary, chat, consent step, answer and sources
      AiSettingsSection.ets           Settings › Speech and AI, with the log sheet
      AiDevice.ets                    the library's assistant, API keys in the Asset Store
      AiModel.ets                     failures, insert position, right to left, sources (pure, tested)
    backup/                         Settings › Backup to WebDAV or Nextcloud (M8):
      BackupSettingsView.ets          the page: connect, back up now, schedule, restore, disconnect
      BackupCenter.ets                core calls, app passwords in the Asset Store, scheduled backups
      BackupModel.ets                 settings, error text, server line, schedules (pure, tested)
    location/                       Settings › Library location: a library in a cloud folder (M8):
      LocationSettingsView.ets        the page: where the library is, open or create one in a folder
      LibraryLocation.ets             folder picker, permissions, switching, rescans every 30 s
      LocationModel.ets               picker paths, new library names, provider, status line (pure, tested)
    workspace/                      tabs, split view and picture-in-picture (M9):
      WorkspaceView.ets               tab strip, one or two panes with the divider, the floating window, "N tabs"
      TabPane.ets                     the editor or reader for one tab
      WorkspaceModel.ets              open, close, split, float, the window frame (pure, tested)
      WorkspaceStore.ets              workspace(), setWorkspace() and the per-window calls of the core
      WindowCenter.ets                a second window (M9): opens, restores and keys WindowAbility instances
      PaneDrop.ets                    drag data between the panes: .inkj fragments, text, images
  src/main/resources/{base,nl,ar}/element/   string.json and plural.json (English, Dutch, Arabic)
  src/main/cpp/types/libinkstead_ohos/   type declarations for the native module
  src/test/                       local unit tests (hypium)
scripts/build-core.sh             builds libinkstead_ohos.so from core/
```

## The Rust core

The native module is `core/crates/inkstead-ohos` (napi-ohos). `CoreBridge.ets` imports it as
`libinkstead_ohos.so`; `src/main/cpp/types/libinkstead_ohos/index.d.ts` declares the API (the
camelCase form of the UniFFI contract, records as plain objects, `PenTool` as a lowercase string).
The rest of the app imports only types from it.

When the library is not in `entry/libs`, the import is undefined: About shows
"0.0.0 (stub, native core not packaged)" and the library, notebooks, pages and stroke outlines come
from `StubCore.ets`, in memory, with simple geometry. Nothing is saved then. A library built
before M1 (without `strokeOutline` and `openLibrary`) also gets the stub, and so does one built
before M2 (without `markdownSpans` and `markdownHtml`).

The stub starts with a few sample items (a folder, a notebook and two linked notes) so the
library, links, tags and search can be tried. Its search, link resolution and Markdown parsing
are simple stand-ins for the core's, good enough to exercise the UI.

The library opens at `filesDir/library` with the search index in `filesDir/index`
(`attachIndex`). With the M2b API it opens through `openLibraryWith(path, filesDir/keys,
deviceId)`; the device id is made once with `newDeviceId` and kept in preferences. A library
that came in through `joinLibrary` or `recoverLibrary` lives in `filesDir/libraries/<id>` with
its own index folder, and its path is remembered; the library that was there before stays on
disk.

Sync: the observer passed to `setObserver` is a threadsafe function on the Rust side, so it runs
on the UI thread. `SyncCenter` accepts both the plain `(change)` call and the error-first
`(null, change)` form of napi-rs. `joinLibrary` and `recoverLibrary` are awaited; the app works
with a synchronous export too, but an async one keeps the screen responsive while it connects.
The stub fakes a single, always-online device so the sync screens can be tried without a core.
The app needs `ohos.permission.INTERNET` and `ohos.permission.GET_NETWORK_INFO`, and for LAN
sync `ohos.permission.GET_WIFI_INFO` (all granted at install); Scan Kit's
scanner needs no camera permission. Search, the quick switcher and `reindex` run on the UI thread (reindex 600 ms
after start and on return to the foreground). This is fine for a few thousand notes; a larger
library needs a worker.

Item kinds from the core are lowercased with `_`, `-` and spaces removed before use, so
`"Folder"`, `"folder"` and `"FOLDER"` all work; Markdown span kinds the same way
(`"inline_code"` becomes `"inlinecode"`).

LAN and cloud (M2b part 2): `setLanAdapter`, `lanServiceFound`, `lanServiceLost`,
`setLanEnabled`, `lanPeers`, `cloudAuthStart`, `cloudAuthFinish` and `disableCloudSync` are
checked with `typeof` like the other APIs, so a core without them hides the switch and shows
"This build of the core cannot sync through a cloud yet". The `LanAdapter` handed to the core is
an object with the four methods of the contract, called on the UI thread. Transport and provider
names are normalized like item kinds (`GoogleDrive`, `google_drive` and `googledrive` are the
same); the app passes providers as `'onedrive'`, `'dropbox'` and `'googledrive'`. `cloudAuthFinish` may return
the status or a Promise of it. "Same Wi-Fi only" turns sync on with `enableSync('', name,
'harmonyos')` and LAN on. The stub fakes one tablet nearby once an adapter is set (it never
puts anything on the real network) and finishes a cloud sign-in without a network.

## Sync through your own cloud: OAuth client ids

The client ids are not in the repository. Until they are set, the providers show "Not
configured in this build". To set them, edit `entry/src/main/ets/common/BuildConfig.ets`
(keep your changes out of commits, or patch the file in the release pipeline):

- OneNote import (ORG-19): Import › OneNote › Sign in with Microsoft uses `BuildConfig.ONENOTE_CLIENT_ID`, else
  the OneDrive id. The Entra app needs the delegated permission `Notes.Read` and the redirect URI
  `org.inkstead.app://onenote` under "Mobile and desktop applications" (Entra only takes `scheme://`); EntryAbility hands that path to the import
  sheet (`inkstead.onenoteRedirect`). See `docs/formats/note-app-import.md`.
- OneDrive: in the Microsoft Entra admin center (App registrations) register an app for
  "personal Microsoft accounts" (or any account type), add the public client redirect URI
  `org.inkstead.app://oauth` (`BuildConfig.MICROSOFT_REDIRECT_URI`; Entra refuses the one-slash form) under "Mobile and desktop applications", add the delegated Microsoft
  Graph permissions `Files.ReadWrite.AppFolder` and `offline_access`, and put the application
  (client) id in `ONEDRIVE_CLIENT_ID`. No client secret is used (PKCE).
- Dropbox: create an app at dropbox.com/developers with the "App folder" access type, add
  `org.inkstead.app:/oauth` as a redirect URI, allow PKCE (no app secret is used), and put the
  app key in `DROPBOX_CLIENT_ID`.
- Google Drive: in Google Cloud Console enable the Drive API, set up the OAuth consent screen
  with the `drive.appdata` and `drive.file` scopes, create an OAuth client that allows the
  custom scheme redirect `org.inkstead.app:/oauth`, and put its id in `GOOGLE_DRIVE_CLIENT_ID`.
  Google allows custom-scheme redirects only for some client types; if yours does not, use an
  iOS-type client and set the redirect to its reversed client id
  (`com.googleusercontent.apps.<id>:/oauth`) as described below.

If you change the redirect URI, change `OAUTH_REDIRECT_URI` and the `uris` scheme of the second
skill in `entry/src/main/module.json5` together.

## How the editor works

- Stroke geometry comes from the core: committed strokes are filled outline polygons
  (`StrokeView.outline`), and the live stroke is the same `strokeOutline` call on the points so
  far, plus a short predicted tail (linear, at most 20 ms or 3 mm, PEN-02).
- Two `Canvas` layers: the dry one (paper, template, strokes, highlighters under the ink, with a
  `Path2D` cache per stroke) and the wet one (live stroke, eraser trail, lasso, selection). Only
  the wet one redraws while the pen moves.
- Input: `onTouch` with `sourceTool`; historical points from `getHistoricalPoints()`; pressure
  and tilt (converted to altitude and azimuth) for the pen; fingers and mouse send pressure -1.
  Finger drawing is "Automatic" (PEN-04): fingers draw until a pen is seen, then they pan and
  zoom; the More menu has Always and Never. Two-finger tap undoes, three-finger tap redoes, a
  quick second two-finger tap fits the page width again. Fingers are ignored while the pen is
  down and for 300 ms after.
- Eraser: whole stroke (strokes hide as they are touched) or precise; the core call happens on
  pen-up with the whole path, so one wipe is one undo step. Lasso: draw around strokes, then drag
  inside the box to move or the corner handle to scale; one drag is one `transform` call.
- The page is saved 500 ms after the last edit, on page change, on close and when the app goes
  to the background. Thumbnails are the core's SVG preview, written to `cacheDir/thumbnails`.

## Languages and right-to-left

Strings are in `resources/base` (English), `resources/nl` and `resources/ar`; counts use
`plural.json` (Arabic has all six forms). The language setting calls
`i18n.System.setAppPreferredLanguage` and rebuilds the page. For Arabic the root gets
`.direction(Direction.Rtl)`, the sidebar moves to the right, paddings use `LengthMetrics`
start and end, and directional icons (back, chevrons) are mirrored. Canvases, the page itself
and code blocks stay left to right. Names and note text use first-strong direction.

## Build on the Mac

### One-time setup

1. Install DevEco Studio (5.0.0 or newer, with the HarmonyOS SDK for API 12 or later) and sign
   in with a Huawei developer account.
2. Rust for the core:
   ```sh
   rustup target add aarch64-unknown-linux-ohos
   rustup target add x86_64-unknown-linux-ohos     # only for the emulator on Intel Macs
   ```
   The script uses the clang and sysroot from the SDK in DevEco Studio. If DevEco Studio is not
   in `/Applications`, set `OHOS_SDK_HOME` to its `Contents/sdk/default/openharmony` folder.

### Build the core (optional)

```sh
cd harmony
scripts/build-core.sh            # release build; pass "debug" for a faster debug build
```

This writes `entry/libs/arm64-v8a/libinkstead_ohos.so` (and `x86_64` when that target is
installed). hvigor packages everything in `entry/libs`. The script first clones and builds
llama.cpp and whisper.cpp (MIT, pinned tags, one shared ggml) with CMake and the SDK's toolchain
for the local model and transcription, so it needs git and cmake; `INKSTEAD_LLAMA=0` or
`INKSTEAD_WHISPER=0 scripts/build-core.sh` leaves one out.

### DevEco Studio

1. File › Open, choose the `harmony` folder. Let DevEco Studio sync (it runs `ohpm install`).
2. File › Project Structure › Signing Configs, tick "Automatically generate signature". This
   adds a signing config to `build-profile.json5`; don't commit your personal certificate paths.
3. Start an emulator from Device Manager (a tablet such as MatePad Pro for the sidebar, a phone
   for the tabs) or connect a device, then Run › Run 'entry'.
4. Tests: right-click `entry/src/test` and choose Run 'Tests in test'.

### Command line

With DevEco Studio's tools on the path
(`export PATH="/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:$PATH"`):

```sh
cd harmony
ohpm install
hvigorw assembleHap --mode module -p product=default -p buildMode=debug
# entry/build/default/outputs/default/entry-default-signed.hap (signed once a signing config exists)
hdc install entry/build/default/outputs/default/entry-default-signed.hap
```

## Release (AppGallery)

Settings live in a release env file outside the repository, `release.env` next to the checkout (or `INKSTEAD_RELEASE_ENV`): the team, the iCloud container and the public OAuth client ids. Passwords never go in it. `INKSTEAD_HARMONY_SIGNING` names a JSON file with the release signing config, which
`hvigorfile.ts` passes to hvigor; the version code comes from the script's argument.

To make that file once: in DevEco Studio, File › Project Structure › Signing Configs, untick
"Automatically generate signature" and enter the release keystore (`harmony-release.p12`, alias
`inkstead-release`), its passwords, the AppGallery profile (`.p7b`) and certificate (`.cer`). DevEco
writes the config with encrypted passwords into `build-profile.json5` and a `material` folder next to
the keystore. Move that config object (name, type, material) into the JSON file and put
`build-profile.json5` back as it was.

```sh
scripts/build-core.sh release
scripts/build-release.sh 1000001   # versionCode; build/outputs/default/*.app
```

The OAuth client ids go into `BuildConfig.ets` for the build only. Google Drive uses an Android client
with the custom scheme `org.inkstead.app` on, so it shares `org.inkstead.app:/oauth` with Dropbox.

## Notes

- Breakpoints: below 600vp is `sm`, 600 to 840 is `md`, 840 and up is `lg`, the same bounds as
  Android's window size classes. Only `lg` gets the sidebar.
- Icons are drawn with `Path` from `design/IconPaths.ets` so they take token colors. Several
  are stand-ins until `design/icons` has them (marked in the file). The file was converted by
  hand from the SVGs; it should move to a generator in `tools/` next to the token generator.
- The sidebar width comes from the `size.sidebar-width` token (264vp), as in `design/app-frame.md`.
- `resources/*/element/color.json` repeats the light and dark `surface` colors for the start
  window. Update them if those tokens change.

## To check in DevEco Studio (M1)

The M1 code was written without a compiler. On the first build, check:

1. ArkTS compiles: type imports from `'libinkstead_ohos.so'` in `.ets` files and in the tests,
   the `delete` method name on `InkPage`, `@Builder` calls with arguments passed to `bindSheet`,
   `bindMenu` and `bindContextMenu`, and `@Prop` arrays of objects (`PageSummary[]`, `PenPreset[]`).
2. The napi names match `index.d.ts` once inkstead-ohos has the M1 exports (camelCase methods,
   `tMs`, `modifiedMs`, `PenTool` as lowercase strings, `Vec<f32>` arriving as `number[]`).
3. `TouchEvent.timestamp` and `HistoricalPoint.timestamp` are nanoseconds, `tiltX`/`tiltY` are
   degrees, and `sourceTool` is `Pen` for a stylus on the test tablet.
4. Drawing feels immediate on a device with a pen (the Canvas path is the M1 fallback; PEN-01
   asks for an XComponent surface later), and fingers pan and zoom without drawing.
5. Thumbnails: `Image` shows the SVG files from `file://` in the cache folder.
6. Sheets (page overview on phones, paper picker) open and close, and back closes the editor.
7. Tests: right-click `entry/src/test` and run them (Breakpoints, geometry, stub core).

## To check in DevEco Studio (M2)

The M2 code was also written without a compiler or device. The pure files (`TextUtil`,
`MdRuns`, `ReadingPage`, `DarkPages`, the stub core) and the tests were type-checked with `tsc`
and the suites run in Node; nothing that imports ArkUI or a kit has been compiled. Check:

1. ArkTS compiles, in particular: `RichEditor` with `RichEditorStyledStringController`,
   `MutableStyledString` with `TextStyle`, `DecorationStyle`, `ParagraphStyle` and
   `GestureStyle`, and `onContentChanged`; `@Link` passed with `$` into components built inside
   `@Builder`; `LocalizedPadding` from `edges()`; `bindContextMenu` and `swipeAction` builders.
2. The napi names match `index.d.ts` once inkstead-ohos has the M2 exports (`listFolder`,
   `SortOrder`, `LibraryItem`, `TrashEntry`, `MdSpan`, `markdownSpans`, `markdownHtml`,
   `noteProperties`, `search`, `quickSwitch`, `resolveLink`, `backlinks`, `unlinkedMentions`,
   `tags`, `itemsWithTag`, `InkNote`).
3. Live view: markers fade off the cursor line, typing keeps the caret, IME composition is not
   broken by restyling, Arabic lines align right, tapping a link, tag or task does what it should.
4. Reading view: `loadData` with a `file://` base URL shows embedded images, and
   `onLoadIntercept` catches `inkstead://` links (open, create, tag) and opens web links outside.
5. Language: switching to Arabic flips the whole layout (including `SideBarPosition.End`) and
   strings change without a restart; Dutch and Arabic plurals show (`$r('app.plural.…', n, n)`).
6. Theme: System, Light and Dark through `setColorMode`; tinted pages in the dark theme.
7. Import: the document picker's suffix filters, and the copy into the library folder.
8. The keyboard resizes the editor (`setKeyboardAvoidMode(RESIZE)`) instead of covering it.
9. Search and reindex speed on a library with a few thousand notes.
10. Tests: Library, Markdown and DarkPages suites next to the M1 ones.

## To check in DevEco Studio (M2b part 2)

Written without a compiler, a device or the matching core exports (they were built at the same
time). `LanModel` and the stub were type-checked with `tsc` and the LanModel logic run in Node.
Check:

1. ArkTS compiles: `@kit.NetworkKit` `mdns` (`addLocalService`, `removeLocalService`,
   `createDiscoveryService`, `on('serviceFound')` and `on('serviceLost')` with a
   `LocalServiceInfo`, `resolveLocalService`), object literals for `LanSink`, `Radio` with
   `radioStyle`, `Flex` wrap in `TransportChips`, and `Promise.resolve` over
   `SyncStatus | Promise<SyncStatus>`.
2. The napi names match `index.d.ts` once inkstead-ohos has the M2b part 2 exports, in
   particular how `setLanAdapter` takes the adapter (an object with four methods), the TXT map
   as a plain object, the `Transport` and `CloudProvider` strings, and whether `cloudAuthFinish`
   is sync or async.
3. Two devices on the same Wi-Fi find each other (the services show in `hdc shell` logs with the
   `lan:` prefix), with and without a server, and the peer appears under "Ways to sync".
4. The browser opens for OneDrive, Dropbox and Google Drive, and the redirect comes back to the app both
   when it is running (`onNewWant`) and after it was closed (`onCreate`, the sign-in is then lost
   and has to start again).
5. Joining through a cloud on a second tablet, with the approval on the first.
6. Strings in Dutch and Arabic fit in the choice cards and the "Ways to sync" rows.
7. Tests: the Lan suite next to the others.

## PDF and EPUB (M3)

PDFs and EPUBs are plain files in the library. Import them with "+" › Import (the picker now
offers `.pdf` and `.epub`) or save a web page as a PDF with "+" › Web page. Word, Excel and
PowerPoint files (`.docx`, `.xlsx`, `.pptx` and the 97-2003 `.doc`, `.xls`, `.ppt`) picked
there become text PDFs (DOC-11, `document/OfficeImport.ets`): the core reads their text and
writes the PDF without PDFium (see `core/README.md`), and the original goes in next to it. The
PDF opens in the PDF reader and its text can be searched; the layout, pictures and charts of
the original are not kept. Files the core cannot convert (password protected, OpenDocument,
damaged, without text) are copied as they are, and a dialog says why for each one. Tapping one opens
`document/DocumentView`, which picks the PDF or the EPUB reader. `File.pdf.md`, `Book.epub.md`
and `File.pdf.ink/` are hidden in the list next to their document (`withoutDocSiblings`), and the
grid shows the first page or the cover (`DocThumb`).

- **PDF reader** (`PdfReader`, `PdfCanvas`, `PdfSession`, `PdfLayout`): one continuous,
  zoomable canvas pair (pages and ink, plus the live stroke) instead of PDF Kit's `PdfView`,
  because `PdfView` does not expose the page geometry an ink overlay needs. Page bitmaps come from
  the core (`renderPage`/`renderTile`, when the core has PDFium) or from PDF Kit, with a small
  cache; zoomed views get sharp tiles. Ink uses the M1 `InkPage` per page (`openInkPage`), with
  undo across pages. Text selection (pen or long press), highlights with notes, search, outline,
  page thumbnails, go to page, extra margin, form fields (text, checkbox, radio) as an overlay
  that writes through `setFormValue`, the Excerpt Pen and export (flattened or with annotation
  layers). The page shown is shared for "Continue where you left off".
- **EPUB reader** (`EpubReader`, `EpubSession`, `EpubBook`, `rawfile/reader/`): an incognito
  ArkWeb view. Chapters come from the core (`epubResource`) through `onInterceptRequest` under the
  private origin `https://book.inkstead.invalid`; anything else is blocked, and the book's own
  scripts are stripped. `reader.js` paginates, turns pages, reports the location and selection,
  and draws highlights. Settings (size, theme, font, line spacing, margins, justify, paged or
  scrolling, two columns) become readium-css `--USER__*` variables and sync as `epub.reader`.
- **Positions and highlights** in an EPUB are stored in the `cfi` field as Readium Locator JSON
  (`{"href","type","locations":{"progression","totalProgression","position"},"text":{"highlight","before","after"}}`),
  the same format the Readium toolkits on iPad and Android write. Highlights are found by href and
  text quote, then by progression. Older EPUB CFI values still open.
- **Engines on HarmonyOS**: no prebuilt PDFium exists for OHOS, so the core's PDF features are
  built without PDFium here (the core's cargo feature is off for OHOS). The app then uses PDF Kit
  (`PdfKitEngine`, `PdfKitDuck.ts`) for page images, text, search and flattened export. Every
  PDF Kit call goes through `PdfKitDuck.ts`, so a renamed API only needs fixing there. Export with
  separate annotation layers needs the core.
- **readium-css** is fetched, not committed: run `scripts/fetch-readium-css.sh` once (pinned
  `@readium/css` 2.0.5, sha256 checked). It writes `entry/src/main/resources/rawfile/readium-css/`.
  Without it the reader uses `reader/reader-fallback.css`.
- Assumptions about the core: pages count from 0 (`CORE_PAGE_BASE` in `DocModel` is the one
  place to change), EPUB hrefs are paths from the root of the zip, and byte results arrive as a
  `Uint8Array` (`bytesOf` also takes an `ArrayBuffer` or a number array).
- The stub core opens a 3-page PDF with blank pages (sample text, outline and a small form) and a
  two-chapter EPUB, so the readers work without the native core.

## To check in DevEco Studio (M3)

Written without a compiler or a device. The pure files (`DocModel`, `PdfText`, `PdfLayout`,
`EpubBook`, `StubDocument`) and the `Document` suite ran in Node; `PdfSession`, `EpubSession`,
`PdfKitEngine` and `DocumentBridge` were type-checked with `tsc` against stubbed kits. Check:

1. ArkTS compiles, in particular `@Observed`/`@ObjectLink` form field boxes, `Canvas` with
   `OffscreenCanvas` for export, `Web` with `javaScriptProxy`, `onInterceptRequest` and
   `incognitoMode`, and `Record<string, Object>` literals in `EpubBook`.
2. PDF Kit names in `PdfKitDuck.ts` and `PdfKitEngine.ets`: `pdfService.PdfDocument`,
   `loadDocument`, `getPageCount`, `getPage`, `getWidth`/`getHeight`, `getCustomPagePixelMap`
   (else `getPagePixelMap`), `getGraphicsObjects` with text objects and their bounds (y is
   flipped from PDF user space), `addImageObject`, `saveDocument`, `releaseDocument`.
3. The napi names match `index.d.ts` once inkstead-ohos has the M3 exports (`openDocument`,
   `importWebPage`, `InkDocument` methods in camelCase, `DocKind`/`FieldKind` as lowercase
   strings) and that `renderPage` fails cleanly when the core has no PDFium.
4. A 1,000-page PDF opens fast and scrolls without loading every page; pinch zoom stays sharp.
5. The pen draws on pages and in the margin, fingers pan and zoom, and a two-finger tap undoes.
6. EPUB: chapters load from the private origin, readium-css paginates (also right to left for an
   Arabic book), taps and swipes turn pages, highlights reappear after reopening, and a position
   written on the iPad or Android opens at the same spot.
7. Web page to PDF: the hidden web view loads the page, and the core writes the PDF.
   Office files: import a `.docx`, `.xlsx` and `.pptx`; each gives a PDF next to the original,
   and a password protected file gives the dialog. Not tried on a device yet (the emulator image
   only runs in mainland China).
8. Arabic: the readers' bars, sheets and sidebar mirror; page canvases do not.
9. Tests: the Document suite next to the others.

## Voice notes and transcripts (M5)

`speech/`: `VoiceNotesView` (the Voice notes place and the phone's Voice tab), `VoiceRecorder`,
`SpeechCenter` (settings and the queue), `TranscriptView` (in the audio panel),
`SpeechSettingsSection` and the pure `SpeechModel` (tested in `Speech.test.ets`). The core's speech
calls are checked with `typeof` (`hasSpeech`), so a core without them shows "Voice notes need a core
with the speech API". The stub (`core/StubSpeech.ets`) keeps typed messages in memory.

- Voice notes (AUD-07): title, "N messages · a Markdown file in Voice notes/ · transcribed on this
  device", conversation chips (Inbox first, + makes "Conversation 2"), messages by day, tinted text
  bubbles in Inkstead Text, voice cards with play, bars read from the audio, length and the transcript. The 64 vp
  microphone records while held (slide to the start edge cancels, up locks, a tap locks) or tap to
  start and stop. Long press: Copy text, Edit transcript (an inline field), Transcribe again, Move to
  a new note, Make task (`todo.txt`), Delete. While a note plays the word spoken now is highlighted
  and a tap on a word plays from it; paragraphs take the direction of their first strong character.
  `SpeechCenter.repair` runs at launch.
- Recording: `AVRecorder` writes ADTS AAC-LC into the core's chunk as for a notebook recording, and
  an `AudioCapturer` reads the same microphone as 48 kHz PCM for the level and keeps it at 16 kHz in
  `filesDir/speech-pcm/`, so the queue can give the core that file without decoding the AAC.
- Queue (AUD-08): one job at a time; `runSpeechJob` runs on the core's worker thread. It pauses on a
  hot device (`thermal` at HOT or above) or under 20 % battery while not charging, and follows "Right
  after recording", "While charging" and "Only when I ask". A job without kept PCM (a notebook
  recording, imported audio, a voice note from another device) is decoded first, see "Audio
  decoding" below. `scripts/build-core.sh` builds whisper.cpp (CPU, NEON) into the core
  (`INKSTEAD_WHISPER=0` leaves it out, and jobs then end with the core's message).
- Transcripts (AUD-11): the audio panel shows the selected recording's transcript with times and
  speakers, the current word during playback, tap to play from a word, and search. With none yet
  it offers Transcribe; a notebook recording is queued when it stops unless the setting is "Only
  when I ask".
- Models (AUD-09): Settings lists the models (recommended for this device's memory from
  `hidebug`), downloads with progress and stop, deletes, and keeps downloads to Wi-Fi when asked.
- Audio decoding: ArkTS has no decoder, so `core/crates/inkstead-ohos/src/media.rs` drives the
  system codecs from the NDK (`AVSource`, `AVDemuxer`, `AudioCodec`; the native library links
  `libnative_media_*.so`) and `audio/AudioDecoder.ets` calls it: `decodeAudio` writes a job's 16 kHz
  PCM, `audioPeaks` gives the voice note bars (a long file is read at one point per bar), and
  `convertAudioToAac` turns picked MP3, WAV, FLAC, Ogg and Opus files into mono 48 kHz AAC-LC in ADTS
  for `importRecording`, as Android does; M4A and AAC are kept as they are. The sample work is in
  the core (`audio::pcm`). With the stub core the queue still cancels jobs without kept PCM and the
  bars come from the id. The pure decisions are in `audio/AudioDecodeModel.ets`
  (`AudioDecode.test.ets`).
- Not done yet on HarmonyOS: editing cues, renaming speakers and export in the panel, the lasso's
  stretch and "Insert as text box", photos in the composer, picking an existing note for "Move to note", the service widget
  for a voice note, and a live transcript.

To check in DevEco Studio:

1. ArkTS compiles: `VoiceNotesView` (touch handling on the microphone, `bindContextMenu` with a
   parameter, `ListItemGroup` headers), `SpeechSettingsSection` (`hidebug.getSystemMemInfo`,
   `connection.getNetCapabilities`, `i18n.System.getDisplayLanguage`) and `SpeechCenter`
   (`batteryInfo`, `thermal`).
2. `AVRecorder` and `AudioCapturer` share the microphone during a voice note, and the kept PCM is
   about 32 kB per second.
3. With a core built with whisper.cpp and a model installed, a 30-second note has a transcript in
   about ten seconds.
4. Tests: the Speech suite next to the others.

## Search everywhere, formulas and graphs (M5)

- Search (AUD-14, design flow 5): `LibraryApi.searchAll` asks the core, which finds typed text,
  handwriting, scans, PDF text and spoken words in transcripts (an older core answers with its
  text hits). The screen shows source tabs with counts (All, Handwriting, Audio, PDF, Typed,
  Scans), results grouped per item with up to three hits and "N more", where each hit is
  ("Handwriting, p. 3", "Audio, 16:44", "PDF, p. 113"), "Matched a likely reading", and a banner
  while pages are still being recognized. A hit opens where it was found: `SearchModel` keeps a
  jump that the notebook takes when it opens (its page, with the matched words in yellow drawn
  by `PageCanvas`, or its recording two seconds before the word); PDF hits open their page and
  text hits their line.
- Formulas (AUD-18): Math in the lasso menu and Formula in the insert menu. On strokes, the core
  draws them into a gray picture (`prepareSelection`), Core Vision Kit reads its lines
  (`MathReader`), and the core turns the words into LaTeX (`mathFromWords`); there is no math
  model in the core yet, and the sheet says the text recognizer read it. The math sheet shows
  the core's display text and LaTeX, Evaluate, Solve for x, Graph, Copy LaTeX and Insert as
  formula, decimal places and angles; the decimal separator follows the language. A selected
  formula or graph opens again from Math.
- Graphs (AUD-19): Graph in the math sheet or the insert menu puts a graph object on the page and
  opens the graph sheet: one function per line, sliders, grid, equal scale, drag to pan, pinch to
  zoom, tap a curve for its nearest point, zeros, extrema and crossings. The core samples;
  `drawGraph` draws on the page (from `CanvasRenderer`) and in the sheet.
- Not done: KaTeX in the sheet (display text instead), live evaluation after `=`, back to
  handwriting, and two-finger pan inside a graph on the page (it pans in the graph sheet).

## To check in DevEco Studio (M5 search and math)

Written without DevEco Studio or a device. `SearchModel`, `MathModel` and `LibraryApi` were
type-checked with `tsc` against the module's `index.d.ts` and stubbed kits, and the `SearchMath`
suite ran in Node. Check:

1. ArkTS compiles: `SearchView`, `MathSheets` (`PanGesture` with `parallelGesture(PinchGesture())`
   on a `Canvas`, `@Prop @Watch`, `Slider`, `Toggle`), `MathReader` (`image.createPixelMap` with
   `srcPixelFormat`, `textRecognition.recognizeText` with `TextRecognitionConfiguration`), and the
   new branches in `NotebookEditor`, `PageCanvas` and `CanvasRenderer`.
2. The napi names match `index.d.ts` (`searchAll`, `mathEvaluate`, `mathFromWords`, `graphPlot`,
   `graphTrace`, ...), with errors in the `error` field instead of thrown.
3. Core Vision Kit reads a handwritten `3/4 + 2^5` from a lasso selection, and Math falls back to
   typing when it reads nothing.
4. A handwriting hit opens its page with yellow boxes on the matched words; an audio hit plays
   from two seconds before the word.
5. Tests: the SearchMath suite next to the others.

## Summaries, questions and the AI log (M5, AUD-15 to AUD-17, AUD-20)

The `ai/` folder. The core does the work (sources, chunks, the question index, prompts, HTTP,
the log; see `docs/formats/ai-format.md`); the app shows it. `InkLibrary.aiAssistant()` comes
from the "M5 AI" block of `index.d.ts`. The stub core has no AI, so without the native library
every AI entry point stays hidden.

- Engine (AUD-15): Settings › Speech and AI, after the M6 sections: Off, Local model, Own API key
  (OpenAI-compatible or Anthropic, or a custom adapter from the library) and Own server. The
  connection syncs; the key does not. `AiKeys` keeps it in the Asset Store under the core's
  `ai-key-…` alias (`DEVICE_FIRST_UNLOCKED`, this device only) and hands it to each call.
- Summaries (AUD-16): "Summarize" in the More menu of a note or notebook opens the AI sheet with
  the engine chip, the format, the streamed text, Stop, Copy, Insert (notes; one undoable edit
  after the front matter and title) and "Insert as new note".
- Questions (AUD-17): "Ask about this note/notebook" opens the chat with This note, This folder
  and Everything; source numbers and cards open the spot, "Not in your notes." when nothing
  fits, and "Save as note".
- Privacy (AUD-20): before text leaves the device the sheet shows the consent step (tokens,
  passages that can be left out, the exact text; Send or Cancel). Consent per request, session
  or note; `#private` and the tags and folders in Settings never leave the device; the AI log
  sheet lists every external request on this device and clears it.
- Strings: `resources/{base,nl,ar}/element/string_ai.json`. Answers in Arabic are laid out right
  to left.
- Tests: the `AiModel` suite (failures, insert position, right to left, names, exclusion fields,
  where sources open).
- Local model: `scripts/build-core.sh` builds llama.cpp (CPU, NEON) into the core. "Local
  model" can be chosen once an answer model is installed and loaded (Local models in the same
  section); an installed embedding model gives the question index vectors. Without models it
  says it is not available, and questions use keywords only (the sheet says so). Not run on a
  device yet.
- Not done yet: a system model, the managed setting that turns external engines off (the core
  call `setExternalAllowed` is there; no enterprise policy is read yet), and "Do it locally" on
  the consent step (disabled until there is a local model).

## To check in DevEco Studio (M5 AI)

Written without a compiler or a device. Check that ArkTS accepts the `bindSheet` of the AI panel
in both editors, the Asset Store calls (`asset.addSync`, `querySync`, `removeSync` with
`Tag.ALIAS`, `Tag.SECRET`, `Accessibility.DEVICE_FIRST_UNLOCKED`, `SyncType.THIS_DEVICE`), the
`onText` callback of `AiPlan.run` updating the sheet while text streams, and that the napi names
match the M5 AI block of `index.d.ts`.

## Backups to WebDAV and Nextcloud (M8, SYN-19 and SYN-22)

The `backup/` folder, Settings › Backup (under "Backup and export"). The core does the work
(`docs/formats/webdav-backup.md`); the calls come from the "M8" blocks of `index.d.ts` and are
checked with `typeof`, so a core without them shows "This build of the core cannot make backups
yet".

- Not set up: server address, user name and app password; Connect calls `connectWebdav`. The
  core keeps the address and the user; `BackupPasswords` keeps the app password in the Asset
  Store under `backup-webdav-<library id>` (`DEVICE_FIRST_UNLOCKED`, this device only), never in
  a file or a log, and hands it to each call.
- Set up: the server and user, "Back up now" (`backUpNow`) with the last backup time and the
  last error, the automatic backup picker (Off, Every day, Every week; `setBackupSchedule`),
  Restore and Disconnect. Disconnect calls `disconnectWebdav` and removes the password; the
  backups on the server stay.
- Scheduled backups run only while the app is open: on start and whenever it comes back to the
  foreground, Index asks `backupDue()` and then calls `backUpNow`. There is no WorkScheduler
  extension for it yet.
- Restore lists the backups (`listBackups`, newest first). After the confirmation,
  `restoreInkBackup` in `CoreBridge.ets` unpacks the backup into a new folder under
  `filesDir/libraries/` with `restoreWebdavBackup`, opens it and makes it the app's library the
  same way as a join; the library that was open stays in its folder.
- "Encrypt backup" (`setBackupEncryption`) encrypts the whole backup with the password for
  encrypted notes (`docs/formats/backup-encryption.md`). Without one yet, the row asks
  `EncryptionCenter` for the "Choose a password" sheet and turns on once it is set. Encrypted
  backups show a lock in the list; restoring one asks for the password or the recovery code in
  a card above the list, checks it with `checkWebdavBackupPassword` before the library is
  switched, and restores with `restoreWebdavBackupWithPassword`.
- Errors from the core start with "sync: "; the page shows the message without it.
- The stub keeps a pretend server in memory; the password `wrong` is refused, so the error text
  can be tried out.
- Strings: `resources/{base,nl,ar}/element/string_backup.json`.
- Tests: the Backup suite (error text, schedules, the server line, the settings record, the
  stub's backups) and the OneDrive cases in the Lan suite.
- Not checked on a device yet: the page in light and dark, Arabic and Dutch, a real Nextcloud,
  restoring a large backup and switching to it.

## Working together (M8, SYN-24 to SYN-26)

Design: [collaboration.md](../docs/collaboration.md). `collab/` holds the screens (`LibrariesView`, `ShareSheet`,
`PeerAvatars`) and `CollabCenter`, which every editor goes through so a failing call never takes one down.

- Libraries, invites, join requests, roles, sharing a folder or note, presence (avatars, "Sara is here, line 12",
  pens on a page) as before. LAN between members works without the server (nothing to set up in the app).
- Without a server (sync over the same Wi-Fi only) the share sheet works too
  ([collaboration.md 3.3](../docs/collaboration.md#33-without-a-server)): a note that people join on this network
  while the app is open, no "Ask me before someone joins" (an admin always lets people in), and the new invite as a
  `QRCode` next to the link. The join view says so for a LAN invite (`InviteLink.overLan`; `isLanInvite` and
  `sharesOverLan` in `CollabModel`).
- The people row of a shared library has **People**: **Follow** someone (a notebook turns to their page and shows
  their part; moving the page by hand, writing or tapping "Following ×" stops it) and **Show authors** (strokes
  drawn again in each person's color). The note editor (RichEditor) can't color text or scroll to an offset yet, so
  a note lists who wrote which lines, follows the leader's place by moving the caret, and reports no place of its
  own to people who follow.
- Mounts: a folder lists the shared items shown in it; a long press removes one. The Libraries page has "Show in My
  library" for each shared library while My library is open.

Checked here: `assembleHap` and the hypium tests (`Collab.test.ets`: viewport and follow arithmetic, what the
core sends, author runs, LAN invites). The emulator is China-only, so nothing ran on a device.

## Custom toolbar, eye comfort and e-ink mode (M9)

`common/DisplaySettings.ets` keeps the state in the `display` preferences and calls the core's display
functions (`toolbarLayoutParse`, `eyeComfortTint`, `looksLikeEink`, ...); without the native library small
stand-ins do the same. Settings shows `components/DisplaySettingsSection.ets`.

- **Toolbar**: Settings › This device › Toolbar opens a sheet: the position (Top, Left, Right, Floating), the
  tools on the toolbar (long-press and drag in the list, or the arrow buttons), the tools to add, and Back to
  the default toolbar. "More" is the tools button and always stays. `ToolTray` reads the layout from
  AppStorage (`inkstead.toolbar`); `vertical` turns it into a rail. Phones keep the floating tray.
- **Eye comfort**: on or off, the strength, and a schedule with `TimePickerDialog`. Index lays the tint over
  the app (`hitTestBehavior(HitTestMode.None)`, so touches go through); sheets and dialogs are not tinted.
  A timer waits for the next edge of the schedule; returning to the app checks again. Synced as
  `eyeComfort` through `AppSettings.applyRemote` and `pushAll`.
- **E-ink mode**: AppStorage's color mode becomes `EINK_COLOR_MODE`, so `inkColors` gives the e-ink tokens to
  every screen and nothing is drawn dark; the system color mode is light. No toast fade, no tray shadow,
  larger tool buttons.
- **Offered on e-ink devices**: on a device the core recognises from `deviceInfo` (such as a Huawei MatePad
  Paper), Index offers e-ink mode once.
- Strings: `resources/{base,nl,ar}/element/string_display.json`. Tests: the Display suite.
- Not checked on a device yet.

## Libraries in cloud folders (M8)

Settings › Library location opens or creates a library in a folder picked with
`DocumentViewPicker` (`selectMode: FOLDER`), such as one Huawei Drive syncs, and opens it directly
with `openLibraryInCloudFolder` (`docs/cloud-folders.md`). The picker URI becomes a path through
`fileUri.FileUri`; "New library in a folder…" makes a subfolder with the typed name.
`DeviceSettings` keeps the path, the URI and that it is a cloud folder.

- Permission: the app tries `fileShare.persistPermission` after picking and
  `fileShare.activatePermission` at each start, before Index opens the library. Both need
  `ohos.permission.FILE_ACCESS_PERSIST`, which only AppGallery Connect grants, so it is not in
  `module.json5`. Without it the page says "Inkstead can open this folder until the app closes.",
  and after a restart the library on this tablet stands in while the page offers "Pick it again".
- `rescan()` runs when the app comes to the foreground, every 30 seconds while it is there, and on
  "Check now". The binding is synchronous and a library object cannot go to a worker, so it runs on
  the UI thread after a `setTimeout`.
- Folder selection is documented for 2-in-1 devices (`SystemCapability.FileManagement.
  UserFileService.FolderSelection`). The app asks for a folder anyway and says "Pick a folder." when
  the picker gives something else.
- Strings: `resources/{base,nl,ar}/element/string_location.json` and `plural_location.json`.
- Tests: the Location suite and the iCloud case in the Lan suite.
- Not checked on a device yet: the picker on a tablet, Huawei Drive folders, the permission
  without FILE_ACCESS_PERSIST, two devices sharing one folder, the page in light and dark, Arabic
  and Dutch.

## Tabs, split view and picture-in-picture (M9)

Opening a note, notebook, PDF or EPUB, or a knowledge file from anywhere opens it as a tab in the
workspace (`workspace/`) that covers the library, or brings its tab to the front. The core keeps
the tabs per device (`workspace()` and `setWorkspace()`, the "M9 tabs" block of `index.d.ts`);
every change is saved through `setWorkspace` and the app keeps what it returns. On launch the
workspace comes back on the tab that was in front. The stub keeps the tabs in memory and repairs
them the way the core does (`normalizeWorkspace`).

- Tab strip: Library (the tabs stay; a "N tabs" pill at the bottom trailing corner of the library
  brings them back), one chip per tab with its kind and a close button, + for the quick switcher.
  Long press or right click on a chip: Open beside, Float, Close, Close other tabs. An editor's
  own close button and Back close its tab; the neighbour on the right, else on the left, comes to
  the front.
- At the large breakpoint: two panes with a divider (drag the grip, 0.2 to 0.8, saved), swap and
  close-split buttons in the strip; the floating window (320×420 vp, drag by its title bar, resize
  from the corner, kept inside the workspace) with bring to front and close. Below it: one pane,
  no split and no window, but the tabs work the same.
- Each pane's editor lays itself out by the pane (HDS component-level breakpoints): in split view each
  side by its own width (`paneBreakpoint` in WorkspaceModel, by the saved ratio: it changes when the divider is let go),
  so an 840 vp window gives two phone-form editors and a 1280 vp one two md editors; the floating
  window is always sm (phone tray and title bar). Alone, an editor follows its window. The notebook,
  Markdown, PDF and EPUB editors (and Views and the task date picker inside them) read it through `bp()`.
- Drag and drop between the panes: the lasso bar has a grip (hold and drag) that carries the
  selection as `application/x-inkstead-inkj` (the `copy` fragment), its text boxes as plain text
  and its SVG picture as an image. On another page it is pasted at the drop point (`paste`); on a
  note it is drawn into a PNG, imported next to the note and embedded (`![[…]]`). Text dropped on a
  page becomes a text box, an image an image object; on a note, text goes in at the caret and an
  image is imported and embedded.
- Open in new window (tab menu and the library's item menu, on tablets and 2-in-1 devices): the
  item opens in an extra window, a tab moves out of the window it was in. Each extra window is an
  instance of `WindowAbility` with the launch type `specified`; `abilitystage/AppStage.ets` keys
  the instances by window id. Chosen over a sub-window (`createSubWindow`): a sub-window floats
  inside the app's own window and goes away with it, while a UIAbility instance is a window of its
  own to the system (split screen on a tablet, a free window on a 2-in-1, its own entry in the task
  view). The abilities share one process and one ArkTS engine, so the open library, AppStorage
  (theme, eye comfort tint, the app lock state) and the study timer are shared; the window id and
  the item to open travel in a `LocalStorage` per window (`pages/WindowPage.ets`).
- Each window keeps its own tabs in the core (`windowWorkspace` and `setWindowWorkspace`); the main
  window keeps `workspace()`. The windows that were open come back when the app starts again
  (`WindowCenter.restore`). Closing an extra window while the app stays open, or closing its last
  tab, forgets it (`closeWorkspaceWindow`). Each window gets the app lock's covers and the task
  view's privacy mode (`LockCovers.add`). Not tested on a device yet.
- Edits in one window show at once in the others (`common/WindowSync.ets`): the windows share the
  core's note and page objects but each editor draws its own copy, so after each edit an editor
  posts, and the others take the note's text as one edit or read the page's strokes again.
- The extra window has no library of its own: Library and tags bring the main window to the front.
  Its layout follows the main window's breakpoint (AppStorage is shared). Dragging a tab out to
  make a window is not offered (no such gesture on HarmonyOS). Tab
  pages are not followed while you turn pages (a tab reopens where its editor saved its place).
- Strings: `resources/{base,nl,ar}/element/string_tabs.json` and `plural_tabs.json`.
- Tests: the Workspace suites (tab logic, split and window moves, the window frame, drop helpers,
  the stub) and the Window suites (per-window tabs, moving a tab out, forgetting a window, the
  edit between two windows).
- Not checked on a device yet: extra windows (the emulator is China-only), the panes and the floating window with real editors side by side
  (the notebook editor picks its layout from the window's breakpoint, not the pane's width), the
  drag grip and drops (whether the Markdown editor's own text drop also runs next to ours), right
  to left, light and dark.

## Phone layouts (M9)

The rules are in [design/phone.md](../design/phone.md); on HarmonyOS they hang off the `sm` breakpoint and live
in `common/Breakpoints.ets` (`isPhone`, `toolbarPosition`, `trayTools`).

- `PhoneFrame`: Today, Notes, Study, Tasks and Voice in the bottom tab bar. The Notes tab shows the library; its
  places menu has Recent, Pinned (new), Tags and Trash, and the library home has the pinned items above the rest
  as on a tablet. The grid has two columns.
- Tabs: one pane, no split view and no floating window (below the large breakpoint, `WorkspaceView.wide`).
- Notebook: the toolbar floats on a phone whatever this device chose (`Breakpoints.toolbarPosition`), and the
  tray shows the first seven tools of this device's toolbar (`Breakpoints.trayTools`); the tools button stays.
  Settings › Toolbar shows a line about this on a phone instead of the position buttons
  (`display_phone_toolbar`). Page overview, pen box, paper picker, the note's info with the graph and the PDF
  sidebar open as sheets or full width, as before.
- Tests: the Breakpoints suite (the phone bound, the floating toolbar, seven tools in order, Pinned in the Notes
  menu).
- Not run on a phone: DevEco's phone and tablet emulator images can only be downloaded from mainland China, so
  the phone layout builds and passes its hypium tests but has not been seen on a screen. To check on a phone: the tab bar and the places menu, the floating tray with
  a custom toolbar of more than seven tools, the notebook title bar at 360 vp, the sheets, and right to left.

## Folder colors, covers and pinned items (M9)

`looks/` holds the screens' side of the core's M9 calls (see `core/README.md`, "API added in M9"):

- `LooksModel.ets` (pure, tested): palette names to the light and dark colors, symbol names to
  HarmonyOS system symbols (`sys.symbol.*`, the closest ones: star_fill, heart_fill,
  book_pages_fill, briefcase_fill, graduationcap_fill, laboratories, lightbulb_fill, music_fill,
  house_fill, map for the globe, calendar, square_and_pencil; pin_fill for pins), cover values,
  cache keys, the picture size and the item menu entries.
- `LooksBridge.ets`: `libraryHasLooks`, the free functions with the stub's answers, the photo
  picker (scaled to 1200 px on the long side, JPEG quality 85) and an in-memory cache of decoded
  covers keyed by path, cover, modified time and width. `notebookCover` is synchronous in the
  binding and a library object cannot go to a worker, so it runs after a `setTimeout`; decoding is
  asynchronous in Image Kit.
- `LooksViews.ets`: the folder art of a tile (a filled folder in the color with the symbol in white),
  the small icon of list rows, the sidebar and the folder picker, a notebook's cover over its tile,
  and the pin badges.
- `LooksSheets.ets`: "Color and symbol" and "Cover", overlays like the folder picker; changes apply
  at once.
- The library home shows a Pinned shelf above the items; the sidebar's Pinned place lists them.
  The item menu gains Pin/Unpin, "Color and symbol…" (folders) and "Cover…" (open notebooks) when
  the core has the calls. The stub keeps the looks on its nodes (`core/StubLooks.ets`) and draws no
  pictures, so built-in covers show their color.
- Strings: `resources/{base,nl,ar}/element/string_looks.json`.
- Tests: the Looks suite (LooksModel and StubLooks).
- Not checked on a device yet: the symbols' look, the sheets in light and dark, Arabic and Dutch,
  the photo picker, and covers drawn by the real core.

## App lock and locked notebooks (M9)

See `docs/formats/app-lock.md`. `encryption/AppLockModel.ets` (pure, tested) holds the setting and
the rules (`PlainAppLockRules`; `CoreBridge.appLockRules` uses the core's when it has them), the menu
entry and the tab check. `encryption/AppLockCenter.ets` keeps the setting in preferences
(`inkstead-privacy`), the locked state, the system check (User Authentication Kit with PIN, face and
fingerprint at ATL1), the windows' privacy mode and the locked notebook calls;
`encryption/AppLockView.ets` the lock screen and Settings › App lock. `encryption/LockState.ets` is the locked state
for the rest of the app: what may not act or show while locked waits there for the unlock.

- App lock: each ability starts it and passes its window's background and foreground. Until the setting has been
  read, the app counts as locked. If reading it fails, the lock counts as off, which is open before release. A later
  change reads it again: if it turns out to be on, the app locks straight away, and the change isn't made.
- Each window has its own time away (`WindowTimes`), on a clock that nobody can set. It ends only after that window's
  return was checked. When one was away too long, every window locks. A real unlock ends all old times, and a window
  that is still away counts from then. With "Immediately", each return locks, also from one full-screen window to
  another.
- Index and WindowPage draw the lock screen over their page. ArkUI draws sheets, dialogs, menus and popups above the
  page, so each window also gets two covers (`LockCovers.add`): the lock screen as a dialog (`LockLayer`) and a window
  of its own (`LockWindow`). They go up when that window is left with the lock on. The dialog goes back to the top when
  a sheet, cover or menu opens through the shared helpers. `LayerStack` keeps each dialog and lock window until it
  has really closed, also one that was made but couldn't be shown, and notices when one goes away. Nothing under the covers closes, so typed text stays. A cover that can't open is
  tried again. A window that was used and has neither goes to the background once both have failed, still locked. **How
  the person reaches Unlock then isn't solved yet.** A window that only opened after the lock has nothing above its
  page, so its page's lock screen is enough. The person gets one prompt per lock; after that, the button asks.
- While locked, dialogs and toasts wait for the unlock. Share panels, save screens and the print dialog also wait
  until their own window is in front (`LockState.whileUnlocked`). If that window is gone, they don't open, and a message
  says that it didn't work.
- A join, restore or recovery that ends while locked changes the open library only after the unlock
  (`WaitingLibrary`). Each one opens in the order it ended, also after a restart.
- Requests from other devices and people can't be answered while locked, and a lock answers none. The core's own time
  limit still applies. The second display of a presentation turns black.
- While the lock is on, also when unlocked, media controls and the study timer's notification don't name the recording
  or the subject (`LockState.hidesNames`), and reminders leave out their text.
- Privacy mode (`ohos.permission.PRIVACY_WINDOW`) is on while the app lock is on, or a locked notebook or a recovery
  code is open. If it fails 5 times, a warning asks before a locked notebook or recovery code shows (`PrivateGate`,
  `PrivateView`). Nothing shows without that choice, and it counts for that one time only. After that, it's hidden
  while its window isn't active, and the dialog cover goes over the whole window. Privacy mode is tried again every 5
  seconds, and a message says when it works. **Not tested on a device yet:** whether the cover is there before recent
  apps can show the content.
- Quick capture while locked: with the switch on, a capture (service card, shortcut, link) makes a typed note. The
  main window's lock window shows only that note, in a plain text field (`LockedNote`), not in the Markdown editor. If
  that window can't open, the note isn't shown. Back or Done goes to the lock screen once the note is saved. If it can't be
  saved, the first time says so, and the next one closes it all the same, so Unlock can always be reached. `QuickNote`
  checks the note's own id and text before it shows and before each save. When something else changed the note, it
  leaves it alone, and the whole text goes to a new note. The check and the write aren't one step in the core yet
  (CG-1). Text that can't be saved stays in memory, is tried again, and can be read, saved and copied after the unlock
  (`UnsavedNotesSheet`). **It is lost if the app ends first.** With the switch off, and for any other launch, the intent waits and runs after unlocking (`lockedIntent` in
  `AppLockModel.ets`).
- Locked notebooks: "Lock notebook" and "Remove lock" in the item menu, "Lock now" in the notebook's
  More menu, a shield lock on the tile; Index and TabPane ask `notebookAccess` before opening, and a
  tab whose lock came back closes (or shows a shield and Unlock when it is restored). While the core
  sets `titleHidden`, the library, Recent, Pinned, the quick switcher, tabs and the graph say "Locked
  notebook" (`shownName` in `AppLockView.ets`) and the menu has no Rename; Settings › Encrypted notes
  has "Show titles of locked notebooks" (synced, off). The stub (`core/StubEncryption.ets`) follows
  the core's rules.
- Strings: `resources/{base,nl,ar}/element/string_applock.json`.
- A change of the setting counts, and shows, only once `flush` has saved it (`LockSetting`, with the preferences in
  `LockPreferences`). One that can't be saved is taken out of the preferences again, and the screen says so. Changes
  run one at a time, and each changes only its own part.
- Tests: the AppLockModel, AppLockNow, LockCovers, LayerStack, LockSetting, PrivateView, QuickNote, WindowTimes and
  StubLockedNotebooks suites (rules, times away, covers that fail, saving that fails, what waits for the unlock,
  captures while locked, hidden titles). `ohosTest/ets/test/AppLock.test.ets` runs the real lock screens on a device,
  also with two windows, but without the system's prompt (`applock.test`, `applock.clock` and `applock.fail`, debug
  builds only).
- None of the app lock has run on a device yet (the phone and tablet emulator images are China-only). The steps are in
  `docs/release/app-lock-harmony-device.md`. Until they pass, nothing here shows that the lock covers everything, or
  that the task view and screenshots hide the app.

## Flashcards and review sessions (M7, LRN-03 to LRN-05)

The `study/` folder. The core finds the cards in the Markdown notes, schedules them with FSRS
and keeps the reviews; the app shows them. `StudyCore` is the one place the screens call (the
M7 block of `index.d.ts`); the stub library answers with a small sample deck from
`StubStudy`, so the screens and the tests run without the native core.

- Study place (flow 6, Home A2/A3): the sidebar's Study and the phone's Study tab show today's
  plan ("12 cards are waiting, about 2 minutes"), Start studying (or Practice more when nothing
  is due), the cards up next with their phase, the daily goal, the week, the last three months
  and the decks as a shelf with their new, learning and due counts. "New deck" makes
  `Flashcards/<name>.md` with the deck tag and a first card and opens it. Statistics are the
  second tab.
- Review session (Review A1): over the whole window (`bindContentCover`), the card with its
  deck and kind, a scratch area to write the answer first (not saved), the turn, and Again,
  Hard, Good and Easy with the time until the card comes back (Wrong and Right for a preset with
  two buttons, and in Practice). Cloze gaps are boxed, occlusion cards cover their shapes, and
  each paragraph of a card takes its own text direction. Undo, Edit card (opens the note at the
  card), Bury, Suspend and Open source; Space turns, 1 to 4 rate, U undoes, E edits, S suspends,
  Esc closes. After the last card a summary shows the cards, time, right share, the ratings and
  the streak, with Study 10 more new.
- Statistics (Stats A1): 7 days, 30 days or a year, for all decks or one; streak, reviews,
  retention against the target, time a day, the study days over the year, reviews a day split
  into right and Again, the next 30 days, and a note when the scheduler was trained on the
  user's own reviews.
- Markdown editor: a cards button in the title bar when the note has card blocks (in the
  warning color when a card has no answer or is in its deck twice); its menu lists the blocks
  with their deck and number of cards, and a tap goes to the block.
- Strings: `resources/{base,nl,ar}/element/string_study.json` and `plural_study.json`, made from
  the Android translations.
- Tests: the Study suite (card sides, cloze runs, intervals, the overview and shelf, a review
  session and Practice against the stub).
- Not done: reading cards aloud (the system's text to speech does not cover these languages),
  and training the scheduler in the background (the core call is there; the note shows when
  another device trained it).

## Cards from handwriting (M7, LRN-06 and LRN-07)

- Make flashcard (lasso menu, flow 6 "Make" A1/A2): the lasso is the question, and the
  flashcard panel opens beside the page on a tablet or over its lower part on a phone, so the
  page stays usable. The answer is the next lasso (Select on page), typed, or written in a small
  pad; then the deck (the notebook's own, `Flashcards/<notebook>.md`, or another deck file) and
  one way or both. Quick mode saves a card for every two lassos and counts them. The core
  writes the card with SVG snapshots of the strokes and a link back to them
  (`NotebookCards.save`, `makeInkCard`).
- New flashcard (+ on Study, F9): each side is Text or Handwriting, in Simple and in Advanced. A
  written side is lined paper with Clear; its strokes go to the core as a `written` side, drawn into
  the deck as an SVG. A card half made (typed or written) survives a swipe-away of the sheet (F11).
  Tests: NewCard (a written front and a typed back, switching faces, a written card both ways).
- Occlusion card (lasso menu, "Tape" A2/A3): the lassoed ink is the picture, and tape in the
  lasso gives the first shapes. In the editor over the whole window, drag over a part to add a
  shape, tap one to label or delete it, and choose Hide all, guess one or Hide one, guess one.
  Each shape is a card.
- The page: strokes that became a card get a small card mark at their top right corner, and the
  page menu says how many cards came from the page and turns the page's tape into occlusion
  cards.
- Reviews: "Update from source" in the More menu draws a handwriting card's pictures again from
  its strokes.
- Tests: the StudyCards suite (a card from a lasso and a typed answer, quick mode, occlusion
  shapes, previews and written answers).
- Not done: a PDF or picture under the ink is not sent along as a PNG (the card shows the ink
  only), recognized text is not added to the card, freehand occlusion shapes (rectangles only),
  and Cornell pages.

## Quizzes (M7, LRN-08)

- Quiz in the Study place: a sheet sets up a quiz from all decks, one deck or a quiz file (a
  note tagged `#quiz`), with the number of questions, the kinds (multiple choice, true or false,
  type the answer, mix and match), a time limit, hard cards only, shuffled answers and "Counts
  as review" (remembered on the device). The core picks the questions and their distractors;
  with too few cards, or no hard ones, the sheet says so in the app's language.
- The quiz covers the window (`QuizRun`): the question in the reading font, cloze gaps boxed;
  choices turn green or red; typed answers are checked by the core, with "Almost right: count
  it?" for one letter off; in mix and match a tap on each side pairs them, and each pair shows
  its number. Enter goes on to the next question. A time limit counts down in the top bar and
  ends the quiz. Closing a quiz with answers, also by the back gesture, asks first.
- Results: the score, the questions answered wrong with their right answers, Practice mistakes
  (a new round of those, without a time limit), and Export as HTML (one file that works
  offline, saved where you pick). With "Counts as review" a deck quiz rates its cards Good or
  Again.
- Card pictures in a deck quiz are found through the library's links, since such a quiz has no
  note to look next to.
- "Write the answer" is not offered: there is no handwriting check in the app yet. A written
  question from a quiz file shows the answer, and you grade yourself.
- Tests: the Quiz suite (the answer check, a deck quiz that counts as review, choice, true or
  false and mix and match, the right answers in the results).

## Study timer and focus mode (M7, LRN-09 and LRN-10)

- The timer lives in the core, with its end time in the synced study state, so it runs on with
  the app closed and a timer started on another device shows here too (`StudyTimer`). Start it
  from "Study timer" in the Study place, or "Start study timer" in a notebook's menu (the
  notebook is the subject).
- The floating timer (`StudyTimerOverlay`) sits in a corner over every screen, also over a
  review and a quiz; drag it to another corner. Its button pauses and resumes; a long press
  offers skip, stop and focus mode. After a phase without "start the next by itself" it shows
  "Short break next" with Start.
- Signals: a notification counts down to the end of the phase, and the end is a timer reminder
  (`reminderAgentManager`), which the system rings with the app closed; it is published again
  whenever the timer changes. When the app settles a phase that no reminder rang for, it shows
  the end itself.
- Focus mode (`FocusMode`): from a notebook's menu (or Ctrl+Shift+F), the More menu of a review,
  or the timer's menu, and with the timer when that is set. The system bars go away, the screen
  stays on, a notebook hides its title bar and page panel (the pens stay), and task reminders
  wait until it ends (they are taken back from the system and come back after). "Leave focus" at
  the top, or Back, ends it. A focus mode left behind by a crash ends on the next start.
- Settings › Study timer and focus: the block and break lengths, blocks before a long break,
  starting the next phase by itself, a line in the daily note, the sound at the end, and focus
  mode with the timer (synced settings `study.timer.*` and `study.focus.withTimer`).
- Statistics: a card with the study time a day and the subjects with the most time.
- Not on HarmonyOS: Do Not Disturb and pinning the screen in focus mode. Apps cannot change
  them here, so the settings are not offered.
- Tests: the Timer suite (a focus block and its break, stop, skip, the stopwatch, focus records,
  the settings and names).

## To check on a device (M7 study)

Built with `hvigorw assembleHap` and tested with the local hypium suites; there is no tablet
image for this region, so nothing ran on a device. Check:

1. The Study place on a tablet and a phone, in light and dark, in English, Dutch and Arabic.
2. The review cover: the turn, the rating buttons, keyboard keys with a hardware keyboard, and
   the scratch area with a finger and the pen.
3. Card pictures: handwriting snapshots (SVG) and images next to the note or in `_media/`.
4. The cards button and menu in the Markdown editor, and the jump to a block.
5. Make flashcard and quick mode with the pen, the panel beside the page and on a phone, the
   card marks on the page, and the occlusion editor's drag to add a shape.
6. A quiz with a time limit, the back gesture during a quiz, mix and match with long items,
   and Export as HTML.
7. The timer reminder with the app closed (sound on and off), the countdown notification
   (`isCountDown`), dragging the timer to each corner, and focus mode: the system bars, the
   screen staying on, task reminders held back and coming back after.

## Crash reports and symbols (M9, PLT-14)

See `docs/formats/crash-reports.md`. `crash/CrashCenter.ets` holds errorManager, `hiAppEvent`, safe mode and the
prompt; `crash/CrashModel.ets` the rules (tested with hypium).

- The service card runs in its own process (`org.inkstead.app:form`). Its crashes, ArkTS errors included, arrive
  through `hiAppEvent` on the app's next launch with kind `widgets:app-crash` (`processPrefix`).
- AppGallery: see crash-reports.md, "Store privacy forms".
- Symbols per release: after the release build, keep the source maps and the unstripped core:

  ```bash
  CARGO_PROFILE_RELEASE_DEBUG=line-tables-only scripts/build-core.sh release
  hvigorw assembleHap -p buildMode=release && scripts/collect-symbols.sh
  ```

  They go to `~/Inkstead-symbols/harmony/<versionName>-<versionCode>/` (or `INKSTEAD_SYMBOLS_DIR`), and to the crash
  server when `INKSTEAD_SYMBOLS_URL`, `INKSTEAD_SYMBOLS_TOKEN`, `INKSTEAD_SYMBOLS_ORG` and `INKSTEAD_SYMBOLS_PROJECT`
  are set (`../tools/symbols/upload.sh`). Locally, `hstack` from DevEco's command line tools turns a crash stack back
  with both.
