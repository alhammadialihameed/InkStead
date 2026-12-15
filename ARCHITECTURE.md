# Architecture

Inkstead stores handwriting, Markdown, PDFs and EPUB books in one local folder. Apple and Android are the active clients. HarmonyOS NEXT is paused and appears here for reference.

## Principles

1. **Native interfaces.** SwiftUI on iPhone and iPad and Jetpack Compose on Android handle controls, input capture and rendering.
2. **Shared behavior.** The Rust core interprets touch input, computes stroke geometry and manages files, search, study and sync. UniFFI connects it to Swift and Kotlin.
3. **Local files.** Only the core writes the library. Apps keep indexes and caches in private storage.
4. **Offline use.** Writing and reading work offline. Remote model use is optional. Device credentials belong in the [platform secret store](docs/adr/0002-device-secrets-in-the-system-keystore.md).

## Overview

```
┌──────────────────┐  ┌──────────────────┐  ┌──────────────────┐
│  iPadOS / iOS    │  │  Android         │  │  NEXT (paused)   │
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

- The active clients use UniFFI. The paused HarmonyOS NEXT client uses N-API.
- The libraries we need already exist: comrak (CommonMark and GFM), SQLite, WebDAV, EPUB parsing, yrs.
- Shared tests cover behavior used by both active clients.

## Per platform

| Area | iPad and iPhone | Android | HarmonyOS NEXT (paused) |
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
- **Annotations** on PDF and EPUB are stored as Markdown next to the file ([annotation format](docs/formats/annotation-format.md)). The original file is never modified unless you export.

## Sync and backup

The [sync client](docs/formats/sync-client.md) uses yrs in the shared core to merge offline edits. The regular files remain readable outside the app.

- **Self-hosting.** The [Rust server](sync-server/README.md) relays encrypted data. See [operations](sync-server/OPERATIONS.md) for deployment and recovery.
- **Direct sync.** Devices can exchange changes over a [local network](docs/formats/lan-sync.md).
- **Cloud storage.** The [cloud sync format](docs/formats/cloud-sync.md) describes how clients exchange encrypted changes through storage providers. Real-account iCloud validation is still open.
- **Backup.** The core supports [encrypted archives](docs/formats/backup-encryption.md) and [WebDAV backups](docs/formats/webdav-backup.md).

## Repository layout

```
inkstead/
├── core/          Rust core (cargo workspace)
├── sync-server/   inkstead-sync (Rust, Docker)
├── apple/         Xcode project, iPadOS and iOS
├── android/       Gradle project
├── harmony/       HarmonyOS NEXT project (paused)
├── design/        design tokens (JSON) and HTML prototypes per flow
├── docs/          specs: ink format, library, sync, feature spec
├── ROADMAP.md
├── ARCHITECTURE.md
└── README.md
```

## Testing

- Core: unit tests plus fixture files (huge Markdown, real Obsidian vaults, corrupted files).
- Apps: UI tests for the main flows, and pen latency measured on real tablets.
- [GitHub workflows](.github/workflows/README.md) run manually. See the [contribution guide](CONTRIBUTING.md) for local checks.
