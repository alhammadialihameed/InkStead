# Inkstead for iPadOS and iOS

SwiftUI app, one universal target `Inkstead` (iPad and iPhone; on a Mac it runs as "Designed for iPad").
Minimum iPadOS/iOS 18.0. Bundle id `org.inkstead.app`, set once in `project.yml` (placeholder until the store
account exists).

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml` and is
not committed.

## Layout

```
project.yml              XcodeGen spec: app, unit tests, UI tests, scheme
project.core.yml         merged in when the Rust core is linked (INKSTEAD_CORE=YES)
scripts/link-core.sh     copies the core's XCFramework and Swift bindings into Frameworks/
scripts/generate.sh      runs xcodegen, with or without the core depending on Frameworks/
Inkstead/
  App/                   app entry, picks the iPad or iPhone shell; theme and language settings (L10n)
  Core/                  InkTypes.swift and LibraryTypes.swift (app-side types and backend protocols),
                         CoreBridge.swift (entry point), CoreAdapter.swift (the only file that uses the
                         generated types), StubCore.swift, StubLibrary.swift and StubMarkdown.swift
                         (in-memory stand-in when the core is not linked)
  Design/                Tokens.swift (generated, do not edit), Theme.swift, the mark
  Editor/                the notebook editor: canvas (UIKit), model, title bar, tool tray, pen box,
                         page panel, paper picker, SVG reader for page previews and icons
  Library/               iPad sidebar with the folder and tag trees, folder screen (grid or list, sort,
                         breadcrumb, New and Import), Move to…, Trash, Tags, Recent, the shared store
  Markdown/              the Markdown editor: text view (TextKit 2), styling from the core's spans,
                         reading view (WKWebView), formatting bar, link picker, outline and info panels
  Search/                search screen (all sources, source tabs, jump to the match) and quick switcher
  Math/                  formulas and graphs (M5): math sheet, graph sheet, drawing on the page
  Phone/                 iPhone tab bar: Today, Notes, Study, Tasks, Voice
  Settings/              settings sheet: language, theme, dark pages, sync and devices, About
  Sync/                  sync (M2b): status card and details, Sync and devices, turn on sync, recovery
                         code, Add a device (QR), Join a library (camera or typed code), restore,
                         diagnostics, "Continue where you left off", replacing the library on join
  Audio/                 recording, playback, import and their settings (M5)
  Speech/                voice notes, the transcription queue, the transcript panel, speech models (M5)

  AI/                    summaries, questions, the consent sheet, Speech and AI settings and the AI log (M5)
  Workspace/             tabs, two items side by side, the floating window and dragging between them (M9)
  Resources/             asset catalog with the app icon, Localizable.xcstrings (English, Dutch, Arabic)
InksteadTests/           unit tests (stub core and library, Markdown helpers, settings, editor model, SVG,
                         colors, geometry, core round trips)
InksteadUITests/         UI tests: smoke test, drawing, adding a page, screenshots (English and Arabic)
```

## Build and run

You need a Mac with Xcode 16 or newer (iOS 18 SDK) and Homebrew.

1. Install XcodeGen:

   ```sh
   brew install xcodegen
   ```

2. Build the core XCFramework and the Swift bindings, as described in `core/README.md`. This step is optional:
   without it the app builds and shows "not linked" as the core version. The app expects the output in
   `core/target/apple/`:

   ```
   core/target/apple/InksteadFFI.xcframework   static library per platform, with the C header and module.modulemap
   core/target/apple/swift/*.swift             the UniFFI-generated Swift file(s)
   ```

   Then copy it into this folder:

   ```sh
   cd apple
   ./scripts/link-core.sh            # or INKSTEAD_CORE_OUT=/other/path ./scripts/link-core.sh
   ```

3. Generate the Xcode project:

   ```sh
   cd apple
   ./scripts/generate.sh
   ```

   This runs `xcodegen generate` with `INKSTEAD_CORE=YES` when `Frameworks/` holds the core and `NO` otherwise.
   Plain `xcodegen` also works and builds without the core; `INKSTEAD_CORE=YES xcodegen` forces it in.
   Run the script again after linking or removing the core.

4. Open and run:

   ```sh
   open Inkstead.xcodeproj
   ```

   Choose the `Inkstead` scheme and an iPad simulator (for example iPad Pro 11-inch (M4)), then Run (Cmd-R).
   Settings › About (the gear at the bottom of the sidebar) shows the core version. Choose an iPhone simulator to
   see the tab bar. Light and dark follow the system unless Settings › Appearance says otherwise; switch with
   Features › Toggle Appearance (Shift-Cmd-A) in the Simulator. Add `-demo.seed` under Edit Scheme › Run ›
   Arguments for a library with sample content.

   For a real device, set your team under Signing & Capabilities, or pass `DEVELOPMENT_TEAM=<id>` to xcodebuild.

## Tests and CI

`Cmd-U` in Xcode runs both test targets. On the command line, and in CI on a macOS runner:

```sh
cd apple
brew install xcodegen
./scripts/link-core.sh        # once the core build is part of CI; skip to build against the stub
./scripts/generate.sh
xcodebuild test \
  -project Inkstead.xcodeproj \
  -scheme Inkstead \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M4),OS=latest' \
  -resultBundlePath build/Inkstead.xcresult
```

Simulator names change between Xcode versions; `xcrun simctl list devices available` lists what the runner has.
Simulator builds need no signing team. To check that the app builds for devices without signing:

```sh
xcodebuild build -project Inkstead.xcodeproj -scheme Inkstead \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## The notebook editor (M1)

All notes opens a notebook full screen (a new library starts with "First notebook"; the plus button adds
one). The editor follows flow 2 of the prototypes: the 60 pt title bar, the page, the floating tool tray
(iPad) or the pen button that fans out (iPhone), the pen box, the page panel and the paper picker.

- **Input.** Apple Pencil draws; one finger scrolls, two fingers zoom, two- and three-finger taps undo and
  redo, a two-finger double tap fits the page width (PEN-04, PEN-05). Until a pencil has been seen, one
  finger draws and scrolling takes two fingers ("automatic"; the launch argument
  `-pen.fingerDrawing always|never|automatic` overrides it). Every coalesced sample is used, with force,
  altitude and azimuth; predicted touches extend the wet stroke. Pencil double tap and Pencil Pro squeeze
  follow the system preferences (eraser, previous tool or the pen box).
- **Rendering.** Core Graphics and Core Animation, not Metal yet: committed strokes are filled outline
  polygons from the core in one bitmap, extended stroke by stroke; the stroke in progress is a shape layer
  rebuilt from `strokeOutline` on every event. The bitmap is capped at 4096 px on its long side, so very
  deep zoom gets soft. Templates (`blank`, `lined`, `dotted`, `grid`) are drawn from their names with the
  `template-line` token, at the positions pinned in docs/formats/library-format.md § Templates. Outlines
  are filled with the nonzero rule; fingers send pressure and altitude -1 and azimuth NaN (unknown).
- **Saving.** The page is saved 500 ms after the last edit, on page changes, in the background and on
  close, on a background queue. Thumbnails are the core's SVG previews (`pageSvg`), drawn by a small SVG
  reader, on the page color with the template.

To check on a device: latency and smoothness at 120 Hz with Apple Pencil, palm rejection, double tap and
squeeze, and the look of each pen next to the Android app.

## Library, Markdown and search (M2)

The library is the app's Documents folder, which Files shows as "On My iPad › Inkstead"
(`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`). The search index lives in
`Caches/Index`, never inside the library. On launch the app purges trash older than 30 days, attaches the
index and reindexes off the main thread; it reindexes again when it comes back to the foreground.

- **Library.** The iPad sidebar has Search, Recent, Pinned, All notes, the folder tree (folders accept
  drops), the tag tree, Voice notes, Study, Tasks, Trash and the settings gear. A folder shows a breadcrumb,
  grid or list, and a sort menu; both are remembered per folder. The + menu makes a notebook, a Markdown
  note or a folder, or imports files (Markdown, text, images). Items have Rename, Move to… and Delete in
  their context menu; drag an item onto a folder to move it; swipe a row to delete. Every change shows a
  toast with Undo. Trash restores to the original folder (or the top level), deletes for good, and empties.
- **Markdown editor.** Live view fades the markers (`**`, `#`, `[[`) on every line but the cursor's;
  source view shows them all in a monospaced font; reading view is the core's HTML in a `WKWebView` with
  the token colors, JavaScript off. Cmd-E cycles the views and the choice is kept per file. Every edit is
  one `replace` on the core's note, so undo and redo (Cmd-Z, Shift-Cmd-Z) use the core's history. The
  formatting bar covers headings, bold, italic, strikethrough, highlight, code, links, wikilinks, tasks,
  lists and quotes; Enter continues lists and `[[` opens a note picker fed by `quickSwitch`. Tapping a
  link opens the note (a missing one is created next to the current note); Back returns to the previous
  note. The outline lists the headings; Note info shows properties, tags, backlinks, unlinked mentions
  (with a Link button) and details. Notes save one second after the last edit and when the app pauses.
- **Search.** The search screen sends the query syntax of ORG-10 to the core, with kind filters, results
  grouped per note and matches highlighted; recent searches are kept on the device. The quick switcher
  (Cmd-O or the toolbar button) opens the first match on Return or creates a note.
- **Theme and language.** Settings › Appearance picks System, Light or Dark. Settings › General picks the
  language (System, English, Nederlands, العربية); the app switches at once through the SwiftUI locale and
  layout direction, and the choice is written to `AppleLanguages` so system menus follow from the next
  launch. All strings are in `Resources/Localizable.xcstrings`; code that needs a `String` uses
  `L10n.tr`. Arabic mirrors the layout; lines in the editor take their direction from their first letter.

Launch arguments for testing: `-demo.seed` (debug builds only) fills the library with sample folders, notebooks
and notes (English and Arabic) once; `-ui.language ar` (with `-AppleLanguages "(ar)"`) starts in Arabic.

To check on the Mac and on a device:

- The project builds against the real core and the stub (`#if canImport(InksteadCore)`); there was no
  Mac to build on while M2 was written.
- Xcode lists English, Dutch and Arabic under the project's Localizations after `xcodegen` (the catalog
  and `Inkstead/Info.plist` declare them); the Settings language switch changes every screen, including
  plurals, and Arabic mirrors.
- Typing feel in long notes: styling runs on every keystroke from `markdownSpans`.
- The reading view shows images inside the library and follows links back into the app.
- Drag and drop between the grid, the list and the sidebar folders.

## Sync (M2b)

The core runs sync on its own threads; the app only calls it and listens. `LibraryStore` subscribes to the
library's events (`LibraryObserver` in the core, fanned out by `LibraryEventHub`) and hops to the main thread:
tree changes reload the lists (at most every 150 ms) and the search index catches up 2 s after the last one;
document changes make the open note apply `takeRemoteEdits()` (cursor kept on the same characters, no scroll)
and the open notebook apply `takeRemoteChange()` and reload its page list; settings changes reapply theme,
language, dark pages and the pen box; status changes update the sidebar card.

- Device id: made once with `newDeviceId()` and kept in the app's preferences. Device keys live in
  Application Support/Sync (left out of backups), passed to the core as `appDataDir`. Moving them to the
  Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) is still open.
- Network: `NWPathMonitor` calls `setOnline`. Lifecycle: entering the background calls `pause()`, coming back
  calls `resume()` (which also rescans the folder).
- Synced settings: keys `theme` ("system", "light", "dark"), `language` ("system", "en", "nl", "ar") and
  `darkPages` (true/false), as JSON. The pen box goes through the core's `penPresets()`/`setPenPresets()`.
- Joining or restoring replaces the library in Documents: the old contents move to Application Support/
  Earlier libraries/<date>, the core joins into the empty folder, and the old visible items come back in a
  folder "From this iPad" (an untouched starter notebook is left behind). If the join fails, everything moves
  back.
- Scanning uses VisionKit's `DataScannerViewController`, or `AVCaptureMetadataOutput` where VisionKit is not
  supported. The camera, Face ID and local network prompts are set in `project.yml` and translated in
  `Resources/InfoPlist.xcstrings`.
- Without the core, the stub fakes sync: once turned on, it is always online with this device as the only one.

To try it on a Mac: run `inkstead-sync` (see sync-server/README.md), turn on sync on one simulator with
`http://<mac>:<port>`, then on a second simulator or the Android emulator choose Join a library and type
the code (simulators have no camera).

## Same Wi-Fi and own cloud sync (M2b part 2)

Settings › Sync and devices › Turn on sync opens "Choose how to sync": Inkstead Sync (shown, not available yet),
Google Drive, OneDrive, Dropbox, your own server, or the same Wi-Fi only. With sync on, the same screen gets a Same Wi-Fi
section (switch, devices seen on the network) and a Your own cloud section (add or disconnect a provider). The
sidebar card shows the active ways as small icons, and its details list them under Connection.

- **Same Wi-Fi (SYN-09).** The core listens for Noise connections on its own TCP port and asks the app, through
  its `LanAdapter`, to advertise and browse `_inkstead._tcp`. `Sync/BonjourDiscovery.swift` does that through the
  system's mDNS responder, so no multicast entitlement is needed: `DNSServiceRegister` advertises the core's port
  (an `NWListener` would bind a port of its own), `NWBrowser` browses with TXT records, and each service is
  resolved to an address with a UDP `NWConnection` (IPv4 first, then IPv6 with its interface, "fe80::1%en0").
  `Inkstead/Info.plist` lists `_inkstead._tcp` under `NSBonjourServices`; `NSLocalNetworkUsageDescription` is in
  `project.yml`. When iOS refuses local network access, the Same Wi-Fi section says so and links to Settings.
  The switch is kept per device (`sync.lanEnabled`, on by default) and handed to the core when a library opens.
  "Same Wi-Fi only" calls `enableSync` with an empty server address and shows no recovery code, since restoring
  with one needs a server.
- **Own cloud (SYN-29).** The core builds the sign-in URL (OAuth with PKCE) and later exchanges the code and
  refreshes the token; the app only shows the provider's page with `ASWebAuthenticationSession` and passes the
  redirect back. A second device without a server uses Join through your own cloud: it signs in to the same
  account and waits until a device that already syncs lets it in (Add a device open there).
- **Own cloud sync: client ids.** None are in the source. A build without them shows Google Drive, OneDrive and
  Dropbox disabled with "Not configured in this build". To set them, pass them to `scripts/generate.sh`, which writes
  them into the generated project as build settings; `Inkstead/Info.plist` picks them up:

  ```sh
  INKSTEAD_GOOGLE_CLIENT_ID=123-abc.apps.googleusercontent.com \
  INKSTEAD_DROPBOX_APP_KEY=abcdefghijklmno \
  INKSTEAD_ONEDRIVE_CLIENT_ID=00000000-0000-0000-0000-000000000000 \
  ./scripts/generate.sh
  ```

  `xcodebuild ... INKSTEAD_GOOGLE_CLIENT_ID=...` works too. Google: an OAuth client of type iOS with bundle id
  `org.inkstead.app`, scope `drive.appdata`; its redirect is the reversed client id
  (`com.googleusercontent.apps.123-abc:/oauth2redirect`), made by the app. Dropbox: an app with "App folder"
  access; add `db-<app key>://oauth` to its redirect URIs. OneDrive (M8): a Microsoft Entra app registration for
  personal and work or school accounts with the delegated permissions `Files.ReadWrite.AppFolder` and
  `offline_access`, and an iOS/macOS platform for bundle id `org.inkstead.app`, which gives the redirect
  `msauth.org.inkstead.app://auth`. Each redirect can be overridden with `INKSTEAD_GOOGLE_REDIRECT_URI`,
  `INKSTEAD_DROPBOX_REDIRECT_URI` or `INKSTEAD_ONEDRIVE_REDIRECT_URI`.
- **OneNote through a Microsoft account (ORG-19).** Import › OneNote › Sign in with Microsoft needs
  `INKSTEAD_ONENOTE_CLIENT_ID` (passed to `scripts/generate.sh` like the ids above): a Microsoft Entra app for
  personal and work or school accounts with the delegated permission `Notes.Read`, and an iOS/macOS platform for
  bundle id `org.inkstead.app` (redirect `msauth.org.inkstead.app://auth`, override with
  `INKSTEAD_ONENOTE_REDIRECT_URI`). Without it the OneDrive id is used; with neither the button is dimmed. The
  launch argument `-onenote.stub` (debug builds only) signs in to a made-up account with two notebooks (UI tests). See
  `docs/formats/note-app-import.md`.
- Without the core, the stub fakes both: with LAN sync on, one tablet ("Galaxy Tab S9 FE") is always nearby, and
  a configured provider signs in without a browser.

To check on the Mac and devices: the local network prompt appears on first use and two devices find each other
(also with the server down); a second advertiser on the same network with another library is ignored by the
core; sign-in with a real Google, Dropbox and OneDrive client, including cancelling the sheet; joining through
the cloud while Add a device is open on the other device.

## Backups to WebDAV and Nextcloud (M8)

Settings › Backup sets up a WebDAV server or Nextcloud for the open library (SYN-19): server address, user name
and an app password. The core checks the sign-in (a bare Nextcloud address finds the user's files folder) and
keeps the address and user; the password goes into the Keychain (`org.inkstead.app.webdav`, one entry per server
and user, this device only, readable after the first unlock so a background backup can read it) and never into
the core. With a server set up the page shows Back up now with the last backup time and error, Automatic backup
(Off, Every day, Every week) and Restore.

- `Settings/BackupScheduler.swift` runs a due backup when the app comes to the front, and asks for a
  `BGProcessingTask` (`org.inkstead.app.backup`, needs a network and power) a few hours later. Test it in the
  debugger with `e -l objc -- (void)[[BGTaskScheduler sharedScheduler]
  _simulateLaunchForTaskWithIdentifier:@"org.inkstead.app.backup"]`.
- Restore lists the backups on the server and restores one as a new library through `LibrarySwitch`: the
  current library moves to "Earlier libraries" as when joining, nothing comes back into the restored one, and
  the restored library is connected to the same server.
- Without the core the stub fakes a server: any password but "wrong" works, and the list starts with two
  older backups.
- "Encrypt backup" encrypts the whole backup with the password for encrypted notes
  (`docs/formats/backup-encryption.md`). Without one yet, the switch opens "Choose a password" first
  (`PasswordSetupView`, then the recovery code) and turns on once it is set. Encrypted backups have a lock in the
  restore list; restoring one asks for the password or the recovery code (`BackupPasswordView`), checks it
  with `checkWebdavBackupPassword` before the library is switched, and restores with
  `restoreWebdavBackupWithPassword`. The stub takes its own password for encrypted notes or recovery code.

SYN-19 follow-ups (November 2026):

- The server card is `Settings/WebDavSignInForm.swift`: Nextcloud signs in through Login Flow v2
  (`Core/WebDavTypes.swift`, `NextcloudSignIn`, which opens Nextcloud's page with `openURL` and polls every 3 s for
  20 minutes), any other server with the three fields. The same form turns on folder sync over WebDAV
  (`Sync/WebDavSync.swift`, in Change method) and joins through it.
- "Back up to a folder": iCloud Drive (`<container>/Documents/Backups`) or a folder picked in Files, kept as a
  bookmark and opened around each backup, listing and restore (`Settings/BackupFolder.swift`). A folder needs no app
  password; the core refuses one inside the library.

The format and the API are in `docs/formats/webdav-backup.md`.

## Working together (M8, SYN-24 to SYN-26)

Design: [collaboration.md](../docs/collaboration.md). The screens are in `Inkstead/Collaboration/`; the core calls go
through `CollabBackend` (`Core/CollabTypes.swift`), with `StubCollab.swift` for the stub core.

- Libraries, invites, join requests, roles, sharing a folder or note, and presence (avatars, cursors in a note,
  pens on a page). LAN between members works without the server; nothing to set up beyond Same Wi-Fi.
- In a shared library the people button in the editor's bar opens a menu: **Follow** someone (their note or
  notebook opens, a notebook turns to their page and zooms to the part they see, a note scrolls to their place;
  dragging or pinching, writing, or the "Following ×" chip stops it) and **Show authors** (each person's text with a
  wash and an underline in their color, strokes drawn in their color). "Sara following you" shows who follows.
- Mounts: a folder lists the shared items shown in it (long press: Remove from this folder); tapping one opens its
  library and the item. The Libraries sheet has **Show in My library** next to each shared library while My library
  is open.
- Without a server (sync over Same Wi-Fi only) the share sheet works too
  ([collaboration.md 3.3](../docs/collaboration.md#33-without-a-server)): it says people join on this Wi-Fi while
  Inkstead is open here, has no "Ask me before someone joins" (an admin always lets people in), and shows a new
  invite as a QR code next to the link. The join screen says so for a LAN invite (`CoreBridge.isLanInviteLink`).
  "Same Wi-Fi" has to be on for this device; otherwise the sheet says sharing needs sync.

Checked here: the app builds with the core linked, and the unit tests pass except
`BackupTests.testPasswordStaysInTheKeychain`, which needs a signed build for the Keychain (it failed before this
work too). Clicked through on one iPad simulator against a local server, with a second person played by the core
test `sara_as_a_peer_for_manual_testing` (`INKSTEAD_PEER_SERVER`, `INKSTEAD_PEER_LINK_FILE`, then
`cargo test -p inkstead-core --test collab sara_as_a_peer -- --ignored`): joining her library from the link, her
pen on the page, Follow (the page held her moving part) and stopping it, Show authors in a note with her text and
this iPad's in their own colors, and Show in My library with the mount opening her library.

Joining over the LAN alone was clicked through on one iPad simulator with two people played by the core test
`sara_over_the_lan_for_manual_testing` (`INKSTEAD_PEER_LINK_FILE`; `cargo test -p inkstead-core --test lan_join
sara_over_the_lan -- --ignored --nocapture`): joining her serverless library from the pasted link (the same code on
both sides, her note and lines arriving), the share sheet's LAN note, an invite made on the iPad as admin with its QR
code, letting a third person in with the matching code, all three listing all three, and typing on the iPad reaching
both. Screens: `~/Documents/Inkstead/inkstead-m8-screens/lan-join/ipad`. Opening an `inkstead://join` link while a
note fills the screen did not show the join sheet (it did from the Libraries sheet); not looked into.

## Custom toolbar, eye comfort and e-ink mode (M9)

- **Toolbar** (`Editor/ToolbarTools.swift`, `Settings/DisplaySettingsView.swift`): Settings › This device › Toolbar,
  or a long press on the tray (Customize toolbar…, and the position). Add tools, take them off, drag them into
  order, pick Top, Left, Right or Floating, or go back to the default. More tools always stays, so every tool is
  still in reach, and it stands for any active tool that is not on the toolbar. On a side the tray is a rail with
  the tools, the quick colors and the pen box; the eraser's and other tools' options show in a bar at the bottom.
  The layout is the core's JSON (`Core/DisplayRules.swift`) in `UserDefaults` (`ui.toolbar`), on this device only.
  The iPhone keeps its fan button.
- **Eye comfort** (Settings › Appearance): on or off, the strength, and an optional schedule (from, to). The tint
  is a window of its own above the app (`App/DisplaySettings.swift`, `EyeComfortOverlay`), so sheets and popovers
  get it too, and it lets every touch through. One timer waits for the next edge of the schedule. Synced as
  `eyeComfort`, with the local copy in `ui.eyeComfort`.
- **E-ink mode** (Settings › This device): the e-ink theme of the design tokens (black on white, outlines and
  secondary text black), no SwiftUI or UIKit animations (`transaction`, `UIView.setAnimationsEnabled`), larger
  controls and tool buttons (`size.hit-target-eink`, 56 pt), no tray shadow and a black frame around the picked
  tool. `-ui.eink YES` as a launch argument turns it on. iPads have no e-ink screens, so nothing is detected here.
- Strings: `Resources/Display.xcstrings` (en, nl, ar), read through `DL`.

## Libraries in cloud folders and iCloud (M8)

Design and the owner's steps: [docs/cloud-folders.md](../docs/cloud-folders.md).

- **Settings › Library location** (`Settings/LibraryLocationView.swift`): open or make a library in a folder picked
  with the system picker (iCloud Drive, Google Drive, OneDrive or any File Provider app), or go back to the library
  on this iPad. The folder is kept as a bookmark (`Core/CloudFolderTypes.swift`, `LibraryPlace`); the library opens in
  the core's cloud folder mode. `Library/CloudFolderWatcher.swift` presents the folder, does a coordinated read
  before each `rescan()` (on changes, on foreground and every 30 seconds), asks for files not downloaded yet and
  keeps conflict versions as copies. Joining, recovering and restoring always go to the library on this iPad.
- **iCloud sync**: a choice under "Your own cloud" next to Google Drive, OneDrive and Dropbox. It needs the iCloud
  container from the build: `INKSTEAD_ICLOUD_CONTAINER=iCloud.org.inkstead.app scripts/generate.sh` merges
  `project.icloud.yml` (entitlements) and fills `InksteadICloudContainer` in Info.plist. Without it the option shows
  "Not configured in this build"; while the device gives no iCloud "iCloud is off on this device or for Inkstead",
  and a tap says what to check.
  `Sync/ICloudDownloader.swift` keeps the container's `Sync` folder downloaded.
- To try iCloud sync in the simulator without an account, Debug builds take `-icloud.testFolder <path>`: a plain
  folder stands in for the container. While that folder doesn't exist, iCloud counts as off.

## Tabs, side by side and floating (M9)

Items no longer open one at a time over the library: notes, notebooks, PDFs and ePubs and the M6 files open as
tabs in the workspace (`Workspace/WorkspaceScreen.swift`), which covers the library where the single editor was.

- The tab strip: Library (the tabs stay; an "N tabs" pill on the library brings them back), a chip per tab with its
  close button, Open beside, Swap sides and Close split view, and + for the quick switcher. A tab's context menu has
  Open beside, Float, Close tab and Close other tabs. The editor's own Back closes its tab.
- Two tabs side by side with a divider to drag (20 to 80 percent, VoiceOver can adjust it); one tab floats in a
  window above them, moved by its title bar and resized from its corner. At a compact width (iPhone, a narrow
  window in iPadOS Split View or Stage Manager) only the front tab shows.
- `Workspace/WorkspaceModel.swift` keeps the tabs and saves every change with `setWorkspace`; the core keeps them
  per device, follows renames and moves and drops deleted items. On launch the tabs come back on the front tab.
- Dragging between the sides (`Workspace/WorkspaceDragDrop.swift`): the lasso bar's hand handle drags the
  selection as its `.inkj` fragment and a PNG. A page takes fragments (pasted at the drop point), images (an image
  object) and text (a text box). A note takes text as before and images as files next to it, embedded with
  `![[name]]`.
- More than one window (`App/InksteadWindows.swift`): the app supports multiple scenes. "Open in New Window" in the
  item menu and the tab menu, or a tab or an item dragged to the edge of the screen (an `NSUserActivity` of type
  `org.inkstead.app.window`), opens it in a new window; a tab moves out of the window it came from. Each window has
  its own tabs, saved with the core's `setWindowWorkspace` under the window's id, which lives in the scene
  session's `userInfo`, so iPadOS brings every window back with its tabs; the first window keeps the core's main
  workspace. Closed windows are forgotten (`didDiscardSceneSessions`, and once per launch for windows closed while
  the app was not running). The windows share one core library; the app lock, the eye comfort tint and the study
  timer cover each of them.
- Edits in one window show at once in the others (`Library/WindowSync.swift`): the core sends no event for edits
  made on this device, so after each change a window posts one, and the others reload their lists, take the note's
  text as one edit (the cursor stays on its words) or redraw the strokes and objects of the page that changed.
  PDF and ePub annotations and the M6 files catch up when they are opened again.

## Phone layouts and the Mac (M9)

The iPhone runs the same target at the compact width; the rules are in [design/phone.md](../design/phone.md) and,
for the code, in `Phone/PhoneLayout.swift`. An iPad window in narrow Split View or Stage Manager follows them too.

- Tab bar with Today, Notes, Study, Tasks and Voice (`Phone/PhoneRootView.swift`). Notes is the sidebar as a list:
  sync status, Search, Recent, Pinned, All notes, the folders with their color, symbol and pin (and the Pin and
  Color and symbol menu), Tags and Trash. Library tiles are 104 pt at the least instead of 132.
- Tabs: one pane; the tab strip scrolls and the library has the "N tabs" pill. No side by side, no floating window.
- Notebook: the pen button fans out this device's toolbar in its order, at most six tools and then More tools
  (`PhoneLayout.fanTools`); the pen box button takes the seventh place. The docked top bar or side rail comes
  back at a regular width, and Settings › Toolbar says so on a phone instead of offering the position. The
  microphone and the bookmark are in More, so the title keeps room; the recording capsule shows while recording.
- The page panel, the outline, the note's info panel with the Graph tab, the PDF sidebar, the pen box and More
  tools are sheets. Today puts Today's note above the capture buttons when they don't fit on one line.
- Tests: `PhoneLayoutTests` (unit) and `PhoneUITests` (UI, skipped on iPad). Clicked through on an iPhone 17
  simulator (iOS 26.5): Today, Notes with a pinned folder in a color and symbol, All notes with Pinned, the
  notebook with the pen button after a change in Settings › Toolbar, a Markdown note in a second tab with the info
  sheet and the graph, and Settings. Not tried on an iPhone: the PDF and ePub readers, and landscape (the iPhone
  is portrait only).

On a Mac with Apple silicon the app runs as "Designed for iPad": `project.yml` sets
`SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD` (and `SUPPORTS_MACCATALYST: NO`) for the app and the widgets, so the same
binary is offered on the Mac App Store when "iPhone and iPad apps on Mac" is left on in App Store Connect. The
window gets the iPad layout and falls back to the phone rules when it is made narrow. The build for the
"My Mac (Designed for iPad)" destination compiles and links (checked without signing and with the stub core:
`xcodebuild build -destination 'platform=macOS,arch=arm64,variant=Designed for iPad' CODE_SIGNING_ALLOWED=NO`).
Still to do on a Mac: run it signed with the owner's team (the app id and the app group `group.org.inkstead.app`
must be registered there), with the core built for `aarch64-apple-ios`, and check drawing with a mouse or
trackpad (finger drawing stays on while no pencil has been seen), the camera (pairing code, photos on a page),
iCloud, the widgets and keyboard shortcuts in a resizable Mac window. Mac Catalyst is not planned.

## App lock and locked notebooks (M9)

See [app-lock.md](../docs/formats/app-lock.md). `Encryption/AppLock.swift` holds the system check (`SystemAuth`,
`LAContext.deviceOwnerAuthentication`), `AppLockController` and its window, the lock screen and Settings › App lock;
`Core/AppLockTypes.swift` the setting and the rules (the core's with it linked, a stand-in without).

- App lock: a window above every scene (`windowLevel .alert + 2`, above sheets and the eye comfort tint) shows the
  lock screen when Inkstead starts with the lock on and when it comes back after the chosen time in the background;
  it asks for Face ID or Touch ID with the passcode as the way back, once when it shows and again from its button.
  The same window shows a blank screen in the app switcher while the lock is on or a locked notebook is open. A
  system sheet (the Touch ID prompt, the app switcher) doesn't count as leaving.
- Quick capture while locked: `inkstead://capture` shows only the new typed note's editor over the lock screen; its
  Back goes to the lock screen. With the switch off, the capture waits and opens after unlocking. While the lock is
  on, the Today widget shows "Open Inkstead to see today." instead of tasks and events.
- Locked notebooks: "Lock notebook" and "Remove lock" in the item menu (a locked notebook offers no Remove
  encryption), "Lock now" in the notebook's More menu, a shield on the tile. While the core sets `titleHidden`,
  `LibraryEntry.shownName` and `NoteGraphNode.shownTitle` say "Locked notebook" in the library, Recent, Pinned,
  the quick switcher, the move sheet, tabs (`LibraryStore.tabTitle`) and the graph, and the menu has no Rename.
  Settings › Encrypted notes has "Show titles of locked notebooks" (synced, off). `LibraryStore.open` asks the core's
  `notebookAccess` first, so the library, Recent, search, links and restored tabs all ask; a tab that may not open
  shows its name and an Unlock button. When "Lock now" or the auto-lock ends a grant, the open notebook closes with
  "Notebook locked".
- `-applock.fakeAuth YES` (debug builds) lets the check pass, for UI tests on a simulator without enrolled biometrics.
- Tests: `AppLockTests` (the rules and the stored setting, the controller, the menu, the stub's locked notebooks and
  hidden titles).
  Clicked through on the iPad simulator with the real core and simulated Touch ID.

## PDF and ePub (M3)

PDFs open in a PDFKit `PDFView` (continuous, vertical). Each visible page gets an overlay view from
`PDFPageOverlayViewProvider` that draws highlights, search hits and ink, and takes the pen: the ink is an
M1 `InkPage` per PDF page from the core (`openInkPage`), drawn with the same layers as notebooks, never
PencilKit. Positions go to the core in document space: PDF points from the top left of the visible page
(CropBox after /Rotate), y down; `PageSpace` converts from PDFKit's page space. Text selection uses PDFKit
and becomes `DocRect`s per line; forms are our own controls over the page, writing through
`setFormValue`. Extra margin is a `PDFPage` subclass with a wider box and lined paper, so the PDF file is not
changed. Code: `Inkstead/Documents/`, the core seam in `Core/DocumentTypes.swift`.

ePubs open in Readium's `EPUBNavigatorViewController` (swift-toolkit, pinned in `project.yml`). Readium on
iOS has no EPUB CFI, so the `cfi` field of a highlight and of the position holds a Readium Locator as JSON
(it starts with `{`); the href and progression fields are filled as well.

PDFium: the core renders tiles, excerpts and exports with PDFium, loaded at run time. Fetch it once:

```sh
cd apple
./scripts/fetch-pdfium.sh     # downloads bblanchon/pdfium-binaries chromium/7881, checks SHA-256
./scripts/generate.sh         # embeds Frameworks/PDFium.xcframework when present
```

The app gives the core the path of the embedded `PDFium.framework/PDFium` (`setPdfiumLibraryPath`) before it opens
the library. It removes an `INKSTEAD_PDFIUM` environment variable set from outside, so that never chooses the library.
(`INKSTEAD_PDFIUM=YES` or `NO` in `generate.sh` only says whether the framework is embedded.)
`tools/pdfium-load-check/README.md` has the checks for a release build.
The linked Apple core is built with PDFium support and must load the runtime library before the reader
can display a PDF with PDFKit. If the framework is missing and the core cannot load PDFium from another
supported location, the reader reports an open error and PDF export fails. A core compiled without PDFium
support has a separate metadata-only path. The Apple FFI build always enables PDFium support.
Xcode resolves the Readium package on first open (File › Packages › Resolve Package Versions).

Web pages (New › Web page as PDF) load in a hidden `WKWebView` with a non-persistent data store. Reader view
sends the HTML to the core (`importWebPage`); full page prints with `UIPrintPageRenderer` on A4 or Letter,
or `createPDF` for one long page. Office and iWork files are laid out by the same web view and printed to
PDF on import; the original is kept next to it. OpenDocument files are imported as they are, with a notice.

Without the core, every PDF is a fake three-page document with blank pages; highlights, margins, form values
and ink stay in memory for the run of the app.

## Audio with the pen (M5)

The microphone in the notebook's title bar records into the open notebook (AUD-01); the waveform button opens the
player (on iPhone it is in the More menu). The design is flow 5, variant A3: a red capsule in the title bar with
the time and the level, which opens a card with Mark, Pause, Stop and the timeline so far. Code: `Inkstead/Audio/`,
the editor's part in `Editor/NotebookEditorModel+Audio.swift`, the core seam in `Core/AudioTypes.swift`.

- **Recording.** `AVAudioSession` `.playAndRecord`, an `AVAudioEngine` tap on the input, converted to 48 kHz mono
  and encoded to AAC-LC with `AVAudioConverter` (`AACEncoder`). Every frame goes to the core's chunk file with a
  7-byte ADTS header (`ADTSWriter`), so a crash keeps everything up to the last frame. The engine starts before
  the core's clock, and frames are written only from the moment the clock runs, so the stamps and the audio line
  up. After `chunkMs` of audio the encoder moves on to `nextRecordingChunk()`. The core stamps new ink itself.
  Page changes call `recordingPage`. A long press on Mark names the moment.
- **Background and interruptions (AUD-04).** `UIBackgroundModes` `audio`. A call or another app taking the
  microphone calls `interruptRecording("call")`; with "Resume after a call" on, recording goes on when the system
  says it may. Route changes are logged as `built-in`, `bluetooth`, `usb` or `headset`. The app asks after 2 or
  4 hours and stops at 8. Below 200 MB free it warns, below 50 MB it stops and keeps the file. There is no Live
  Activity yet; the system's microphone indicator shows that recording is on.
- **Repair.** When the library opens, `repairRecordings()` finishes what a crash left behind and the library
  shows which recordings it repaired.
- **Playback (AUD-02, AUD-03, AUD-05).** `AVPlayer` with `audioTimePitchAlgorithm = .timeDomain` at the speed
  steps 0.5 to 3x; back and forward by the skip step; the timeline shows marks and page turns. While the player is
  open, a finger tap on stamped ink plays from its time minus the lead-in, and a long press opens Play from here
  and Copy time link; the pen keeps drawing. Stamped ink gets a dotted underline. Replay (Follow, Dim future,
  Build up, Off) comes from the core's `audioReplay` per frame: hidden and faded items are drawn into the page
  bitmap, the Follow highlight is a layer above it. Follow page turns to the page of `followPage`. The position is
  saved through the core every 5 seconds and on pause. `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` give
  the lock screen, Control Center and headphone controls. After the notebook closes, playback goes on and a mini
  player sits at the bottom of the library (setting).
- **Time links.** `[[Book.ink/audio/r_….m4a#t=754|12:34]]` in a Markdown note opens the notebook and plays from
  that moment, from the editor and from the reading view.
- **Import and export (AUD-06).** M4A and AAC go to the core as they are; other formats (MP3, WAV, FLAC, ...) are
  converted with `AVAssetExportSession` (Apple M4A preset) first, and imported under their original file name.
  The list in the player renames, exports (share sheet), deletes with or without timestamps (Undo restores from
  the trash), and turns on "Write along" for imports. Settings › Audio has quality, after stop (transcribe,
  ask or leave it; see below), the notice, long recordings, playback and the space per notebook.

API used: `InkLibrary.startRecording(notebookId:title:bitrate:pageId:)`, `pauseRecording()`, `resumeRecording()`,
`recordingStatus()`, `markRecording(label:)`, `labelRecordingMark(atMs:label:)`, `recordingPage(pageId:)`,
`interruptRecording(reason:)`, `recordingRouteChange(to:)`, `nextRecordingChunk()`, `stopRecording()`,
`cancelRecording()`, `repairRecordings()`, `startWriteAlong`, `updateWriteAlong`, `stopWriteAlong()`,
`deleteRecording(notebookId:rec:removeTimestamps:)`, `importRecording(notebookId:path:title:)`, `audioUsage()`,
`playbackPosition(rec:)`, `setPlaybackPosition(rec:atMs:)`; `InkNotebook.recordings()`, `recordingSizes()`,
`audioPath(rec:)`, `renameRecording(rec:title:)`, `labelMark(rec:atMs:label:)`, `audioReplay()`,
`setAudioReplay(settings:)`, `clearAudioTimestamps(rec:)`, `recordingMoments(rec:)`; `InkPage.stampedItems()`,
`audioHit(x:y:leadMs:)`, `audioReplay(rec:tMs:settings:)`; the free functions `audioTimeLink`,
`parseAudioTimeLink(link:)` and `followPage(moments:tMs:)`. App-side names start with `Ink` (`InkRecording`,
`InkReplaySettings`, ...) so they never clash with the UniFFI records.

To check on a device: the stroke-to-audio offset with clicks and pen taps (under 100 ms), pen latency while
recording, a three-hour recording with the screen off, a phone call during a recording, a Bluetooth microphone
dropping out, and the lock screen controls.

## Voice notes and transcripts (M5)

Code: `Inkstead/Speech/`, the core seam in `Core/SpeechTypes.swift` (`CoreAdapter+Speech.swift`,
`StubSpeech.swift`), strings in `Resources/Speech.xcstrings`.

- **Voice notes (AUD-07).** The sidebar's Voice notes place and the iPhone's Voice tab show
  `VoiceNotesScreen`: the conversation's title, "N messages · a Markdown file in Voice notes/ · transcribed on
  this iPad", chips for the conversations (Inbox first, + makes one), messages by day. Typed messages are tinted
  bubbles, voice notes white cards with play, waveform and length, the transcript under them (a spinner while
  it runs, "waiting for a speech model" with a download button). The 64 pt microphone records while held,
  slide left cancels, slide up locks, a tap starts a locked recording; Settings › Speech switches to tap to
  start and stop. Recording reuses `AudioRecorder` (AAC-LC in ADTS) into the chunk from `startVoiceNote`;
  `finishVoiceNote` drops notes under half a second. Typing (Enter adds), a photo from the library or the
  camera. The long-press menu: Copy text, Edit transcript, Transcribe again (same settings or another
  language), Move to note (a new or a recent note), Make task (a line in `todo.txt`), Delete. During playback
  (`AVAudioPlayer`) the word spoken now is highlighted and a tap on a word plays from it; each paragraph takes
  the direction of its first strong character. `repairVoiceNotes()` runs when the library opens.
- **The queue (AUD-08).** `SpeechQueue` runs one job at a time at utility priority: it decodes the recording
  with `AVAudioFile` and `AVAudioConverter` to the 16 kHz 16-bit PCM file of `speechJobInput`, then calls
  `runSpeechJob`. With the model `system` it hands the core `SystemSpeechEngine`, Apple's `SFSpeechRecognizer`
  with `requiresOnDeviceRecognition` (no audio leaves the device; `NSSpeechRecognitionUsageDescription`). Other
  models use the core's whisper.cpp, which `core/scripts/build-apple.sh` builds in on Metal (CPU in the
  simulator) unless `INKSTEAD_WHISPER=0` (`speechEngineBuiltIn()`). It pauses at serious thermal state or under 20 % battery and not charging, and
  "While charging" and "Only when I ask" hold back jobs the person did not start. After a notebook recording
  stops, "After stop" queues it, offers Transcribe in the toast, or does nothing.
- **Transcripts (AUD-10, AUD-11).** The player's transcript button opens `TranscriptPanel` as an inspector
  column (a sheet on iPhone): cues with times and speakers, the current word during playback, tap to play from
  a word, edit a cue, rename and assign speakers, search (the first hit plays), export as Markdown with time
  links, plain text, WebVTT or SRT (share sheet). With ink lassoed it shows "Written from 12:34 to 13:10"
  from `transcriptRange(ids:rec:)`, and "Insert as text box" adds the words as a text box with a `source`
  pointing at the stretch (ink-format.md). Speaker labels are set by hand: no diarizer runs on Apple devices
  in this version.
- **Models (AUD-09).** Settings › Speech: record by, when to transcribe, language, translate, vocabulary from
  the note, times and paragraph pause, the model list from `speechModels(ramMb:)` (recommended for this
  device's memory, download with progress and stop, delete, update and unused hints), Apple's recognizer as
  the first choice that needs no download, and Wi-Fi only. Downloads are checked by the core against the signed
  model list; until that list is published, Download reports that the list is not available.

API used: `InkLibrary.voiceInbox()`, `voiceConversations()`, `createVoiceConversation(title:)`,
`voiceMessages(conversation:)`, `startVoiceNote(conversation:)`, `finishVoiceNote()`, `cancelVoiceNote()`,
`voiceNoteRecording()`, `repairVoiceNotes()`, `addVoiceText`, `addVoicePhoto`, `editVoiceMessage`,
`deleteVoiceMessage`, `moveVoiceMessage`, `transcript(audioPath:pauseMs:)`, `editTranscriptCue`,
`renameTranscriptSpeaker`, `assignTranscriptSpeaker`, `searchTranscript`, `exportTranscript`,
`queueTranscription(audioPath:options:user:)`, `speechJobs()`, `speechJobFor(audioPath:)`, `nextSpeechJob()`,
`speechJobInput(id:)`, `runSpeechJob(id:engine:diarizer:)`, `pauseSpeechJobs()`, `resumeSpeechJobs()`,
`cancelSpeechJob(id:)`, `speechModels(ramMb:)`, `refreshSpeechManifest(baseUrl:)`,
`downloadSpeechModel(id:ramMb:baseUrl:)`, `speechModelDownload(id:)`, `stopSpeechModelDownload(id:)`,
`deleteSpeechModel(id:)`, `speechModelsDir()`; `InkPage.transcriptRange(ids:rec:)`; `speechEngineBuiltIn()`;
the callback interface `SpeechEngineAdapter`.

Not here yet: the widget and Control Center shortcut for a voice note (AUD-07 point 9), the Core ML encoder
for whisper.cpp, and a transcription language per conversation.

To check on a device: release to visible message (under 200 ms), a 30-second note with the system recognizer
and with small-q5_1, scrolling a conversation of 500 messages, and a Dutch and an Arabic note side by side.

## Search everywhere, formulas and graphs (M5)

- **Search (AUD-14).** The search screen asks the core's `searchAll(query:limit:)`, which finds typed text,
  handwriting (recognized `text.json` pages and their likely readings), scans, PDF text and spoken words in
  transcripts (`.vtt`). The design is flow 5: tabs All, Handwriting, Audio, PDF, Typed and Scans with counts,
  results grouped per item with up to three snippets and "N more", the source and place of each hit ("Handwriting,
  p. 3", "Audio, 16:44", "PDF, p. 113"), "Matched a likely reading", and a banner while pages are still being
  recognized. A handwriting hit opens the notebook on its page with the matched words in yellow
  (`InkPageView.setSearchBoxes`); an audio hit opens the recording two seconds before the word; PDF and scan hits
  open the page, text hits the line. `in:handwriting`, `in:audio`, `in:pdf` work in the query too. Code:
  `Search/SearchScreen.swift`, the core seam in `Core/SearchTypes.swift`.
- **Formulas (AUD-18).** Select handwriting with the lasso and pick Tidy › Math, or Insert › Formula in the tools
  popover. The math sheet shows the formula rendered with KaTeX (the render service of the Markdown editor; without
  its files, the core's display text), the LaTeX under it, other readings, and Evaluate, Solve for x, Graph, Copy
  LaTeX and Insert as formula; decimal places and angles are set there, the decimal separator follows the
  language. The parser, evaluator and solver are the core's (`mathEvaluate`, `mathSolve`, `mathLatex`,
  `mathAbilities`). Reading the handwriting goes through `InkPage.recognizeMath`: there is no math model in the
  core yet, so Vision (`VisionTextReader`, language correction off) reads the strokes as text and the core turns
  that into LaTeX; the sheet says so. A formula object is drawn on the page with the core's display text; select
  it and pick Edit formula to change it.
- **Graphs (AUD-19).** Graph in the math sheet or Insert › Graph puts a graph object on the page and opens the
  graph sheet: one function per line (`y = a·x^2`, `x = 3`, `(cos t, sin t)`, points), sliders for the
  parameters, grid and equal scale, drag to pan, pinch to zoom, tap a curve for the nearest point, and zeros,
  extrema and crossings to mark. Save writes the window, series and sliders to the object. The core samples
  (`graphPlot`, `graphTrace`, `graphFeatures`, `graphParameters`, `graphObjectJson`); `Math/GraphDrawing.swift`
  draws the lines with Core Graphics, on the page and in the sheet, so both look the same.

Not yet: live evaluation after `=`, KaTeX on the page itself, hiding the strokes a formula was read from ("back
to handwriting"), and panning a graph with two fingers on the page (it pans in the graph sheet).

## Summaries, questions and the AI log (M5)

Settings › Speech and AI (next to Audio) picks the engine (AUD-15): Local model, Own API key, Own server or Off.
The core does the work (prompts, chunking, retrieval, source checks, consent, the log); the app shows it. Code:
`Inkstead/AI/`, the core seam in `Core/AITypes.swift`, `Core/CoreAdapter+AI.swift` and `Core/StubAI.swift`.
The design system has no AI screens yet (design/coverage.md), so the panel, the consent sheet and the log are
built from its Sheet, Banner, ListRow, SegmentedControl, Checkbox and Button with the tokens.

- **Engine.** Own API key takes a connection name, base URL, model and protocol (OpenAI-compatible, Anthropic
  Messages API or a custom adapter) and "Test connection". The key goes to the Keychain
  (`kSecClassGenericPassword`, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, not synchronizable) under the
  core's `ai-key-…` name and is passed to the core for each request; the synced engine settings never hold it.
  Own server needs no key; plain `http://` works only on the local network. Local model runs a downloaded GGUF model
  in the core's llama.cpp (on Metal), which `core/scripts/build-apple.sh` builds in; it can be chosen once a model
  is installed and loaded (Language model › local models), and until then shows "Not available on this device yet"
  and questions use keywords. The system model (Foundation Models) is not offered yet. A managed app configuration with `disableExternalAI = true` hides Own
  API key and Own server and makes the core refuse external requests.
- **Summarize (AUD-16).** In the More menu of a Markdown note and a notebook (the notebook's recognized
  handwriting). The sheet shows the engine (a cloud for an external one), the format (Short, Key points,
  Detailed, Action items), the text as it streams, "Part 2 of 5" for long text, and the answer with numbered
  sources; a number or a source card jumps to the line, the handwritten page or the PDF page. Insert puts the
  callout at the top of the open note through the editor (so the text view and the core stay in step); Insert
  as new note writes a note next to the source. Arabic answers are laid out right to left.
- **Ask (AUD-17).** From a note or notebook (This note, This folder, Everything) and from the library toolbar
  (folder or everything). Answers show source cards; "Not in your notes." when the core finds nothing; a warning
  when an answer cites nothing. New chat and Save as note (`AI chats/`).
- **Consent (AUD-20).** Before an external request the consent sheet shows the connection and base URL, the token
  count, the passages (they can be unchecked) and the exact text, with Send, Do it locally (disabled until a local
  model exists) and Cancel; Cancel sends nothing. "Once per session" ends when the app goes to the background.
  Notes tagged `#private` and excluded folders never reach an external engine (set in Settings).
- **Log.** Settings › Speech and AI › Log lists every external request (time, connection, feature, tokens,
  sources, status) with Clear log; "Store content in log" and "Keep log for" are next to it.

API used: `InkLibrary.aiAssistant()`; `AiAssistant.settings()`, `setSettings(settings:)`, `engineConfig(feature:)`,
`setEngineConfig(feature:config:)`, `adapters()`, `excludeRules()`, `setExcludeRules(rules:)`,
`setExternalAllowed(allowed:)`, `localAvailable()`, `appBackgrounded()`, `testConnection(config:key:)`,
`prepareSummary(path:pageFrom:pageTo:format:key:)`, `prepareSummaryOfSelection(path:text:format:key:)`,
`prepareAsk(chat:question:scope:path:key:)`, `run(plan:decision:observer:cancel:)`,
`insertSummary(plan:notePath:title:)`, `summaryNote(plan:sourcePath:title:)`, `saveChat(chat:title:notFound:)`,
`logEntries()`, `clearLog()`; `AiPlan`, `AiChat()`, `AiCancel()`, the callback `AiStreamObserver` and
`aiKeyId(config:)`. App-side names start with `AI` (`AIOutcome`, `AIPassage`, ...).

Not built: the system model and a local runtime (the core has neither yet), voice input for questions (AUD-07
belongs to the voice notes part), turning action items into tasks beyond the `- [ ]` lines, and summarizing a
PDF chapter from the reader (the core call takes a page range; the reader has no menu entry yet).

## Release (TestFlight and the App Store)

Settings live in a release env file outside the repository, `release.env` next to the checkout (or `INKSTEAD_RELEASE_ENV`): the team, the iCloud container and the public OAuth client ids. Passwords never go in it.

```sh
../core/scripts/build-apple.sh && scripts/link-core.sh
scripts/fetch-pdfium.sh                 # without it the archive stops: no PDF would open
scripts/archive-release.sh 2            # build number; exports to build/release/export
scripts/archive-release.sh 2 --upload   # uploads to App Store Connect for TestFlight
```

Signing is automatic through the Apple account signed in to Xcode (`-allowProvisioningUpdates`), which
creates the distribution certificate and profiles for `org.inkstead.app` and its widgets. Each upload
needs a higher build number. The script keeps the dSYMs with `scripts/collect-symbols.sh`.

## Crash reports and symbols (M9, PLT-14)

See [crash-reports.md](../docs/formats/crash-reports.md). `App/CrashReporting.swift` holds `CrashCenter` (start,
safe mode, the prompt) and MetricKit; `InksteadWidgets/Shared/CrashShared.swift`, compiled into the app and the
widget extension, the handlers for exceptions and signals and the pending files.

- The widget extension installs the same handlers in `InksteadWidgets.init()` and writes into the app group's
  `Library/Caches/crash-reports/`; the app's next launch hands those files to the core with its own (kind
  `widgets:…`, never early, so they don't count towards safe mode).
- Privacy manifests: `Inkstead/Resources/PrivacyInfo.xcprivacy` (no tracking; crash and performance data, opt-in,
  not linked, not tracking; the required reasons) and `InksteadWidgets/PrivacyInfo.xcprivacy` (collects nothing).
  The App Store label to match is in crash-reports.md, "Store privacy forms".
- Symbols per release: build the core with line tables, archive, then keep the dSYMs:

  ```bash
  CARGO_PROFILE_RELEASE_DEBUG=line-tables-only ../core/scripts/build-apple.sh && scripts/link-core.sh
  xcodebuild -project Inkstead.xcodeproj -scheme Inkstead -configuration Release -archivePath build/Inkstead.xcarchive archive
  scripts/collect-symbols.sh build/Inkstead.xcarchive
  ```

  They go to `~/Inkstead-symbols/ipad/<version>-<build>/` (or `INKSTEAD_SYMBOLS_DIR`), and to the crash server when
  `INKSTEAD_SYMBOLS_URL`, `INKSTEAD_SYMBOLS_TOKEN`, `INKSTEAD_SYMBOLS_ORG` and `INKSTEAD_SYMBOLS_PROJECT` are set
  (`../tools/symbols/upload.sh`). Read a frame locally with `atos -o <dSYM>/Contents/Resources/DWARF/Inkstead -l
  <load address> <address>`.
- Debug builds: Crash reports › "Test a crash" has "Crash in Swift" (`fatalError`, a SIGTRAP) and, with the core,
  "Crash in the core" (a Rust panic), to try the prompt on the next launch.

## Design tokens

Colors, spacing and radii come from `InkDesign/Sources/InkDesign/Tokens.swift` (seen by the app through `Inkstead/Design/InkDesignExports.swift`), generated by `python3 tools/tokens/generate.py`
from `design/tokens/`. Never edit it by hand. `Inkstead/Design/TokensAPI.md` lists the names the app relies on.

## The core binding

`Inkstead/Core/CoreBridge.swift` wraps the UniFFI module `InksteadCore`. Everything that uses the core sits behind
`#if canImport(InksteadCore)` in `CoreAdapter.swift`, with the in-memory stub in `StubCore.swift` otherwise. With the core linked, `project.core.yml` adds a framework
target named `InksteadCore` that compiles the generated Swift and links the static XCFramework (whose C module is
`InksteadFFI`), so the module name stays `InksteadCore` whatever the Rust crate is called.

API used, with UniFFI's Swift names: `coreVersion()`, `openLibrary(path:)`, `strokeOutline(style:points:)`,
`builtinTemplates()`; `InkLibrary.listNotebooks()`, `createNotebook(title:)`, `openNotebook(id:)`,
`penPresets()`, `setPenPresets(presets:)`; `InkNotebook.id()`, `title()`, `pages()`, `addPage(at:template:)`,
`movePage(from:to:)`, `duplicatePage(pageId:)`, `deletePage(pageId:)`, `setTemplate(pageId:template:)`,
`setBookmark(pageId:bookmarked:)`, `openPage(pageId:)`, `pageSvg(pageId:)`; `InkPage.summary()`, `strokes()`,
`addStroke(style:points:)`, `eraseStrokesAt(path:radius:)`, `erasePartial(path:radius:)`,
`selectLasso(polygon:)`, `transform(ids:m:)`, `delete(ids:)`, `undo()`, `redo()`, `canUndo()`, `canRedo()`,
`save()`; records `InkPoint`, `StrokeStyle`, `StrokeView`, `Rect`, `PageSummary`, `PenPreset`, `PageChange`,
`Affine`, `NotebookSummary` and the enum `PenTool`. `movePage(from:to:)` is called with the page's final
index as `to`.

M2 adds `markdownSpans(text:)`, `markdownHtml(text:notePath:)` (as a fallback), `noteProperties(text:)`;
`InkLibrary.listFolder(path:sort:)`, `item(path:)`, `createFolder(parent:name:)`, `createNote(parent:title:)`,
`createNotebookIn(parent:title:)`, `renameItem(path:newName:)` (the display name: no `.md` for notes),
`moveItem(path:newParent:)`, `importFile(sourcePath:parent:)`, `trashItem(path:)`, `listTrash()`,
`restoreTrash(id:)`, `deleteTrash(id:)`, `emptyTrash()`, `purgeTrash(retentionDays:)`, `openNote(path:)`,
`markdownHtml(text:notePath:)`, `attachIndex(cacheDir:)`, `reindex()`, `search(query:limit:)`,
`quickSwitch(query:limit:)`, `markOpened(path:)`, `recent(limit:)`, `backlinks(path:)`,
`unlinkedMentions(path:)`, `resolveLink(target:fromPath:)`, `tags()`, `itemsWithTag(tag:)`; `InkNote.path()`,
`title()`, `text()`, `replace(start:len:text:)`, `setText(text:)`, `undo()`, `redo()`, `canUndo()`,
`canRedo()`, `save()`; records `LibraryItem`, `SortOrder` (written `InksteadCore.SortOrder`, since Foundation
has one too), `TrashEntry`, `MdSpan`, `NoteProperty`, `IndexStatus`, `SearchHit`, `LinkRef`, `TagCount` and
the enums `ItemKind`, `SortField`, `MdSpanKind`.

M2b part 2 adds `InkLibrary.setLanAdapter(adapter:)`, `lanServiceFound(serviceName:host:port:txt:)`,
`lanServiceLost(serviceName:)`, `setLanEnabled(enabled:)`, `lanPeers()`, `cloudAuthStart(provider:clientId:redirectUri:)`,
`cloudAuthFinish(redirectUrl:)`, `disableCloudSync(provider:)`; the free functions
`cloudAuthStartForJoin(provider:clientId:redirectUri:)` and
`startJoinFromCloud(provider:clientId:redirectUrl:targetDir:appDataDir:deviceName:platform:)` (a `JoinPending`, as for `startJoin`); the callback
interface `LanAdapter`; records `LanPeer`, `CloudAuthRequest` and the new `SyncStatus` fields `transports` and
`lanPeers`; enums `Transport` and `CloudProvider`. They are adapted in `Core/CoreAdapter+Transports.swift`, with
app-side names (`SyncTransport`, `CloudService`, `LanDevice`, `CloudSignInRequest`) that never clash with them.
