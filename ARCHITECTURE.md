# Architecture

Inkstead is a notes app for pen tablets: iPad, Android tablets and Huawei tablets. Handwriting, Markdown, PDF and EPUB share one library, and that library is a folder of plain files.

## Principles

1. **Native UI on each platform.** The interface and the ink engine are written natively for iPadOS, Android and HarmonyOS. That is the only way to get ink latency close to the hardware limit and an app that behaves the way each platform expects.
2. **One shared core.** Everything that isn't drawing pixels lives in a Rust core used by all three apps: files, Markdown, search, sync, the ink format, flashcards and templates. A core feature is written and tested once.
3. **Your files, your format.** A library is a regular folder. You can open it in Obsidian, a text editor or a PDF reader. No database is needed to read your own notes.
4. **Local first.** Everything works offline. Transcription, OCR and summaries run on the device. Using your own API key for a remote model is optional.

## Overview

```
┌──────────────────┐  ┌──────────────────┐  ┌──────────────────┐
│  iPadOS / iOS    │  │  Android         │  │  HarmonyOS NEXT  │
│  Swift, SwiftUI  │  │  Kotlin, Compose │  │  ArkTS, ArkUI    │
│  UITouch/Pencil  │  │  MotionEvent     │  │  Pen Kit         │
│  Metal renderer  │  │  front buffer    │  │  XComponent      │
│  PDFKit          │  │  pdfium          │  │  PDF Kit         │
└────────┬─────────┘  └────────┬─────────┘  └────────┬─────────┘
         │ UniFFI (Swift)      │ UniFFI (Kotlin)     │ N-API (ohos-rs)
         └─────────────┬───────┴─────────────┬───────┘
                       ▼                     ▼
        ┌─────────────────────────────────────────────┐
        │  inkstead-core (Rust)                       │
        │  library · markdown · links and backlinks   │
        │  search index (SQLite FTS5) · ink format    │
        │  live sync (CRDT, yrs) · WebDAV backup      │
        │  flashcards · templates · todo.txt          │
        │  calendar.txt · version history             │
        │  whisper.cpp · OCR adapters                 │
        └─────────────────────────────────────────────┘
```

### Why Rust for the core

- It builds for all three targets: UniFFI generates Swift and Kotlin bindings, and ohos-rs covers HarmonyOS through N-API.
- It is fast enough for very large Markdown files and an index of a million notes.
- The libraries we need already exist: comrak (CommonMark and GFM), SQLite, WebDAV, EPUB parsing, yrs.
- Tests for shared logic run once instead of three times.

## Per platform

| Area | iPad | Android | HarmonyOS NEXT |
|---|---|---|---|
| Language and UI | Swift, SwiftUI (UIKit where needed) | Kotlin, Jetpack Compose | ArkTS, ArkUI |
| Pen input | Apple Pencil: pressure, tilt, hover, squeeze, double tap | MotionEvent with pressure and tilt, prediction via androidx.input | Pen Kit, touch events with pressure |
| Ink rendering | Custom Metal renderer (PencilKit only as a latency reference) | Front-buffer rendering via androidx.graphics | XComponent with native rendering |
| PDF | PDFKit | pdfium through the core | PDF Kit |
| Audio | AVAudioEngine + whisper.cpp | AudioRecord + whisper.cpp | AudioCapturer + whisper.cpp |
| Storage | Files app, iCloud Drive | Storage Access Framework | File picker and app sandbox |

Stroke geometry is computed in the core. Each platform captures input and renders natively, but the points (position, pressure, tilt, time) go to the core in one format, so a page written on an iPad looks exactly the same on Android.

## File layout

```
MyLibrary/
├── .inkstead/              library settings, per-device CRDT log (crdt/)
├── Courses/
│   ├── Biology.md          Markdown note
│   ├── Biology.ink/        handwritten notebook
│   │   ├── book.json       page order, templates, layers
│   │   ├── p-<ULID>.inkj   strokes and objects for one page (open JSON format)
│   │   ├── p-<ULID>.svg    preview, readable without Inkstead
│   │   ├── assets/         images and stickers
│   │   ├── audio/          recordings with timestamps
│   │   └── cover.webp      cover
│   ├── Chapter3.pdf
│   ├── Chapter3.pdf.ink/   pen strokes on the PDF, one .inkj per PDF page
│   └── Chapter3.pdf.md     highlights and notes as readable Markdown
├── Books/
│   ├── Novel.epub
│   └── Novel.epub.md
├── Flashcards/Biology.md   cards in Markdown
├── todo.txt
└── calendar.txt
```

The search index and caches (SQLite) live in the app's private storage, never in the library. That keeps databases out of cloud folders.

- **Markdown:** CommonMark and GFM (GFM wins on conflicts), Obsidian-style wikilinks, KaTeX, Mermaid, Pandoc columns. An existing Obsidian vault works without changes.
- **Ink (`.inkj`):** an open, versioned JSON format, one file per page. Spec in [docs/formats/ink-format.md](docs/formats/ink-format.md).
- **Annotations** on PDF and EPUB are stored as Markdown next to the file (spec to follow in `docs/formats/`). The original file is never modified unless you export.

## Live sync

Goal: what you write on the iPad shows up on your Android or Huawei tablet within a second, and the other way around. You can switch platforms at any time without converting anything.

### How it works

- Every change is a small operation, not a whole file: a stroke, a typed word, a moved object, a highlight.
- The core keeps notes, ink pages, layers, annotations and flashcards as CRDTs (yrs, the Rust port of Yjs). Two devices can work offline at the same time and merge cleanly when they reconnect.
- Since the CRDT lives in the shared core, all three platforms behave identically. There is nothing to translate between them.
- Files stay readable. After each change the core writes the regular `.md`, `.inkj` and `.pdf.md` files. The CRDT log is kept per device in `.inkstead/crdt/`.

### Sync server

- `inkstead-sync` is a small open source server in Rust (WebSocket). It runs in Docker or on any VPS.
- Data is end-to-end encrypted per library. The server stores and relays operations it cannot read.
- Devices are paired with a QR code. No account with a company is required for self-hosting.
- One server, two ways to use it: **Inkstead Sync** is our hosted, paid service for people who don't want to run anything. Anyone can run the same server for free. The app treats both the same way.
- Devices on the same Wi-Fi network also sync directly, without a server.

### Free sync through your own cloud

People who don't want to pay or run a server can sync through their own Google Drive, OneDrive or Dropbox. Inkstead uses the provider's API and only writes the same small encrypted operation batches the server would relay, into an app folder it can't see outside of. Each device writes its own log files, so there are no conflict copies, and changes arrive within a few seconds. iCloud works the same way for libraries that only live on Apple devices. This costs the user nothing beyond their storage and costs the project nothing to run. Spec: SYN-29.

### Switching devices

- Same file format and same features on every platform. There is no iPad-only version of a note.
- Settings sync too: pen presets, colors, toolbar layout, templates and theme.
- The open note, page and scroll position follow you to the next device.
- A new device is set up by scanning a QR code; the whole library comes down.

### Backups and folder sync

- WebDAV and Nextcloud for backups, or for people who don't want live sync.
- A library can also live in iCloud Drive, Google Drive, OneDrive or Huawei Drive. Inkstead reads the folder; changes arrive when the folder syncs, not live.
- Export the whole library as a .zip at any time.

## Repository layout

```
inkstead/
├── core/          Rust core (cargo workspace)
├── sync-server/   inkstead-sync (Rust, Docker)
├── apple/         Xcode project, iPadOS and iOS
├── android/       Gradle project
├── harmony/       DevEco Studio project
├── design/        design tokens (JSON) and HTML prototypes per flow
├── docs/          specs: ink format, library, sync, feature spec
├── ROADMAP.md
├── ARCHITECTURE.md
└── README.md
```

## Testing

- Core: unit tests plus fixture files (huge Markdown, real Obsidian vaults, corrupted files).
- Apps: UI tests for the main flows, and pen latency measured on real tablets.
- CI on GitHub Actions: a macOS runner for Apple, Linux for Android and the core. HarmonyOS builds run on a self-hosted machine with devices attached.
