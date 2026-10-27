# Roadmap to 1.0

Every feature in the [spec](docs/spec/00-overview.md) ships in 1.0. We get there in milestones, and each milestone ends with a build you can install and test. Feature IDs in the spec point back to these milestones.

Order inside a milestone: core first, then iPad, Android and HarmonyOS in parallel. A milestone is done when it works on iPad and Android. HarmonyOS lands in the same milestone or the next one.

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
- [x] Device pairing with a QR code
- [ ] Live sync of ink, Markdown and folders across iPad, Android and HarmonyOS (target: under 1 second). Works on
  iPad and Android; the 1 second target still needs measuring on devices, and HarmonyOS hasn't run on one yet.
- [x] Offline editing with automatic merge
- [x] Direct sync on the same Wi-Fi network
- [ ] Free sync through the user's own Google Drive and Dropbox (OneDrive and Apple-only iCloud in M8). Built and
  tested against a fake server; waits for OAuth client ids to be tested with real accounts.
- [x] Settings, pen presets and "continue where you left off"
- [ ] Test: edit the same note on an iPad and an Android tablet at the same time. Covered by core tests and by
  edits in turn on both devices; the simultaneous test on devices is still to do.

## M3: PDF and EPUB

- [x] Import PDFs, annotate with the pen, highlight, export
- [x] Select and highlight PDF text; outline; extra margin
- [x] EPUB reader with highlights and notes
- [x] Annotations stored as Markdown next to the file
- [x] Excerpt pen: clip part of a PDF into a note with a link back to the source
- [x] Fill in PDF forms (text fields, checkboxes, radio buttons)
- [ ] Import Office files and web pages as PDF. Web pages work on all three apps; Office files only on iPad so far.

## M4: Advanced pen and canvas

- [ ] Shape recognition
- [ ] Layers: show, hide, reorder, export per layer
- [ ] Selective eraser and scribble to erase
- [ ] Ruler with angle and scale, tape, laser pointer
- [ ] Snapping, insert space, stretch or squeeze handwriting
- [ ] Infinite whiteboard and free canvas
- [ ] Text boxes, tables, images, stickers, locked objects
- [ ] Diagrams with connectors
- [ ] Outline and links between pages
- [ ] Handwriting blocks inside Markdown notes
- [ ] Restyle (cleaner handwriting), calligraphy pen, mirrored ink

## M5: Audio and on-device recognition

- [ ] Audio recording synced to ink; tap a stroke to hear that moment
- [ ] Voice notes in a chat layout with on-device transcription (whisper.cpp)
- [ ] Handwriting to text and OCR, on device
- [ ] Search across handwriting, PDF text and transcripts
- [ ] Summaries and Q&A with a local model or your own API key
- [ ] Math recognition and graphing

## M6: Knowledge base and productivity

- [ ] Templates with variables, daily notes
- [ ] KaTeX, Mermaid, highlighted code blocks, callouts, Pandoc columns
- [ ] Table and kanban views over notes
- [ ] Keep-style checklists, tasks with reminders
- [ ] todo.txt and calendar.txt with highlighting and their own views
- [ ] Slides from Markdown; presenter mode on an external display
- [ ] Planners with calendar data
- [ ] Quick capture (widget, lock screen)

## M7: Study

- [ ] Flashcards in Markdown with spaced repetition
- [ ] Make cards by selecting handwriting
- [ ] Quizzes, study timer, focus mode

## M8: Backup, export and collaboration

- [ ] WebDAV and Nextcloud backup
- [ ] Free sync through OneDrive, and iCloud for Apple-only libraries
- [ ] Libraries in iCloud Drive, Google Drive, OneDrive, Huawei Drive
- [ ] Version history per note
- [ ] Export to PDF, PNG, Markdown and .zip; import from Obsidian and .zip
- [ ] Import Goodnotes and Notability notebooks with the ink kept as vectors
- [ ] Import from OneNote, Noteful, StarNote, Niman and Evernote (ORG-19)
- [ ] Optional per-file encryption
- [ ] Real-time collaboration
- [ ] Inkstead Sync (hosted): accounts and subscriptions through the stores and the web, beta

## M9: Polish for 1.0

- [ ] Two notes side by side, tabs, picture-in-picture
- [ ] Custom toolbar, eye comfort mode, e-ink mode
- [ ] Folder colors, covers, pinned notes
- [ ] Local graph of the current note's links
- [ ] App lock and locked notebooks
- [ ] Phone layouts on all three platforms; Mac through the iPad app
- [ ] Accessibility (VoiceOver, TalkBack, HarmonyOS screen reader)
- [ ] Performance and pen latency measured on real tablets
- [ ] Inkstead Sync generally available
- [ ] Release on the App Store, Google Play, F-Droid and Huawei AppGallery (outside mainland China)

## After 1.0

- Full vault graph
- Windows and Linux apps
- HarmonyOS NEXT in mainland China, and Simplified Chinese
- Our own handwriting recognition model, Arabic first
- BOOX pen SDK, Excalidraw drawings (read-only), federation between sync servers
