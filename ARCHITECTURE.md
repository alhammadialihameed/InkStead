# Architecture

Inkstead has two active native clients and one shared Rust core. The core owns the library, document formats and editing rules. The clients capture input, draw the interface and provide access to platform services.

[Input and rendering](#input-and-rendering) · [File layout](#file-layout) · [Sync and backup](#sync-and-backup) · [Testing](#testing)

## Overview

```text
iPhone and iPad                         Android phones and tablets
SwiftUI and UIKit                       Jetpack Compose and Android views
       │ Swift bindings                       │ Kotlin bindings
       └──────────────────┬───────────────────┘
                          │ UniFFI
                    inkstead-ffi
                          │
                    inkstead-core
                     ├─ Local files and document formats
                     ├─ Touch interpretation and stroke geometry
                     ├─ Markdown, search and study
                     └─ Sync client and backup
```

Lumen is the default interface on iOS and iPadOS 18+ and Android 10+ (API 29). Android runs without Google Play services. BOOX, ChromeOS and Huawei devices running HarmonyOS 2–4 are Android targets pending hardware verification.

The separate HarmonyOS NEXT client and its Rust bridge are paused. The [roadmap](ROADMAP.md#platform-status) distinguishes the intended Designed for iPad route on Apple Silicon from the native desktop apps planned after 1.0.

## Input and rendering

1. The native view reports touch samples, including input type, position, time and available pressure or tilt data.
2. The [touch arbiter](core/crates/inkstead-core/src/touch.rs) interprets the sequence as drawing, scrolling, zooming or another action. [ADR 0001](docs/adr/0001-touch-meaning-decided-in-core.md) explains why these decisions are shared.
3. The platform renders feedback while the core computes stroke geometry and writes completed edits to the document.

| Responsibility | iPhone and iPad | Android |
| --- | --- | --- |
| Input | UIKit touch events and Apple Pencil on supported iPads | MotionEvent for touch and stylus input |
| Ink | Metal renderer | AndroidX front-buffer renderer with a fallback drawing path |
| PDF | PDFKit for display. Tile rendering can use PDFium through the core with a PDFKit fallback. | PDFium through the core |
| File access | Files and document providers | Storage Access Framework |
| Device secrets | Keychain with device-only protection | Android Keystore and app storage excluded from backup |

The Apple and Android apps register a platform implementation of [SecretStore](core/crates/inkstead-core/src/secrets.rs). A temporarily unavailable store can be retried. Missing keys for an existing library require recovery. Silently replacing them could make encrypted data inaccessible. See [ADR 0002](docs/adr/0002-device-secrets-in-the-system-keystore.md).

## File layout

Only the core writes the library. This example shows an unencrypted library with one notebook and two annotated documents.

```text
MyLibrary/
├── .inkstead/
│   ├── library.json
│   └── crdt/<device-id>/
├── Biology.md
├── Biology.ink/
│   ├── book.json
│   ├── p-<ULID>.inkj
│   ├── p-<ULID>.svg
│   ├── assets/
│   └── audio/
├── Chapter3.pdf
├── Chapter3.pdf.ink/
├── Chapter3.pdf.md
├── Novel.epub
└── Novel.epub.md
```

- **Markdown.** The core parses Markdown with comrak and indexes text with SQLite FTS5. Search indexes and caches stay in app-private storage.
- **Notebooks.** `book.json` records page order. Each [ink page](docs/formats/ink-format.md) has a JSON file and an SVG preview. The [library manifest](docs/formats/library-format.md) records the cover selection. Custom cover images live in the notebook's assets.
- **Annotations.** PDF ink lives in a separate notebook. PDF and EPUB highlights and notes use [Markdown sidecar files](docs/formats/annotation-format.md). The source documents stay intact.
- **Study data.** The hidden library folder also holds [review history](docs/formats/study-format.md). Include it when backing up the library.

## Sync and backup

Reading and writing work offline. The [sync client](docs/formats/sync-client.md) uses yrs to merge concurrent changes. Each device writes its own log under `.inkstead/crdt/`.

| Option | How it works |
| --- | --- |
| [Self-hosted server](sync-server/README.md) | The Rust server relays end-to-end encrypted changes. The client and server share the [protocol definitions](proto/sync.proto). |
| [Local network](docs/formats/lan-sync.md) | Devices exchange changes directly on the same network. |
| [Cloud storage](docs/formats/cloud-sync.md) | Clients exchange encrypted changes through storage providers. Real-account iCloud validation remains open. |

Sync propagates edits and deletions. Keep independent backups for recovery. See [encrypted archives](docs/formats/backup-encryption.md), [WebDAV backups](docs/formats/webdav-backup.md) and [server recovery](sync-server/OPERATIONS.md#recovery).

## Repository layout

| Path | Responsibility |
| --- | --- |
| [core](core/) | Rust workspace with the [shared core](core/crates/inkstead-core/) and [UniFFI bridge](core/crates/inkstead-ffi/) |
| [apple](apple/) and [android](android/) | Native apps, platform integrations and UI tests |
| [proto](proto/) and [sync-server](sync-server/) | Shared wire format and independently deployed server |
| [design](design/) and [tools](tools/) | Design tokens, generators and checks |
| [docs](docs/) | Format references, decisions, specifications and release criteria |
| `harmony/` and `core/crates/inkstead-ohos/` | Paused HarmonyOS NEXT implementation |

## Testing

Core tests cover shared behavior and recorded touch sequences. Native tests exercise the platform integrations. Physical pen latency, simultaneous editing across devices and real-account checks remain part of [release validation](ROADMAP.md#before-release).

See the [contribution guide](CONTRIBUTING.md) for local checks and the [workflow index](.github/workflows/README.md) for manual GitHub workflows. Report security issues through the [private reporting process](SECURITY.md).
