# Feature spec

This is the detailed spec for Inkstead 1.0. Each feature has an ID, a milestone from the [roadmap](../../ROADMAP.md), and acceptance criteria. Every decision made along the way is recorded in [decisions.md](decisions.md).

## Fixed decisions

| Topic | Decision |
|---|---|
| Platforms | iPadOS (and iOS), Android tablets (and phones), HarmonyOS NEXT. Older Huawei tablets run the Android build. |
| Stack | Native UI: Swift/SwiftUI, Kotlin/Jetpack Compose, ArkTS/ArkUI. Shared core in Rust. |
| Scope of 1.0 | Every feature in this spec, delivered in milestones. |
| Data | A library is a plain folder with open formats (Markdown, the `.inkj` ink format, PDF, EPUB). |
| Sync | Live sync across platforms through CRDTs. Free through the user's own Google Drive, OneDrive or Dropbox (a few seconds, SYN-29), free over Wi-Fi or a self-hosted server, or paid through the hosted Inkstead Sync (under a second, plus collaboration). WebDAV, Nextcloud and cloud folders for backup. |
| Switching platforms | No feature or file format is tied to one platform. |
| Recognition and models | On device by default (whisper.cpp, local OCR, local language model). Your own API key is optional. |
| Languages | English, Dutch and Arabic (right to left) in 1.0. |
| Pricing | Every feature is free. The only paid product is the hosted Inkstead Sync. |
| License | GPL-3.0-or-later for the apps and core, with an app store permission. AGPL-3.0-or-later for the sync server. |
| Minimum OS | iPadOS 18, Android 10 (API 29), HarmonyOS 5.0 (API 12). Phones are supported on all three; the Mac runs the iPad app. |

## Reference tablets

Unless a feature says otherwise, every "Done when" number is measured on these devices. The full device lab is in [10-platforms.md](10-platforms.md) (PLT-02).

| Class | iPad | Android | HarmonyOS NEXT |
|---|---|---|---|
| Reference | iPad (A16) with Pencil USB-C | Samsung Galaxy Tab S9 FE with S Pen | Huawei MatePad 11.5 with M-Pencil |
| Minimum | oldest iPad on iPadOS 18 | Android 10 tablet, 4 GB | oldest tablet on API 12 |
| High end (latency and 120 Hz only) | iPad Pro (M4) with Pencil Pro | Galaxy Tab S10 Ultra | MatePad Pro 13.2 |

## Cross-cutting rules

These override anything that disagrees in a single section.

| Topic | Rule |
|---|---|
| Slides | Authoring is MD-20. Presenting (external display, laser pointer) is LRN-11 and LRN-12. |
| Notebook page files | Stable ID per page (`p-<ULID>.inkj`), never a sequence number. Order lives in `book.json`. |
| Ink on PDFs | Stored next to the PDF in `File.pdf.ink/`, one `.inkj` per PDF page, named by page number. |
| CRDT data | Per-device log in `.inkstead/crdt/` inside the library. Caches and the search index live in app-private storage, never in the library or a cloud folder. |
| Settings | Synced settings live in the profile's `settings` document (SYN-10). Any mention of `.inkstead/settings.json` refers to that document. |
| Annotation format | Specified separately in `docs/annotation-format.md`, next to `docs/ink-format.md`. |

## Sections

| File | Covers |
|---|---|
| [01-pen-and-ink.md](01-pen-and-ink.md) | Ink engine, tools, layers, shapes |
| [02-pages-and-canvas.md](02-pages-and-canvas.md) | Notebooks, templates, whiteboard, objects |
| [03-markdown.md](03-markdown.md) | Editor, wikilinks, tags, templates, table views |
| [04-pdf-and-epub.md](04-pdf-and-epub.md) | PDF and EPUB reading and annotation, excerpt pen |
| [05-audio-and-recognition.md](05-audio-and-recognition.md) | Audio synced to ink, voice notes, OCR, local models |
| [06-study-and-tasks.md](06-study-and-tasks.md) | Flashcards, quizzes, checklists, todo.txt, calendar.txt, presenting |
| [07-library-and-search.md](07-library-and-search.md) | Library, folders, search, version history |
| [08-sync.md](08-sync.md) | Live sync, hosted and self-hosted server, export, encryption |
| [09-interface.md](09-interface.md) | Navigation, toolbar, themes, RTL, accessibility |
| [10-platforms.md](10-platforms.md) | Platform differences, pens, devices, release |
| [decisions.md](decisions.md) | Decisions and the reasons behind them |

## Feature template

```
### PEN-01 Feature name

**Goal:** what the user can do and why.
**Milestone:** M1

**Behavior**
1. What the user does and what the app does, step by step.

**Settings:** options and their defaults.

**Edge cases:** empty state, errors, large files, offline, sync conflicts, RTL.

**Data:** what is stored, in which file and field, and how it syncs.

**Platform notes**
- iPad: ...
- Android: ...
- HarmonyOS: ...

**Done when:** measurable acceptance criteria.
```

ID prefixes: `PEN`, `PAG`, `MD`, `DOC`, `AUD`, `LRN`, `ORG`, `SYN`, `UI`, `PLT`.
