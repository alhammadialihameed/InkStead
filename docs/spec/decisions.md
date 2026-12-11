# Decisions

Every open question from the spec has been decided. This file is the record: what we chose, and for the choices that differ from the first proposal, why. The section files carry the same decisions next to the features they affect.

## Guiding choices

These choices shape the rest of the decisions. When a later decision conflicts with one of them, this list wins.

1. **Every feature is free.** The only paid product is hosted sync, for people who don't want to use their own cloud or run a server.
2. **Free sync between platforms.** Sync through your own Google Drive, OneDrive or Dropbox costs nothing and works between iPad, Android and HarmonyOS (SYN-29).
3. **Notes are plain files.** Markdown, an open ink format and untouched PDFs. An Obsidian vault opens as is.
4. **Recognition runs on the device.** Transcription, OCR, handwriting search and summaries work offline.
5. **The same app on every pen tablet.** iPad, Android, older Huawei tablets and HarmonyOS NEXT, with the same features and the same files.
6. **Bring your notes with you.** Import Goodnotes and Notability notebooks with the ink kept as vectors, and Obsidian vaults without conversion.
7. **Open source.** The code and the file formats stay open.

## Top decisions

| # | Topic | Decision | Why |
|---|---|---|---|
| 1 | License | GPL-3.0-or-later for the apps and core, with an additional permission (GPLv3 section 7) that allows distribution through app stores. AGPL-3.0 for `sync-server/`. Contributions under the same terms (DCO sign-off). | Keeps forks open and stops anyone from running a closed copy of Inkstead Sync. The app store permission avoids the conflict that once pulled GPL apps from the App Store. |
| 2 | Inkstead Sync pricing | Two plans and a supporter option. **Sync**: €3.99/month or €34.99/year, 100 GB. **Sync Plus**: €7.99/month or €69.99/year, 500 GB, real-time collaboration with up to 10 people per space. **Supporter**: €9.99, €19.99 or €49.99 a year for people on free sync who want to fund the project; it unlocks nothing. Members of a shared space don't pay. No device limits. | The hosted service has to pay for servers, backups, monitoring and maintenance with room to spare after VAT, store commission and payment fees. The yearly price is clearly cheaper per month because it loses far less to fees. The free path (SYN-29) means nobody is forced to pay. Device limits annoy people who own a tablet, a phone and a laptop. |
| 3 | Test devices | Start with the existing iPad plus simulators and emulators. An Android tablet with a pen by M1 (borrowed or a used Galaxy Tab S9 FE). HarmonyOS through the DevEco emulator and Huawei's free remote real-device testing. Reference devices stay as listed in the overview. | No upfront spending. Pen pressure, palm rejection and latency can't be tested in a simulator, so real Android hardware is needed by M1. |
| 4 | Minimum OS | iPadOS 18, Android 10 (API 29), HarmonyOS 5.0 (API 12). | Covers every Pencil-capable iPad from the last seven years, older Huawei tablets and BOOX devices. |
| 5 | HarmonyOS NEXT and China | Build the NEXT app for 1.0 and publish it wherever AppGallery distributes NEXT apps outside mainland China. Mainland China comes after 1.0, through the required app filing with a local partner. Simplified Chinese after 1.0. Verify distribution regions in M0. | China filing takes time and a partner; it shouldn't block 1.0. |
| 6 | Phones | Phone builds in 1.0 on all three platforms. | Every competitor has a phone app; people capture on the phone and study on the tablet. |
| 7 | Desktop | Mac runs the iPad app in 1.0. Windows and Linux after 1.0. | Goodnotes and Notability are on Mac; a native Windows app is a project of its own. |
| 8 | Graph view | A local graph panel (the current note and its direct links) in 1.0 (M9). A full vault graph after 1.0. | Obsidian users expect some graph. The local graph is cheap and actually useful; the global one rarely is. |
| 9 | Arabic digits and Hijri | Digits follow the system locale. Hijri calendar as an option in planners, calendar.txt and the ruler labels. | Respects regional conventions without another setting. |
| 10 | Design workflow | Screens are designed as interactive HTML prototypes per flow. Design tokens live in the repo as JSON and are generated into Swift, Kotlin and ArkTS. No Penpot or Figma files. | Prototypes can be clicked through on a tablet, and generated tokens keep the three apps in step. |

## Section decisions

Decisions marked **changed** differ from the original proposal in the section file.

### Pen and ink

Background for each question is in [01-pen-and-ink.md](01-pen-and-ink.md#decisions).

| ID | Decision |
|---|---|
| Q-PEN-1 | The core computes all stroke geometry, wet ink included. |
| Q-PEN-2 | Delta-encoded integers in a flat list. |
| Q-PEN-3 | Undo per notebook, jumping to the page of the step. Per page as a setting. |
| Q-PEN-4 | Undo history isn't kept after closing. Version history (ORG-12) covers older states. |
| Q-PEN-5 | Show another device's wet ink live when it has the same page open. |
| Q-PEN-6 | Layers per notebook, up to 64, with per-page visibility. |
| Q-PEN-7 | 24 presets. |
| Q-PEN-8 | **Changed:** default eraser is precise (partial), with whole-stroke one tap away. That is what people expect coming from paper and from Notability. |
| Q-PEN-9 | Restyle for Arabic: geometric smoothing only in 1.0. |
| Q-PEN-10 | Own ink engine on HarmonyOS, not `HandwriteComponent`. |
| Q-PEN-11 | sRGB as the stored color, optional P3 value. |
| Q-PEN-12 | Automatic mode: fingers draw until a pen is detected, then only the pen. |
| Q-PEN-13 | Squeeze shows the context palette at the tip. |
| Q-PEN-14 | **Changed:** latency targets are measured on the reference and high-end devices from the overview, not a seven-device list. |
| Q-PEN-15 | Set square and Eastern Arabic ruler labels in 1.0. |
| Q-PEN-18 | Polyline, freeform polygon, curve, arc, pie, brace, callout, sine wave and a radius per corner in M12. |
| Q-PEN-19 | A held loop around ink selects it; around nothing it becomes a shape. |

### Pages and canvas

Background for each question is in [02-pages-and-canvas.md](02-pages-and-canvas.md#decisions).

| ID | Decision |
|---|---|
| Q-PAG-1 | Stable page IDs (`p-<ULID>.inkj`). |
| Q-PAG-2 | A4 by default, Letter in the US and Canada. |
| Q-PAG-3 | Custom templates in a library catalog, with a copy inside each notebook that uses them. |
| Q-PAG-4 | Objects in the `.inkj` under `objects`, files in `assets/`. |
| Q-PAG-5 | Text box content is a Markdown subset (inline, headings, lists, tasks). |
| Q-PAG-6 | Open segmentation model in the core as fallback for sticker cut-outs. |
| Q-PAG-7 | Convert HEIC to JPEG on import (quality 90). |
| Q-PAG-8 | Own CC0 sticker set plus an emoji set under CC BY 4.0. No marketplace. |
| Q-PAG-9 | Hijri calendar and configurable first weekday in planners. |
| Q-PAG-10 | Whiteboard is a page type. |
| Q-PAG-11 | **Changed:** yes. App lock with Face ID, fingerprint or passcode in 1.0 (M9), and locked notebooks built on per-file encryption (SYN-23) with biometric unlock. Samsung Notes has this and people ask for it in Goodnotes. |
| Q-PAG-12 | No merged table cells in 1.0. |
| Q-PAG-13 | Calendar read-only in 1.0, plus "put on page". |
| Q-PAG-14 | Link form `[[Biology.ink#p-<id>]]`. |
| Q-PAG-15 | Bookmarks in M1, outline and links in M4. |
| Q-PAG-16 | Videos copied into the notebook up to 500 MB, larger ones linked; Wi-Fi only. |
| Q-PAG-17 | Sticky notes are their own object, not a group. |

### Markdown

Background for each question is in [03-markdown.md](03-markdown.md#decisions).

| ID | Decision |
|---|---|
| Q-MD-1 | comrak only, parsed per block. |
| Q-MD-2 | **Changed:** a single line break is shown as a line break by default, like Obsidian and Bear. Strict CommonMark is a setting. On a tablet people expect Enter to start a new line. The file stays valid Markdown either way. |
| Q-MD-3 | One render service per platform on the system web view, with bundled KaTeX and Mermaid and a cache. |
| Q-MD-4 | Follow Obsidian's attachment folder in a vault; `_ink/` next to the note elsewhere. |
| Q-MD-5 | **Changed:** `.obsidian/` syncs by default, minus workspace, cache and plugin data files (same as Q-SYN-7). Settings should follow you to the next device. |
| Q-MD-6 | Excalidraw drawings are shown read-only after 1.0. |
| Q-MD-7 | **Changed:** local graph in 1.0, global graph later (see top decision 8). |
| Q-MD-8 | No Arabic prefix stemming in 1.0. |
| Q-MD-9 | Large-file mode from 20 MB, 4 MB segments. |
| Q-MD-10 | Fixed Bases subset for 1.0, updated each quarter. |

### PDF and EPUB

Background for each question is in [04-pdf-and-epub.md](04-pdf-and-epub.md#decisions).

| ID | Decision |
|---|---|
| Q-DOC-1 | Ink in `File.pdf.ink/`. |
| Q-DOC-2 | Native display on iPad and HarmonyOS, pdfium on Android. Export and text extraction always through pdfium in the core. |
| Q-DOC-3 | Readium on iPad and Android, own reader on ArkWeb for HarmonyOS. |
| Q-DOC-4 | Native conversion on iPad, HTML conversion in the core elsewhere, optional Gotenberg on a self-hosted server. Never through Inkstead Sync. |
| Q-DOC-5 | Write `#page=N`; follow PDF++ links at page level. |
| Q-DOC-6 | Respect copy restrictions for text. |
| Q-DOC-7 | **Changed:** fill in PDF form text fields, checkboxes and radio buttons in 1.0 (M3). No scripts or digital signatures. Students and office users get worksheets and forms as PDFs every week. |
| Q-DOC-8 | Reading position written to the `.md` on close, at most every 5 minutes. |
| Q-DOC-9 | Web pages as a Markdown note or as a PDF; the share sheet asks. |

### Audio and recognition

Background for each question is in [05-audio-and-recognition.md](05-audio-and-recognition.md#decisions).

| ID | Decision |
|---|---|
| Q-AUD-1 | AAC-LC 64 kbps mono in M4A. |
| Q-AUD-2 | `small-q5_1` by default, `large-v3-turbo` suggested on devices with 6 GB or more. |
| Q-AUD-3 | Models hosted on our own mirror (GitHub Releases), public archive as fallback, signed manifest. |
| Q-AUD-4 | Recordings sync by default over Wi-Fi only. |
| Q-AUD-5 | Benchmark local models in M5 and pick the best permissively licensed one; available from 6 GB of RAM. |
| Q-AUD-6 | System models offered as an option. |
| Q-AUD-7 | Platform recognizers plus PaddleOCR for 1.0; our own handwriting model after 1.0, Arabic first. |
| Q-AUD-8 | Math: evaluation, linear and quadratic solving, numeric solving. |
| Q-AUD-9 | Speaker recognition ships as experimental, off by default. |
| Q-AUD-10 | **Changed:** yes, transcription can use your own API key (any OpenAI-compatible endpoint), opt-in. It makes long recordings practical on low-end tablets. On-device stays the default. |
| Q-AUD-11 | Export recording as video after 1.0. |
| Q-AUD-13 | AI features off by default, one switch for all and one per feature; recognition isn't part of it. |
| Q-AUD-14 | No web search in Ask in 1.0. |
| Q-AUD-15 | Note views are Markdown files in `<Note>.views/` next to the note. |

### Study and tasks

Background for each question is in [06-study-and-tasks.md](06-study-and-tasks.md#decisions).

| ID | Decision |
|---|---|
| Q-LRN-1 | FSRS-6. |
| Q-LRN-2 | Review history in `.inkstead/study/reviews-<year>.jsonl`, synced and included in backups. |
| Q-LRN-3 | **Changed:** write `<!--SR:...-->` comments only in vaults where the Obsidian Spaced Repetition plugin is present. Elsewhere the schedule lives in the review history and notes stay clean. |
| Q-LRN-4 | Reminders fire on all devices and clear everywhere once handled. |
| Q-LRN-5 | Request exact alarms on Android at the first reminder, with a fallback. |
| Q-LRN-6 | Read Tasks and Dataview syntax, write Tasks emoji. |
| Q-LRN-7 | calendar.txt generated one year at a time on request. |
| Q-LRN-8 | Hijri dates as an option, off by default. |
| Q-LRN-9 | Handwriting cards are snapshots with "Update from source". |
| Q-LRN-10 | Presenter annotations are temporary unless "Keep annotations" is on. |
| Q-LRN-11 | Do Not Disturb in focus mode as an option, off by default. |
| Q-LRN-12 | Generated quiz questions, opt-in, always shown as a draft first. |
| Q-LRN-13 | Generated cards are always a draft first. |

### Library and search

Background for each question is in [07-library-and-search.md](07-library-and-search.md#decisions).

| ID | Decision |
|---|---|
| Q-ORG-1 | Android default: app folder exposed through our `DocumentsProvider`. |
| Q-ORG-2 | Trash retention 7, 30, 90 days or never; default 30. |
| Q-ORG-3 | Pinned items and recents are personal; keep on top, colors and covers are shared. |
| Q-ORG-4 | No item ID in frontmatter. |
| Q-ORG-5 | **Changed:** yes. Import `.goodnotes` and Notability `.note` files natively, best effort, keeping ink as vectors and falling back to PDF for anything we can't read (M8). This is the main way to win users from the two biggest iPad apps. |
| Q-ORG-6 | HarmonyOS: service card and shortcut first, lock screen when the API allows it. |
| Q-ORG-7 | Quick capture in M6. |
| Q-ORG-8 | Extra trigram index for CJK text. |
| Q-ORG-9 | Version history capped at 10 percent of library size. |
| Q-ORG-10 | **Changed:** note titles go into system search (Spotlight, AppSearch) by default; note content never does. Can be turned off per library. Finding a note from the home screen is expected on every platform. |
| Q-ORG-11 | Public read-only web links after 1.0. |

### Sync

Background for each question is in [08-sync.md](08-sync.md#decisions).

| ID | Decision |
|---|---|
| Q-SYN-1 | **Changed:** see top decision 2. |
| Q-SYN-2 | Email only required for web payments. |
| Q-SYN-3 | Content-free push gateway, opt-in for self-hosters, plus UnifiedPush. |
| Q-SYN-4 | Recovery code confirmed by typing back two groups. |
| Q-SYN-5 | One server codebase for SQLite and PostgreSQL. |
| Q-SYN-6 | No federation in 1.0. |
| Q-SYN-7 | `.obsidian/` syncs, minus workspace, cache and plugin data. |
| Q-SYN-8 | Google Drive, OneDrive and Dropbox through their APIs as free sync (SYN-29). |
| Q-SYN-9 | AGPL-3.0 for the server (see top decision 1). |
| Q-SYN-10 | Members of a shared space don't pay. |
| Q-SYN-11 | 90 days after cancellation (30 read-only, 60 stored), with notices. Local data is never touched. |
| Q-SYN-12 | Accept and document the blinded metadata the server sees. |
| Q-SYN-13 | **Changed:** Paddle as merchant of record for web payments. It handles VAT and sales tax in every country, which a small team can't do by hand. Mollie stays as a fallback for Benelux-only payment methods. |
| Q-SYN-14 | **Changed:** no device limit on any plan. |

### Interface

Background for each question is in [09-interface.md](09-interface.md#decisions).

| ID | Decision |
|---|---|
| Q-UI-1 | Inkstead colors by default; Material You later as an option. |
| Q-UI-2 | Pen tray docked at the bottom by default. |
| Q-UI-3 | Digits follow the system locale. |
| Q-UI-4 | Two- and three-finger tap gestures on by default. |
| Q-UI-5 | One ICU MessageFormat source, generated per platform, translated in Weblate. |
| Q-UI-6 | **Changed:** no Penpot. HTML prototypes plus generated design tokens (see top decision 10). |
| Q-UI-7 | System fonts for the interface; bundled open fonts for content, including an Arabic face. |
| Q-UI-8 | Generic e-ink mode in 1.0; BOOX SDK after 1.0. |
| Q-UI-9 | No picture-in-picture for web video in 1.0. |
| Q-UI-10 | No tab limit; inactive tabs unload after 5 minutes. |
| Q-UI-11 | Sync step in onboarding, with "Later" as an equal choice. |
| Q-UI-12 | iPad sidebar hidden in portrait, shown in landscape. |
| Q-UI-13 | No custom shortcuts in 1.0. |
| Q-UI-14 | "Welcome to Inkstead" sample notebook in new libraries. |
| Q-UI-15 | Font catalog from Inkstead's own mirror, not straight from Google Fonts. |

### Platforms

Background for each question is in [10-platforms.md](10-platforms.md#decisions).

| ID | Decision |
|---|---|
| Q-PLT-1 | iPadOS 18. |
| Q-PLT-2 | Android 10 (API 29). |
| Q-PLT-3 | HarmonyOS 5.0 (API 12). |
| Q-PLT-4 | StoreKit 2, Play Billing and IAP Kit in their stores; Paddle on the web. |
| Q-PLT-5 | See top decision 5. |
| Q-PLT-6 | Mac through "Designed for iPad". |
| Q-PLT-7 | Windows and Linux after 1.0. |
| Q-PLT-8 | GlitchTip hosted in the EU, opt-in per report. |
| Q-PLT-9 | No File Provider extension in 1.0. |
| Q-PLT-10 | No all-files access on Android. |
| Q-PLT-11 | One Android signing key for every channel. |
| Q-PLT-12 | **Changed:** start with personal developer accounts so testing isn't blocked; move to an organization account before Inkstead Sync launches. |
| Q-PLT-13 | Phone builds in 1.0. |
| Q-PLT-14 | List encrypted sync content in the privacy label. |
