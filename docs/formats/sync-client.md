# Sync client, version 1

How `inkstead-core` syncs a library through an `inkstead-sync` server (SYN-04 to SYN-12, SYN-18, SYN-28): what a device keeps, what it sends, and how changes reach the folder. The wire protocol and the server are described in [../sync-protocol.md](../sync-protocol.md); this document covers the client side as written in `core/crates/inkstead-core/src/sync/` and `remote.rs`. The library folder itself is described in [library-format.md](library-format.md).

## What syncs

A library is one space on the server. Every CRDT document of the library syncs: the `manifest` (folder tree), `settings` (pen box, synced settings, positions), `book:<id>` (notebooks), `page:<id>` (pages) and `md:<item id>` (notes). Other files (images, PDFs, ...) sync as encrypted blobs. The readable files (`.md`, `book.json`, `.inkj`, `.svg`) are written from the documents on each device; they never travel.

Not synced: `.inkstead/local/`, `.inkstead/crdt/` (each device keeps its own log), the trash folder (each device moves items in and out as the manifest says), the search index and the cache.

## What a device keeps

Everything lives in app-private storage, `<app_data_dir>/libraries/<library id>/`, never in the library:

| File | Content |
|---|---|
| `crdt-cache.sqlite` | the cache (see [library-format.md](library-format.md#app-private-cache)), including the outbox and the server position |
| `sync.json` | the keys, file mode 0600 (below) |
| `blobs/<blob id>` | downloaded file contents waiting to be written into the folder |

`sync.json`:

| Field | Meaning |
|---|---|
| `shared.server_url` | the server, without a trailing `/` |
| `shared.identity_seed` | seed of the person's Ed25519 identity key (base64url) |
| `shared.space_id` | the library's space on the server |
| `shared.library_id`, `shared.library_name` | from `library.json` |
| `shared.keys` | library key per epoch (base64url, 32 bytes) |
| `shared.recovery_secret` | the 28 bytes behind the recovery code |
| `device_seed`, `box_seed` | this device's Ed25519 and X25519 seeds |
| `device_name`, `platform` | as passed to `enable_sync`, `join_library` or `recover_library` |
| `registered` | false until the first device's registration went through |
| `invite` | an invite token until registration |
| `created_ms` | when sync was turned on |

Moving the seeds into the platform keychain (Keychain, Android Keystore, HUKS) is still open.

## Keys and encryption

All with libsodium primitives through the `dryoc` crate.

- **Device key** (Ed25519) signs envelopes, device tokens and challenges. **Box key** (X25519) receives keyboxes (`crypto_box_seal`). The device id shown to the apps is the base64url device public key.
- **Identity key** (Ed25519) of the person signs the device list. The person id is its public key. Every device of the person holds the identity seed (it travels in the pairing channel and in the recovery bundle), so any device can add or remove devices.
- **Library key**, 32 random bytes per epoch. Subkeys: `crypto_kdf_derive_from_key(key, id, "inkstlk1")` with 1 `doc`, 2 `blob`, 3 `bid` (blob ids), 4 `tag`, 5 `aw` (awareness, unused), 6 `name`. The `tag` and `bid` keys always come from the first epoch, so document tags and blob ids stay the same after a key change.
- **Document tag**: the first 16 bytes of BLAKE2b-256 keyed with the tag key over the document id. The server sees only tags.
- **Update payload**: `u32 BE length ‖ (version 1, flags (1 = zstd), u16 BE document id length, document id, Yrs v2 update)`, the inner part zstd-compressed when above 1 KiB, zero-padded to a multiple of 256 bytes. Encrypted with XChaCha20-Poly1305 under the `doc` subkey of the current epoch, a random 24-byte nonce in the envelope, and the envelope's associated data (`envelope_aad` in `proto/src/signing.rs`). After decrypting, the client checks that the tag matches the document id inside.
- **Device names** in the device list: JSON `{"name", "platform"}` encrypted with a key derived from the identity seed (`crypto_kdf`, context `inkstpm1`, id 1) and associated data `inkstead-device-meta-v1`. The server never sees names.

The log on disk stores v1 updates; the client converts to v2 for the wire and back.

## Turning sync on (first device)

`enable_sync(server_url, device_name, platform)`:

1. Checks the address: `https://`, or `http://` only for loopback, private and link-local addresses and `.local` names. An invite link (`inkstead://server?u=...&t=...`, or `https://host/...?invite=...`, whose origin is the server) is split into the server and the token.
2. Makes the identity, device and box seeds, a space id, the first library key (epoch 1) and a recovery secret, and writes `sync.json`.
3. Puts every document's full state in the outbox and starts the engine, then returns. The engine registers in the background: the person with the signed first device-list entry (with the invite when given), the space, this device's keybox, and the recovery bundle. A failure shows in `sync_status().message` and is retried.

`disable_sync()` stops the engine and deletes `sync.json`. The files and the log stay. Turning it on again makes a new space.

## The engine

One per library, on a tokio runtime the core owns (four worker threads named `inkstead-sync`). App calls return at once; only `join_library` and `recover_library` wait.

- **Connection**: WebSocket `/v1/sync` with `TCP_NODELAY`, `Hello`, `Challenge`, `Auth` (device signature), `Welcome`, then `Subscribe` from the stored position. A lost connection is retried after 0.25 s, doubling to 2 s during the first minute of an outage and to 30 s after that, with jitter; at once after `set_online(true)`, `resume()` or `sync_now()`. A ping goes out every 25 s. A connection is taken for dead and opened again when nothing at all came from the server for 60 s, or for 15 s while a sent change waits for its acknowledgement (a network that dropped the connection without closing it).
- **Sending**: a local change is appended to the log and to the outbox in the same step, which wakes the sealer. The sealer waits 30 ms for more, merges the unsent updates of each document into one and seals them (below); the connection sends them at once as `Push` (or `PushBundle` up to 1 MiB) with a `client_msg_id` from a counter in the cache. Up to 512 messages are in flight. A row leaves the outbox when the server acknowledges its message. After a reconnect every unacknowledged row is sent again with the same `client_msg_id`, which the server deduplicates.
- **Receiving**: `Entries` are checked (signature of a device in the verified device list, epoch key known, tag), decrypted and converted to v1, then applied as one batch (below). The position (`through_seq`) is stored after the batch is in the log. A sender the list does not know makes the engine fetch the list once; entries from a device still not in it are skipped. An unknown epoch makes it fetch the keyboxes once.
- **Keys**: a `SpaceInfo` with a newer `key_epoch` makes the engine fetch and open its keyboxes.
- **Devices**: `DevicesChanged` makes it fetch the device list and check the chain of identity signatures. `devices()` answers from the last checked list.
- **Removed**: a `Revoked` message, or a close with code 4003, stops the engine with state `Error` and the message "This device was removed from sync on another device."

## Applying changes from other devices

For each batch (`remote.rs`):

1. The updates are appended to this device's log first (so a crash loses nothing), with origin `remote`.
2. `manifest` and `settings` updates are applied to the loaded documents. Then the tree is written to disk (see [library-format.md](library-format.md#manifest)): new folders, moves, renames, trash and restore, deletes, and new items written from their documents. The observer hears `Tree`; `settings` gives `Settings`, and `Handoff` when positions changed.
3. Note updates: an open note queues them and the observer hears `Document` with the note's path; the app calls `take_remote_edits()`, which applies them and returns the text edits (UTF-16), so the text view keeps its cursor. A closed note's file is rewritten from its document.
4. Notebook and page updates: an open notebook applies `book:` updates at once; an open page editor queues `page:` updates and the app calls `take_remote_change()` for what to redraw. Closed pages' `.inkj` and `.svg` are rewritten.

Documents whose open object has not taken its updates yet are written when the app pauses or the object closes. The tree lock is held while the disk is changed, so local operations and remote changes never interleave. Large files (above 1 MiB) are not copied while the lock is held: an arrived blob, or an imported file, is first copied under a hidden temporary name next to its place (`.<name>.<random>.inkstead-tmp`, which folder scans skip) and only renamed under the lock, so changes from other devices never wait behind a long copy.

## Offline and merging (SYN-05)

Changes made offline wait in the outbox (it survives restarts) and go out on the next connection. All merges are CRDT merges of the Yrs documents. Rules that need more than that:

- Rename on one device and move on another: both apply (separate keys).
- Two renames: one name wins everywhere (Yrs map rule).
- Same name in one folder: the later item gets ` (2)` on disk.
- Move cycle: the item with the latest `moved` time goes to the root.
- Edit against delete: an item whose documents moved past `trashedSv` comes back from the trash, with its content.
- A file changed outside Inkstead while offline is read in on open or `resume()` and merged three ways for notes.

## Status (SYN-12)

`sync_status()` gives `state` (`Off`, `Connecting`, `Online`, `Offline`, `Error`), the server, `pending` (outbox rows), `last_synced_ms` (when this device last caught up with the server; kept in the cache key `sync_last_synced`), `device_count` and `message` (what went wrong, in English). Every change of these fires `Status`.

## Adding a device (SYN-06)

`pairing_offer()` on a syncing device makes a 160-bit code, valid 5 minutes:

- typed form: 8 groups of 4 Crockford base32 characters (`code`);
- QR form: `inkstead://pair?v=1&s=<server, percent-encoded>&p=<pair id>&k=<secret>&f=<first 8 bytes of BLAKE3 of the device key>` (base64url), where pair id = first 16 bytes of `BLAKE3.derive_key("inkstead pair id v1", code)` and secret = `BLAKE3.derive_key("inkstead pair secret v1", code)`.

Both devices connect to the server relay `/v1/pair/<pair id>` and exchange frames encrypted with `crypto_kdf(secret, 1, "inkpair1")`. The new device sends `PairRequest` (device key, box key, name, platform). The offering device appends an `ADD` entry to the device list, puts a keybox for every epoch, and answers `PairAccept` with the sealed keys and the shared part of `sync.json` without keys. The new device then writes `sync.json`, fills the empty `target_dir` from the server (folder tree first) and returns the opened library; content keeps arriving in the background.

Deviation from the brief: the offering device accepts the first device that knows the secret, without a 6-digit confirmation on both screens; the app contract has no call for it. If one is added later it goes in `PairingOffer.confirm_code`.

## Removing a device and recovery (SYN-08)

`revoke_device(id)` (not this device) appends a `REMOVE` entry, makes the next epoch's library key, puts keyboxes for the remaining devices, and uploads a new recovery bundle. Updates are encrypted with the new key from then on; the removed device can still read what it already had.

The recovery code is 28 random bytes and a 2-byte BLAKE3 checksum, shown as 12 groups of 4 Crockford base32 characters (`O` reads as `0`, `I` and `L` as `1`; case, spaces and `-` are ignored). Recovery id = `BLAKE3.derive_key("inkstead recovery id v1", secret)`, recovery key = `BLAKE3.derive_key("inkstead recovery key v1", secret)`. The bundle at `/v1/recovery/<id>` is the shared part of `sync.json` as JSON, encrypted with the recovery key (XChaCha20-Poly1305, associated data `inkstead-recovery-v1`). `recover_library(code, server_url, ...)` downloads and opens it, registers the new device with the identity key, and fills `target_dir` as a join does. The code is kept in `sync.json`, so `recovery_code()` can show it again.

Deviation: the code carries 224 bits of secret (the brief says 256) so it fits in 12 groups with a checksum.

## Files (SYN-18)

Files that are not CRDT documents (PDFs, EPUBs, images, anything else) travel as blobs over every transport: the server, the LAN and cloud folders. Code: `sync/blobs.rs`, `sync/lan/files.rs`, `sync/cloud/files.rs`.

- **Blob id.** Keyed BLAKE3 (`bid` subkey of the first epoch) of the content, lowercase hex. The same file has the same id on every device and every transport.
- **Reference first.** A device computes the id from the file and sets the manifest entry's `blob: {id, size}` at once, with no transport involved (before M3 part 2 this waited for a server upload). A blob pass runs when sync starts, after local changes, after changes from other devices and every 20 seconds; it gives every file item without a reference one. That includes items imported before sync was on or by an older build. Files above 256 MiB get no reference and do not sync.
- **Files that change.** A PDF saved again or a picture edited in another app gets a new reference, `{id, size, was}`: `was` lists the ids of the contents it came after, newest first, at most 32. Each device keeps in its app data (`files.json`) the content it last held per file (`sync/files.rs`), which tells three cases apart. The file changed here: it gets a new reference after the old one. The reference moved on: the blob is fetched, and it replaces the file when the bytes on disk are in `was` or were never this device's own change; the apps hear a `Document` change. Both changed: the bytes here are first saved next to the file as a conflict copy (`Notes (conflict iPad 2026-10-31 1405).pdf`), an item of its own that syncs, and then the file is replaced. The bytes on disk are hashed right before they are replaced, so a change the library has not read in yet also ends up in a conflict copy. A device without a record (just updated) treats its bytes as its own change unless `was` lists them, also when they are what the manifest names and did not come from another device. An older build takes a reference away before it makes a new one, so a device waits 10 minutes for that new one before it names what it has itself. Ids are made per sync space: starting a new one takes the references of the files and pictures on that device away, and they get new ones. When the content a reference names has not come for 3 days while the file has a change of this device, the change gets a reference that does not list that content, so a device that has it after all keeps it as a conflict copy. In a cloud folder library the provider brings the new file, so nothing is replaced there. Older builds ignore `was` and keep the old bytes, as before.
- **Sealed form.** `u32 BE epoch ‖ nonce ‖ XChaCha20-Poly1305(content)` with the `blob` subkey of that epoch and the 32-byte blob id as associated data. The nonce is the first 24 bytes of `BLAKE3-keyed(blob subkey, "inkstead-blob-nonce-v1" ‖ blob id)`. Sealing is deterministic within an epoch, so a download that stopped halfway goes on from its offset, from the same or another device. The nonce is derived from the content's keyed hash, so it is only ever reused with the same message.
- **Wanting.** A device wants a blob when the manifest names it, the library file is missing or older (see *Files that change*) and `blobs/<id>` (in the app data folder) is not there. Each blob is downloaded through one transport at a time; whichever has it first wins, and a blob that arrived is not fetched again. Downloads in parts are kept in `blobs/<id>.part` (sealed bytes so far) and `blobs/<id>.part.json` (`{"v":1,"total"}`) until complete. Then the blob is decrypted, its id checked against the keyed hash, the plaintext kept as `blobs/<id>` and the tree written (PDF and EPUB companions appear as in [annotation-format.md](annotation-format.md)).
- **Notebook assets.** Pictures and sticker art in `Name.ink/assets/` (PAG-17, PAG-18) are blobs too. Their references sit on the notebook's manifest entry, one field per asset, `asset:assets/<hash>.<ext>` = `{id, size}`, so two devices adding different pictures never overwrite each other's (older builds keep fields they do not know). The blob pass gives every asset file on disk without a reference one. A device wants an asset whose file is missing from the notebook; when the blob has arrived it is copied into `Name.ink/assets/` and the apps hear a `Document` change for the notebook path, so the gray box of a missing picture turns into the picture on the open page. The same picture in two notebooks is one blob, downloaded once. Recordings in `Name.ink/audio/` (M5) travel the same way, as `asset:audio/r_<ULID>.m4a` (or `.aac`); their metadata comes with the notebook document. A recording in the trash has `{gone: <Unix ms>}` in that field instead of a reference, so no device gives it a new one or fetches it, until it is restored. See [audio-format.md](audio-format.md#sync).
- **Recognized text (M5).** The derived files of [recognition-format.md](recognition-format.md) are blobs too: `p-<ULID>.text.json` and `assets/<asset>.ocr.json` on the notebook's entry, and `X.pdf.ocr.json` on the entry of the file `X.pdf`, each as a field `derived:<name>` = `{id, size}` with the name relative to the folder that holds it. Unlike an asset, a derived file changes when its page is recognized again, and its new content replaces the reference. Each device keeps in its app data (`derived.json`) the blob it last agreed on per file. A file whose content differs from that gets a new reference; a reference that moved on while the file stayed as agreed is fetched and put in place, and the apps hear a `Document` change for the item. When both changed, the device's own result wins. `X.<ext>.ocr.json` is hidden from listings like the other companions of a file.
- **Transcripts (M5).** The transcripts of [transcript-format.md](transcript-format.md) are derived files the same way: `audio/r_<ULID>.vtt` and `audio/r_<ULID>.transcript.json` on the notebook's entry, and `X.vtt` and `X.transcript.json` on the entry of the audio file `X.m4a` (a voice note). A device that transcribed a recording sends the result, so others do not redo the work. They are hidden from listings next to their audio file.
- **Server.** Every blob a device has (library file or `blobs/`, its hash checked when read) is uploaded once: `HEAD /v1/spaces/<space>/blobs/<id>` first, and `PUT` with `Upload-Length` when the server lacks it. Store key `blob_srv:<id>` remembers it. So devices that only use the server get files that reached this device over the LAN or a cloud folder. A wanted blob the server does not have yet (its device is often still uploading it) is asked for again after 2 seconds, then after twice as long each time up to 60 seconds. An upload that fails is tried again after 30 seconds; the other uploads and the downloads go on. Downloads are checked and kept off the async threads.
- **LAN.** Pulled part by part from a connected peer (256 KiB of sealed bytes per message, so a change sent meanwhile waits behind one small part at most); see [lan-sync.md](lan-sync.md#files).
- **Cloud folders.** Stored in parts under `<space>/blobs/`; see [cloud-sync.md](cloud-sync.md#files).

## Settings and handoff (SYN-10, SYN-11)

`setting(key)` and `set_setting(key, json)` read and write the `values` map of `settings`; the pen box lives in the same document. `set_position(path, page_id)` records where this device is (by item id, with its name); `handoff()` gives the newest position of another device. See [library-format.md](library-format.md#pen-box-and-synced-settings).

## Diagnostics: live sync timing

The core writes one line per step of a change's way to the platform log, so the time from an edit on one device to its arrival on another can be read off two devices' logs:

| Platform | Where | Filter |
| --- | --- | --- |
| Android | logcat, tag `InksteadSync`, level INFO | `adb logcat -s InksteadSync` |
| iPadOS, iOS | unified log through `syslog`, level Default, process `Inkstead` | `log stream --predicate 'eventMessage BEGINSWITH "InksteadSync"'` on a Mac with the device attached, or Console.app with the device selected and the search `InksteadSync` |
| HarmonyOS | hilog, domain `0x4953`, tag `InksteadSync`, level INFO | `hdc shell hilog -T InksteadSync` |
| Desktop, tests | standard error, only with `INKSTEAD_SYNC_LOG=1` | |

Every line is `InksteadSync <event> t=<Unix ms> <fields>`. A message id `msg=<sender>:<client_msg_id>` (the sending device's first 4 key bytes in hex) is the same on both devices. No content and no names are logged.

| Event | Device | Fields |
| --- | --- | --- |
| `seal` | sender | `doc`, `msg`, `bytes`, `queued_ms` (since the edit reached the outbox) |
| `send` | sender | `via=server`: `doc`, `msg`, `queued_ms`; `via=lan`: `peer`, `msgs=<first>..<last>`, `n` |
| `ack` | sender | `via=server`, `msg`, `seq`, `rtt_ms` (send to acknowledgement) |
| `apply` | receiver | `via` (`server`, `lan`, `cloud`), `doc`, `msg`, `wait_ms` (queued behind another batch), `apply_ms` (writing it, including the tree lock) |
| `dup` | receiver | `via`, `doc`, `msg`: the second copy of a change, skipped |
| `apply_failed` | receiver | `via`, `error`; the batch comes again |
| `server_connected`, `server_live`, `server_closed`, `server_retry`, `server_error` | both | the connection: `since_seq`, `seq`, `after_ms`, `live`, `end`, `in_ms`, `outage_ms`, `code` |
| `lan_connected`, `lan_closed` | both | `peer`, `initiator`, `after_ms`, `end` |
| `blob_upload`, `blob_done` | both | `via`, `id` (first 8 hex digits), `bytes`, `ms`, `ok` |
| `asset_placed` | receiver | `notebook` (the notebook's path; arrived pictures were copied into it) |
| `file_replaced`, `file_not_replaced` | receiver | `item` (the file's id), `error` |
| `derived_placed` | receiver | `item` (the path of the notebook or file whose recognized text arrived) |

Edit to visible = the receiver's `apply` `t` minus the sender's `seal` `t` minus `queued_ms` of that `seal` (the two clocks must agree; compare against `ntp`). The sender's `send` and `ack` lines and the receiver's `wait_ms` and `apply_ms` show where the time went.

## Privacy (SYN-28)

The server stores and forwards: space and person ids, device public keys, document tags, sizes, times, epochs, signatures and ciphertext. It never receives file names, folder names, note text, strokes, settings, device names or library names. No telemetry is sent.

## Not done yet

- Seeds in the platform keychain.
- Server snapshots (`SnapshotPut`): a new device downloads every update since the start.
- Awareness (live cursors).
- Resumable uploads to the server (cloud folders and the LAN resume); blobs above 256 MiB.
- More than one person in a space (sharing).
- Version markers.

## Transports (SYN-09, SYN-29)

From M2b part 2 a library syncs through any of: the server, devices on the same network ([lan-sync.md](lan-sync.md)) and the person's Google Drive or Dropbox ([cloud-sync.md](cloud-sync.md)). `enable_sync("")` (or `"lan"`) turns sync on without a server.

All transports carry the same envelopes:

- **Sealing.** Local updates still go to the outbox. The sealer merges the unsealed rows per document, gives each a `client_msg_id` and builds its envelope once, into `mesh.sqlite` (next to `sync.json`; tables `env(sender, msg, own, data)` and `meta`). With a server the outbox row keeps its `client_msg_id` until the server acknowledges it; without one it is removed.
- **Ingest.** Envelopes from the server, a LAN peer or a cloud folder are checked the same way (space, a member as sender, signature, key, tag), then those whose `(sender, client_msg_id)` is already in `mesh.sqlite` are skipped and the rest applied as one batch and stored. So a change that arrives twice is applied once, and a device can pass on what it got from others.
- **Members.** Without a server nobody keeps the signed device-list chain. Each device keeps a roster instead: a set of the same identity-signed device-list entries plus identity-signed keyboxes (format in [cloud-sync.md](cloud-sync.md#layout)), merged whenever two devices meet. A `REMOVE` entry wins. With a server the members are the roster and the server's list together.
- **Baseline.** When `mesh.sqlite` is new, the device writes the full state of every document as its own envelopes once, so a device that joins over the LAN or a cloud folder gets everything.
- **Adding a device** without a server: a LAN offer (QR code with addresses) or a cloud join request. Both end in the same `pairing_request()` and `answer_pairing(id, accept)`, which answers only the request with that id, on the existing device and the same `JoinPending` on the new one.
- **Removing a device** without a server: `revoke_device` adds a `REMOVE` entry and the next epoch's key, sealed in keyboxes for the remaining devices, to the roster; the roster travels over the LAN and in the cloud folders.

`sync_status()` adds `transports` (connected now) and `lan_peers`. Without a server `state` is `Online` while any transport is connected, otherwise the cloud link's state or `Offline`; `pending` adds own envelopes no transport has delivered; `device_count` counts the roster. `disable_sync()` also deletes `mesh.sqlite` and `cloud.json`.

Not done yet for these transports: files (blobs) travel only through a server; recovery codes need a server; the version vectors assume each device's envelopes arrive in order (a Merkle-style comparison as a fallback is left for later); LAN sessions and cloud folders are not compacted.
