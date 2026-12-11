# Roadmap to 1.0

Every feature in the [spec](docs/spec/00-overview.md) ships in 1.0. We get there in milestones, and each milestone ends with a build you can install and test. Feature IDs in the spec point back to these milestones.

Order inside a milestone: core first, then iPad, Android and HarmonyOS in parallel. A milestone is done when it works on iPad and Android. HarmonyOS lands in the same milestone or the next one.

An item is ticked as soon as it is built and tested (unit and UI tests, the simulator or the emulator). Trying it on
real devices and with real accounts doesn't keep it open: that is tracked under [Before release](#before-release).

## The way to 1.0 (16 November 2026)

The design is finished and signed off (13 flows; Apple, Android and HarmonyOS each drawn on their own). The app is
built to it in phases; a phase starts only when the gate of the one before holds. The release checklist is
[docs/release/ready-for-1.0.md](docs/release/ready-for-1.0.md) and the budgets are
[docs/perf/budgets.md](docs/perf/budgets.md), both approved by the owner on 16 November 2026.

- [x] **Phase 0, baseline and the bar** (16 November): measurement on every platform, recorded touch sequences in
  the core, every item of the beta feedback as an issue (#251), budgets and checklist approved.
- [ ] **Phase 1, core feel**: every touch through the core (ADR 0001); the stall at pen-up (#182), scrolling and
  zooming (#180, #181, #247), the slow first open of a notebook and Back on Android (#183). Gate: the budgets hold on
  the iPad and iPhone simulators and the Android emulator, the recorded touches pass, and the owner feels it on an
  iPad.
- [x] **M12 design** (16 to 18 November; drawings only, no builds): flow 14 "Smart notes" and the M12 additions to
  flows 2, 3, 4, 5, 6, 8 and 12, drawn for Apple, Android and HarmonyOS on every device, in English and Arabic, light
  and dark, and in the app prototype. Signed off by the owner on 18 November. See
  [M12](#m12-smart-notes-and-canvas-extras).
- [ ] **Phase 2, every tool works**: one behaviour spec ([docs/spec/tools](docs/spec/tools/README.md)) and test per tool (pen, pencil, highlighter, eraser, lasso,
  shapes, ruler, laser, tape, text, table, formula, live math, held finger, the note's menu), then M12's canvas
  tools (sticky notes, video, the new shapes, watercolor, circle to lasso, rotating pages). Gate: green on iPad,
  iPhone and Android, the tool feedback closed with evidence.
- [ ] **Phase 3, the design system in code**: tokens and components per platform (Liquid Glass with its fallbacks,
  Material 3 Expressive, HDS), foldables. Gate: a component gallery per platform matches its own design.
- [ ] **Phase 4, the flows**: 1 Library, 2 Editor, 12 Ink tools and live math, 3 Markdown, 6 Flashcards, 4 PDF and
  ePub, 5 Recording and search, 14 Smart notes (M12), 9 Tasks, 10 Scanning, 7 Sync, 8 Settings and app lock, 11
  Onboarding, 13 Other; each
  compared screen by screen with its own platform's design, with an e2e test and QA by someone who did not build it.
- [ ] **Phase 5, one product**: whole journeys end to end, accessibility, Arabic, large text, reduced motion, the
  budgets over the whole app, a week of daily use. Gate: the release checklist is green.
- [ ] **Beta and release**: real users on real devices for at least two weeks, then the stores.

## Where we stand (8 December 2026 — 1.0 Release Candidate 1 `7bc972d5c`)

M1 to M10 and M12 core/Apple/Android work (including Apple `UI-27` and `UI-28` in `#1090`), all active 1.0 parity rows of [owner-kept-rows.md](docs/release/owner-kept-rows.md) on both Apple (116/116: `#1064`–`#1085`) and Android (114/114 applicable rows: `#1058`–`#1087`, zero Google Play Services), and all RustSec dependency upgrades (`#1089`) are merged on `main`. HarmonyOS NEXT (`harmony/`, `core/crates/inkstead-ohos/`) is paused/deferred.

Verified on integrated `main` (`7bc972d5c`):
- **Rust core & sync server (`#1089`):** `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` pass; `cargo audit` reports **0 vulnerabilities** in `core/` (9 upstream-unmaintained warnings with no upstream fix) and **0 vulnerabilities, 0 warnings** in `sync-server/`. `cargo test --workspace --no-fail-fast` passes **1,605/1,605** in `core/` (32 suites; 23 intentionally ignored) and **26/26** in `sync-server/`.
- **Apple (iPadOS / iOS):** M12 `UI-27` (More fonts) and `UI-28` (Selection tools) merged (`#1090`); full `InksteadTests` suite **1,243/1,243** passed, `./apple/scripts/touch-replay.sh` **10/10** stub and **10/10** core match. Optimized Release Candidates built with fresh `--release` 0-vulnerability `InksteadFFI.xcframework` and `PDFium.xcframework` (`270 MB` arm64 `Release-iphoneos/Inkstead.app` and `272 MB` `Release-iphonesimulator/Inkstead.app`). Live E2E passed with **0 crashes** on both iPad (`Inkstead 1025 iPad Air 11`, iOS 26.5) and iPhone (`Inkstead 1016 Release gate`, iPhone 17, iOS 26.5), covering Library, Search All libraries, Notebook/Ink/Lasso/Export, Markdown + font catalog, PDFium reader + annotations, Voice notes, Settings › Audio and AI (off by default, toggled on then off), Privacy/App Lock, `.zip.age` Backup, Sync, and Accessibility. TestFlight build 3 (`archive-release.sh 3 --upload`) is staged and awaiting owner approval on the Mac build host. A partial `InksteadUITests` run reached 74 passed / 8 failed (0 crashes: 4 `AccessibilityUITests` audit/Arabic checks, `AppOnlyScreensUITests.testSettingsPages` core crate list, `AudioUITests.testRecordMarkStopAndPlay` speed label `"1 times speed"` vs `"1×"`, `FirstRunUITests.testFirstRunOpensTheLibraryAndComesBackFromSettings`, and `IPadSizesUITests.testTheEditorFitsANarrowRegularWindow` 778 pt vs 760.5 pt); these 8 UI test items remain tracked for follow-up.
- **Android:** Optimized Release Candidate APK (`app-release.apk`, **287.4 MB**, full R8/ProGuard `minifyReleaseWithR8`, 34 reflective adapters checked, zero Google Play Services) built with fresh `--release` 0-vulnerability `arm64-v8a` & `x86_64` `libinkstead_ffi.so` and `libpdfium.so`; `lintDebug` 0 errors, `lintVitalRelease` 0 errors, **422/422** unit tests passed (0 failed, 0 skipped across 70 suites). Live E2E passed with **0 crashes** on both Tablet (`Inkstead_Pixel_Tablet_API_36`, Android 16.0) and Phone (`Inkstead_Pixel_9_API_36`, Android 16.0), covering onboarding, Library, Notebook, live PDF export, Search All libraries, Settings › Audio and AI (off by default, toggled on then off), `.zip.age` Backup, Privacy/App Lock, and Accessibility.
- **Tokens, elements & design gates:** all 13 repo-root checks pass (`tools/tokens` 46/46 incl. `test_contrast.py`, `tools/design` 60/60, 0 raw controls, 0 platform-word violations, 0 unreasoned skips).

What is left before 1.0 release falls into four groups:

- **Remaining Apple UI-test polish:** resolve the 8 failed `InksteadUITests` items noted above (including the 700 pt narrow Split View toolbar overflow and Arabic/a11y audit checks).
- **Accounts and keys** (only the owner can do these): the Apple, Google, Dropbox, Microsoft, AppGallery and Play
  accounts and app ids are set up (8 November); left are the signed model list with `INKSTEAD_MODEL_MANIFEST_KEY` (speech, language,
  embedding and speaker models), a symbolicated report on the GlitchTip server (running in the EU since
  8 November), the Inkstead Sync server with accounts and subscriptions, and the privacy policy and store pages.
- **Real devices & owner QA:** pen latency and the 1 second sync target, two tablets on one note, phones, an e-ink tablet, a Mac, VoiceOver and TalkBack spoken through, crash reports, motion on devices, and a week of daily use by the owner (plus HarmonyOS on a real device once resumed).
- **Beta and stores:** TestFlight (build 3 staged for upload approval) and Google Play internal/open beta with real users for at least two weeks, then store release.

M11, the desktop apps, comes after 1.0.

## M0: Foundation

- [x] Repo layout, license (GPL-3.0-or-later for the apps and core, AGPL-3.0 for the sync server), CI
- [x] Rust core with Swift, Kotlin and ArkTS bindings (hello world on all three)
- [x] Library and ink format specs in `docs/`
- [x] Empty apps with navigation and a tablet sidebar layout
- [x] CRDT-based data model (yrs) from day one, so live sync doesn't have to be bolted on later
- [x] Design tokens as JSON, generated into Swift, Kotlin and ArkTS
- [ ] Confirm which regions AppGallery serves HarmonyOS NEXT apps in

## M1: Pen and notebooks

- [x] Low-latency ink with pressure and tilt; pen draws, finger scrolls
- [x] Ballpoint, fountain pen, pencil, highlighter; width, color, presets
- [x] Eraser (stroke and partial), lasso (move, scale), unlimited undo
- [x] Notebooks with paper templates, several templates per notebook
- [x] Page overview with thumbnails; add, move and duplicate pages
- [x] Bookmarks
- [x] Saved in the open ink format, with an SVG preview per page

## M2: Library, Markdown and search

- [x] Library as a plain folder; nested folders, sorting, trash
- [x] Markdown editor with source and live preview (CommonMark and GFM)
- [x] Obsidian-style wikilinks and automatic backlinks
- [x] Tags (including nested), YAML properties
- [x] Full-text search with SQLite FTS5
- [x] Light and dark themes; English, Dutch and Arabic (right to left)

## M2b: Live sync

Comes early because everything after it has to fit the sync model.

- [x] `inkstead-sync` server (Rust, WebSocket, Docker)
- [x] End-to-end encryption per library
- [x] Device pairing with a QR code, or with six typed words on a device without a camera (`spake2`; core, iPad,
  Android and HarmonyOS)
- [x] Live sync of ink, Markdown and folders across iPad, Android and HarmonyOS (target: under 1 second). Works on
  iPad and Android; the 1 second target still needs measuring on devices, and HarmonyOS hasn't run on one yet.
- [x] Offline editing with automatic merge
- [x] Direct sync on the same Wi-Fi network
- [x] Free sync through the user's own Google Drive and Dropbox (OneDrive and Apple-only iCloud in M8). Built and
  tested against a fake server; waits for OAuth client ids to be tested with real accounts.
- [x] Settings, pen presets and "continue where you left off"
- [ ] Test: edit the same note on an iPad and an Android tablet at the same time. Covered by core tests and by
  edits in turn on both devices; the simultaneous test on devices is still to do.

## M3: PDF and EPUB

- [x] Import PDFs, annotate with the pen, highlight, export
- [x] Select, highlight, underline and strike out PDF text; the book's outline and your own; extra margin; your
  own pages inserted between the PDF's pages
- [x] EPUB reader with highlights and notes
- [x] Annotations stored as Markdown next to the file
- [x] Excerpt pen: clip part of a PDF into a note with a link back to the source
- [x] Fill in PDF forms (text fields, checkboxes, radio buttons)
- [x] Import Office files and web pages as PDF. Office files: iPad prints them with WebKit; Android and HarmonyOS
  convert their text in the core (layout, pictures and charts not kept; the original stays next to the PDF).

## M4: Advanced pen and canvas

- [x] Shape recognition
- [x] Layers: show, hide, reorder, export per layer
- [x] Selective eraser and scribble to erase
- [x] Ruler with angle and scale, tape, laser pointer
- [x] Snapping, insert space, stretch or squeeze handwriting
- [x] Infinite whiteboard and free canvas
- [x] Text boxes, tables, images, stickers, locked objects
- [x] Diagrams with connectors
- [x] Outline and links between pages
- [x] Handwriting blocks inside Markdown notes
- [x] Restyle (cleaner handwriting), calligraphy pen, mirrored ink

## M5: Audio and on-device recognition

- [x] Audio recording synced to ink; tap a stroke to hear that moment
- [x] Voice notes in a chat layout with on-device transcription (whisper.cpp). Voice notes work on iPad and Android,
  and whisper.cpp is built into the iPad, Android and HarmonyOS apps, but no speech model can be downloaded yet: that needs the
  signed model list and `INKSTEAD_MODEL_MANIFEST_KEY`. The live transcript while recording and speaker labels work
  on all three platforms once a speech model and a speaker model are installed.
- [x] Handwriting to text and OCR, on device
- [x] Search across handwriting, PDF text and transcripts
- [x] Summaries and Q&A with a local model or your own API key. Works with your own server or API key, but not yet
  tested against a real model of the catalog. llama.cpp is built into the iPad, Android and HarmonyOS apps and runs
  downloaded models for answers and for search by meaning, but the signed model list has no language or embedding
  models yet; until a model is installed Q&A finds passages by keyword only.
- [x] Math recognition and graphing. Formulas, solving and graphs work on iPad and Android. With the math model
  (pix2text-mfr 1.5, MIT, about 120 MB, run in the core with tract) a lassoed formula is read as LaTeX on the device,
  fractions and roots included, on all three apps, Android's one build included; it is downloaded from the signed
  model list as kind `math` under Audio and AI › Handwritten math. Without it, handwriting is read as text by the
  platform recognizer (Vision on iPad, Core Vision Kit on HarmonyOS; Android has none until the core engine, AUD-12) and turned
  into a formula. Tested with a test model list and the real model on the development Mac (`1+2=3`, `2x+5=4` and
  `\frac{3}{4}` read exactly, 0.1 to 0.3 s each).

HarmonyOS builds M5 and passes its tests, but hasn't run on a device: the phone and tablet emulator images are only
offered in mainland China. It can't decode audio, so transcripts reach it only through sync, and its transcript
panel is read-only.

## M6: Knowledge base and productivity

- [x] Templates with variables, daily notes
- [x] KaTeX, Mermaid, highlighted code blocks, callouts, Pandoc columns
- [x] Table and kanban views over notes
- [x] Keep-style checklists, tasks with reminders, also on handwritten checkboxes
- [x] todo.txt and calendar.txt with highlighting and their own views
- [x] Slides from Markdown; presenter mode on an external display
- [x] Planners with calendar data
- [x] Quick capture (widget, lock screen)

## M7: Study

- [x] Flashcards in Markdown with spaced repetition (FSRS, trained on the device), with a star per card
- [x] Make cards by selecting handwriting
- [x] Quizzes, study timer, focus mode

Built on iPad, Android and HarmonyOS; HarmonyOS builds and passes its hypium tests but hasn't run on a device.

## M8: Backup, export and collaboration

- [x] WebDAV and Nextcloud backup: Back up now, a daily or weekly schedule and restoring as a new library, with
  the app password in the Keychain, Keystore or Asset Store. Tested against an in-test server that answers like
  Nextcloud. "Encrypt backup" encrypts a whole backup with `age` and the password for encrypted notes
  ([backup-encryption.md](docs/formats/backup-encryption.md)).
- [x] Automatic backup and its location (flow 8): backups to a folder instead of a server (iPad: iCloud Drive or a
  folder picked in Files; Android: a folder from the system picker, which the app copies into; HarmonyOS: a folder
  from the document picker), pruned to 7/4/12 like a server's and restored as a new library. Scheduled backups run
  in the background while the tablet charges: `BGProcessingTask` on iPad, WorkManager on Android and a WorkScheduler
  job on HarmonyOS, which backs up from the library folder without opening the library, with a lock file between
  processes ([webdav-backup.md](docs/formats/webdav-backup.md)). Tested in the core, with iPad unit tests (the
  real core in the simulator), Android unit tests and HarmonyOS hypium tests.
- [x] Nextcloud Login Flow v2 and folder sync over WebDAV (SYN-19) on all three apps: Nextcloud's own sign-in page
  hands Inkstead an app password (backups and sync), and a library syncs through the `Inkstead Sync` folder on any
  WebDAV server, with joining a new device through it ([cloud-sync.md](docs/formats/cloud-sync.md#webdav-and-nextcloud)).
  Two devices sync against an in-test server that answers like Nextcloud (folder ETags, one listing per quiet
  check) and like plain WebDAV; the login flow against an in-test Nextcloud. Waits for a real Nextcloud and the
  HarmonyOS screens on a device (under Before release).
- [x] Free sync through OneDrive, and iCloud for Apple-only libraries. OneDrive is built on all three platforms and
  tested against a fake Microsoft Graph; it waits for an OAuth client id to be tested with real accounts, like
  Google Drive and Dropbox. iCloud sync is built on iPad (a folder mailbox in the app's iCloud container, the same
  status card as the other ways) and tested in the core with a shared folder and in the simulator with a stand-in
  folder; it waits for the owner to register the iCloud container
  ([cloud-folders.md](docs/cloud-folders.md#for-the-owner)) to be tried with real devices.
- [x] Libraries in iCloud Drive, Google Drive, OneDrive, Huawei Drive. Open or make a library in a folder picked with
  the system picker: on iPad any File Provider folder (security-scoped bookmark, coordinated reads, conflict
  versions kept as copies), on Android a working copy mirrored to a Storage Access Framework folder, on HarmonyOS
  the DocumentViewPicker folder opened directly. The core reads other devices' logs, keeps files that aren't
  downloaded yet and lets outside changes settle. Tried on iPad with "On My iPad" (iCloud Drive needs an Apple
  account in the simulator); not yet on Android or HarmonyOS devices. Google Drive and OneDrive offer no folders
  to other apps on Android, and keeping the HarmonyOS folder across launches needs an AppGallery permission. See
  [cloud-folders.md](docs/cloud-folders.md).
- [x] Version history per note: Markdown and text notes, notebook pages, and the annotations and ink of PDFs, on
  all three platforms (timeline, preview with changes, restore, names). A notebook's pages each keep their own
  versions in one timeline; page previews mark added strokes green and removed ones red. The HarmonyOS screens
  are not tested on a device, and EPUB annotations keep versions in the core but have no screen yet.
- [x] Export to PDF, PNG, Markdown, `.ink` notebook, `.zip` and encrypted `.zip.age`; import from Obsidian, `.zip` and
  `.zip.age`. Core encrypted `.zip.age` export/import landed in `#1060`, and full Apple and Android PDF/PNG/notebook
  export sheets (page ranges, template, links/bookmarks, recognized text, hidden layers, recordings, named versions,
  extra margins, appendix notes, PDF password protection, and live size estimates) landed in `#1070`, `#1073`,
  `#1082`, `#1084` and `#1087`. HarmonyOS NEXT is paused/deferred.
- [x] Import Goodnotes and Notability notebooks with the ink kept as vectors. Goodnotes is checked
  against real notebooks; Notability only against notes built to its description, as no real note
  was available. HarmonyOS screens not tested on a device.
- [x] Import from OneNote, Noteful, StarNote, Niman and Evernote (ORG-19). Evernote `.enex` and OneNote web
  pages (`.mht`) become Markdown notes with attachments, tags and dates; a Niman folder imports like a vault;
  Noteful and StarNote come in through their PDF export. OneNote sections (`.one`) and notebook packages
  (`.onepkg`) come in as a folder per section with Markdown notes, attachments and the handwriting as
  notebooks (M9; checked against real sections from open source test suites, packages only as built from
  them). OneNote also through a Microsoft account (Microsoft Graph, OAuth with PKCE, read-only): notebooks,
  section groups and sections as folders, pages with their pictures, files, To Do tags and InkML handwriting,
  paging and throttling, tested against a fake Graph in the core. Noteful and StarNote PDF exports get their
  handwriting back as ink (stroked paths, stroke outlines and `/Ink` annotations, taken out of the PDF; pure Rust,
  so also on HarmonyOS), and a backup folder or archive of any of the apps comes in whole (best effort for
  Noteful's and StarNote's own backups: no public format or samples). The import sheet has "3. Options" (keep
  folders, keep ink, recordings, recognize now), How to export from each app, and Open pages / How to unlock on
  the findings, on all three apps. The Microsoft app registration is under [Before release](#before-release). See
  [note-app-import.md](docs/formats/note-app-import.md). HarmonyOS screens not tested on a device.
- [x] Optional per-file encryption. Markdown notes, notebooks and folders on all three platforms: the age format, one
  password per library with an optional recovery code, auto-lock, unlocking with Face ID, Touch ID or a
  fingerprint, and sealed records so sync, version history, backups and search keep them encrypted. A backup can
  also be encrypted as a whole with the same password or the recovery code: content, file names and manifest, with
  scheduled backups running while locked and older backups restoring as before
  ([backup-encryption.md](docs/formats/backup-encryption.md)). The HarmonyOS screens are not tested on a device.
- [x] Real-time collaboration. Design in [collaboration.md](docs/collaboration.md). Invites with a link and a 6-digit
  check, roles (owner, admin, editor, reader), removing people with a new library key, sharing a folder or note as a
  library of its own, a list of libraries shared with you, and presence: who has a note open, cursors in Markdown and
  pens and strokes in progress in notebooks. Tested in the core with two people typing into the same note at once
  through a real server, and on two iPad simulators against a local server (invite, join with the code, typing at
  the same time, cursors). Android compiles and passes its unit tests; HarmonyOS builds; neither has run on a
  device. Also built, on iPad, Android and HarmonyOS:
  - LAN between people: members of a shared library find each other on the network and keep editing, and see each
    other's cursors and pens, without the server; a reader's changes stay with the reader. Tested in the core with
    three people over a fake LAN after the server stopped.
  - Joining over the LAN alone: a library without a server is shared and joined with the same link (naming the
    inviting device's addresses, or its QR code) and 6-digit check; the keys come over a channel only the link
    opens, and the devices keep the members and pass them on ([collaboration.md 3.3](docs/collaboration.md#33-without-a-server)).
    Roles, removing someone with a new key, and new devices of members work without a server too. Tested in the
    core with people in one process over loopback: joining and typing at once, a declined request and a forged
    link, a cancelled request, an admin who goes to the background and rejoining, a restart, admins, readers,
    removing someone, new devices of members. Clicked through on an iPad simulator with two people played by the
    core (join with the code, an invite with its QR code made on the iPad, letting a third person in, typing).
    Android and HarmonyOS pass their unit and hypium tests. A library with a server is still joined through it.
  - Mounts: a shared item shown in a folder of a library. Sharing leaves one where the item was; "Show in My
    library" puts a library shared with you there. Mounts follow folder renames and go to one's other devices.
  - Author colors: "Show authors" colors each person's text and strokes, attributed from signed envelopes, never
    from the server. HarmonyOS lists who wrote which lines instead of coloring the text (its editor can't yet).
  - Follow: your screen shows the page and the part of it the other person sees, and the leader sees who follows
    them. HarmonyOS notes follow by moving the caret; it reports no place of its own.
  Clicked through on an iPad simulator against a local server with a test person from the core (Follow, Show
  authors, a mount); Android passes its unit tests and HarmonyOS its hypium tests, neither ran on a device.
  HarmonyOS draws other people's carets and selections in Markdown from API 14 on (the editor's text layout); on
  API 18 they follow the scroll, on API 14 to 17 only notes too short to scroll show them. Older versions keep the
  list of lines. Still to do: clicking it through on Android, and trying it on devices.
- [ ] Inkstead Sync (hosted): accounts and subscriptions through the stores and the web, beta

## M9: Polish for 1.0

- [x] Two notes side by side, tabs, picture-in-picture. Notes, notebooks and documents open as tabs over the library;
  two tabs sit side by side with a divider to drag, one floats in a window over the others, and lasso selections,
  text and images can be dragged from one side to the other. The core keeps each device's tabs in its private cache
  (they follow renames and moves, and come back after a restart). A tab or an item also opens in a window of its
  own on all three platforms; on iPad and HarmonyOS each window keeps its own tabs in the core, the windows come
  back after a restart, and edits in one window show at once in the others. Clicked through on an iPad simulator
  (two and three windows side by side) and an Android tablet emulator; HarmonyOS builds and passes its tests but
  has not run on a device. An image embedded in a note drags out as the image file, to the other side (a page makes
  it an image object, a note embeds a copy) and to other apps: on iPad by dragging the embed, on Android and
  HarmonyOS with the "Drag image" chip of the formatting bar while the caret is on it; unit tests on all three.
- [x] Custom toolbar, eye comfort mode, e-ink mode. On all three platforms: each device picks its own tools, their
  order (drag) and the toolbar's place (top, left, right or floating), with "More tools" always there and a way back
  to the default; eye comfort lays a warm tint with less blue light over the app, with a strength and an optional
  schedule, and follows the person through sync; e-ink mode switches to a black and white theme, stops animations,
  draws no shadows and makes tap targets larger (56 pt). The rules and the formats are the core's (`display`).
  Android offers e-ink mode once on devices it recognises (Onyx Boox, reMarkable, Kobo, Supernote and the like),
  HarmonyOS on a MatePad Paper. Clicked through on an iPad simulator and the Android tablet emulator; HarmonyOS
  builds and passes its tests but has not run on a device, and no real e-ink device has been tried. Sheets,
  dialogs, menus and pickers on Android and HarmonyOS take the token colors and the eye comfort tint from one
  place per app.
- [x] Folder colors, covers, pinned notes. A color and a symbol per folder, a cover per notebook (its first page,
  twelve built-in covers or a picture) and pins for notes, notebooks, files and folders, kept as keys of the
  library's manifest so they sync and leave the files alone ([library-format.md](docs/formats/library-format.md)).
  Pinned items come first in their folder and have their own section on the library home and in the sidebar. On
  iPad, Android and HarmonyOS; tested in the core on one device, with an encrypted notebook and between two devices
  (a cloud folder and the LAN), on the iPad simulator (unit and UI tests) and the Android tablet emulator. HarmonyOS
  builds and passes its hypium tests but hasn't run on a device.
- [x] Local graph of the current note's links. A Graph tab in the note's info panel on iPad, Android and
  HarmonyOS: the note with what it links to and what links to it, one to three links deep, with tag, folder and
  dead-link filters, zoom, pan and a full screen view; tapping a node opens it and keeps the graph showing. The
  core walks the links and lays the graph out the same way on every device and every time; locked encrypted notes
  show their name only. Tried on the iPad simulator and the Android tablet emulator; HarmonyOS builds and passes
  its tests but has not run on a device.
- [ ] App lock. On iPad, Android and HarmonyOS, Inkstead can ask for the face, finger or device passcode when it
  opens and after a chosen time away (a setting of each device). Locked, it has to cover every window and
  everything open in them, keep the app switcher blank, and can let a quick note be written. The rules are the
  core's ([app-lock.md](docs/formats/app-lock.md)). Open again since 30 November 2026. These gaps were found by
  reading the code and haven't been reproduced on a device. Fixes are being made or planned, and none is merged:
  - HarmonyOS: the main window isn't covered, and sheets, dialogs and menus may not be either.
  - Android: dialogs, sheets and menus that open while it's locked may not be covered.
  - All three: requests to add a device or join a library have to wait for the unlock and be checked again right
    before the answer. An external display has to follow the lock too. What an export does when it finishes while
    locked still has to be checked on each platform.
  - The quick note while locked has to be limited to that one new note. On iPad and iPhone its editor isn't. On
    HarmonyOS it's the normal editor, and on Android a handwritten note opens in a notebook editor. What those two
    can reach hasn't been fully checked. Android's typed note has a simple text field.
  - Earlier checks: clicked through on the iPad simulator (simulated Touch ID) and the Android tablet emulator (a
    screen lock PIN). HarmonyOS's builds and tests passed, but it hasn't run on a device. These checks didn't cover
    the gaps above.
  - Apple: the lock takes keyboard focus and hides the library and editors from the accessibility tree. Simulator
    UI tests cover keyboard input and accessibility before, during and after the lock. Unit tests cover multiple
    scenes returning at the 1-, 5- and 15-minute limits and after the clock goes back.
  - Update (8 December 2026): Android dialog/sheet/menu lock guards and quick-capture isolation landed in `#1058`, and Apple keyboard focus, VoiceOver hiding, and multi-window lock timeout coverage landed in `#1064`. Still open: external-display lock checks on real hardware, real-device lock verification across phones/tablets, and HarmonyOS (paused/deferred).
- [x] Locked notebooks. On iPad, Android and HarmonyOS, a notebook can be locked: it is encrypted with the M8
  password and asks for the face, finger or passcode each time it opens, also while the other encrypted notes are
  unlocked and on every device; search, the graph, tabs, covers and widgets don't show what is in it; until it is
  opened its title is hidden too ("Locked notebook" in the library, Recent, search, tabs and the graph, a synced
  setting). The rules and the formats are the core's ([app-lock.md](docs/formats/app-lock.md)). Clicked through on
  the iPad simulator (simulated Touch ID) and the Android tablet emulator (a screen lock PIN); the hidden titles on
  both, with the stub core and then the real core (a unit test on the iPad simulator and an instrumented test on the
  Android emulator, both against the real core, and clicked through on the iPad simulator); the system check before
  it opens no longer names a notebook whose title is hidden. HarmonyOS builds and passes its tests, but has not run
  on a device. Trying it on real tablets is under [Before release](#before-release).
- [x] Phone layouts on all three platforms; Mac through the iPad app. One set of rules for a compact width
  ([design/phone.md](design/phone.md)), kept with its tests in one place per platform: a tab bar, the Notes tab as
  the sidebar (with Pinned and the folders' colors and symbols), one tab pane, panels and the graph as sheets, and a
  floating toolbar that shows this device's own tools in their order (six on iPhone, seven on Android and HarmonyOS)
  with More tools always there; Settings › Toolbar says so on a phone. The editors' title bars keep room for the
  title on a phone (the microphone and the bookmark move into More). Clicked through on an iPhone 17 simulator and
  the Android phone emulator; HarmonyOS builds and passes its hypium tests but its phone emulator images are only
  offered in mainland China, so it has not run on a phone. The iPad app builds for Apple silicon Macs as "Designed
  for iPad" (`project.yml`); still to do there: run it signed with the owner's team and check mouse drawing, the
  camera, iCloud and the widgets in a Mac window.
- [x] Accessibility (VoiceOver, TalkBack, HarmonyOS screen reader). The rules are in
  [design/accessibility.md](design/accessibility.md). On all three platforms an ink page reads as "Page 2 of 5" with
  its stroke count and, when the core has recognized it, the handwriting; pen colors read as names; "Saved" (at
  most once a minute), the locks and sync trouble and recovery are announced. Touch targets are 44 pt on iPad and
  48 dp / 48 vp on Android and HarmonyOS (per-platform token values), and the iPad sidebar, lists and editors keep
  their text whole at the largest text sizes. The main screens (library, notebook editor, Markdown note, graph,
  Settings, lock screen) pass `performAccessibilityAudit` on iPad and a Compose semantics audit on Android;
  HarmonyOS builds and passes its hypium tests but has not run with the screen reader on a device. Contrast
  (UI-22): every token pair is checked in all six themes (`tools/tokens/test_contrast.py`), iPad's secondary text
  uses the muted token, and the iPad audit includes contrast. Library items and tabs have their menu as VoiceOver
  and TalkBack actions (HarmonyOS, without named actions in ArkUI, says a long press opens the menu); the
  Markdown source has a Headings rotor on iPad; ink pages have Undo, Redo and "Recognize this page" (on Android
  hidden until the core's handwriting engine comes, AUD-12: the one Android build has no ML Kit, PLT-03),
  and their text boxes and images are elements of their own; custom colors read as the closest name on iPad too;
  the HarmonyOS planner, PDF and ePub readers and ink blocks have 48 vp touch areas. All three say the tool when
  it changes and "New content from <device>" when another device's ink lands on the page on screen (at most every
  30 seconds; both can be turned off in Settings › Accessibility and follow you), and a long press on a toolbar
  button shows its name large past 1.5 times the text size (Large Content Viewer, tooltip, popup; UI-20, UI-21).
  The Play Data safety form and a spoken run with VoiceOver, TalkBack and the
  HarmonyOS screen reader on real devices are under [Before release](#before-release) (the TalkBack on the
  Android emulator image would not start from the shell, and the HarmonyOS emulators run only in mainland China).
- [ ] Performance and pen latency measured on real tablets
- [ ] Inkstead Sync generally available
- [ ] Release on the App Store, Google Play, F-Droid and Huawei AppGallery (outside mainland China)

## M10: Fill, finger modifiers and live math

Order as in every milestone: design first (a flow canvas with the chosen variants), then the core, then iPad, Android and HarmonyOS.

- [x] Design: flow 12 "Ink tools and live math" canvas (finger chip, fill, live math answers, settings), chosen variants noted
  (page "Chosen design": chip A1, fill A1, settings A1, live math A1, answer card A1, errors A1, page menu A2;
  Q-PEN-16, Q-PEN-17 and Q-AUD-12 settled)
- [x] Finger modifiers while writing (PEN-31): hold one finger and the pen switches to a second behavior per tool.
  Core (#151), iPad (#155), Android (#153) and HarmonyOS (#154), and shapes with a held finger (keep proportions,
  grow from the center) on Android and HarmonyOS (#156); with a real pen under [Before release](#before-release)
- [x] Fill within lines (PEN-32): the highlighter with a held finger paints inside the lines, stored as a fill object under the ink.
  Core (#151), iPad (#155), Android (#153) and HarmonyOS (#154)
- [x] Live math on the page (AUD-21): variables, formulas that use them, answers that update when a value changes.
  Depends on AUD-18's math model for stacked fractions; simple lines work with the platform text recognizer.
  Core done (#150: lines from `.text.json`, variable table and dependency order, "?", "Loop", duplicates,
  `liveMath` per page or notebook, answers in the SVG export, bound in ffi and ohos); iPad (#155), Android (#153)
  and HarmonyOS (#154)

## M12: Smart notes and canvas extras

Planned 16 November 2026 after comparing Inkstead with Notewise 4.2 (its site, help center and changelog). We took
what fits Inkstead: on-device first, plain files, every feature free. AI features are off until the person turns
them on, with one switch for all of them and one per feature. Left out on purpose: web search in Ask (Q-AUD-14), a
template marketplace (Q-PAG-8), AI credits and school licenses (not features), and public web links (after 1.0,
Q-ORG-11).

Order as in M10: design first, then the core, then iPad, Android and HarmonyOS. The canvas tools are built in Phase 2,
the rest with the flows in Phase 4.

- [x] Design: flow 14 "Smart notes" and the M12 screens in flows 2, 3, 4, 5, 6, 8 and 12, for Apple (Liquid Glass),
  Android (Material 3 Expressive) and HarmonyOS (HDS), on tablets, phones and foldables, with references from Mobbin
- [x] AI features on and off (AUD-22): one switch in Settings › Audio and AI, one per feature, off by default
- [x] Note views (AUD-23): Overview, Key points, Action items, Cornell, Mind map and more, plus your own, as
  Markdown next to the note, kept up to date
- [x] Ask about a selection (AUD-24) and Ask during a recording (AUD-25)
- [x] Listen to a note, also as a conversation, with the device's own voices (AUD-26)
- [x] Cards from a whole note, always as a draft first (LRN-16)
- [x] Web page as a Markdown note (DOC-16)
- [x] Assistants, shortcuts and Visual Intelligence (ORG-20): Siri and App Intents, Google Assistant and App
  Functions, Celia and Intents Kit (built with unit tests on all three: #859, #863, #860; the spoken checks on
  devices are under Before release)
- [x] Sticky notes (PAG-26), videos on the page (PAG-27), rotating pages (PAG-28)
- [x] More shapes (PEN-33) and a watercolor brush (PEN-34): built on all three apps with the core's shape groups,
  handles and watercolor (unit tests on each; on Android also an instrumented watercolor render test)
- [x] Circle to lasso (PEN-35): built on all three apps, with the "Circle to select" switch under Pen and handwriting
- [x] More fonts from Inkstead's own catalog (UI-27); look up, translate and search the web from a selection (UI-28)
  (Apple: `#1090`, superseding `#865` and `#864`; Android: `#902`/`#899`/`#909`; HarmonyOS: `#891`/`#890`)

Where the M12 items landed, per platform (verified on `main` `7bc972d5c` on 8 December 2026). All M12 items are merged on `main`.

| Item | Apple | Android | HarmonyOS |
|---|---|---|---|
| AUD-22 AI on/off | Main (#841) | Main (#793) | Main (#860) |
| AUD-23 Note views | Main (#841, #852, #871) | Main (#793, #914) | Main (#838, #926) |
| AUD-24 Ask a selection | Main (#841) | Main (#793) | Main (#838) |
| AUD-25 Ask during a recording | Main (#870) | Main (#913) | Main (#886) |
| AUD-26 Listen | Main (#868, #873) | Main (#912, #915) | Main (#883, #927) |
| LRN-16 Cards from a note | Main (#867, #873) | Main (#911, #915) | Main (#884, #887, #928) |
| DOC-16 Web page as a note | Main (#866, #872) | Main (#910) | Main (#885, #906) |
| PEN-35 Circle to lasso | Main (#408) | Main (#408, #894, #925) | Main (#408) |
| UI-27 More fonts | Main (#1090) | Main (#902, #899) | Main (#891) |
| UI-28 Selection tools | Main (#1090) | Main (#909) | Main (#890) |

The Apple M12 chain (`#852` to `#878`) and Apple `UI-27`/`UI-28` (`#1090`, superseding `#865` and `#864`) are all merged on `main`.

## M11: Desktop apps for Mac, Windows and Linux (after 1.0)

How, as decided in PLT-08 and Q-PLT-7: no new UI from scratch. The Mac gets the iPad app (Mac Catalyst); Windows and
Linux get the Android UI through Compose Multiplatform. All three use the same Rust core, library and sync.

- [ ] Prototype both ways for two weeks each (Mac Catalyst, Compose Multiplatform desktop) and write down the choice
- [ ] Mac: a Mac Catalyst target in the Xcode project (Mac menus, windows, keyboard shortcuts, drawing with mouse,
  trackpad or a drawing tablet), on the Mac App Store; native SwiftUI screens only where Catalyst falls short
- [ ] Shared Kotlin UI: move the Android screens into a Kotlin Multiplatform module, with Android-only parts
  (camera, audio, notifications) behind interfaces that the desktop fills in or leaves out
- [ ] Windows and Linux: a Compose Multiplatform desktop app on that module, calling the core through the same UniFFI
  Kotlin bindings (JNA) the Android app uses; the core built for Windows and Linux on x86_64 and arm64
- [ ] Pen on desktop: a thin native layer for pressure and tilt (Windows Pointer Input `WM_POINTER`, Linux libinput
  and the Wayland tablet protocol); no release on a platform until pressure works there
- [ ] Handwriting recognition on desktop: Windows' own ink recognizer; Linux waits for our own model (after 1.0)
- [ ] Packages: Windows MSIX (Microsoft Store, winget), Linux Flatpak (Flathub) and AppImage, Mac App Store, built
  in CI

## Before release

Code:

- [x] Office import on Android and HarmonyOS
- [x] OneNote `.one` and `.onepkg` import
- [x] Second window on iPad and HarmonyOS
- [x] Math from handwriting on Android (with the math model; the ML Kit path was removed with PLT-03's one build)
- [x] Pressure curve (PEN-03): Light, Default and Firm under Pen and handwriting › Pressure on all three apps, as the
  prototype shows; the core owns the curve (also a custom bezier) and applies it as samples come in, so it changes
  new strokes only
- [x] Local model (llama.cpp) and embeddings for Q&A: llama.cpp is built from source into the iPad (Metal), Android
  (Play and F-Droid) and HarmonyOS cores, "Local model" becomes available once a model is installed, and
  whisper.cpp can share its ggml
- [ ] Local model: first token and speed on the reference tablets; update vectors only while charging when more than
  1,000 passages are new
- [x] Live transcript while recording, speaker labels: the core transcribes the last 10 seconds every 3 seconds
  with the smallest installed speech model and shows stable and tentative text in the voice note recording bar on
  iPad, Android and HarmonyOS (off by default, paused on low battery; tested with whisper.cpp tiny.en). Speaker
  labels come from a speaker embedding model (3D-Speaker CAM++ in ONNX, run with tract in pure Rust) and clustering
  in the core, as "Speaker 1/2/…" that can be renamed; without a speaker model there are no labels. Both use the
  core's whisper.cpp, built into the app cores by default, and need a model of kind `speaker` in the signed model list
- [x] whisper.cpp in the app builds: built from source into the iPad (Metal), Android (Play and F-Droid) and
  HarmonyOS cores on the same ggml as llama.cpp, so transcription, the live transcript and "Identify speakers" work
  once models are installed (`INKSTEAD_WHISPER=0` leaves it out)
- [x] Audio decoding on HarmonyOS
- [x] Other people's carets in Markdown on HarmonyOS (API 14); not tried on a device
- [x] Tinted sheets and dialogs on Android and HarmonyOS: Android through `InkWindows` (the tint over each
  sheet, dialog and menu window; not yet looked at on an emulator), HarmonyOS through `SheetStyle` (the tint blended
  into the background, and a tint layer over full-screen covers; not tried on a device)
- [x] Crash reporting with consent (PLT-14). The core's panic hook, report folder (five reports, 5 MB), the
  cleaning of note content, file names and ids (tested with marked names and content in a test library), the
  Sentry-protocol envelope for GlitchTip without an SDK, email, and safe mode after two early crashes in a row;
  the prompt, the View screen, the settings and safe mode on iPad (exceptions, signals, MetricKit), Android (own
  handler and `ApplicationExitInfo`, the same in Play and F-Droid) and HarmonyOS (`errorManager`, `hiAppEvent`);
  crashes of the iPad widget extension through the app group and of the HarmonyOS card's process, tagged with
  their process; native signals and, through a main-thread watchdog, freezes on Android 10; `debug_meta` in the
  events (Mach-O UUIDs, GNU build ids and load addresses, the R8 mapping's UUID, the ArkTS source maps' id), with
  the symbol scripts keeping and uploading each release's symbols under the same ids; UI tests with an injected
  crash for safe mode on iPad (XCUITest) and Android (instrumented); the privacy manifests and the notes for the
  App Store label, Play Data safety and AppGallery; see [crash reports](docs/formats/crash-reports.md). Left for
  the server and the devices below.

Accounts and keys:

- [x] Apple Developer team: signing, app id, app group, iCloud container (8 November: team HA37D3M2FD, App IDs
  `org.inkstead.app` and `.widgets`, `group.org.inkstead.app`, `iCloud.org.inkstead.app`)
- [x] App Store Connect: iPhone, iPad and Mac (the app record "Inkstead" for iOS; the Mac gets the iPad app)
- [x] OAuth client ids: Google Drive (iOS client and Android clients for the debug, upload and Play keys; consent
  screen in testing until the privacy policy is online), Dropbox, OneDrive (one Entra app with OneNote). Entra only
  takes `scheme://` redirects, so Android and HarmonyOS use `org.inkstead.app://oauth` for Microsoft (#162)
- [ ] Microsoft Entra app for the OneNote import (registered 8 November: `Notes.Read`, redirects
  `msauth.org.inkstead.app://auth` and `org.inkstead.app://onenote`, see [note-app-import.md](docs/formats/note-app-import.md)), and an import from a
  real OneNote account with typed, handwritten and mixed pages; a real Noteful and StarNote PDF export and backup
- [x] AppGallery account and the `FILE_ACCESS_PERSIST` permission (app ID, release certificate and a release
  profile with the permission, approved 8 November)
- [ ] Signed model list (speech, language `llm`, embedding `embed`, speaker `speaker` and math `math` models) and
  `INKSTEAD_MODEL_MANIFEST_KEY`; the math model zip comes from `tools/models/pack-math-model.sh`, and
  `tools/models/` signs a list (a test list and test seed are there for trying downloads)
- [ ] GlitchTip crash server in the EU (90 days, no IP addresses) and its DSN as `INKSTEAD_CRASH_DSN` in release builds;
  upload a release's symbols with `tools/symbols/upload.sh` and check that it symbolicates iPad, Android
  (native and R8) and HarmonyOS reports by their `debug_meta` by itself. The server runs on our own host in
  Germany (8 November: 90 days, registration closed, the DSN in the local release settings); left is a release
  build with the DSN and a symbolicated report from each app
- [ ] Inkstead Sync server, accounts and subscriptions
- [ ] Privacy policy, store pages, screenshots, F-Droid metadata

Devices:

- [ ] iPhone and Android phone
- [ ] iPad, Android tablet, HarmonyOS tablet: pen latency, sync speed, two devices on one note
- [ ] HarmonyOS on a real device
- [ ] Backups and folder sync with a real Nextcloud and another WebDAV server: Login Flow v2 in each app's browser,
  a scheduled backup in the background on each tablet (HarmonyOS's WorkScheduler job in its own process), and
  Android's folder picker with a provider other than the tablet's own storage
- [ ] Finger modifiers (PEN-31) with a pen and a held finger on an Android and a HarmonyOS tablet, and the M10
  screens (fill, live math, the answer card) on a HarmonyOS device
- [ ] Touch input (#179) on the owner's iPad: one finger scrolls without "Straight line", and a finger resting
  while the pen writes (or before it lands) still straightens the stroke (#189); taps with the hand while writing
  never undo, and a double tap switches between page width and the previous zoom (#191); the pen toggles tape and
  checkboxes with a tap, and in read mode a pen drag scrolls and a pen tap follows a link (#193); pinch zoom
  follows the fingers with no jumps or hitches in Instruments, also with a palm coming down, and ink is sharp
  after it (#192); scrolling through 20 pages has no hitches, memory stays flat through 100 pages, and the pen
  writes at once on any visible page (#198); in the horizontal page flow a sideways swipe with one finger (two
  with finger drawing on) turns the page like a book, in portrait and landscape and in an Arabic (right-to-left) notebook, and the setting
  reaches the owner's other devices (#199); with VoiceOver on, writing is quiet and the page label is read
  when the page changes (#200)
- [ ] Touch input on a HarmonyOS tablet (#203): the same checks as on the iPad, with the core's touch model. A lone
  finger scrolls, a resting finger only straightens the pen's stroke, a palm (from API 15 by its contact size, in
  vp as assumed) and taps while writing do nothing; one-finger double tap, pinch within 50-400 % of page width,
  and no hitches while scrolling (the page moves as a picture); finger taps on objects and the long press menu;
  the Draw with finger switch, palm size and hold to shape; a mouse wheel, a trackpad scroll and pinch on a
  HarmonyOS PC, and a right click; the vertical page flow (pictures of the pages around, the pen writes at once
  on one) and the horizontal flow, also in an Arabic notebook
- [ ] Touch input on an Android tablet (#202): the palm at each palm size, the fling's speed, a trackpad
  and a mouse on Android 14 or later, the long press menu near the screen edges and the hold-to-shape
  times; scrolling a full page shows no hitches in a profile; the vertical flow with the pen writing at
  once on the page below, and the horizontal flow turning like a book on a wide tablet in landscape
  (the pages beside show whole there, as on iPad), also in an Arabic notebook
- [ ] What other apps can reach on Android, on real devices (Android 10, 12 and 13 or later):
  - quick capture from the lock screen (the stylus button, the tile and the shortcut): with its setting off, nothing
    shows and no note is made; with it on, it works as before. A capture opened on an unlocked device goes behind the
    lock screen when the device locks, also after it is turned. Lock the device, capture, unlock, write another note
    and lock again: neither the open screen nor a new capture shows that note, with "Open after unlocking" on and off;
  - the recording's notification says only "Recording" with the app lock on, also when it's turned on while recording
- [ ] Wet ink on the owner's iPad (#190): pen latency and dropped frames while writing a full page, measured with
  Instruments before and after; on the simulator the work per touch event no longer grows with the stroke
- [ ] Ruler with a real pen (#168): a line drawn along either long edge of the ruler, and along each side of the set
  square, is straight on that edge while drawing and after; turning the ruler with two fingers keeps it under them;
  on the owner's iPad, an Android tablet and a HarmonyOS tablet (all three now draw the outline the core snaps to)
- [ ] Tape with a real pen and a finger (#169): a strip over handwriting and over typed text hides both, on a new
  notebook and on a welcome notebook made by beta build 2; a tap opens it, a second tap closes it, and it is closed
  again after reopening the notebook (iPad, Android, HarmonyOS)
- [ ] Whiteboard overview on the owner's iPad (#187): in light and dark theme, and with "Pages in dark theme" on,
  the overview shows the board's page color with its ink readable; dragging the outlined view moves the board
  with the finger, and a tap jumps there
- [ ] Formula from handwriting on the owner's iPad (#171): "a x b" with the x written apart reads as a × b, "2x + 1"
  keeps x as the variable; the formula sheet's preview is sharp in light and dark theme (the KaTeX snapshot doesn't
  render in the simulator, so the preview was only checked in code)
- [ ] Tables with a real pen and a finger (#173): insert, type in a cell, add and remove rows and columns from the
  bar with a finger only; writing in a cell with the pen still writes there (iPad, Android, HarmonyOS)
- [ ] Laser pointer with a real pen and a finger (#170): the trail is a thin glowing line along the pen (a loop stays
  open inside), fades within about a second after lifting, saves nothing and leaves undo alone; also on a shared
  screen
- [ ] Live math with a real pen (#172): "12 + 30 =" shows 42; "2x2=" and, in Dutch, "2·2=" show 4; two sums written
  side by side on one line each get their answer; a sum written over other ink (not fixed, see #172)
- [ ] The note menu (⋯) on the owner's iPad and an iPhone (#174): every item and submenu does what it says, the menu
  fits without scrolling in portrait and landscape, and on iPad it leaves the whiteboard overview free
- [ ] Crash reports on devices: an ANR on Android 10, a deliberate crash on a HarmonyOS device (ArkTS, native,
  the card's process), and a hypium UI test of safe mode there
- [ ] The pressure curve with a real pen, and dragging an image out of a note and the lasso between two sides with a
  real pen (iPad, Android, HarmonyOS)
- [ ] Math model on the reference tablets: under 1 second for 20 symbols, and the 300-formula test set (AUD-18)
- [ ] VoiceOver, TalkBack and the HarmonyOS screen reader spoken through on real devices, and the Play Data safety
  form filled in for the one Android build (no ML Kit or other Google SDK since 11 December 2026, PLT-03)
- [ ] Android handwriting recognition (AUD-12) and text recognition of scans (DOC-13) from the core's own engine:
  deferred, the seams (`HandwritingReaders`, `PictureReaders`, `NativeOcr`) are ready
- [ ] App lock, after the gaps under M9 are fixed, on real phones and tablets on all three platforms (face, finger,
  passcode): every window and everything open in it, several windows, an external display, the quick note, requests
  that arrive while locked, a real keyboard, and VoiceOver, TalkBack and the HarmonyOS screen reader
- [ ] Locked notebooks on real tablets (face, finger, passcode)
- [ ] Security checks for pairing, invites and removing devices. They're still open
- [ ] E-ink tablet
- [ ] Motion on devices: Reduce Motion on an iPad, "Remove animations" on an Android tablet, the animation scale
  and every transition on a HarmonyOS tablet (none seen running yet)
- [ ] Assistants on devices (ORG-20): Siri and Shortcuts on an iPhone and iPad, Gemini with App Functions and
  App Actions on an Android 16 phone, Celia with Intents Kit on a HarmonyOS device, each in English, Dutch and
  Arabic: new note, new notebook, open a note, find notes, start a recording; locked and encrypted notes are never
  offered or named
- [ ] Mac with mouse and trackpad, and an iPad with a Magic Keyboard: click and drag draws, two-finger scroll
  scrolls, pinch zooms, a right click draws nothing (#197); the Mac must be in the team's provisioning profile
- [ ] Sticky notes, videos and rotating pages on devices (PAG-26/27/28, #388 #392 #401): TalkBack reads a sticky
  note's first line and whether it is folded; a sticky note folds and opens with a pen and a finger on an Android
  tablet; pinch zoom on Android with a video playing (the player follows the page); a video clip plays and ink
  written meanwhile seeks it on a HarmonyOS device

Steps:

- [x] M7 (`main`) and M8/M9 on one branch (`m9/integration`)
- [x] Open pull requests merged
- [ ] Beta: TestFlight, Google Play internal testing, AppGallery. The release scripts build all three
  (`apple/scripts/archive-release.sh`, `android/scripts/bundle-release.sh`, `harmony/scripts/build-release.sh`),
  and the first builds are up (8 November): iPad build 2 in TestFlight, Android 0.1.0 (1) on Play's internal
  track, HarmonyOS 0.1.0 (1000001) in AppGallery for testing only. On 8 December (`7bc972d5c`), 1.0 RC1 builds were
  verified on iPad, iPhone, Android tablet, and Android phone (Android R8 `app-release.apk` 287.4 MB; Apple arm64
  270 MB + simulator 272 MB, with TestFlight build 3 staged for upload approval). Left: TestFlight build 3 upload
  approval, Play/F-Droid beta upload, testers on each for two weeks, and a build with the crash DSN and signed model key.
- [x] UI and UX on every platform checked against [design](design/README.md) and [motion](design/motion.md):
  the design half is done ([platform check](design/platform-check.md)): a short first run (welcome, where the
  notes live, sync or Later) on iPad, Android and HarmonyOS, one empty state with the spec's words, Settings in
  the spec's order with a Privacy group and Android's long groups on pages of their own, "Pages in dark theme"
  and the sidebar the same everywhere. The motion half is done too ([motion check](design/motion-check.md)): the
  named animations of `motion.md` are generated tokens on all three platforms, every animation goes through one
  motion file per platform (iPad and Android unit tests fail on one that doesn't), and Reduce Motion (iPad),
  "Remove animations" (Android, which the e-ink recomposer had switched off) and the animation scale (HarmonyOS)
  are respected. Left: the HarmonyOS screens on a device
- [x] Animations finished everywhere, the same on iPad, iPhone, Android and HarmonyOS: panels, bars, toasts (4 s),
  the lasso menu, tool selection, popovers, flashcards (no more 3D turn) and the handoff card move with the same
  tokens on all three. Now also: the "open notebook" transition (the tile grows into the page and back; Android
  and HarmonyOS draw it over a picture of the library, so the `SurfaceView` page never moves and the pen never
  waits), Settings and the other full screens sliding up like a sheet over a scrim on Android and HarmonyOS,
  toasts waiting while the pen is down, Android's page no longer going black when it changes size, HarmonyOS's
  folder list, sync icon and reader panels, the syncing arrows turning while data moves, and the theme switch,
  loader, rolling counts, streak, reminder bell and swipe action, the recent shelf (it settles on a card and
  reorders with `recent-shelf`) and HarmonyOS's tab strip (8 November). Sticky notes have no editor feature to
  animate yet; what is left to see is under "Motion on devices" and "Still open" in the
  [motion check](design/motion-check.md)
- [ ] One look and feel on all platforms, the same as the prototypes in `design-flows`. Done: one design of Sync
  and devices ([sync.md](design/sync.md), flow 7), the sample notebook "Welcome to Inkstead" (flow 11), settings
  search with the prototype's parts (flow 8), the pen and audio settings on HarmonyOS, shared libraries under Tags
  in the sidebar, and the new screens photographed in dark mode, Arabic and the largest text on the iPad
  simulator and the Android emulator. Round 2: Settings as the prototype's fourteen groups beside the open one,
  with "Follows you" / "This device only" on every setting, the library's "Your library is ready" card after the
  welcome, and the welcome's three lines. Round 3 (flows 5 and 6): the Study overview, its deck shelf and the
  review card as in the prototype, and search results as cards with the source tabs on one track. Round 3
  (flows 1 and 9): the Tasks overview as the prototype's cards, chips, foldable groups and sort; the sample
  notebook's tile as its first page with "Sample"; plain covers with their title; the iPad library's heading
  with the order; long sidebar rows, the title bar and the tiles at the largest text. Round 4 (flow 2): the
  editor's page strip, insert group, tray objects, pen box panel, lasso bar with its menu, pages panel and Add
  page sheet as in the prototype. Round 4 (flow 3): the Markdown editor's title bar with the views on a track and
  Insert, the floating formatting bar in the prototype's groups, the link picker and Note info as in the
  prototype. Rounds 5 to 19 compared every flow with an artifact again and closed most gaps: the PDF and ePub
  readers (flow 4), recording, transcripts and search (flow 5), the empty library and the import sheet (flow 1),
  Settings (flow 8), the hand and pen step and the tips (flow 11), sync's first run, Add a device and status (flow
  7), study's statistics, session summary, quick mode and tape (flow 6), the editor's title bar, notebook info,
  find and pen box (flow 2), the Markdown template gallery, table and kanban views (flow 3), the task picker,
  filters, saved views and reminders (flow 9), scanning and the background search queue (flow 10), and in round 19
  the core's flashcard star, dates and Correct on handwritten tasks, "Add the Welcome notebook again", your own PDF
  outline and inserted pages, underline and strikethrough, and "Last change from …"; before 1.0 the editor's
  headings found in the handwriting, Notebook settings and the paper options of Add page (flow 2). Left: the
  settings the prototype shows that the apps do not have yet (Sync Plus), server storage
  (flow 7), import options and OneNote sign-in (flow 1), the cameras themselves (flow 10), and the HarmonyOS
  screens on a device (see "Still open" in the [platform check](design/platform-check.md))
- [ ] Release

## After 1.0

- Full vault graph
- HarmonyOS NEXT in mainland China, and Simplified Chinese
- Our own handwriting recognition model, Arabic first
- BOOX pen SDK, Excalidraw drawings (read-only), federation between sync servers
- A public read-only link to a note with a web viewer, the key in the link (Q-ORG-11); web search in Ask (Q-AUD-14)
