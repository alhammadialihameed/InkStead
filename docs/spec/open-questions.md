# Open questions

123 questions are still open across the spec. Each one has a proposal; unless someone objects, the proposal is what we build. The ten below need a decision before design work starts.

## Decisions needed first

| # | Decision | Proposal | Refs |
|---|---|---|---|
| 1 | License | GPL-3.0 for the apps and core, AGPL-3.0 for the sync server, so improvements stay open and nobody can run a closed copy of Inkstead Sync. MIT if we want the most permissive option. | Q-SYN-9 |
| 2 | Inkstead Sync pricing | Basic €2.49/month (10 GB, 5 devices), Plus €4.99 (100 GB), Family €7.99 (500 GB); yearly costs 10 months. Free sync through your own cloud stays available (SYN-29). | Q-SYN-1, Q-SYN-14 |
| 3 | Test devices | Decided: start with the iPad we have plus simulators and emulators. Simulators can't test pen pressure, palm rejection or latency, so an Android tablet with a pen is needed by M1 (borrowed or a used Galaxy Tab S9 FE). HarmonyOS uses the DevEco emulator and Huawei's free remote real-device testing until a MatePad is available. | Q-PEN-14 |
| 4 | Minimum OS versions | iPadOS 18, Android 10 (API 29), HarmonyOS 5.0 (API 12). | Q-PLT-1 to 3 |
| 5 | HarmonyOS NEXT outside China | Find out in M0 where NEXT apps are distributed. If it's mostly China, add Simplified Chinese and start ICP filing before 1.0. | Q-PLT-5 |
| 6 | Phone builds in 1.0 | Yes, same app with a compact layout. | Q-PLT-13 |
| 7 | Mac, Windows, Linux | Mac runs the iPad app in 1.0; Windows and Linux after 1.0. | Q-PLT-6, Q-PLT-7 |
| 8 | Graph view | Not in 1.0. | Q-MD-7 |
| 9 | Arabic digits and Hijri calendar | Digits follow the system locale; Hijri calendar as an option in planners and calendar.txt. | Q-UI-3, Q-PEN-15, Q-PAG-9, Q-LRN-8 |
| 10 | Design tool | Penpot, or interactive HTML prototypes per flow. | Q-UI-6 |

## All questions

## Pen and ink

Details in [01-pen-and-ink.md](01-pen-and-ink.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-PEN-1** One stroke geometry for all platforms, Android included? | The core is the only source of geometry, wet ink included. |
| **Q-PEN-2** How are points stored in `.inkj`? | Delta integers in a flat list, as in PEN-16. |
| **Q-PEN-3** Default undo scope: per notebook or per page? | Per notebook, jumping to the step's page automatically. |
| **Q-PEN-4** Keep undo history after closing a notebook? | No. |
| **Q-PEN-5** Live co-writing: show another device's wet ink while it's being written? | Yes, as ephemeral awareness data (up to 30 times per second), only when the other device has the same page open. |
| **Q-PEN-6** Layers per notebook or per page? | Per notebook (as in ARCHITECTURE.md, with layers in `book.json`), up to 64. |
| **Q-PEN-7** How many presets can the pen box hold? | 24. |
| **Q-PEN-8** Default eraser mode: whole stroke or precise? | Whole stroke. |
| **Q-PEN-9** Restyle for Arabic handwriting in 1.0? | Geometric version only for Arabic in 1.0. |
| **Q-PEN-10** Use Pen Kit's ready-made `HandwriteComponent` on HarmonyOS? | No. |
| **Q-PEN-11** Store colors in sRGB or Display P3? | Always sRGB as the main value (`color`), plus an optional P3 value (`colorP3`) when the user picks a P3 color. |
| **Q-PEN-12** Should fingers draw by default? | "Automatic" mode: fingers draw until a pen is seen, then only the pen. |
| **Q-PEN-13** What does squeeze on Apple Pencil Pro do by default? | Show the context palette at the tip (Apple's convention), with the last six presets, eraser, lasso and color picker. |
| **Q-PEN-14** Which tablets become the official latency reference devices? | The list in PEN-01 (seven devices, one per class). |
| **Q-PEN-15** Keep the set square and Eastern Arabic digits on the ruler in 1.0? | Yes. |

## Pages and canvas

Details in [02-pages-and-canvas.md](02-pages-and-canvas.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-PAG-1** Page file names: by position (`p001.inkj`) or by fixed ID (`p-7f3k9q2m.inkj`)? | Decided: stable ID (see overview). |
| **Q-PAG-2** Default paper size per language, or always A4? | Per region: A4 everywhere, Letter for the US and Canada. |
| **Q-PAG-3** Where do custom templates live: in the notebook, in the library, or both? | Both. |
| **Q-PAG-4** Do objects (text boxes, images) go in the `.inkj` or in a separate file per page? | In the `.inkj` under `objects`, with the files themselves in `assets/`. |
| **Q-PAG-5** Is text box content a markdown subset? | Yes: CommonMark inline, headings, lists and tasks. |
| **Q-PAG-6** Sticker background removal on Android without Google Play services? | A small open segmentation model in the core as fallback, so the feature works everywhere. |
| **Q-PAG-7** Convert HEIC photos to JPEG on import? | Yes, by default (quality 90), so the `.svg` preview works in every browser. |
| **Q-PAG-8** Which sticker packs ship with the app, and under what license? | A small set of our own (school, planner, arrows) under CC0, plus an emoji set under an open attribution license (Twemoji graphics under CC BY 4.0, for example). |
| **Q-PAG-9** Planners: Hijri calendar and first day of the week in 1.0? | Yes. |
| **Q-PAG-10** Is a whiteboard its own document type or a page type inside a notebook? | A page type. |
| **Q-PAG-11** Lock notebooks with a passcode or Face ID in 1.0? | No. |
| **Q-PAG-12** Merged table cells in 1.0? | No. |
| **Q-PAG-13** Calendar integration read-only, or also create events from a planner? | Read-only in 1.0, plus "put on page". |
| **Q-PAG-14** Is `[[Biology.ink#p-7f3k9q2m]]` the right link form from markdown to a handwritten page? | Yes, this form, with the fixed IDs as fallback. |
| **Q-PAG-15** Bookmarks, outline and links in M4, or bookmarks already in M1? | Bookmarks in M1 (with the overview), outline and links in M4. |

## Markdown

Details in [03-markdown.md](03-markdown.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-MD-1** Which parser: comrak, pulldown-cmark or both? | Comrak only, parsed per block (MD-03). |
| **Q-MD-2** Soft line breaks: CommonMark or Obsidian behavior? | Strict CommonMark and GFM in an Inkstead library, as decided. |
| **Q-MD-3** KaTeX and Mermaid through a hidden web view or native? | One render service per platform on the system web view (WKWebView, Android WebView, ArkWeb) with bundled KaTeX and Mermaid, no network, and a cache. |
| **Q-MD-4** Where do handwriting blocks and attachments go? | In a vault, follow Obsidian's attachment folder; in an Inkstead library, `_ink/` next to the note. |
| **Q-MD-5** Should `.obsidian/` sync with Inkstead Sync? | Not by default. |
| **Q-MD-6** Show Excalidraw drawings from Obsidian? | Not in 1.0. |
| **Q-MD-7** Should Inkstead have a graph view? | Not in 1.0. |
| **Q-MD-8** Recognize Arabic prefixes in unlinked mentions? | Not in 1.0 (same as Obsidian). |
| **Q-MD-9** At what size do large-file mode and the segmented CRDT kick in? | 20 MB threshold, 4 MB segments as Yrs subdocuments, re-split only when all devices are caught up. |
| **Q-MD-10** How far do we go with the Bases expression language? | Fix the MD-19 subset for 1.0 with a clear notice for unknown expressions, and update quarterly based on the functions most used in community examples. |

## PDF and EPUB

Details in [04-pdf-and-epub.md](04-pdf-and-epub.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-DOC-1** Where do pen strokes on a PDF go? | Decided: `File.pdf.ink/` folder (see overview). |
| **Q-DOC-2** One PDF engine everywhere (pdfium) or native per platform? | Native display and selection on iPad (PDFKit) and HarmonyOS (PDF Kit), pdfium on Android. |
| **Q-DOC-3** Readium for ePub, or our own reader? | Readium Swift and Kotlin Toolkits on iPad and Android. |
| **Q-DOC-4** How do we convert Office files on Android and HarmonyOS? | The three-tier approach from DOC-11: native where possible (iPad), conversion through HTML in the core by default, and an optional LibreOffice service (Gotenberg) on the user's self-hosted server. |
| **Q-DOC-5** Compatibility with the link format of the Obsidian PDF++ plugin? | In 1.0, write only `#page=N` (which Obsidian understands without plugins) and follow PDF++ links at page level when reading. |
| **Q-DOC-6** Do we respect a PDF's copy restrictions? | Yes, for text: with a copy restriction, no text is copied, neither into excerpts nor to the clipboard. |
| **Q-DOC-7** Fill in PDF forms in 1.0? | Not in 1.0, but display them. |
| **Q-DOC-8** Should the reading position be in the markdown file? | Yes, but only on document close and at most every 5 minutes (DOC-07). |

## Audio and recognition

Details in [05-audio-and-recognition.md](05-audio-and-recognition.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-AUD-1** Which audio format do we store: AAC in M4A or Opus? | AAC-LC 64 kbps mono in M4A, with ADTS during recording for crash recovery. |
| **Q-AUD-2** Which speech model is the default? | Small-q5_1 as default (good balance for NL and AR). |
| **Q-AUD-3** Where do we host the models? | Our own mirror (e.g. |
| **Q-AUD-4** Do recordings sync by default? | Yes, on by default with "Wi-Fi only" on. |
| **Q-AUD-5** Which local language model is the default, and from which device up? | In M5, benchmark five candidates of 1 to 4 billion parameters with an Apache-2.0 or MIT license on the Inkstead test set in NL, EN and AR. |
| **Q-AUD-6** Do we offer the iPadOS and Android system models? | Yes, but only as an option (not the default), clearly labeled that results may differ per device. |
| **Q-AUD-7** Do we invest in our own online handwriting model in the core? | For 1.0, use Apple Vision, ML Kit, Core Vision Kit and PaddleOCR as described. |
| **Q-AUD-8** How far does math evaluation go? | In 1.0, only evaluation, exact linear and quadratic solving, and numeric solving, with a small solver of our own in Rust. |
| **Q-AUD-9** Is speaker recognition ready for 1.0 or experimental? | Ship in 1.0 labeled "experimental", off by default. |
| **Q-AUD-10** Can transcription also use an own API key? | Not in 1.0. |
| **Q-AUD-11** Do we want "export recording as video" (page replay with sound)? | After 1.0. |

## Study and tasks

Details in [06-study-and-tasks.md](06-study-and-tasks.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-LRN-1** FSRS or SM-2 for flashcard scheduling? | FSRS-6 via the crate `fsrs`. |
| **Q-LRN-2** Where does the review history live? | In `.inkstead/study/reviews-<year>.jsonl`, synced through the CRDT and explicitly included in backups and the .zip export. |
| **Q-LRN-3** Do we write `<!--SR:…-->` comments into markdown by default? | Yes, on by default, like the Obsidian plugin. |
| **Q-LRN-4** Do reminders fire on all devices or just one? | All devices by default, dismissed on the others as soon as one handles it (through sync). |
| **Q-LRN-5** Do we ask for exact alarms on Android? | Use `SCHEDULE_EXACT_ALARM` and ask at the first reminder with a short explanation. |
| **Q-LRN-6** Which task syntax do we write: Tasks emoji or Dataview fields? | Read both, write Tasks emoji by default (the most common in Obsidian), with `(@date time)` for reminders. |
| **Q-LRN-7** Do we pre-generate a full year of lines in calendar.txt? | Yes, per the format, one year at a time on request. |
| **Q-LRN-8** Do we offer Hijri dates in planners and calendar.txt? | Yes, as an option, off by default. |
| **Q-LRN-9** Are handwriting cards a snapshot or a live link? | Snapshot (SVG or PNG) with an "Update from source" button and a card icon on the source page. |
| **Q-LRN-10** Are annotations made while presenting kept? | Temporary by default; with "Keep annotations" they go into their own layer (`.slides.inkj`). |
| **Q-LRN-11** Do we turn on Do Not Disturb in focus mode on Android? | As an option, off by default, with a clear explanation. |
| **Q-LRN-12** Do we generate quiz questions with a language model in 1.0? | Yes, opt-in through the AI engine (AUD-15), always as a draft the user reviews first. |

## Library and search

Details in [07-library-and-search.md](07-library-and-search.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-ORG-1** Where does the library live by default on Android? | Default to the app folder with our `DocumentsProvider`, so Files and other apps can see it. |
| **Q-ORG-2** Is trash retention configurable? | Yes: 7, 30, 90 days or "never automatically", default 30. |
| **Q-ORG-3** Are favorites personal or shared? | Favorites, Recent and sort preferences are personal (user document). |
| **Q-ORG-4** Do we put the item ID in markdown frontmatter? | No. |
| **Q-ORG-5** Do we support native `.goodnotes` and `.note` files? | Not in 1.0. |
| **Q-ORG-6** What can Quick Capture do on the HarmonyOS NEXT lock screen? | In M6, ship a home screen service card and a shortcut first. |
| **Q-ORG-7** Which milestone gets Quick Capture? | M6 (productivity), after the ink and audio foundations from M1 and M5. |
| **Q-ORG-8** How do we search Chinese, Japanese and Korean text? | A second FTS5 table with the `trigram` tokenizer, filled only for chunks containing CJK characters. |
| **Q-ORG-9** How much space can version history take? | The retention schedule from ORG-12, capped at 10 percent of library size. |
| **Q-ORG-10** Can Inkstead put titles in system search (Spotlight, AppSearch)? | Off by default, opt in per library. |

## Sync

Details in [08-sync.md](08-sync.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-SYN-1** What prices and limits do we use for Inkstead Sync? | The plan from SYN-16 (Basic €2.49 with 10 GB, Plus €4.99 with 100 GB, Family €7.99 with 500 GB; a year costs 10 months). |
| **Q-SYN-2** Is an email address required for the hosted service? | No for store payments, yes for web payments. |
| **Q-SYN-3** Do we offer content-free push for background sync, including for self-hosters? | Yes. |
| **Q-SYN-4** Must the user confirm the recovery code during setup? | Yes, by typing back two groups. |
| **Q-SYN-5** One server codebase for SQLite and PostgreSQL? | Yes, with `sqlx` and a shared test suite. |
| **Q-SYN-6** Is cross-server collaboration (federation) in 1.0? | No. |
| **Q-SYN-7** Do we sync a vault's `.obsidian/` folder? | Yes, as normal files (blobs and text), except `workspace*.json`, `cache` and `.obsidian/plugins/*/data.json`, which may contain secrets. |
| **Q-SYN-8** Do we integrate Google Drive, OneDrive and Dropbox through their APIs? | Decided: yes, as free sync (SYN-29). |
| **Q-SYN-9** What license does the sync server get? | AGPL-3.0 for `sync-server/`, so nobody can run a closed hosted copy without sharing the source. |
| **Q-SYN-10** Do members of a shared space pay? | No. |
| **Q-SYN-11** How long do we keep data after cancellation? | 30 days read-only plus 60 days stored, 90 days in total, with notices at 30, 7 and 1 day(s). |
| **Q-SYN-12** Do we accept that the server sees the number of documents and their (blinded) activity? | Yes, accept it and document it honestly (SYN-28). |
| **Q-SYN-13** Which web payment provider do we use? | Mollie (Dutch, supports iDEAL and Bancontact, subscriptions through Mollie Subscriptions), with Stripe as the alternative outside the Benelux. |
| **Q-SYN-14** How many devices does the Basic plan allow? | 5. |

## Interface

Details in [09-interface.md](09-interface.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-UI-1** Material You (dynamic color) on Android? | Off by default, using Inkstead colors. |
| **Q-UI-2** Default toolbar position: docked top or floating? | Docked top. |
| **Q-UI-3** Digits in Arabic: Western or Eastern Arabic? | Follow the system locale (for example `ar-EG` uses Eastern Arabic digits, `ar-MA` Western). |
| **Q-UI-4** Gestures on by default? | Two-finger tap (undo) and three-finger tap (redo) on by default, since Goodnotes and Notability users expect them. |
| **Q-UI-5** Which translation workflow and source format? | One ICU MessageFormat source in `i18n/`, with a generator for `.xcstrings`, `strings.xml` and HarmonyOS `string.json`/`plural.json`. |
| **Q-UI-6** Design tool: Figma or Penpot? | Penpot. |
| **Q-UI-7** Custom content font or system fonts only? | System fonts for the interface. |
| **Q-UI-8** E-ink: generic mode only, or also the BOOX SDK? | Generic e-ink mode in every build for 1.0. |
| **Q-UI-9** Picture-in-picture for YouTube and other web video? | Not in 1.0. |
| **Q-UI-10** Maximum number of tabs? | No hard limit, but unload inactive tabs after 5 minutes (UI-11). |
| **Q-UI-11** Sync step in onboarding, or later? | Show it, because switching devices freely is a core promise. |
| **Q-UI-12** iPad sidebar in portrait? | Hidden by default in portrait (more room for the page), visible in landscape. |
| **Q-UI-13** Custom shortcuts in 1.0? | Not in 1.0. |
| **Q-UI-14** Sample notebook "Welcome to Inkstead" in a new library? | Yes. |

## Platforms

Details in [10-platforms.md](10-platforms.md#open-questions).

| Question | Proposal |
|---|---|
| **Q-PLT-1** Minimum iPadOS version: 18? | Yes, iPadOS 18. |
| **Q-PLT-2** Minimum Android version: API 29 (Android 10)? | Yes. |
| **Q-PLT-3** Minimum HarmonyOS version: API 12? | Yes, HarmonyOS 5.0.0 (API 12), with `canIUse` for newer APIs. |
| **Q-PLT-4** How to pay for Inkstead Sync per channel? | StoreKit 2 in the App Store, Play Billing in the Play flavor, IAP Kit in the HarmonyOS app. |
| **Q-PLT-5** HarmonyOS NEXT: international only, or China too? | In M0, find out which countries AppGallery distributes HarmonyOS NEXT apps to. |
| **Q-PLT-6** Mac in 1.0? | Only "Designed for iPad" on Apple silicon Macs, with light testing. |
| **Q-PLT-7** Windows and Linux: when and how? | After 1.0, through Compose Multiplatform desktop reusing the Android UI and the Rust core, plus a thin native layer for pen pressure. |
| **Q-PLT-8** Which crash server? | GlitchTip (open source, Sentry protocol), hosted by us in the EU, with opt-in per report as the default. |
| **Q-PLT-9** File Provider extension on iPad in 1.0? | Not in 1.0. |
| **Q-PLT-10** All-files access on Android for speed? | No, in every flavor. |
| **Q-PLT-11** One Android signature for Play, F-Droid and GitHub? | Yes. |
| **Q-PLT-12** Developer accounts in a personal name or as an organization? | If a legal entity is coming anyway for paid Inkstead Sync, create organization accounts right away, before the first public test. |
| **Q-PLT-13** Phone version from 1.0 on all three platforms? | Yes. |
| **Q-PLT-14** List encrypted sync content in the App Store privacy label? | List it anyway as "User Content: Other", not linked to tracking, with "end-to-end encrypted" explained in the description. |
