# 08 Sync, export and privacy

How Inkstead keeps notes in sync live across devices, how pairing and encryption work, how the sync server works (hosted and self-hosted), and how backup, export, import and collaboration work.

What we promise users:

1. What you write on the iPad shows up on your Android or Huawei tablet within a second, and the other way around.
2. You can switch platforms at any time. No conversion, no "iPad version", no loss.
3. Everything works offline. When the connection returns, the core merges automatically, with no conflicts.
4. The server sees nothing. Everything is end-to-end encrypted per library. Our own hosted service can't read your notes either.
5. Your files stay yours. The library is a normal folder of readable files. Cancelling never means losing anything.

None of the apps we looked at (Goodnotes, Notability, Noteful, StarNote, Obsidian, Saber and others) offer live sync between iPad, Android and HarmonyOS through a server you can run yourself. That's our own design choice (see ARCHITECTURE.md).

Related: organizing, trash, version history and import are in [07-library-and-search.md](07-library-and-search.md). The ink format is specified in `docs/ink-format.md` (M0).

## Contents

| ID | Feature | Milestone |
|---|---|---|
| **A. Live sync core** | | |
| [SYN-01](#syn-01-crdt-document-model) | CRDT document model | M0 (model), M2b |
| [SYN-02](#syn-02-writing-readable-files-and-reading-external-changes) | Writing readable files and reading external changes | M2b |
| [SYN-03](#syn-03-local-crdt-storage-and-compaction) | Local CRDT storage and compaction | M2b |
| [SYN-04](#syn-04-live-sync-within-one-second) | Live sync within one second | M2b |
| [SYN-05](#syn-05-offline-work-and-merging) | Offline work and merging | M2b |
| **B. Devices and security** | | |
| [SYN-06](#syn-06-pairing-devices-with-a-qr-code) | Pairing devices with a QR code | M2b |
| [SYN-07](#syn-07-end-to-end-encryption-per-library) | End-to-end encryption per library | M2b |
| [SYN-08](#syn-08-recovery-code-and-device-revocation) | Recovery code and device revocation | M2b |
| [SYN-09](#syn-09-lan-sync-on-the-same-wi-fi) | LAN sync on the same Wi-Fi | M2b |
| **C. Switching platforms** | | |
| [SYN-10](#syn-10-syncing-settings-and-presets) | Syncing settings and presets | M2b |
| [SYN-11](#syn-11-continue-where-you-left-off) | Continue where you left off | M2b |
| [SYN-12](#syn-12-sync-status-and-diagnostics) | Sync status and diagnostics | M2b |
| **D. The server** | | |
| [SYN-13](#syn-13-inkstead-sync-server-architecture-and-api) | inkstead-sync server: architecture and API | M2b |
| [SYN-14](#syn-14-server-storage-and-scale) | Server storage and scale | M2b, scale in M9 |
| [SYN-15](#syn-15-inkstead-sync-hosted-accounts-and-payment) | Inkstead Sync (hosted): accounts and payment | M8 (beta), M9 |
| [SYN-16](#syn-16-pricing-storage-limits-and-cancellation) | Pricing, storage limits and cancellation | M9 |
| [SYN-17](#syn-17-self-hosting) | Self-hosting | M2b |
| [SYN-18](#syn-18-large-files-blobs) | Large files (blobs) | M2b, M3 |
| **E. Backup, export and import** | | |
| [SYN-19](#syn-19-webdav-and-nextcloud-backup) | WebDAV and Nextcloud backup | M8 |
| [SYN-20](#syn-20-library-in-a-cloud-folder) | Library in a cloud folder | M8 |
| [SYN-21](#syn-21-export) | Export | M1 (notebook to PDF), M8 |
| [SYN-22](#syn-22-import-and-restore-from-a-backup) | Import and restore from a backup | M8 |
| [SYN-23](#syn-23-optional-per-file-encryption) | Optional per-file encryption | M8 |
| **F. Collaboration** | | |
| [SYN-24](#syn-24-shared-libraries-and-shared-notes) | Shared libraries and shared notes | M8 |
| [SYN-25](#syn-25-roles-and-invitations) | Roles and invitations | M8 |
| [SYN-26](#syn-26-cursors-and-presence) | Cursors and presence | M8 |
| **H. Free sync through your own cloud** | | |
| [SYN-29](#syn-29-free-sync-through-your-own-cloud-storage) | Free sync through your own cloud storage | M2b, M8 |
| **G. Other** | | |
| [SYN-27](#syn-27-moving-between-servers) | Moving between servers | M8 |
| [SYN-28](#syn-28-privacy-and-metadata) | Privacy and metadata | M2b, M9 |
| [Sequence diagrams](#sequence-diagrams) | Pairing, live edit, offline merge | |
| [Decisions](#decisions) | Q-SYN-1 to Q-SYN-14 | |

## Shared terms

| Term | Meaning |
|---|---|
| Space | The unit of sync and encryption. A library is a space. Your profile is also a (small, private) space. A shared note is its own space with one item (SYN-24). |
| Document | One Yrs `Doc` with a fixed `docId` (UUIDv7). A markdown note, an ink page and the manifest are each a document. |
| Update | A binary Yrs update (encoding v2). The smallest unit sent over the network. Updates are idempotent and commutative, so duplicates and reordering are harmless. |
| Manifest | The document holding the library structure: all items, their parent folder, name and properties. |
| Profile | One person's space: settings, presets, Recent, "continue where you left off", and the list of libraries with their keys. |
| Device | One Inkstead install. Has its own key pair (Ed25519 for signing, X25519 for encryption). |
| Person | Someone with one or more devices. Has an identity key (Ed25519) shared by all their devices, which signs their device list. |
| Library key (LK) | Random 256-bit key per space, with an `epoch` that increments on revocation. |
| Server log | Per space, a list of encrypted messages on the server, numbered by an increasing `seq`. |
| HLC | Hybrid Logical Clock: a timestamp that always moves forward, even when a device clock is wrong. Used for metadata times and for deterministic cycle resolution. |
| Reference tablets | As defined in [00-overview.md](00-overview.md#reference-tablets). |

### Overview

```
 iPad (Swift)          Android (Kotlin)        HarmonyOS (ArkTS)
     │ UniFFI               │ UniFFI                 │ N-API (ohos-rs)
     ▼                      ▼                        ▼
 ┌───────────────────── inkstead-core (Rust) ─────────────────────┐
 │  Yrs documents ── materialization ──► .md / .inkj / .pdf.md     │
 │       │                                                         │
 │  CRDT log (.inkstead/crdt/)       cache (crdt-cache.sqlite)     │
 │       │                                                         │
 │  sync engine (tokio) ── encryption (dryoc/libsodium, age)       │
 │     │             │                │                            │
 │  WebSocket     LAN (mDNS +      WebDAV / cloud folder           │
 │  (tungstenite) Noise over TCP)  (reqwest, std::fs)              │
 └─────┼─────────────┼────────────────┼────────────────────────────┘
       ▼             ▼                ▼
  inkstead-sync   other devices      Nextcloud, iCloud Drive,
  (axum, Docker)  on the same Wi-Fi  Google Drive, OneDrive, Huawei Drive
  hosted or self
```

### Libraries used (Rust core and server)

| Purpose | Crate |
|---|---|
| CRDT | `yrs` (Rust port of Yjs), with `UndoManager` and `sync::Awareness` |
| Async runtime | `tokio` |
| WebSocket (client) | `tokio-tungstenite` with `rustls` and `rustls-platform-verifier` |
| HTTP (client) | `reqwest` (rustls) |
| Server | `axum` (WebSocket via tungstenite), `tower-http`, `sqlx` (SQLite and PostgreSQL), `object_store` (files or S3) |
| Messages | `prost` (Protocol Buffers) |
| Encryption | `dryoc` (pure Rust libsodium: XChaCha20-Poly1305, `crypto_box_seal`, Ed25519, BLAKE2b KDF), `age` for files and backups |
| LAN | `mdns-sd` (Android, HarmonyOS), Network.framework Bonjour on iPad via an adapter; `snow` (Noise protocol) |
| Camera-less pairing | `spake2` |
| Compression and hashing | `zstd`, `blake3` |
| Local storage | `rusqlite` (bundled SQLite) |
| Text diff | `similar`, `diff-match-patch-rs` |
| Archives | `zip` (ZIP64, streaming) |
| Export | `krilla` (PDF), `tiny-skia` (PNG) |

We picked `dryoc` because it's libsodium-compatible and compiles to every target without a C toolchain, including OpenHarmony (`aarch64-unknown-linux-ohos`). Primitives and formats are libsodium's, so another implementation (C libsodium, for instance) can read the same data.

---

## A. Live sync core

### SYN-01 CRDT document model

**Goal:** one data model for all content, so two devices can work at the same time (offline too) and the core merges automatically. Because the model lives in the shared core, iPad, Android and HarmonyOS behave identically.
**Milestone:** M0 (define the model), M2b (live)

**Behavior**
1. Every UI change becomes a Yrs transaction on the right document in the core. The UI never talks to files directly.
2. Every transaction carries an `origin`: `local-ui`, `remote`, `import`, `materializer`, `restore`. That way the core doesn't echo remote updates back, and undo only reverts your own changes.
3. Document types:

| Document | Content (Yrs types) | Granularity |
|---|---|---|
| `manifest` (1 per space) | `Y.Map entries`: itemId to `Y.Map { kind, name, parent, order, created, createdBy, color, cover, pinned, trashedAt, trashedSv, docId, blob }`; `Y.Map clients`: Yrs clientId to `{ device, person }`; `Y.Map meta { name, schema }` | per item and per property (last writer wins per key) |
| `md:<itemId>` markdown, `todo.txt`, `calendar.txt` | `Y.Text body` with the full source text, including YAML frontmatter | per character; Yrs merges consecutive characters into one item |
| `book:<itemId>` notebook | `Y.Map meta { title, cover, defaults }`, `Y.Map pages`: pageId to `{ order, template, size, background, docId }`, `Y.Map outline` | per page and per property |
| `page:<pageId>` ink page | `Y.Map layers`: layerId to `{ name, visible, locked, order }`; `Y.Map strokes`: strokeId to `Y.Map { d, style, xf, layer, z }`; `Y.Map objects`: objectId to `Y.Map { type, xf, z, layer, locked, props, text: Y.Text }` | stroke = one immutable object; object = per property |
| `ann:<itemId>` PDF or ePub annotations | `Y.Map annotations`: id to `Y.Map { anchor, kind, rects, color, note: Y.Text, strokes }` | per annotation, note text per character |
| `srs:<deckId>` flashcard reviews | `Y.Array reviews` of `{ cardId, at, grade, device }` (append only) | per review; the schedule is recomputed from the log |
| profile: `settings`, `state`, `libraries` | see SYN-10 and SYN-11 | per setting |

4. Strokes. A stroke becomes one CRDT item only after pen lift. Key `d` holds the points as a binary block (delta-encoded varints of x, y, pressure, tilt, time) that never changes. Edits go through separate keys:
   - lasso move, scale, rotate: `xf` (affine matrix, 6 numbers);
   - color or width changed afterwards: `style`;
   - moved to another layer: `layer`;
   - z-order: `z` (fractional index string, `fractional_index` crate).
   So a concurrent move (device A) and recolor (device B) of the same stroke both apply.
5. Precise erasing splits a stroke: the core deletes the old stroke and inserts the remaining pieces as new strokes, in one transaction.
6. Strokes in progress. While the pen is still down, points go through the ephemeral presence channel (SYN-26) every 33 ms, not the CRDT. Other devices draw a provisional stroke. On pen lift the real stroke enters the CRDT and replaces it.
7. Ordering of pages, folders and presets uses fractional indexes, never `Y.Array` with moves (which duplicates items on concurrent moves).
8. Undo uses one `yrs::UndoManager` per document, tracking only the `local-ui` origin. You only undo your own changes, even while another device or person is working. Changes within 500 ms form one step.
9. Schema version. Every document has `meta.schema`. A newer app always reads older documents. An older app that receives a document with a higher schema opens it read-only with "Update Inkstead to edit this". Unknown keys are always preserved and passed on.
10. Client IDs. Yrs needs a unique client ID per session. The core generates a new random 53-bit client ID on any launch where local state might be behind (after a restore or cache rebuild), and otherwise reuses the stored one. The manifest maps each client ID to device and person, so history and collaboration can show who did what.

**Settings:** none for users. Developer menu: document statistics (item count, size, client IDs).

**Edge cases:**
- Two devices typing at the same spot: Yrs orders the inserts deterministically (by client ID). Both texts survive, never interleaved letter by letter within a word one device typed in one go.
- Two devices setting the same property (a folder color, say): `Y.Map` picks one value deterministically, and all devices land on it.
- Page with 20,000 strokes: each stroke is a nested `Y.Map` with about 120 bytes of overhead. 20,000 strokes averaging 150 points is about 12 MB in memory. Above 20,000 strokes the app suggests splitting the page.
- RTL: the CRDT works on Unicode code points in logical order, so Arabic text merges correctly. Display direction is purely a UI concern.

**Data:**
- Documents live in the CRDT log (SYN-03) and as readable files (SYN-02).
- All `Y.Text` content is UTF-8 with offsets in UTF-16 units (`OffsetKind::Utf16`), because Swift, Kotlin and ArkTS use those internally. Cursor positions match across platforms.

**Platform notes**
- iPad: the ink engine hands a `StrokeData` struct per stroke to the core through UniFFI; the core does the rest.
- Android: same, through UniFFI from the `androidx.ink` layer.
- HarmonyOS: same, through N-API (ohos-rs) from the XComponent layer.

**Done when:**
- A shared Rust test suite replays 10,000 random concurrent edits on 3 simulated devices and always ends with identical documents (property-based test with `proptest`).
- The same update sequence produces byte-identical `.md` and `.inkj` files on iPad, Android and HarmonyOS.
- Concurrently moving and recoloring the same stroke on two devices yields a stroke that is both moved and recolored.
- Undo on device A never reverts a change from device B (tested).

---

### SYN-02 Writing readable files and reading external changes

**Goal:** the library is always a folder of normal, readable files, even though the CRDT is the source of truth. Changes made outside Inkstead (in Obsidian, a text editor, or through a cloud folder) get into the CRDT cleanly.
**Milestone:** M2b

**Behavior**
1. Materializing. After a change, the core rewrites the readable file:
   - `.md`, `todo.txt`, `calendar.txt`: 500 ms after the last change;
   - `p-<ULID>.inkj` and `book.json`: 1 s after the last change; the `p-<ULID>.svg` preview after 5 s;
   - `X.pdf.md` and `X.epub.md` (annotations as markdown): 1 s;
   - always immediately when the note closes or the app goes to the background.
2. Writes are atomic: write `.<name>.inkstead-tmp`, `fsync`, then rename over the old file.
3. The core records what it last wrote per file in the cache table `materialized`: `{ path, itemId, stateVector, blake3, size, mtime, baseText }`. `baseText` (text files only, zstd) is the text as last written.
4. Detecting external changes. On library open, on returning to the app, and on a file watcher event, the core compares size, mtime and if needed the BLAKE3 hash against `materialized`. A mismatch means the file changed outside Inkstead.
5. Text files get a three-way merge:
   - base = `baseText`, external = file on disk, internal = current CRDT text;
   - if internal equals base (no local edits since the write), the core diffs base to external with `similar` (character level) and applies it as `Y.Text` edits;
   - otherwise it applies the base-to-external patch onto the current text with `diff-match-patch-rs` (`patch_apply`, with context matching), so both sets of changes survive;
   - the result is written back to disk right away.
6. Ink files (`.inkj`): the core parses the JSON and compares by stroke ID: added, deleted, or changed (`xf`, `style`, `layer`). Those become CRDT edits. Strokes without an ID get a new one.
7. New files from outside get a manifest item and a document. Deleted files go to the trash (ORG-05). An external rename or move shows up as a delete plus an add with the same BLAKE3 hash in the same scan, and is applied as a `parent` or `name` change.
8. Every external change also becomes a version marker with reason "Changed outside Inkstead" (ORG-12).
9. Writes by the materializer itself carry origin `materializer` and don't trigger a new external-change event (no loop).

**Settings:**
- Track external changes: on.
- Write SVG previews next to notebooks: on (off saves storage).

**Edge cases:**
- Invalid `.inkj` (broken JSON): the core does not overwrite it right away. It asks: "p003.inkj was changed outside Inkstead and can't be read. Restore from Inkstead or keep the file?" Restoring moves the broken file to the trash first.
- Binary file (PDF, image) replaced externally: new blob version (SYN-18); the old one stays in history for 30 days.
- Two external changes within 100 ms (an editor that truncates, then writes): the core waits 300 ms after the last event before reading.
- Permission lost mid-write: the CRDT stays the source; the core retries and shows a warning in sync status (SYN-12).
- Line endings: the core keeps each file's original line ending (`\n` or `\r\n`) and BOM, so Windows users don't see spurious diffs.
- Very large markdown (100 MB): diff in paragraph blocks; never block the UI.

**Data:**
- Readable: `.md`, `.txt`, `book.json`, `p-<ULID>.inkj`, `p-<ULID>.svg`, `X.pdf.md`, `X.epub.md`.
- Cache (private, not synced): table `materialized` in `crdt-cache.sqlite`.
- Only CRDT updates travel over the network, never whole files (except blobs).

**Platform notes**
- iPad: file watching with `NSFilePresenter` (works for iCloud Drive too); writes through `NSFileCoordinator` in cloud folders.
- Android: `FileObserver` (inotify) for the app folder; SAF folders are checked on return to the app and every 5 minutes while it's open.
- HarmonyOS: `fs.createWatcher` for the sandbox; picked folders are checked on return to the app.

**Done when:**
- After any change in Inkstead, the readable file is on disk within 1 s (md) or 2 s (ink).
- A change in Obsidian and a concurrent change in Inkstead to the same note (different paragraph) both survive (100 repetitions, no loss).
- A `.md` file written by Inkstead and read back unchanged never produces a new CRDT update (no loop).
- A broken `.inkj` is never silently overwritten.

---

### SYN-03 Local CRDT storage and compaction

**Goal:** store CRDT history safely and compactly, so the library stays small and fast after years of use, and the folder is complete by itself (copying it to another device brings everything along).
**Milestone:** M2b

**Behavior**
1. Log in the library. Each device writes only to its own folder, `.inkstead/crdt/<deviceId>/`, containing:
   - `seg-000123.log`: append-only segments of at most 8 MiB with records `{ docId, kind, len, bytes, crc32c }`. `kind` is `update`, `checkpoint` or `snapshot`.
   - `pack-000045.pack`: compacted state of many documents at once (zstd level 3), with an index at the end.
2. Because each device writes only to its own folder, there are never write conflicts, even when the library sits in a cloud folder or on WebDAV. Other devices read that folder and merge through the CRDT.
3. Cache outside the library. `<app-data>/libraries/<id>/crdt-cache.sqlite` (WAL) holds the current state per document for fast opening, the outbox (SYN-05), the server position (`last_seq`) and the `materialized` table (SYN-02). It can always be rebuilt from `.inkstead/crdt/`.
4. Per-document compaction runs in the background once a document has more than 500 updates or 1 MiB of updates since the last compaction:
   - updates are merged with `merge_updates_v2`, but only between kept version markers (ORG-12), never across them;
   - every 50 markers the core writes a keyframe (full state, `encode_state_as_update_v2` from an empty state vector);
   - Yrs garbage collection stays on; deleted content needed for old versions lives in the kept updates between markers.
5. Per-device-folder compaction: once more than 75 percent of a segment is superseded by packs, the device writes a new pack and deletes its own old segments. A device never deletes files in another device's folder.
6. Revoked or vanished devices: their folder stays until an active device has absorbed its content into its own pack. After that, the owner device may clean up the folder of any device gone or revoked for more than 90 days.
7. Permanently deleted items (after the trash): their documents are left out of packs at the next compaction.

**Settings:**
- History retention per the ORG-12 schedule.
- "Clean up storage now": button in Settings > Library > Storage, with a breakdown (readable files, CRDT log, blobs, cache).

**Edge cases:**
- Crash mid-write: records carry a CRC32C; a torn last record is ignored and truncated on open.
- Duplicate device ID (a system backup restored onto a second tablet, say): the core spots a second active writer with the same ID and a diverging counter. The younger device creates a new device ID and must be paired again.
- Library with 1 million notes: after compaction, on average 2 to 3 packs per 10,000 documents. Not a million separate files.
- Low storage: compaction gets priority; the app shows how much space history takes.

**Data:**
- `.inkstead/crdt/<deviceId>/seg-*.log`, `pack-*.pack`: synced through a cloud folder or WebDAV when used. Not needed for server sync (the server has its own log), but always written locally so the folder is complete.
- `crdt-cache.sqlite`: private, not synced, not in system backups.

**Platform notes**
- iPad: cache in `Library/Application Support/` (excluded from backup). For a library in iCloud Drive the core writes segments through `NSFileCoordinator`.
- Android: cache in `noBackupFilesDir`.
- HarmonyOS: cache in `context.filesDir`, excluded from system backup.

**Done when:**
- After a simulated year of daily use (2 hours of writing per day), the CRDT log is under 1.5 times the size of the readable files plus kept versions.
- A deliberately truncated segment loses no record other than the torn last one.
- Deleting `crdt-cache.sqlite` and reopening yields exactly the same documents.
- A library folder copied to a new device contains the full history (versions open without a server).

---

### SYN-04 Live sync within one second

**Goal:** a pen stroke, typed word, moved object or highlight reaches your other devices within a second, on every platform.
**Milestone:** M2b

**Behavior**
1. When a space opens, the sync engine (a tokio task in the core) opens a WebSocket to the server at `wss://<server>/v1/sync`. One connection per server, carrying all of the device's spaces.
2. Auth: the server sends a random challenge; the device signs it with its Ed25519 key (together with the server URL and time). The server checks that the device is a member and not revoked.
3. Subscribe: per space, `Subscribe { spaceId, sinceSeq }`. The server sends everything after `sinceSeq` (in batches of at most 1 MiB), then goes live.
4. Send: every local transaction yields an update (`observe_update_v2`). The engine batches updates per document in a 30 ms window (`merge_updates_v2`), encrypts (SYN-07), signs and sends `Push`. On pen lift the stroke goes immediately without waiting for the window.
5. Server: assigns a `seq`, persists the message (group commit, at most 5 ms wait), confirms with `Ack { clientMsgId, seq }` and forwards it to the space's other connected devices.
6. Receive: the device verifies the signature and the sender's membership, decrypts, applies the update with origin `remote`, updates the UI and schedules materialization.
7. Ephemeral messages (`Awareness`): cursors, selections, strokes in progress, "continue where you left off". The server forwards them without storing (SYN-26).
8. Bulk (first upload, import): `PushBundle` carries up to 4 MiB of updates for many documents at once, so 1 million notes don't cost a million messages.
9. Priority: the open document and the manifest first, then recently opened items, then the rest. Blobs use a separate HTTP connection (SYN-18) so a large PDF never holds up live ink.
10. Reconnect: exponential backoff from 0.25 s to 30 s with jitter; immediate retry on network change. Ping every 25 s. A connection that stays silent while a sent change waits for its acknowledgement (15 s), or silent altogether for 60 s, is taken for dead and reopened.
11. Background: the app flushes pending updates and closes the connection after 30 s. Content-free push notifications can trigger a short sync (Q-SYN-3).

Latency budget from pen lift to visible on another device (target p95 under 1 s; typically 200 to 400 ms):

| Step | Typical | Max |
|---|---|---|
| Core transaction and update | 2 ms | 10 ms |
| Batch window (skipped on pen lift) | 0 to 30 ms | 30 ms |
| zstd, padding, encryption, signing | 1 ms | 5 ms |
| Network to server | 30 to 150 ms | 300 ms |
| Server: persist and forward | 5 ms | 20 ms |
| Network to other device | 30 to 150 ms | 300 ms |
| Verify, decrypt, apply | 2 ms | 20 ms |
| Render in UI | 8 to 16 ms | 33 ms |

With LAN sync (SYN-09) the target is under 100 ms.

Messages (Protocol Buffers, simplified):

```proto
message Envelope {
  uint64 seq = 1;            // assigned by the server
  bytes  space_id = 2;       // 16 bytes
  bytes  doc_tag = 3;        // 16 bytes, blinded document ID (SYN-07)
  bytes  sender_device = 4;  // Ed25519 public key, 32 bytes
  uint64 client_msg_id = 5;  // per-device increasing counter
  uint32 key_epoch = 6;
  Kind   kind = 7;           // UPDATE, CHECKPOINT, SNAPSHOT, MEMBERSHIP
  bytes  nonce = 8;          // 24 bytes
  bytes  ciphertext = 9;
  bytes  signature = 10;     // Ed25519 over all of the above except seq
}
message ClientMsg { oneof m { Hello hello = 1; Auth auth = 2; Subscribe sub = 3;
  Push push = 4; PushBundle bundle = 5; Awareness aw = 6; SnapshotPut snap = 7; Ping ping = 8; } }
message ServerMsg { oneof m { Challenge ch = 1; Welcome welcome = 2; Entries entries = 3;
  Ack ack = 4; Awareness aw = 5; Revoked revoked = 6; Quota quota = 7; Error err = 8; Pong pong = 9; } }
```

**Settings:**
- Live sync: on.
- Sync on Wi-Fi only: off (blobs over 20 MB are Wi-Fi only by default, see SYN-18).
- Server: Inkstead Sync, own server (URL), or none.

**Edge cases:**
- Bad connection (on a train): updates wait in the outbox; the server acks each message; after reconnecting only unacked messages are resent. Duplicates are harmless.
- Server rejects a message (too large, quota full, no write permission): `Error` with a code; the app shows it in sync status (SYN-12) and keeps the change locally.
- Wrong device clock: irrelevant to the CRDT; metadata times use HLC.
- Captive portal (hotel Wi-Fi): the TLS error is recognized as "Network sign-in required".
- Proxy or firewall blocking WebSocket: fall back to HTTP long polling (`POST /v1/sync/poll`) with the same messages.
- Older server: `Welcome` lists supported protocol versions; the app uses the highest common one or reports "Server needs an update".

**Data:**
- Local: `last_seq` per space and the outbox in `crdt-cache.sqlite`.
- Server: see SYN-14.

**Platform notes**
- iPad: network changes via `NWPathMonitor`; background time via `beginBackgroundTask` (about 30 s); silent push via APNs (`content-available`).
- Android: network changes via `ConnectivityManager.NetworkCallback`; background sync via WorkManager (periodic, minimum 15 minutes) and optionally FCM or UnifiedPush (for builds without Google services, such as F-Droid).
- HarmonyOS: network changes via `@ohos.net.connection`; background via `backgroundTaskManager` (short task); push via Push Kit.

**Done when:**
- Two tablets on different networks (Wi-Fi and 4G) with the server in Europe: pen lift to visible is under 1 s at p95 and under 400 ms at p50 (1,000 measurements per platform pair, all 6 combinations of iPad, Android and HarmonyOS).
- Typed text appears with p95 under 1 s.
- 10 minutes of continuous writing on two devices in the same note gives identical documents (the "same note on iPad and Android at once" test, ROADMAP M2b).
- After 1 hour offline and reconnecting, nothing is lost and nothing shows up twice.

---

### SYN-05 Offline work and merging

**Goal:** keep working without internet, on several devices at once, and merge automatically on reconnect without conflict dialogs.
**Milestone:** M2b

**Behavior**
1. Everything works locally. Offline, the user only notices an icon in sync status.
2. Every local update goes into the outbox (cache table `outbox`: `{ clientMsgId, spaceId, docId, update, createdAt }`) and the log (SYN-03).
3. On reconnect:
   - the engine merges pending updates per document into one (`merge_updates_v2`), so a week of offline work doesn't become thousands of messages;
   - it fetches and applies everything after `last_seq`;
   - it sends the merged updates and waits for acks.
4. Yrs merges everything. The core then applies these rules for semantic conflicts, deterministically, so every device reaches the same result:

| Situation | Result |
|---|---|
| Both edit the same paragraph | Both edits survive, in a fixed order |
| Both move the same stroke or object | One position wins (Yrs per-key rule); never a duplicate stroke |
| A moves, B recolors the same stroke | Both apply |
| A deletes a stroke, B moves it | Deleted |
| A trashes a note, B edits it | Edit wins: restored with a notice (ORG-05) |
| A and B rename a note differently | One name wins; the other is in version history |
| Both create a note with the same name in the same folder | Both stay; one gets " (2)" on disk (ORG-01) |
| A moves folder X into Y, B moves Y into X (cycle) | The move with the highest HLC time is undone; that item goes to the root with a notice |
| Both add a page at the same position | Both pages, in a fixed order (fractional index plus client ID) |
| Both record a flashcard review | Both reviews in the log; the schedule is recomputed |

5. After merging, the app shows one summary: "Merged with Galaxy Tab: 14 notes updated". Tapping shows the list. There is never a "which version do you want to keep" dialog.
6. Any merge after more than 1 hour offline gets a "Merged" version marker (ORG-12), so you can always go back.

**Settings:**
- Show notice after merge: on.

**Edge cases:**
- Months offline: works. If the server has meanwhile compacted old messages (SYN-14), it sends snapshots instead. Merging is the same, since a full state is just another update.
- Offline queue over 1 GB (lots of imported PDFs, say): blobs go separately and resumably (SYN-18); updates go in bundles.
- Library key rotated while this device was offline: the device first fetches the new key (if it's still a member), re-encrypts the outbox, then sends. If it was revoked, everything stays local and the app says so.
- Another device runs a newer app with a higher schema: see SYN-01, item 9.

**Data:** `outbox` in the cache; log in `.inkstead/crdt/`; version markers as `checkpoint` records.

**Platform notes**
- iPad: same as the other platforms, it all lives in the core. Network detection via `NWPathMonitor` (SYN-04).
- Android: same; network detection via `ConnectivityManager.NetworkCallback`.
- HarmonyOS: same; network detection via `@ohos.net.connection`.

**Done when:**
- Three devices (one per platform) work a simulated week offline with 5,000 edits each in the same 50 notes; after reconnecting, all documents are identical on all three within 30 s, with no loss.
- Every situation in the table above has an automated test with the stated result on all three platforms.
- The app has no "pick a version" screen for CRDT documents.

---

## B. Devices and security

### SYN-06 Pairing devices with a QR code

**Goal:** add a new device in seconds, with no account and no password: scan a QR code and the whole library comes over.
**Milestone:** M2b

**Behavior**
1. First device. On first sync setup the user picks "Inkstead Sync" (sign in or subscribe, SYN-15), "Own server" (URL or server QR, SYN-17), or "Same Wi-Fi only" (SYN-09). The device then creates its keys, the person identity, the profile and the library keys, and shows the recovery code (SYN-08) when a server holds the recovery bundle. "Same Wi-Fi only" and a cloud have no server, so no code is shown there; it is offered once a server is added.
2. Pairing a new device. On a paired device: Settings > Sync and devices > "Add device". It shows a QR code, valid for 5 minutes and single use.
3. QR contents:
   ```
   inkstead://pair?v=1&s=<server URL or "lan">&p=<pair ID, 16 bytes>&k=<pairing secret, 32 bytes>&f=<fingerprint of device A, 8 bytes>
   ```
   (base64url, about 150 characters, QR version 8 with error correction M).
4. On the new device: "Pair with another device", camera on, scan.
5. Both devices open an encrypted channel through the server's pairing endpoint (`/v1/pair/{pairId}`, WebSocket) or directly over LAN. They derive a key from the pairing secret (`crypto_kdf` with context `inkpair1`) and encrypt everything with XChaCha20-Poly1305.
6. The new device sends its public keys, name ("Galaxy Tab S9") and platform.
7. Confirm on the old device: "Add Galaxy Tab S9?" with a 6-digit code shown on both screens (derived from the transcript hash). The user taps "Add" if the codes match. Someone who secretly photographs the QR code can't add a device without you seeing it.
8. The old device:
   - adds the new device to the person's signed device list;
   - seals the profile key and all library keys for the new device with `crypto_box_seal` (X25519);
   - registers the new device with the server (signed);
   - sends all of this over the pairing channel.
9. The new device fetches the profile first (settings, libraries), then per library the manifest and recent notes, then the rest. You can start working after about 30 s; the rest arrives in the background.
10. Without a camera: the old device shows a 6-word code (`spake2`, PAKE) that the user types on the new device. Otherwise identical.

**Settings:**
- Keep everything offline after pairing: on for tablets, off for phones (phones get the manifest, recent notes and whatever you open).
- Device name: system name, editable.

**Edge cases:**
- QR expired or already used: "This code is no longer valid. Show a new code on your other device."
- Old device offline during pairing: pairing requires both devices to be reachable at the same time (via server or LAN).
- New device already belongs to another person: the app asks "Merge with this person or start over?" Merging keeps the local libraries and adds them to the profile.
- Server unreachable but both devices on the same Wi-Fi: pairing over LAN works; server registration follows automatically later.
- RTL: the 6-digit code is always left to right (digits in an LTR isolate).
- Device limit: none, technically or on any Inkstead Sync plan (SYN-16).

**Data:**
- The person's device list: signed log `{ idx, action: add | remove, devicePk, boxPk, name, platform, at, sig }` in the profile space.
- Per-device sealed keys: `keyboxes` on the server and in the profile.
- Device private key: only in the system keystore (see Platform notes). Never leaves the device.

**Platform notes**
- iPad: scan with VisionKit `DataScannerViewController` (fallback `AVCaptureMetadataOutput`); generate QR with `CIFilter.qrCodeGenerator`. Keys in the Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (so not in iCloud Keychain and not in backups).
- Android: scan with CameraX and `zxing-cpp` (no Google services needed, works in the one Android build, PLT-03). Keys encrypted with an AES-GCM key from the Android Keystore (StrongBox where available).
- HarmonyOS: scan with Scan Kit (`scanBarcode.startScanForResult`); generate QR with `generateBarcode`. Keys encrypted with a HUKS (Universal Keystore) key.

**Done when:**
- QR scan to first note open on the new device: under 30 s for a 10,000-note library on Wi-Fi.
- A photographed QR code scanned after 5 minutes or after use doesn't work (tested).
- No key is sent without confirmation on the old device (tested).
- Pairing works in all 6 directions between iPad, Android and HarmonyOS.

---

### SYN-07 End-to-end encryption per library

**Goal:** only your devices (and people you share with) can read your notes. The server, including our hosted service, only sees ciphertext.
**Milestone:** M2b

**Behavior**
1. Keys:

| Key | Type | Where | Purpose |
|---|---|---|---|
| Device key | Ed25519 + X25519 | system keystore | auth, signing messages, receiving keys |
| Person identity key | Ed25519 | encrypted in the profile on each of the person's devices | signing the device list and invitations |
| Profile key | 256-bit symmetric | keybox per device | encrypting the profile space |
| Library key LK (per epoch) | 256-bit symmetric | keybox per device | encrypting the space |
| Recovery key | 256 bits from the recovery code | never stored | recovery (SYN-08) |

2. Subkeys are derived from each library key with `crypto_kdf_derive_from_key` (BLAKE2b): `doc` (updates), `blob` (files), `bid` (blob IDs), `tag` (blinded document IDs), `aw` (presence), `name` (library name).
3. Encrypting messages:
   - plaintext = the Yrs update, zstd-compressed if over 1 KiB, padded to a multiple of 256 bytes (Padmé-style, so size leaks less);
   - encrypted with XChaCha20-Poly1305 (`crypto_aead_xchacha20poly1305_ietf`) and a random 24-byte nonce;
   - associated data: `spaceId ‖ docTag ‖ senderDevice ‖ clientMsgId ‖ keyEpoch ‖ kind`, so the server can't move a message to another document or space;
   - signed with the device key (Ed25519), so read-only members can't forge messages on someone else's behalf.
4. Blinded document ID: `docTag` = first 16 bytes of `BLAKE2b(key = tag key, docId)`. The server can group messages per document (needed for compaction) without knowing which note it is. The tag key comes from the first epoch and never changes, so tags stay stable across key rotations.
5. What the server does see: space ID, document count, times, sizes (rounded), device public keys, roles (SYN-25), IP addresses. See SYN-28.
6. New library: the device creates LK, makes a keybox for each of the person's devices (`crypto_box_seal` with that device's X25519 key), and stores the keyboxes on the server and in the profile.
7. Key rotation (on device revocation or member removal): a new epoch with a new LK and keyboxes for all remaining devices. New messages use the new epoch. See SYN-08.

**Settings:**
- End-to-end encryption: always on for server sync; can't be turned off.
- Device fingerprints: shown in Settings > Sync and devices, for anyone who wants to verify.

**Edge cases:**
- Keybox missing for a device (paired during a key rotation, say): the device requests one through the server, and another online device of the same person supplies it automatically.
- Corrupt message or bad signature: ignored and logged; the server gets a content-free report so a broken client can be tracked down.
- Read-only member sends an update anyway: the server rejects it. If it still gets through (an old server), every client ignores it based on the role in the signed membership.
- LAN sync is encrypted in transit with Noise (SYN-09). On the device itself and in a cloud or WebDAV folder, the readable files and the log are not encrypted: they're your normal files. Users who want more use per-file encryption (SYN-23) or an encrypted backup (SYN-19).

**Data:**
- Server: only encrypted messages, keyboxes, public keys, signed membership.
- Profile: library list with `{ spaceId, server, name (encrypted), epoch, keyboxes }`.

**Platform notes**
- iPad: Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. The Secure Enclave doesn't support Ed25519, so a Secure Enclave P-256 key wraps the Ed25519 seed (ECIES).
- Android: the Android Keystore (AES-256-GCM, StrongBox where available) wraps the Ed25519/X25519 seeds.
- HarmonyOS: HUKS (AES-256-GCM) wraps the seeds.

**Done when:**
- An external security audit of protocol and implementation before 1.0, with no open serious findings.
- A test server that dumps all stored data contains no note name, folder name, tag or text (automated search for 1,000 known words).
- A message moved by the server (different `docTag`) is rejected by every client (tested).
- Encrypting and signing takes under 1 ms per 10 KB update on the reference tablets.

---

### SYN-08 Recovery code and device revocation

**Goal:** get back into your notes if every device is lost, and lock out a lost or sold device right away.
**Milestone:** M2b

**Behavior**

*Recovery code*

1. When the person identity is created, the device generates a recovery code: 256 random bits, shown as 12 groups of 4 Crockford base32 characters (`K7QX-3MPA-…`) with a checksum.
2. The app asks the user to keep it: write it down, print a PDF with a QR (SYN-21), or save it in a password manager. To confirm, the user types back 2 random groups.
3. The core derives two things from the code: `recoveryId` (for lookup) and the recovery key. The recovery key encrypts a recovery bundle: identity key, profile key and the current keyboxes. The bundle lives on the server under `recoveryId` and is updated on every key rotation.
4. Recovering on a new device: "I don't have another device", choose the server, enter the recovery code (or scan its QR). The device fetches and decrypts the bundle, creates its own device keys, adds itself to the device list and syncs everything.
5. After recovery the app asks whether to revoke old devices (default yes for devices not seen in over 30 days).

*Revoking a device*

1. Settings > Sync and devices lists every device with name, platform, last seen and fingerprint.
2. "Revoke" (confirmed with Face ID, fingerprint or passcode on the current device):
   - the device is removed from the signed device list;
   - the server marks it revoked immediately: open connections close, new logins are refused;
   - every space the device had access to gets a key rotation (new epoch);
   - the recovery bundle is updated.
3. The revoked device gets `Revoked` on its next connection. The app shows "This device has been revoked" and offers to wipe the local copy. That's a request: a stolen device that never connects again keeps its local copy, and the app says so plainly.
4. Re-encrypting old data (optional, on by default): after the rotation, an active device uploads a snapshot per document in the new epoch, and the server then deletes the old messages. If a revoked device ever obtains server data, it can only read old states it already had.

**Settings:**
- Show or regenerate the recovery code (requires unlocking; regenerating invalidates the old code immediately). Only with a server: without one (Same Wi-Fi, cloud folders) no bundle exists to recover from, so the option is hidden until a server is added ("Add a server", the move of SYN-27 from no server).
- Suggest revoking devices not seen for more than 90 days: on.

**Edge cases:**
- Recovery code and all devices lost: the server data is unreadable, to us as well. The app states this clearly during setup and in help. Readable copies in backups (SYN-19) or cloud folders still work.
- Skipping the recovery code during setup: allowed, with a clear warning. The app reminds again after 7 days and after a second device is paired (Q-SYN-4).
- Guessing the code: 256 bits is not guessable. The server also rate-limits lookups per IP and per `recoveryId` (10 per hour).
- Revoking the last device: not allowed from that device itself ("Use Delete library from server").
- Revoking a device that has offline changes: those changes are rejected by the server and every client. The owner sees "Galaxy Tab still had unsent changes" in sync status (only if that device managed to report it).

**Data:**
- Server: `recovery(recoveryId, blob, updatedAt)`; `devices.revokedAt`.
- Profile: signed device list with a `remove` entry.

**Platform notes**
- iPad: confirm with `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`.
- Android: `BiometricPrompt` with `DEVICE_CREDENTIAL` as fallback.
- HarmonyOS: User Authentication Kit (`userAuth.getUserAuthInstance`) with PIN fallback.

**Done when:**
- Recovering with only the recovery code on an empty device returns the complete library (tested on each platform).
- **Goal, not fully built and not proven:** a revoked device can't receive or send any message within 2 s of revocation (to be tested).
- **Goal, not fully built and not proven:** after revocation and re-encryption, the revoked device can't decrypt any new update (to be tested with a compromised copy of the old keys).
- Until both are built and proven, no text may say that revoking a device keeps out a lost one.
- **Goal, not built and not proven:** a new sync recovery code invalidates the old one within 5 s (to be tested).

---

### SYN-09 LAN sync on the same Wi-Fi

**Goal:** devices on the same network sync directly with each other, without a server or internet. Fast, also for big PDFs, and usable by people who don't want a server at all.
**Milestone:** M2b

**Behavior**
1. Every paired device with LAN sync on advertises itself over mDNS/DNS-SD as `_inkstead._tcp.local` on a random TCP port.
2. TXT record: `v=1` and `h=<8 bytes>`. `h` is an HMAC over the current hour, keyed with the group key (derived from the profile key). Only your own devices (and members of shared spaces, with the space key) recognize the service. Strangers can't track your devices because `h` changes every hour.
3. Two devices that recognize each other open a TCP connection with Noise (`snow`, pattern `Noise_XX_25519_ChaChaPoly_BLAKE2s`) using their device keys as static keys. Each checks that the other is in the device list or membership.
4. Catching up without a server:
   - each update in the log has an origin `(device, counter)`;
   - the devices exchange a version vector ("from device X I have up to counter n") and send each other what's missing;
   - if one device is behind the other's compaction horizon, they fall back to per-document comparison: a Merkle tree over `docId → hash(state vector)` in 256 buckets, recursing only into buckets that differ.
5. Then live: the same messages as with the server (SYN-04), directly between devices.
6. Blobs (PDF, audio) come over LAN when the other device has them.
7. Server and LAN at once: both run. A device that receives an update over LAN doesn't resend it to the server; each device sends only its own updates there. Exception: if a device hasn't reached the server for more than 10 minutes (LAN only, for example), another device forwards its updates with the original signature.
8. LAN only (no server configured) is fully supported. Devices sync whenever they share a network, including a personal hotspot.

**Settings:**
- LAN sync: on.
- LAN only (no server): off, unless chosen during setup.
- Prefer LAN for blobs: on.

**Edge cases:**
- Wi-Fi with client isolation (hotel, university, guest network): devices can't see each other, so sync falls back to the server. Sync status shows "LAN not available on this network".
- Multiple interfaces or IPv6: the core tries every address in the mDNS response, IPv6 link-local first.
- Firewall on the device (rare on tablets): a notice with an explanation.
- Two people in one house, each with Inkstead: they don't see each other's service (different `h`), except for shared spaces.
- Device in the background: LAN sync stops with the app (SYN-04); whichever comes to the foreground first reconnects.

**Data:** no extra storage; version vector and Merkle buckets are computed from the cache.

**Platform notes**
- iPad: advertise and browse with Network.framework (`NWListener` with `NWListener.Service`, `NWBrowser`) through an adapter to the core. Info.plist: `NSLocalNetworkUsageDescription` and `NSBonjourServices` with `_inkstead._tcp`. This avoids needing the multicast entitlement.
- Android: `mdns-sd` in the core with a `WifiManager.MulticastLock` while the app is in the foreground; fallback to `NsdManager`.
- HarmonyOS: `@ohos.net.mdns` (`mdns.createDiscoveryService`, `mdns.addLocalService`) through an adapter; permissions `ohos.permission.INTERNET` and `GET_WIFI_INFO`.

**Done when:**
- Two tablets on the same Wi-Fi without internet: pen lift to visible under 100 ms at p95.
- A 200 MB PDF transfers over LAN in under 20 s (Wi-Fi 5).
- A device belonging to someone else on the same network learns nothing useful about your devices (tested with a packet capture).
- After a week of LAN-only use with three devices that are home at different times, all documents are identical.

---

## C. Switching platforms

### SYN-10 Syncing settings and presets

**Goal:** moving from iPad to Android or HarmonyOS (or using them side by side), you get the same pen presets, colors, toolbar, templates and theme.
**Milestone:** M2b

**Behavior**
1. Personal settings live in the profile space: a small private space only your own devices have. It syncs like a library (SYN-04), using the profile key.
2. Profile documents:
   - `settings` (`Y.Map`): theme, language, UI options, toolbar layout, pen box (presets), color palette, default templates, shortcuts, gestures, quick capture settings, AI settings (without API keys);
   - `state` (`Y.Map`): Recent, favorites, search history, saved searches, per-folder views, positions ("continue where you left off", SYN-11);
   - `libraries` (`Y.Map`): libraries with server, name (encrypted) and keyboxes.
3. What syncs and what doesn't:

| Syncs | Stays per device |
|---|---|
| Pen presets (tool, color, width, pressure curve) | Palm rejection sensitivity, pen calibration |
| Color palette and custom colors | Screen brightness, e-ink mode |
| Toolbar layout (per form factor: tablet, phone) | Window layout and open tabs |
| Custom templates and covers | Local cache settings, storage location |
| Theme, language, font size | System accessibility settings |
| Shortcuts and gestures (platform-neutral) | Notification permissions |
| Quick capture, sync preferences | API keys (in the system keystore) |

4. Platform-neutral names. A pen gesture is called `stylus.primaryAction`, not "Apple Pencil double tap". Each platform maps it to its own pen: double tap or squeeze (Apple Pencil), button (S Pen), double tap (M-Pencil). A setting a platform doesn't support is preserved and shown grayed out with an explanation.
5. Per-device override: any setting can differ on one device ("Only on this device"). Overrides live in `settings.devices[deviceId]` and win there.
6. Custom templates and covers are files, stored as blobs in the profile space (SYN-18).

**Settings:**
- Sync settings: on.
- Can be turned off per category: toolbar, presets, theme, templates.

**Edge cases:**
- Two devices editing the same preset at once: one winner per property (Yrs rule). A preset never ends up half-applied.
- A preset or template font missing on a platform: fall back to the closest system font, and ship the custom font as a blob if its license allows.
- Phone and tablet: toolbar layout is per form factor, so the phone doesn't get the full tablet toolbar.
- Arabic UI on one device, Dutch on another: language can be overridden per device.

**Data:** profile space, documents `settings`, `state`, `libraries`; blobs for templates and fonts.

**Platform notes**
- iPad: map `stylus.primaryAction` to `UIPencilInteraction` (double tap; squeeze on Apple Pencil Pro).
- Android: map to `MotionEvent.BUTTON_STYLUS_PRIMARY` and `BUTTON_STYLUS_SECONDARY`.
- HarmonyOS: map to Pen Kit pen events (double tap on M-Pencil).

**Done when:**
- A new preset on iPad is in the pen box on Android and HarmonyOS within 1 s, with the same color (ΔE under 1) and width.
- After pairing a new device, every setting in the left column of the table has come over (automated test on all keys).
- A setting that exists on only one platform survives a round trip through another platform.

---

### SYN-11 Continue where you left off

**Goal:** put down the iPad, pick up the Huawei tablet, and continue on the same note, page and spot. Like Apple Handoff, but across all platforms.
**Milestone:** M2b

**Behavior**
1. While you work, the core tracks: open item, page, scroll position, zoom, cursor or selection, and active tool.
2. This goes to your other devices as an ephemeral message (on every change, at most once per second), and every 10 s (and when backgrounding) into the profile document `state.positions`.
3. Positions survive edits: the markdown cursor is a `Y.RelativePosition` (sticky index); the markdown scroll position is "heading or paragraph plus offset"; in a notebook it's "page ID plus visible rect in page coordinates".
4. When you open or unlock a device, and another device had activity in the last 24 hours that's newer than the last activity here, the app shows a bar: "Continue in Biology, p. 12 (from iPad, 3 min ago)". Tapping opens exactly there.
5. Each item also remembers its own last position, so opening from Recent or search starts in the right place (ORG-13).

**Settings:**
- Continue where you left off: show bar (default), open automatically, or off.
- Window: 24 hours.

**Edge cases:**
- Page deleted in the meantime: open the nearest page with a notice.
- Item in a library not yet downloaded on this device: fetched with priority, with a progress bar.
- Different screen size (phone after tablet): the visible rect is scaled so its center stays put.
- Two devices active at once: no bar; each keeps its own position.

**Data:** `state.positions`: itemId to `{ page, anchor, offset, zoom, cursor, at, device }`; `state.lastActive`: `{ itemId, device, at }`.

**Platform notes**
- iPad: also `NSUserActivity` for Apple Handoff between Apple devices.
- Android: the bar can also appear as a notification when the app is closed and the device is unlocked (only if push is available; opt-in).
- HarmonyOS: also integrates with the system's cross-device continuation (`continuation`) for Huawei to Huawei.

**Done when:**
- Device A's position is known on device B within 2 s.
- After 100 text edits above the cursor by another device, the cursor is still on the same word (tested).
- "Continue" opens the right page and visible rect (deviation under 5 percent of screen height) in all 6 platform combinations.

---

### SYN-12 Sync status and diagnostics

**Goal:** always know whether everything is synced, and understand what's wrong when it isn't.
**Milestone:** M2b

**Behavior**
1. A small icon in the sidebar (and in an open note's toolbar) shows the status:

| Status | Icon | Meaning |
|---|---|---|
| Up to date | cloud with tick | everything sent and received |
| Syncing | cloud with arrows | updates or blobs in flight (with count) |
| Direct | two tablets | connected over LAN |
| Offline | crossed-out cloud | no connection; "14 changes waiting" |
| Attention | cloud with exclamation mark | action needed (quota, outdated server, access revoked) |

2. Tapping shows details: server, connection (server or LAN), latency (ms), last sync, pending updates and blobs, and "last seen" for each of your devices.
3. Settings > Sync and devices > Diagnostics: connection test, protocol version and server info, and "Export diagnostic log" (no content, names or keys; only times, error codes and sizes).
4. In the note list, a small marker on notes with local changes not yet sent.

**Settings:**
- Show status icon in toolbar: on.
- Notify when offline for long (over 24 hours with pending changes): on.

**Edge cases:**
- Quota full (SYN-16): "Attention" with "Storage full: text and ink still sync, new PDFs don't".
- Access revoked: "Attention" with an explanation and the option to keep the local copy.
- Device clock off by more than 5 minutes: warning (TLS and tokens can fail).

**Data:** cache only; diagnostic log in `<app-data>/logs/` (7 days, max 5 MB).

**Platform notes**
- iPad: optional Live Activity during a large initial sync.
- Android: foreground notification with progress during a large initial sync (`foregroundServiceType="dataSync"`).
- HarmonyOS: ongoing notification with a progress bar (`notificationManager`) and a `continuousTask` for data transfer.

**Done when:**
- The icon updates within 500 ms of a state change (connection lost, everything acked).
- The diagnostic log contains no note name or text (automated search test).
- Every server error code has a clear message in Dutch, English and Arabic.

---

## D. The server

### SYN-13 inkstead-sync server: architecture and API

**Goal:** one small, open source server that stores and forwards messages. The same code runs for us (Inkstead Sync) and for self-hosters. The server can't read anything.
**Milestone:** M2b

**Behavior**
1. A single Rust binary (`sync-server/` in the repository), shipped as a Docker image for `linux/amd64` and `linux/arm64` (including Raspberry Pi 4 and 5).
2. Stack:
   - `tokio` runtime, `axum` for HTTP and WebSocket (WebSocket via tungstenite), `tower-http` for compression, limits, CORS and tracing;
   - `sqlx` with SQLite (default for self-hosting) or PostgreSQL (hosted, or larger self-hosted installs);
   - blobs through `object_store`: a local folder or S3-compatible storage;
   - `tracing` for logs, `metrics-exporter-prometheus` for `/metrics`;
   - optional `rustls-acme` for automatic Let's Encrypt certificates, so no separate reverse proxy is required.
3. Server responsibilities:
   - device auth (Ed25519 challenge) and short-lived HTTP tokens (1 hour);
   - assigning `seq` per space, storing and forwarding messages;
   - forwarding ephemeral messages without storing them;
   - accepting snapshots and compacting old messages (SYN-14);
   - storing and serving blobs (SYN-18);
   - checking signed membership and enforcing write permissions (SYN-25);
   - the pairing endpoint (SYN-06) and recovery bundles (SYN-08);
   - hosted only: accounts, subscriptions and quotas (SYN-15).
4. The server never processes content. It knows nothing about Yrs, markdown or ink. That keeps it small (about a 15 MB image, 20 MB RAM idle) and means it rarely changes when the app gains features.

API outline (all paths under `/v1`; JSON for management, Protocol Buffers for sync):

| Method and path | Purpose |
|---|---|
| `GET /info` | server version, protocol versions, features (hosted or not, LAN relay, push), limits |
| `POST /auth/challenge`, `POST /auth/token` | auth with device key, returns a short-lived token |
| `POST /persons` | register a new person (with invite token or subscription) |
| `PUT /persons/{pid}/devices` | update the signed device list (add, revoke) |
| `POST /spaces` | new space (library, profile, shared note) |
| `DELETE /spaces/{sid}` | delete a space (owner only), everything gone immediately |
| `GET`, `POST /spaces/{sid}/membership` | read or append to the signed membership log |
| `GET`, `PUT /spaces/{sid}/keyboxes/{device}` | sealed keys per device and epoch |
| `PUT`, `PATCH`, `HEAD`, `GET /spaces/{sid}/blobs/{bid}` | blob upload (resumable with `Upload-Offset`), check, download (with `Range`) |
| `POST /spaces/{sid}/blobs/live` | list of blob IDs still in use, for cleanup |
| `PUT`, `GET /recovery/{rid}` | recovery bundle |
| `GET /pair/{pairId}` (WebSocket) | pairing endpoint for two devices (ephemeral, 5 minutes) |
| `GET /sync` (WebSocket) | live sync (SYN-04) |
| `POST /sync/poll` | fallback without WebSocket |
| `POST /push/register` | register for content-free push (optional) |
| `GET /healthz`, `GET /metrics` | health and metrics |
| `/admin/*` | administration (admin token only): invites, usage, blocking devices |
| `/account/*`, `/billing/*` | hosted only: account, purchase verification, store notifications |

**Settings:** see SYN-17 for configuration.

**Edge cases:**
- Message too large (over 4 MiB): `413`; the client splits it.
- Too many requests: rate limits per device and per IP (`tower_governor`), `429` with `Retry-After`.
- Server restart: connections drop; clients reconnect and resume from `last_seq`. Nothing is lost because a message is only acked after it's persisted.
- Database full or corrupt: the server rejects writes with `503` and keeps serving reads.
- Protocol changes: the server always supports the current and the previous protocol version.

**Data:** see SYN-14.

**Platform notes**
- iPad: the client lives entirely in the core; only adapters for network state (`NWPathMonitor`) and push (APNs).
- Android: same; adapters for `ConnectivityManager` and push (FCM or UnifiedPush).
- HarmonyOS: same; adapters for `@ohos.net.connection` and Push Kit.

**Done when:**
- The server starts with `docker run` and an empty folder within 10 s with no further configuration (localhost only).
- A public API specification (`docs/sync-protocol.md` and the `.proto` files) is good enough for a third party to write a compatible server.
- The client test suite passes against the server on both SQLite and PostgreSQL with the same results.
- The server image is under 30 MB and uses under 50 MB RAM when idle.

---

### SYN-14 Server storage and scale

**Goal:** the server stays small and fast, from one family on a Raspberry Pi to hundreds of thousands of Inkstead Sync users.
**Milestone:** M2b (storage), M9 (hosted scale test)

**Behavior**
1. Tables (simplified):

```sql
persons(person_id, identity_pk, created_at, account_id NULL)
devices(device_pk PRIMARY KEY, person_id, box_pk, created_at, last_seen, revoked_at NULL)
spaces(space_id PRIMARY KEY, kind, owner_person, created_at, head_seq, bytes_used)
membership(space_id, idx, entry BLOB, sig BLOB, PRIMARY KEY(space_id, idx))
members(space_id, person_id, role, since_idx, removed_idx NULL)      -- derived from membership
keyboxes(space_id, device_pk, epoch, sealed BLOB, PRIMARY KEY(space_id, device_pk, epoch))
log(space_id, seq, doc_tag, sender, client_msg_id, epoch, kind, nonce, ciphertext, sig, created_at,
    PRIMARY KEY(space_id, seq))
snapshots(space_id, doc_tag, upto_seq, epoch, ciphertext, sig, created_at, PRIMARY KEY(space_id, doc_tag))
blobs(space_id, blob_id, size, created_at, last_live_at, PRIMARY KEY(space_id, blob_id))
recovery(recovery_id PRIMARY KEY, blob, updated_at)
push_tokens(device_pk, provider, token)                               -- optional
-- hosted only:
accounts(account_id, email NULL, created_at), entitlements(account_id, plan, source, expires_at, state)
```

2. Compaction with snapshots. The server can't read messages, so clients drive compaction.
   - When a document has more than 1,000 messages or 4 MiB since its last snapshot, an active device uploads an encrypted snapshot (`SnapshotPut { docTag, uptoSeq }`). The snapshot keeps the same version markers as the local log (SYN-03), so a new device gets the version history.
   - The server keeps only the newest snapshot per document (highest `upto_seq`) and deletes that document's messages with `seq` up to and including `upto_seq` once they're older than 30 days.
   - If a device asks for messages from a `seq` that has been compacted away, the server sends the snapshot plus everything after it.
3. Group commit: messages are written together every 5 ms or every 256 messages (one transaction), for high throughput with few `fsync` calls.
4. Hosted scale:
   - connections for a space are pinned to one node (consistent hashing on `space_id` in the load balancer) so forwarding happens in memory;
   - members of a space that land on another node get messages through NATS (one subject per space);
   - PostgreSQL with `log` hash-partitioned on `space_id` (32 partitions); blobs on S3-compatible storage in the EU;
   - stateless nodes behind a TCP load balancer; scale by adding nodes.

Estimates for the hosted service (to be confirmed by the scale test):

| Quantity | Assumption | Result |
|---|---|---|
| Active users | 100,000, 2.5 devices each | 250,000 devices |
| Concurrent connections | 20 percent | 50,000 WebSockets; 2 nodes of 8 vCPU (with headroom) |
| Messages | 1 per second per writing device, 10 percent writing at once | about 5,000 messages per second |
| Log | 50 MB per user on average after compaction | 5 TB PostgreSQL |
| Blobs | 3 GB per user on average | 300 TB object storage |

**Settings:** (for the server admin) retention for compacted messages (30 days), max size per space, max spaces per person.

**Edge cases:**
- Two devices upload a snapshot at once: the server keeps the highest `upto_seq` and rejects the other.
- Malicious member uploads an empty snapshot: only members with write access can, and the old messages stay for 30 days. Clients merge snapshots into their own state (CRDT), so an empty snapshot erases nothing for anyone who already has the content. Recover through version history.
- First upload of a 1 million note library: `PushBundle`s of 4 MiB; server throughput at least 50 MB/s per connection.
- First download on a new device: snapshots in bundles; manifest and recent items first.

**Data:** see the tables above. All content is encrypted; SYN-28 lists what is readable.

**Platform notes**
- iPad: no platform code; the client requests snapshots and bundles through the core.
- Android: same.
- HarmonyOS: same.

**Done when:**
- Scale test with `goose` (Rust): 50,000 concurrent connections and 5,000 messages per second on 2 nodes, with p99 in-server forwarding under 50 ms.
- A Raspberry Pi 4 (4 GB) serves a family of 5 people with 3 devices each at p99 forwarding under 50 ms.
- After a simulated year of use, no document's log exceeds its snapshot plus 30 days of messages.
- First sync of a library with 1 million markdown notes (2 GB) to a new device at 100 Mbit/s: usable within 30 s, complete within 10 minutes.

---

### SYN-15 Inkstead Sync (hosted): accounts and payment

**Goal:** people who don't want to install anything subscribe and it just works. The subscription pays for the servers and for Inkstead's development.
**Milestone:** M8 (beta), M9 (public)

**Behavior**
1. Under "Set up sync" the user picks "Inkstead Sync". The screen shows the plans (SYN-16) and "Try free for 14 days".
2. Accounts are minimal: a random account ID linked to the person's identity key. An email address is:
   - optional when buying through the App Store, Google Play or AppGallery (the store handles payment; restore via "Restore purchases");
   - required for web payment (receipts, VAT invoices, subscription recovery).
   There's no password login; devices authenticate with their device key. New devices pair by QR code (SYN-06); after recovery with the recovery code (SYN-08) the account is back.
3. In-app payment:
   - iPad: StoreKit 2, auto-renewing subscriptions in one subscription group; the server verifies with the App Store Server API and receives App Store Server Notifications V2.
   - Android: Google Play Billing Library (version 7 or later); the server verifies with the Google Play Developer API and receives Real-time Developer Notifications (via Pub/Sub).
   - HarmonyOS: IAP Kit (subscriptions); the server verifies with the Huawei IAP server API and receives subscription notifications.
4. Web payment: `inkstead.app/sync` through Paddle as merchant of record (cards, PayPal, Apple Pay, Google Pay). Paddle collects and remits VAT and sales tax in every country. Mollie is the fallback for Benelux payment methods (iDEAL, Bancontact, SEPA direct debit). Where store rules allow it (in the EU under the DMA, for example) the app links to web payment; elsewhere it doesn't. The F-Droid build has web payment only.
5. The subscription belongs to the person, not the device or platform. Pay on the iPad and you also have sync on Android and HarmonyOS.
6. After a valid purchase the server sets an `entitlement` (plan, source, expiry). The sync server only reads "plan and quota"; outside the billing module it doesn't know which store was used.
7. Management: Settings > Sync and devices shows plan, storage used, paired devices, renewal date and "Manage subscription" (opens the store or the web page).

**Settings:**
- Plan and billing period (monthly or yearly).
- Email for receipts and notices (optional for in-app purchases).

**Edge cases:**
- Payment fails (expired card): the store's grace period (up to 16 days at Apple, configurable at Google and Huawei); after that, cancellation rules apply (SYN-16).
- Subscribed through two stores at once: the app detects a second active purchase and warns. The one valid longest counts; the user has to cancel the other themselves (we can't do that on the store's behalf).
- Refund through the store: the server receives the notification and downgrades the plan, with 7 days of grace.
- Shared spaces: members join for free; only the owner needs Sync Plus (SYN-16).
- Tax: store prices include VAT per country; on the web Paddle issues the invoices and handles VAT and sales tax as merchant of record.

**Data:**
- Server (hosted only): `accounts`, `entitlements`, store and Paddle or Mollie transaction IDs (hashed where possible). No payment details (those stay with the store or payment provider).
- App: purchase state from the store API; `entitlement` in the cache.

**Platform notes**
- iPad: `Product.SubscriptionInfo`, `Transaction.currentEntitlements`, `appAccountToken` = account ID, so the server attaches purchases to the right account.
- Android: `BillingClient` with `obfuscatedAccountId` = hashed account ID.
- HarmonyOS: `iap.createPurchase` with `developerPayload` = account ID.

**Done when:**
- From tapping "Inkstead Sync" to sync running: under 60 s on all three platforms, payment included (store test environments).
- A subscription bought on iPad works on Android and HarmonyOS within 10 s.
- All store and Paddle notifications (renewal, cancellation, refund, grace) are processed within 5 minutes (tested in the Apple, Google, Huawei and Paddle sandboxes).
- The billing module lives in the same open source repository behind a feature flag (`--features hosted`), so anyone can see what happens with account data.

---

### SYN-16 Pricing, storage limits and cancellation

**Goal:** clear prices, fair limits, and a guarantee that cancelling never costs you data. Syncing between your own devices is always possible for free (SYN-29, LAN, self-hosting). The subscription pays for sub-second sync, hosted storage and collaboration, with no Google or Microsoft account needed.
**Milestone:** M9

**Behavior**
1. Pricing (VAT included, eurozone; same prices in every store and on the web):

| Plan | Monthly | Yearly | Storage | Devices | Collaboration |
|---|---|---|---|---|---|
| Self-hosted, LAN, WebDAV, own cloud (SYN-29) | free | free | your own storage | unlimited | yes (own server) |
| Inkstead Sync | €3.99 | €34.99 | 100 GB | unlimited | join spaces others share with you |
| Inkstead Sync Plus | €7.99 | €69.99 | 500 GB | unlimited | real-time collaboration, up to 10 people per space |
| Supporter | | €9.99, €19.99 or €49.99 | none | | none |

   No plan has a device limit. Also: 14-day free trial; 50 percent off for students and teachers (web payment with verification). Every app feature is free and works without a subscription.

   Supporter is a yearly contribution for people who use free sync and want to fund development. It unlocks nothing; supporters get alternate app icons and, if they want, their name in the credits. It is sold in the stores and on the web like the other plans.
2. Storage counts the server log after compaction, snapshots and blobs, encrypted and rounded. Members of a shared space pay nothing, whatever plan they have or none; their edits count toward the owner (Q-SYN-10).
3. At 80 percent: a notice explaining what uses the most space (for example "PDFs: 7.2 GB").
4. At 100 percent: new blobs (PDF, audio, images) stop uploading. Text and ink (small updates) keep syncing up to 110 percent, so you never get stuck in the middle of a class. Above 110 percent the server goes read-only for those spaces. Everything keeps working locally.
5. Cancellation:
   - the subscription runs to the end of the paid period;
   - then 30 days read-only: devices can still download everything but can't upload;
   - then another 60 days stored but unreachable (resubscribing restores everything);
   - after 90 days in total, all encrypted data is permanently deleted. The app, and email if known, warn 30, 7 and 1 day(s) ahead;
   - your local library always stays complete, with all files and history. The app switches to LAN sync and offers to set up your own server or WebDAV (SYN-27).
6. Delete everything now: "Delete my data from the server" removes everything within 24 hours (backups within 30 days), independent of the subscription.

**Settings:** change plan (immediately, prorated), cancel, delete data.

**Edge cases:**
- Downgrading from Sync Plus to Sync with 150 GB in use: the app warns first; after the switch the 100 percent rule applies until the user cleans up.
- Shared space whose owner cancels: members get a notice, and the space goes read-only on the same schedule. A member can take over the space (becoming owner and payer) with no data loss.
- Downgrading from Sync Plus while owning shared spaces: the spaces go read-only for members after the paid period, on the cancellation schedule below, unless a member with Sync Plus takes them over.

**Data:** `entitlements` and `spaces.bytes_used` on the server.

**Platform notes**
- iPad: manage subscription via `showManageSubscriptions(in:)`.
- Android: link to `https://play.google.com/store/account/subscriptions?sku=…&package=…`.
- HarmonyOS: manage subscriptions via IAP Kit (`iap.showManagedSubscriptions` or the AppGallery subscriptions page).

**Done when:**
- Cancellation timelines are enforced automatically (tested with an accelerated clock): read-only after the period ends, deleted after 90 days, notices at 30, 7 and 1 day(s).
- After cancelling and deleting server data, the local library on every device is complete and usable (tested).
- At 100 percent quota, text and ink still sync (tested).

---

### SYN-17 Self-hosting

**Goal:** the same sync, free, on your own server, NAS or Raspberry Pi. Fully open source.
**Milestone:** M2b

**Behavior**
1. The user starts the server with Docker Compose:

```yaml
# docker-compose.yml
services:
  inkstead-sync:
    image: ghcr.io/inkstead/inkstead-sync:1
    restart: unless-stopped
    environment:
      INKSTEAD_PUBLIC_URL: "https://sync.example.com"
      INKSTEAD_DATABASE_URL: "sqlite:///data/inkstead.db"   # or postgres://user:pass@db/inkstead
      INKSTEAD_BLOB_STORE: "file:///data/blobs"             # or s3://bucket?endpoint=...
      INKSTEAD_ADMIN_TOKEN_FILE: "/run/secrets/admin_token"
      INKSTEAD_REGISTRATION: "invite"                        # invite | open | closed
    volumes:
      - ./data:/data
    secrets:
      - admin_token
    ports:
      - "127.0.0.1:8080:8080"
  caddy:                                                     # optional: TLS via Let's Encrypt
    image: caddy:2
    restart: unless-stopped
    ports: ["80:80", "443:443"]
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile
      - caddy_data:/data
secrets:
  admin_token:
    file: ./admin_token.txt
volumes:
  caddy_data:
```

   with `Caddyfile`: `sync.example.com { reverse_proxy inkstead-sync:8080 }`. Without Caddy, the server can fetch certificates itself via `INKSTEAD_ACME_DOMAIN`.
2. Configuration through `inkstead-sync.toml` or environment variables (`figment`):

| Key | Default | Meaning |
|---|---|---|
| `public_url` | (required outside localhost) | address embedded in QR codes |
| `listen` | `0.0.0.0:8080` | listen address |
| `database_url` | `sqlite:///data/inkstead.db` | SQLite or PostgreSQL |
| `blob_store` | `file:///data/blobs` | folder or S3 |
| `registration` | `invite` | who may create a person |
| `max_space_bytes` | `0` (no limit) | quota per space |
| `max_persons` | `0` (no limit) | max number of persons |
| `log_retention_days` | `30` | retention for compacted messages |
| `push_gateway` | off | content-free push through the Inkstead gateway (Q-SYN-3) |
| `allow_insecure_lan` | `false` | allow `ws://` without TLS on a LAN address |
| `acme_domain` | empty | automatic certificates |

3. Registering the first device: `docker compose exec inkstead-sync inkstead-sync admin invite --name "Ali"` prints a QR code and a link `inkstead://server?u=https://sync.example.com&t=<token>` (valid 24 hours). Scanning it in the app attaches the first device to the server. Further devices of yours pair through SYN-06; other people need a new invite.
4. Updating: `docker compose pull && docker compose up -d`. Images follow semver; the `:1` tag gets all 1.x updates. Database migrations (`sqlx migrate`) run automatically at startup, after an automatic SQLite backup (`VACUUM INTO /data/backup/…`). The server always supports the current and previous protocol version, so app and server don't have to update in lockstep. The app shows "Your server is out of date" when the server is more than one version behind.
5. Server backup: `inkstead-sync admin backup /data/backup` (consistent SQLite copy plus blob list). All content is encrypted, so the backup can be stored anywhere.
6. No public address needed: works behind Tailscale, WireGuard, or inside a home network only.
7. Docs in `sync-server/README.md`, with ready-made examples for Synology, Unraid, Raspberry Pi, Hetzner and Kubernetes (Helm chart).

**Settings:** in the app under Settings > Sync and devices > Own server: URL or scan QR, test connection, show server version. On the server: see the configuration table above.

**Edge cases:**
- Server on plain `http://` over the internet: the app refuses (except `allow_insecure_lan` on a private address, with a red warning). Content is still end-to-end encrypted, but tokens and metadata are not.
- Self-signed certificate: the app offers to pin it (shows the fingerprint for confirmation).
- Disk full: the server rejects writes with `507`; the app shows it; local work continues.
- Server lost without backup: no data loss, since every device has everything locally. Set up a new server and "Move" (SYN-27) uploads it all again.
- Open registration on a public server: the admin page warns; the default is `invite`.

**Data:** `/data/inkstead.db` (or PostgreSQL), `/data/blobs/`, `/data/backup/`.

**Platform notes**
- iPad: same as Inkstead Sync; certificate pinning happens in the core (`rustls` with the pinned fingerprint), including background uploads through the adapter.
- Android: same; pinning in the core (`rustls`), no `network_security_config` needed.
- HarmonyOS: same; pinning in the core (`rustls`).

**Done when:**
- A user with no server experience gets a working server running on a Raspberry Pi from the README in under 15 minutes (tested with 5 people).
- `docker compose pull && up -d` from 1.0 to 1.1 works with no manual step and no data loss (tested in CI).
- The app behaves identically against a self-hosted server and Inkstead Sync (the same end-to-end suite passes against both).
- amd64 and arm64 images are built reproducibly; each release lists the digest.

---

### SYN-18 Large files (blobs)

**Goal:** PDFs, ePubs, audio, images and other files sync efficiently, resumably and encrypted, without holding up live ink.
**Milestone:** M2b (basics), M3 (PDF and ePub at scale)

**Behavior**
1. Binary files aren't CRDTs. The manifest points to a blob: `blob: { id, size, mime, chunks }`.
2. `blobId` = keyed BLAKE3 (the space's `bid` key) over the content. Identical files within a space become one blob (dedup), but the server can't tell that two people have the same file.
3. Encrypted with `crypto_secretstream_xchacha20poly1305` in 4 MiB chunks; the server stores the result as one object.
4. Upload: `PUT`/`PATCH` with `Upload-Offset` (resumable). The device sets the manifest entry only after the upload completes, so other devices never reference a partial blob.
5. Download: everything by default on tablets ("Keep everything offline"), on open on phones. `Range` requests let a large PDF render while it's still arriving.
6. Changes: a modified file (a PDF edited outside Inkstead, for example) becomes a new blob; the old one is kept 30 days for version history.
7. Cleanup: devices send a daily list of blobs still referenced in the manifest, trash and kept versions included (`POST /blobs/live`). The server deletes blobs absent from that list for 7 days.
8. PDF annotations aren't stored in the PDF but in the `ann:` CRDT document (SYN-01), so highlighting never changes the PDF blob.

**Settings:**
- Keep everything offline: on for tablets, off for phones.
- Large files (over 20 MB) on Wi-Fi only: on.
- Free up space: "Remove offline copies of files I haven't opened in 90 days".

**Edge cases:**
- Upload interrupted: resumes from `Upload-Offset`, also after an app restart.
- 10 GB file (video): allowed if the quota permits; Wi-Fi only.
- Blob missing on the server (after a bad cleanup, say): any device that has it locally re-uploads it as soon as it notices.
- Same file replaced on two devices at once: two blobs; one wins in the manifest; the other appears in version history as "Other version from Galaxy Tab".

**Data:** manifest field `blob`; locally the file itself in the library; on the server the `blobs` table and object storage.

**Platform notes**
- iPad: large uploads and downloads in the background via `URLSession` with a background configuration (the core hands the encrypted chunks to the app).
- Android: background transfer via WorkManager with `setExpedited`, or a foreground notification for large files.
- HarmonyOS: background transfer via `request.agent` (background upload/download).

**Done when:**
- A 500 MB PDF uploads within 2 minutes at 50 Mbit/s and resumes after interruption without starting over.
- An opened 200 MB PDF shows its first page within 3 s while the rest arrives.
- Importing the same file twice uses storage once on the server.
- After permanent deletion the blob is gone from the server within 8 days (tested with an accelerated clock).

---

## E. Backup, export and import

### SYN-19 WebDAV and Nextcloud backup

**Goal:** back up to your own storage, or sync without live sync, through WebDAV or Nextcloud.
**Milestone:** M8

**Behavior**
1. Settings > Backup > "Add WebDAV or Nextcloud".
2. Nextcloud uses Login Flow v2 (the browser opens, you sign in, the app receives an app password). Plain WebDAV takes a URL, username and password.
3. The user picks a mode:
   - Backup (default): every night (or when charging on Wi-Fi), a snapshot `Inkstead-<library>-2026-10-25T0300.zip`, optionally encrypted with `age` (`.zip.age`, password via scrypt, or the recovery code as recipient). Keeps the last 7 daily, 4 weekly and 12 monthly.
   - Folder sync (not live): the library folder is synced both ways with a folder on the server, readable files plus `.inkstead/crdt/<device>/`. Because each device writes only to its own log folder (SYN-03), the CRDT merges everything without conflicts, WebDAV included.
4. Folder sync runs on app open, 60 s after the last change, and every 15 minutes while the app is open (in the background as often as the OS allows).
5. The WebDAV client lives in the core on `reqwest`: `PROPFIND` (depth 1, per folder), `PUT` with `If-Match` (ETag), `MKCOL`, `MOVE`, `DELETE`. For Nextcloud, chunked upload v2 for files over 10 MB.
6. Change detection uses per-folder ETags; only changed folders are examined further.

**Settings:**
- Mode: backup (default) or folder sync.
- Backup time: 03:00, only when charging and on Wi-Fi.
- Encrypt: on, with password or recovery code.
- Retention: 7/4/12.

**Edge cases:**
- Server returns no ETag: fall back to size and mtime, with a reliability warning.
- Readable file changed on two devices between syncs: the CRDT logs are authoritative and merge; the readable file is rewritten afterwards (SYN-02).
- Blob (PDF) replaced differently on two devices: both kept, with " (conflict Galaxy Tab 2026-10-25)" appended to the losing name.
- Password changed on the server: sync pauses with "Sign in again".
- Huge libraries (1 million files): folder sync gets slow (one `PROPFIND` per changed folder); above 100,000 items the app recommends live sync.

**Data:**
- Credentials in the system keystore.
- Last known state per folder (ETag) in the cache.

**Platform notes**
- iPad: background via `BGAppRefreshTask` and `BGProcessingTask` (nightly backup while charging).
- Android: WorkManager with `setRequiresCharging(true)` and `NetworkType.UNMETERED` for backups.
- HarmonyOS: `workScheduler` with charging and Wi-Fi conditions.

**Done when:**
- A 5 GB backup reaches Nextcloud within 15 minutes (100 Mbit/s) and can be restored on another platform (SYN-22).
- Folder sync between two devices over WebDAV yields identical documents after 100 random concurrent edits.
- An encrypted backup opens with the official `age` command-line tool and the password.

---

### SYN-20 Library in a cloud folder

**Goal:** keep the library in iCloud Drive, Google Drive, OneDrive or Huawei Drive for people who already pay for that storage. It works, but it isn't live.
**Milestone:** M8

**Behavior**
1. The user picks a cloud storage folder under "Open existing folder" (ORG-01), or picks "iCloud Drive" as location under "New library".
2. Inkstead reads and writes the folder like any other. The system's cloud app handles upload and download.
3. The limitation is stated up front: "Changes from other devices arrive once the cloud app has downloaded them, usually within a few minutes, not live." For live sync the app offers Inkstead Sync, an own server, or LAN.
4. Merging uses the per-device CRDT logs (SYN-03). No write conflicts, since each device writes only its own files in `.inkstead/crdt/`.
5. Conflict copies created by the cloud app (`Biology (conflict).md`, `Biology (1).md`, `Biology-DESKTOP-AB12.md`) are recognized by known name patterns. The core merges their content into the original (three-way, SYN-02) and moves the copy to the trash.
6. A cloud folder plus live sync on the same library works (everything is idempotent) but doubles traffic. The app recommends picking one.

**Settings:**
- Always keep files local (not cloud-only): on.
- Merge conflict copies automatically: on.

**Edge cases:**
- Cloud-only placeholder files: the core requests the download on open or during indexing; the list shows a small cloud while downloading.
- Cloud storage full: the cloud app stops uploading. Inkstead can't always see that, so it shows a generic warning when another device's log hasn't updated in a long time.
- SQLite: never in the cloud folder (cache in private storage, ORG-01).
- Provider doesn't support folder picking (some Android providers lack `ACTION_OPEN_DOCUMENT_TREE`): the app explains and points to WebDAV or live sync (Q-SYN-8).

**Data:** the library folder itself in cloud storage; bookmark or URI permission in private storage.

**Platform notes**
- iPad: iCloud Drive through the ubiquity container `iCloud.app.inkstead` (visible as the "Inkstead" folder in Files); changes tracked with `NSMetadataQuery`; downloads with `startDownloadingUbiquitousItem`. Google Drive, OneDrive and others through their File Provider extension in the folder picker, with `NSFileCoordinator`.
- Android: Google Drive, OneDrive and others through SAF where the provider supports folders. No live notifications, so check on open and every 5 minutes.
- HarmonyOS: Huawei Drive through the system picker where it offers a folder with persistent access; otherwise WebDAV (Q-SYN-8).

**Done when:**
- A library in iCloud Drive used on two iPads and through iCloud for Windows ends up with identical content after 100 edits on different devices, with no leftover conflict copies.
- The "not live" limitation screen appears when a cloud folder is picked (UI test).
- Every supported provider is tested per platform, with results documented in `docs/cloud-providers.md`.

---

### SYN-21 Export

**Goal:** get notes out in common formats: PDF, PNG, markdown, and the whole library as a .zip.
**Milestone:** M1 (notebook to PDF), M8 (everything)

**Behavior**
1. Export from the share menu of a note, a selection or a folder, or via Settings > Library > "Export entire library".
2. Formats:

| Format | For | How |
|---|---|---|
| PDF | notebook, markdown, annotated PDF, whiteboard | ink as vector paths via `krilla` in the core (identical on every platform), template and PDF background kept; markdown through the system web view (for correct fonts and Arabic shaping) |
| PNG | page or selection | `tiny-skia` in the core, 150, 300 or 600 dpi, optional transparent background |
| SVG | ink page | straight from the ink format |
| Markdown | markdown, notebook, annotations | md as is, with attachments; notebook as md with one image per page and optional OCR text |
| .zip | selection, folder, library | streaming `zip` with ZIP64, folder structure kept |
| `.zip.age` | same, encrypted | `age` with password (scrypt) |

3. PDF options: flatten annotations or keep them as editable PDF annotations (`/Ink`, `/Highlight`); page selection; with or without template; layer selection ([01-pen-and-ink.md](01-pen-and-ink.md)).
4. Whole library as .zip: all readable files with folders; optionally `.inkstead/crdt/` ("with full history"); never caches or keys. Includes a `README.txt` explaining the formats.
5. Export runs in the background with progress; the result goes to the share menu or a chosen folder.

**Settings:**
- PDF defaults: flatten annotations (on), show template (on).
- PNG resolution: 300 dpi.
- Include history in .zip: off.

**Edge cases:**
- 1,000-page notebook to PDF: streamed page by page; memory under 300 MB.
- 50 GB library to .zip: streamed to the target; free space is checked first.
- Encrypted note (SYN-23): export requires unlocking and warns that the result is unencrypted unless `.zip.age` is chosen.
- RTL: PDF export of Arabic markdown uses the system web view for correct shaping and direction, with embedded fonts so it renders the same everywhere.

**Data:** no storage; only the exported file.

**Platform notes**
- iPad: markdown to PDF with `WKWebView.createPDF`; share via `ShareLink`/`UIActivityViewController`; save with `fileExporter`.
- Android: markdown to PDF with `WebView.createPrintDocumentAdapter`; share via `Intent.ACTION_SEND` and `FileProvider`; save with `ACTION_CREATE_DOCUMENT`.
- HarmonyOS: markdown to PDF via ArkWeb printing; share via Share Kit; save with `DocumentViewPicker.save`.

**Done when:**
- A notebook exported to PDF on iPad, Android and HarmonyOS gives visually identical pages (pixel comparison after rasterizing, under 0.5 percent difference).
- A 10 GB library exports to .zip within 10 minutes and opens with the built-in zip tool on Windows, macOS and Linux.
- An exported .zip re-imported (SYN-22) gives the same folders and files (hash comparison).

---

### SYN-22 Import and restore from a backup

**Goal:** restore a backup or export, and bring in libraries from other sources.
**Milestone:** M8

**Behavior**
1. Single files, zipped folders, Obsidian vaults and Goodnotes or Notability PDFs: see ORG-15, ORG-16 and ORG-17.
2. Restoring an Inkstead backup (.zip or .zip.age, local or from WebDAV):
   - "As new library": new ID and new keys; lives next to the current one;
   - "Merge into existing library": if the backup contains `.inkstead/crdt/`, the CRDT merges everything (nothing is overwritten); without history it goes file by file through the three-way merge (SYN-02);
   - "Restore one note": pick a note in the backup; it becomes a new version of the current note (ORG-12).
3. Library from another Inkstead account (school to personal, say): imported as a copy with new IDs.
4. Afterwards, a summary as in ORG-15.

**Settings:** same as ORG-15.

**Edge cases:**
- Wrong password for `.zip.age`: a clear message and no partial result.
- Backup from a newer Inkstead (higher schema): import works; documents open read-only until the app is updated.
- Backup with a library ID that already exists: the app asks "Merge" or "As new".

**Data:** new or merged items; `importedFrom: { kind: "backup", at }`.

**Platform notes**
- iPad: `fileImporter` for .zip and .zip.age; WebDAV backups through the core.
- Android: `ACTION_OPEN_DOCUMENT`; WebDAV backups through the core.
- HarmonyOS: `DocumentViewPicker.select`; WebDAV backups through the core.

**Done when:**
- A backup made on iPad and restored on HarmonyOS gives the same library with full history (hash comparison of readable files, same versions).
- Merging a week-old backup into the current library loses no change made after the backup (tested).

---

### SYN-23 Optional per-file encryption

**Goal:** extra protection for sensitive notes (a diary, medical records), on the device itself and in cloud folders or backups too. Saber does this; we use an open format. Locked notebooks (PAG-25) build on this feature, with biometric unlock, and sit behind the app lock (UI-26).
**Milestone:** M8

**Behavior**
1. Context menu "Encrypt" on a note or folder.
2. The user picks a password (or reuses the one already set for encrypted notes). Strength meter via `zxcvbn`; minimum "fair".
3. The core creates a random file key per note and encrypts:
   - the readable file in age format: `Diary.md` becomes `Diary.md.age` (opens with the official `age` tool and the password, so it's an open format);
   - the note's CRDT updates in the log with the same file key (inside the space's normal encryption);
   - no thumbnails (a lock icon instead).
4. Unlock with the password, or biometrics if enabled (the derived key then sits in the system keystore behind biometric access control). After 5 minutes unused (configurable) the note locks again.
5. Live sync and collaboration keep working: other devices and members see the note but need the password to open it.
6. "Remove encryption" turns it back into a normal file.

**Settings:**
- Auto-lock after: 5 minutes (1, 5, 15, 60 minutes, or on close).
- Use biometrics: off.
- Recovery code: chosen when the password is set (off by default); can be made again or removed later.

**Edge cases:**
- Password forgotten without recovery-code recovery: the note can't be opened, by us either. The app says so during setup.
- Quick capture into an encrypted folder: see ORG-14.
- Search: an encrypted note's text is never indexed; its title (the file name, which isn't encrypted) is.
- External change to `Diary.md.age` (with the `age` tool, say): the core decrypts on unlock and merges as in SYN-02.
- Export: see SYN-21.

**Data:** `Name.md.age`, encrypted to the library's age X25519 recipient; the identity is wrapped with the password (and the recovery code) by `age` scrypt, work factor 18, in the synced setting `encryption` and in `.inkstead/keys/`. The note's CRDT records are sealed in the log. Format: [encryption.md](../formats/encryption.md). A notebook keeps its folder `Name.ink/` with every file in it as `<name>.age`.

**Platform notes**
- iPad: biometric access via `SecAccessControlCreateWithFlags(.biometryCurrentSet)`.
- Android: Keystore key with `setUserAuthenticationRequired(true)` and `BiometricPrompt.CryptoObject`.
- HarmonyOS: HUKS key with user authentication (`HUKS_TAG_USER_AUTH_TYPE`) and User Authentication Kit.

**Done when:**
- An encrypted note opens outside Inkstead with `age -d` and the password.
- Without unlocking, no readable content of the note exists anywhere on the device (library, cache, index, thumbnails, log), checked by searching for known words.
- Unlocking takes under 500 ms with biometrics and under 1.5 s with a password (scrypt) on the reference tablets.

---

## F. Collaboration

### SYN-24 Shared libraries and shared notes

**Goal:** work with others in real time on a note, notebook or whole library, across all platforms. Goodnotes and Notability 16.0 offer this within their own ecosystems.
**Milestone:** M8

**Behavior**
1. Sharing a library: library settings > "Share" > invite people (SYN-25). Every member sees the whole library.
2. Sharing one note or notebook: context menu "Share". The core creates a separate space with one item (and its own key). The note moves into that space: the core copies a snapshot of the document into the new space, encrypted with the new key. In your own library the note stays where it was, as a mount of the shared space (manifest field `mount: { spaceId }`).
3. Recipients see shared items under "Shared with me" in the sidebar and can drag them into a folder in their own library (also as a mount).
4. Live collaboration uses the same sync as your own devices (SYN-04). Everyone sees each other's strokes and text within a second, and strokes in progress live (SYN-26).
5. Stop sharing: the owner can stop sharing, and members lose access (key rotation). They keep a read-only copy of the last state, unless the owner chose "no copy when sharing stops" (best effort, see edge cases).
6. On Inkstead Sync the space owner needs Sync Plus; a space holds up to 10 people, and members don't pay (SYN-16). Self-hosted: collaboration works between everyone on the same server, with no member limit. Collaboration across servers (federation) is not in 1.0 (Q-SYN-6).
7. Undo: everyone only undoes their own changes (SYN-01).
8. Who wrote what: "Show authors" colors text and strokes per person (using the client ID to person mapping in the manifest). Version history also shows who made each change.

**Settings:**
- Color per person: automatic, editable.
- Show authors: off.
- Members keep a copy when sharing stops: on.

**Edge cases:**
- Recipient doesn't have Inkstead: the invite link opens a page with download links for all stores; the invite continues after install.
- Recipient is on another server: not possible in 1.0. The app says so and suggests the recipient create a (free) person on the owner's server.
- 20 people on one page at once (self-hosted): works; presence messages are batched (SYN-26).
- Shared note with wikilinks to unshared notes: those links are gray for the recipient ("not shared").
- Attachments (images, PDFs) of a shared note: copied along as blobs into the shared space.
- "No copy when sharing stops" can't be enforced: a member can always take a screenshot or export. The app says so plainly.
- RTL: mixed Arabic and Latin text from different authors stays correct because the CRDT works in logical order.

**Data:**
- A shared space with its own manifest, membership and key.
- In your own library: a manifest item with `mount`.

**Platform notes**
- iPad: invite via `ShareLink` (Messages, Mail, AirDrop).
- Android: invite via `Intent.ACTION_SEND`.
- HarmonyOS: invite via Share Kit (including Huawei Share).

**Done when:**
- Three people (iPad, Android, HarmonyOS) write in the same notebook for 10 minutes: p95 visibility for the others under 1 s, identical final result.
- After sharing stops, a former member can't receive or send any new change (tested).
- Sharing a note and taking it back changes nothing about its content or history (hash comparison).

---

### SYN-25 Roles and invitations

**Goal:** control who can do what in a shared space, and invite people safely.
**Milestone:** M8

**Behavior**
1. Roles:

| Role | Read | Edit | Delete (trash) | Invite and change roles | Delete space |
|---|---|---|---|---|---|
| Owner | yes | yes | yes | yes | yes |
| Admin | yes | yes | yes | yes (not the owner) | no |
| Editor | yes | yes | yes | no | no |
| Reader | yes | no (own highlights stay local) | no | no | no |

2. Inviting:
   - an admin picks a role and creates an invite: a link `https://inkstead.app/i/#<data>` or a QR code. Everything after `#` (server URL, space ID, invite secret) never reaches our web server;
   - the recipient opens the link in Inkstead, picks or creates their person, and sends a request through the server (encrypted with the invite secret) with their identity key and name;
   - the inviter (or another online admin device) sees "Sara wants to join as editor" with a fingerprint, and confirms;
   - the membership log gets a signed entry, and each of Sara's devices gets a keybox. Sara's device list is signed by her identity key, so the inviter knows which devices are hers.
3. Invite without confirmation: option "Anyone with the link can join as reader", with an expiry (default 7 days) and a max number of users. Useful for a class.
4. Changing a role or removing someone: a signed entry in the membership log; removal triggers key rotation (as in SYN-08).
5. Enforcement: the server reads the signed membership (roles and public keys are visible to it, names are not) and rejects updates from readers. Every client checks this too, using the role that applied at the time of the message.

**Settings:**
- Default role for invites: editor.
- Invites expire after: 7 days.
- Require confirmation: on.

**Edge cases:**
- Two admins change someone's role at the same time: the membership log is not a CRDT but a linear log with sequence numbers, and the server only accepts an entry that references the latest one. The second admin gets "Membership changed in the meantime" and sees the new state.
- Owner leaves the space: must name another owner first.
- Admin loses all devices: their recovery code restores their person and so their role.
- Reader highlights: stay local in a private layer (their own profile space), not in the shared space.

**Data:** `membership` log (signed, on the server and in the space); `members` table on the server; keyboxes.

**Platform notes**
- iPad: the invite link opens the app via Universal Links (`applinks:inkstead.app`).
- Android: via App Links (`autoVerify` with `assetlinks.json`).
- HarmonyOS: via App Linking (domain verification in AppGallery Connect).

**Done when:**
- A reader can't get any change into the shared space, even with a modified client (tested with a deliberately malicious client).
- From opening an invite to the shared note on screen: under 30 s.
- The fragment after `#` appears in no server log (tested).

---

### SYN-26 Cursors and presence

**Goal:** see who's looking and where someone is writing, so collaboration feels natural.
**Milestone:** M8 (collaboration); the channel itself in M2b (strokes in progress, continue where you left off)

**Behavior**
1. Each device sends ephemeral presence messages (based on `yrs::sync::Awareness`), encrypted with the space's `aw` key:
   `{ person, name, color, device, itemId, page, cursor, selection, viewport, tool, activeStroke }`.
2. Rate: on change, at most 20 per second; strokes in progress every 33 ms as point deltas. No message for 30 s means the person has left.
3. On screen:
   - top of the note: avatars with initials or photo of who's there;
   - markdown: a colored cursor with name label, selections as colored highlights;
   - notebook: a colored dot with name where the other person's pen is (hover included), and their stroke in progress as a semi-transparent line;
   - page overview: avatars per page;
   - "Follow": tap someone's avatar and your screen follows their page and viewport (handy when explaining).
4. A person's own devices don't show up as separate people; they do appear in sync status.

**Settings:**
- Show my presence: on (off = "invisible"; your edits are still visible, of course).
- Show others' cursors: on.
- Show name labels: on.

**Edge cases:**
- Many participants (over 20): only the 20 most active get a cursor; the rest are counted in a "+12" avatar.
- Different screen sizes: viewports are in page coordinates, so following scales correctly.
- Bad connection: presence drops first (it's never fetched later or stored); edits don't.
- RTL: name labels sit on the side of the writing direction; cursors in Arabic text follow the logical position.

**Data:** nothing stored; memory only. The server forwards without storing.

**Platform notes**
- iPad: cursors as a layer above the editor (`UIView` or SwiftUI overlay); Apple Pencil hover position (iPad Pro) is sent with `hover: true`.
- Android: Compose overlay; hover via the pen's `MotionEvent.ACTION_HOVER_MOVE`.
- HarmonyOS: ArkUI overlay; hover via Pen Kit's pen hover event where available.

**Done when:**
- Another person's cursor lands in the right spot within 300 ms (p95) under the same network conditions as SYN-04.
- Another person's stroke in progress is visible with under 300 ms lag (p95).
- With 20 participants on one page, your own ink latency doesn't change (measured on the reference tablets, deviation under 1 ms).

---

## H. Free sync through your own cloud

### SYN-29 Free sync through your own cloud storage

**Goal:** let anyone sync between iPad, Android and HarmonyOS for free by using storage they already have: Google Drive, OneDrive or Dropbox. Changes arrive within a few seconds and never create conflict copies. Inkstead Sync stays the paid option for sub-second sync and collaboration.
**Milestone:** M2b (Google Drive and Dropbox), M8 (OneDrive, iCloud between Apple devices)

This is different from SYN-20. SYN-20 puts the whole library in a folder that the provider's own app syncs file by file. SYN-29 talks to the provider's API directly and only exchanges the same small encrypted operation batches the sync server would relay (SYN-04). The provider is just a dumb mailbox.

**Behavior**
1. In Settings > Sync and devices the user picks "Use my Google Drive", "Use my OneDrive" or "Use my Dropbox" and signs in through the system browser (OAuth with PKCE).
2. Inkstead creates one app folder and writes nothing outside it:
   - Google Drive: `drive.file` scope plus the app data folder. No access to the user's other files.
   - OneDrive: `Files.ReadWrite.AppFolder` (the `Apps/Inkstead` folder).
   - Dropbox: app folder access type.
3. Layout inside the app folder, per library:
   - `log/<device-id>/<seq>.bin`: encrypted operation batches, written only by that device. One writer per file means no write conflicts.
   - `snap/<doc-id>/<version>.bin`: encrypted compacted snapshots (SYN-03).
   - `blob/<sha256>`: encrypted attachments, audio and PDFs (SYN-18).
   - `keys.bin`: the library key table, encrypted per device (SYN-07).
4. Each device polls for new log files: every 3 seconds while a note is open and the app is in the foreground, every 30 seconds otherwise, and on resume. Where the provider has a cheap change feed it is used (Drive `changes.list` with a page token, OneDrive delta query, Dropbox `list_folder/longpoll`). Dropbox long-poll gives near-instant delivery without a server.
5. New batches are decrypted and applied in the core exactly like batches from the sync server. The readable files in the library update as usual (SYN-02).
6. Pairing a new device works the same as with the server (SYN-06): scan the QR code on an existing device, then sign in to the same cloud account on the new one. The QR code carries the library key; the cloud account only stores ciphertext.
7. Compaction: a device that has seen every other device's log up to a point writes a snapshot and marks older logs as safe to delete. Logs older than 30 days and covered by a snapshot are deleted to keep storage small.
8. iCloud is offered only when every paired device is an Apple device, using CloudKit private database records with the same layout. As soon as an Android or HarmonyOS device joins, the app asks the user to move to Google Drive, OneDrive, Dropbox, a server, or Inkstead Sync.

**Settings:**
- Provider: none, Google Drive, OneDrive, Dropbox, iCloud (Apple-only libraries).
- Sync attachments and audio: Wi-Fi only (default), always, never.
- Poll interval while editing: 3 s (default), 10 s, 30 s.

**Edge cases:**
- Rate limits or quota errors: back off exponentially and show "Syncing slower than usual" in the sync status (SYN-12). Nothing is lost; batches queue locally.
- Cloud storage full: uploads stop, the app shows the provider's storage page link, local editing continues.
- Token revoked or password changed: one prompt to sign in again; queued batches upload afterwards.
- User deletes the app folder by hand: devices notice the missing `keys.bin`, stop, and offer to re-upload from local state.
- Two devices on different cloud accounts: they simply don't see each other. The pairing screen shows which account each device uses.
- Switching provider or moving to Inkstead Sync: the full state is re-uploaded to the new target from any up-to-date device (SYN-27 covers the same move between servers).
- Offline for weeks: on reconnect the device downloads the latest snapshot plus newer logs, then merges (SYN-05).

**Data:** only ciphertext in the user's cloud. The provider can see file counts, sizes and timestamps, not content or file names (document IDs are blinded, SYN-07). OAuth refresh tokens live in the Keychain, Android Keystore or HarmonyOS HUKS.

**Platform notes**
- iPad: `ASWebAuthenticationSession` for sign-in; background refresh through `BGAppRefreshTask` (best effort). CloudKit for Apple-only libraries.
- Android: Custom Tabs for sign-in, `WorkManager` for background polling with a 15-minute minimum. Works on every Android device (one build for every store, PLT-03), since it uses plain HTTPS and no Google Play services.
- HarmonyOS: sign-in through the system browser; Google services may be unreachable in some regions, so OneDrive and Dropbox are listed first there. Background work through `WorkScheduler`.
- Core: one `CloudMailbox` trait in Rust with an implementation per provider (Drive v3, Microsoft Graph, Dropbox v2), shared by all three apps.

**Cost:** free for users beyond their own storage, and free for the project: no server traffic, no hosting. Google requires an OAuth consent screen review for `drive.file`, which is a non-restricted scope and needs no paid security assessment. Microsoft and Dropbox app registration is free.

**Done when:**
- A stroke written on an iPad appears on an Android tablet through each provider within 5 seconds (median over 100 strokes) while both have the note open.
- 1,000 edits on three devices, two of them offline for part of the test, end with identical libraries and no conflict copies.
- The app never reads or lists files outside its app folder (verified by the granted scopes).
- Storage used in the user's cloud stays under 1.5 times the size of the library after compaction.

---

## G. Other

### SYN-27 Moving between servers

**Goal:** switch freely between Inkstead Sync, your own server and LAN only, without losing anything. No lock-in.
**Milestone:** M8

**Behavior**
1. Settings > Sync and devices > "Move to another server".
2. The user picks the new server (Inkstead Sync, own URL or QR) and signs in.
3. The device creates the person, spaces and keyboxes on the new server (same keys, same IDs) and uploads everything from local state: snapshots in bundles and all blobs.
4. The profile records the new server; the person's other devices see that and switch automatically (they already have the keys).
5. Shared spaces move only if the user owns them; members get an invite to the new server.
6. Then the app asks: "Delete data from the old server?" (default yes).

**Settings:** nothing extra.

**Edge cases:**
- Old server unreachable (cancelled, broken): no problem; the new server gets everything from local state.
- Not everything is offline locally (phone): the app first downloads everything from the old server if it's reachable; otherwise it warns which blobs are missing.
- Interrupted halfway: resumes; uploads are idempotent.

**Data:** the profile document `libraries` gets the new server address per space.

**Platform notes**
- iPad: same; large uploads via a background `URLSession` (SYN-18).
- Android: same; foreground notification with progress while moving.
- HarmonyOS: same; `continuousTask` for data transfer while moving.

**Done when:**
- Moving a 5 GB library from Inkstead Sync to an own server finishes within 15 minutes (100 Mbit/s), and all of the person's devices switch over automatically within 1 minute.
- After the move, version history and shared spaces (where owner) are complete.

---

### SYN-28 Privacy and metadata

**Goal:** know as little as possible about users, and be honest about what the server does see. Local first.
**Milestone:** M2b (design), M9 (audit and documentation)

**Behavior**
1. What the server sees and doesn't see:

| Server sees | Server doesn't see |
|---|---|
| IP address and connection times | Names of notes, folders, libraries |
| Number of spaces, documents (blinded) and blobs | Content, text, ink, tags, properties |
| Sizes (rounded to 256 bytes, blobs to 4 MiB chunks) | Which note a message is about |
| Device public keys, roles in shared spaces | Names of people and devices (encrypted) |
| Hosted: account ID, email (optional), subscription | Searches, OCR, transcripts |

2. No tracking and no analytics. No analytics SDKs, no advertising IDs. Crash reports only with consent, without content, through a self-hosted open source crash service (GlitchTip, for example), and they can be turned off.
3. Hosted server logs: only error codes, times and hashed device IDs, kept 14 days. No IP addresses in long-term logs.
4. GDPR: hosted data stays in the EU (EU data centers, data processing agreements with the hosting provider). "Download my data" returns all account data as JSON; "Delete everything" is in SYN-16.
5. Transparency: the hosted service runs exactly the open source server (with the `hosted` feature). Every release lists the image digest, and the status and transparency page shows which version is running.
6. On the device: keys only in the system keystore; caches excluded from system backups; the app asks only for permissions a feature needs at that moment (camera when pairing, local network for LAN sync, microphone when recording).

**Settings:**
- Send crash reports: off (asked at the first crash).
- Privacy overview: Settings > Privacy shows this table and, per feature, which data goes where.

**Edge cases:**
- Government data request to the hosted service: we can only hand over encrypted data and the metadata in the table. A transparency report is published yearly.
- Users who want to hide metadata too: self-host behind Tor or a VPN, use LAN only, or WebDAV with encrypted backups.

**Data:** see the table; privacy policy in `docs/privacy.md` and on the website, in Dutch, English and Arabic.

**Platform notes**
- iPad: privacy manifest (`PrivacyInfo.xcprivacy`) listing the APIs used and "no tracking"; App Store privacy label: no data linked to identity, except email and purchases for Inkstead Sync.
- Android: Google Play data safety form; F-Droid with no anti-features (no Google services in that build).
- HarmonyOS: AppGallery privacy statement; permissions in `module.json5` with reasons.

**Done when:**
- An external audit (the same one as SYN-07) confirms the table.
- A network analysis of the app (mitmproxy, 1 hour of use) shows no connections to anyone other than the chosen server, the store, and (with consent) the crash service.
- The privacy labels in all three stores match `docs/privacy.md`.

---

## Sequence diagrams

### Pairing a new device (SYN-06)

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant A as iPad (paired)
    participant S as inkstead-sync
    participant B as Galaxy Tab (new)

    U->>A: Add device
    A->>A: create pair ID and pairing secret (valid 5 min)
    A->>S: open pairing endpoint /v1/pair/pair-id
    A-->>U: shows QR code (server, pair ID, secret, fingerprint)
    U->>B: scans QR code
    B->>S: open pairing endpoint /v1/pair/pair-id
    Note over A,B: both derive a key from the pairing secret. S only sees ciphertext
    B->>A: public keys, name, platform (encrypted)
    A-->>U: Add Galaxy Tab? code 482 913
    B-->>U: code 482 913
    U->>A: confirms
    A->>A: update and sign device list
    A->>A: create keyboxes for profile and libraries (crypto_box_seal)
    A->>S: signed device list and keyboxes
    A->>B: confirmation plus keyboxes (encrypted)
    S-->>S: close pairing endpoint
    B->>S: authenticate with own key (sign challenge)
    S-->>B: Welcome
    B->>S: Subscribe profile and libraries from seq 0
    S-->>B: snapshots in bundles (manifest and recent first)
    B-->>U: library usable (rest arrives in background)
```

### Live edit: a stroke from iPad to Android (SYN-04)

```mermaid
sequenceDiagram
    autonumber
    participant P as Pen and UI (iPad)
    participant KA as core iPad
    participant S as inkstead-sync
    participant KB as core Android
    participant UB as UI Android

    P->>KA: pen down, points
    loop every 33 ms while writing
        KA->>S: Awareness with stroke in progress (encrypted)
        S->>KB: forward, don't store
        KB->>UB: draw provisional stroke
    end
    P->>KA: pen up
    KA->>KA: Yrs transaction: strokes.insert(id, d, style, xf, z)
    KA->>KA: update v2, zstd, pad, encrypt, sign
    KA->>KA: write log and outbox
    KA->>S: Push(clientMsgId, docTag, ciphertext)
    S->>S: assign seq, group commit
    S-->>KA: Ack(clientMsgId, seq)
    S->>KB: Entries(seq, envelope)
    KB->>KB: verify signature and role, decrypt
    KB->>KB: apply update (origin remote)
    KB->>UB: final stroke replaces provisional one
    KB->>KB: write p012.inkj after 1 s
    Note over P,UB: target p95 under 1 s from pen up to visible, typically 200 to 400 ms
```

### Offline merge: two devices edit the same note offline (SYN-05)

```mermaid
sequenceDiagram
    autonumber
    participant A as iPad (offline)
    participant S as inkstead-sync
    participant H as MatePad (offline)

    Note over A,H: both have note Biology at state v10
    A->>A: edit paragraph 2, move a stroke (outbox: 40 updates)
    H->>H: edit paragraph 5, recolor the same stroke (outbox: 25 updates)
    Note over A: connection back
    A->>A: merge outbox per document (merge_updates_v2)
    A->>S: Subscribe from last_seq
    S-->>A: nothing new
    A->>S: Push merged update
    S-->>A: Ack seq 101
    Note over H: connection back
    H->>S: Subscribe from last_seq
    S-->>H: Entries seq 101 (iPad changes)
    H->>H: apply: Yrs merges
    H->>H: rules: move and recolor both apply, both paragraphs kept
    H->>S: Push own merged update
    S-->>H: Ack seq 102
    S->>A: Entries seq 102
    A->>A: apply
    Note over A,H: both have identical state v12 with all changes
    A-->>A: notice Merged with MatePad: 1 note updated
    H-->>H: version marker Merged (ORG-12)
```

---

## Decisions

**Q-SYN-1 What prices and limits do we use for Inkstead Sync?**
Decision: two plans plus a supporter option (SYN-16). Sync: €3.99/month or €34.99/year, 100 GB. Sync Plus: €7.99/month or €69.99/year, 500 GB, real-time collaboration with up to 10 people per space. Supporter: €9.99, €19.99 or €49.99 a year, unlocks nothing. Members of a shared space don't pay. No device limits. Same prices in every store and on the web. After VAT, store commission and payment fees this leaves enough margin to run the service properly, and free sync (SYN-29) means nobody is forced to pay.

**Q-SYN-2 Is an email address required for the hosted service?**
Decision: no for store payments, yes for web payments. Sign-in always uses device keys and QR pairing, never a password.

**Q-SYN-3 Do we offer content-free push for background sync, including for self-hosters?**
APNs and Push Kit require our own certificates, which a self-hosted server can't have.
Decision: yes. A small push gateway (`push.inkstead.app`) that only relays "something new in space X", with no content. Opt-in for self-hosters (`push_gateway = true`). On Android, UnifiedPush as well for builds without Google services.

**Q-SYN-4 Must the user confirm the recovery code during setup?**
Decision: yes, by typing back two groups. Skipping only after an explicit warning, with reminders after 7 days and after pairing a second device.

**Q-SYN-5 One server codebase for SQLite and PostgreSQL?**
Decision: yes, with `sqlx` and a shared test suite. SQLite as the self-hosting default (one file, nothing to manage), PostgreSQL for the hosted service and large installs.

**Q-SYN-6 Is cross-server collaboration (federation) in 1.0?**
Decision: no. The protocol leaves room for it (person IDs include the server, messages are already end-to-end encrypted and signed). Federation after 1.0.

**Q-SYN-7 Do we sync a vault's `.obsidian/` folder?**
Decision: yes, by default, as normal files (blobs and text), except `workspace*.json`, `cache` and `.obsidian/plugins/*/data.json`, which may contain secrets. Configurable through `.inksteadignore`.

**Q-SYN-8 Do we integrate Google Drive, OneDrive and Dropbox through their APIs?**
Decision: yes, as free sync (SYN-29). The system-picker folder from SYN-20 stays available for people who want their notes as plain files in their own cloud.

**Q-SYN-9 What license does the sync server get?**
Decision: AGPL-3.0 for `sync-server/`, so nobody can run a closed hosted copy without sharing the source. The core and apps are GPL-3.0-or-later with an app store additional permission (see [decisions.md](decisions.md)). The protocol (`docs/sync-protocol.md`) under CC BY 4.0, so servers under other licenses are possible.

**Q-SYN-10 Do members of a shared space pay?**
Decision: no. Members without a subscription join for free; storage counts toward the owner. That makes sharing with classmates easy and gives owners a reason to subscribe.

**Q-SYN-11 How long do we keep data after cancellation?**
Decision: 30 days read-only plus 60 days stored, 90 days in total, with notices at 30, 7 and 1 day(s). Local data always stays.

**Q-SYN-12 Do we accept that the server sees the number of documents and their (blinded) activity?**
Hiding it completely is possible (everything in one stream per space), but then the server can't compact per document and the log grows without bound.
Decision: yes, accept it and document it honestly (SYN-28). Round sizes to leak less.

**Q-SYN-13 Which web payment provider do we use?**
Decision: Paddle as merchant of record. It handles VAT and sales tax in every country, which a small team can't do by hand. Mollie stays as a fallback for Benelux-only payment methods. Only show web payment in the app where store rules allow it.

**Q-SYN-14 How many devices does a plan allow?**
Decision: no device limit on any plan. Device limits annoy people who own a tablet, a phone and a laptop.
