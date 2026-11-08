# Inkstead sync protocol, version 1

This document specifies the protocol between Inkstead devices and an `inkstead-sync` server: the HTTP API, the
live sync WebSocket, the pairing rendezvous, the signed records, and what the server checks. Together with
[`proto/sync.proto`](../proto/sync.proto) it should be enough to write a compatible client or server. The feature
spec it implements is [08-sync.md](spec/08-sync.md) (SYN-04, SYN-06, SYN-07, SYN-08, SYN-13, SYN-14, SYN-18).
Where this document and the feature spec differ, the difference is listed under [Deviations](#deviations).

This document and `proto/sync.proto` are licensed under CC BY 4.0 (Q-SYN-9). The generated Rust types in
`proto/` (crate `inkstead-sync-proto`) are MIT OR Apache-2.0 so that clients and servers under any license can use
them.

## Contents

1. [Conventions](#1-conventions)
2. [Identities and keys](#2-identities-and-keys)
3. [Signed byte layouts](#3-signed-byte-layouts)
4. [HTTP API](#4-http-api)
5. [Live sync over WebSocket](#5-live-sync-over-websocket)
6. [Long polling fallback](#6-long-polling-fallback)
7. [Pairing](#7-pairing)
8. [Recovery](#8-recovery)
9. [Revocation and key rotation](#9-revocation-and-key-rotation)
10. [Snapshots and compaction](#10-snapshots-and-compaction)
11. [Blobs](#11-blobs)
12. [Limits and rate limits](#12-limits-and-rate-limits)
13. [What the server stores and sees](#13-what-the-server-stores-and-sees)
14. [Client checklist](#14-client-checklist)
15. [Deviations](#deviations)

## 1. Conventions

- All paths start with `/v1`. The protocol version is 1; a server lists the versions it speaks in `GET /v1/info`
  and in the WebSocket handshake. A server supports the current and the previous version.
- Binary values in JSON and in URL paths are **base64url without padding** (RFC 4648 section 5). A 16-byte id is
  22 characters, a 32-byte key 43 characters, a 64-byte signature 86 characters.
- Times are Unix milliseconds as signed 64-bit integers (`*_ms`).
- Management endpoints take and return JSON (`Content-Type: application/json`). Live sync uses Protocol Buffers
  (`proto/sync.proto`, package `inkstead.sync.v1`). Signed records travel as their encoded protobuf bytes inside
  JSON, base64url, together with the signature over exactly those bytes.
- Authenticated HTTP requests carry `Authorization: Bearer <token>` (see [4.2](#42-authentication)).
- HTTP errors have a JSON body `{"error": {"code": "<code>", "message": "<English text>"}}`. Codes:
  `bad_request`, `unauthorized`, `forbidden`, `not_found`, `conflict`, `too_large`, `rate_limited`, `quota`,
  `gone`, `unavailable`, `not_implemented`, `internal`. `429` responses carry `Retry-After` (seconds).
- Status codes used: `200`, `201`, `204`, `206`, `400`, `401`, `403`, `404`, `409`, `410`, `413`, `416`, `429`,
  `501`, `503` (database unavailable; reads may still work), `507` (disk full or space quota reached).

## 2. Identities and keys

| Thing | Size | Notes |
|---|---|---|
| Device key | Ed25519, 32-byte public key | Identifies a device everywhere (`device_pk`, `sender_device`). Signs messages and authenticates. |
| Box key | X25519, 32-byte public key | Receives sealed keys (`crypto_box_seal`). Registered next to the device key. |
| Identity key | Ed25519, 32-byte public key | One per person, shared by the person's devices (stored encrypted in the profile). **The person id is the identity public key.** Signs the device list and membership entries. |
| Space id | 16 random bytes | Chosen by the device that creates the space. A library is a space; the profile is a space. |
| Doc tag | 16 bytes | Blinded document id: first 16 bytes of keyed BLAKE2b (`tag` subkey) over the document id (SYN-07). |
| Key epoch | u32 | Epoch of the library key. Epoch 1 is the first key; 0 means "no key uploaded yet". |
| Blob id | 32 bytes | Keyed BLAKE3 (`bid` subkey) over the plaintext (SYN-18). |
| Recovery id | 32 bytes | Derived from the recovery code by the client (SYN-08). |
| Pair id | 16 bytes | Random for QR pairing, derived for typed codes ([7](#7-pairing)). |

Key derivation, payload encryption, padding and compression are client matters described in SYN-07; the server
never sees plaintext. The fixed parts every client must agree on are in [3](#3-signed-byte-layouts) and
[7](#7-pairing).

## 3. Signed byte layouts

Signatures are Ed25519 (RFC 8032, pure). "`len32(x)`" means the length of `x` as a big-endian u32 followed by `x`.
Integers are big-endian. The Rust crate `inkstead-sync-proto` implements every layout in `signing.rs`.

**Envelope signature** (device key, verified by the server and by every receiving device):

```text
"inkstead-env-v1" ‖ len32(space_id) ‖ len32(doc_tag) ‖ len32(sender_device) ‖ u64(client_msg_id)
  ‖ u32(key_epoch) ‖ u32(kind) ‖ len32(nonce) ‖ len32(ciphertext)
```

`seq` and `signature` are not covered. The signature is checked against `sender_device`.

**Envelope associated data** (XChaCha20-Poly1305, SYN-07), fixed 80 bytes:

```text
space_id(16) ‖ doc_tag(16) ‖ sender_device(32) ‖ u64(client_msg_id) ‖ u32(key_epoch) ‖ u32(kind)
```

**Authentication** (device key or identity key, see [4.2](#42-authentication) and [5.2](#52-handshake)):

```text
"inkstead-auth-v1" ‖ len32(challenge) ‖ len32(public_key) ‖ i64(time_ms) ‖ len32(utf8(server_url))
```

**Device list entry** (identity key): `"inkstead-devlist-v1" ‖ entry_bytes`, where `entry_bytes` is the encoded
`DeviceListEntry` exactly as sent.

**Membership entry** (identity key named in `signer`): `"inkstead-member-v1" ‖ entry_bytes`.

**Hash chain.** `prev_hash` in both logs is BLAKE3 (32 bytes) of the previous entry's `entry_bytes`; empty for
entry 0. `idx` starts at 0 and increases by one.

## 4. HTTP API

### 4.1 Server information

`GET /v1/info` (no auth):

```json
{
  "server": "inkstead-sync",
  "version": "0.1.0",
  "protocol_versions": [1],
  "public_url": "https://sync.example.com",
  "registration": "invite",
  "features": {"hosted": false, "poll": true, "push": false, "lan_relay": false},
  "limits": {"max_message_bytes": 4194304, "max_bundle_bytes": 4194304, "max_frame_bytes": 5242880,
             "max_blob_bytes": 10737418240, "max_space_bytes": 0, "awareness_per_second": 60}
}
```

`GET /v1/healthz` and `GET /healthz`: `200 ok` when the database answers, `503` otherwise.
`GET /metrics` and `GET /v1/metrics`: Prometheus text format (counts and sizes only, never ids).

### 4.2 Authentication

Devices authenticate by signing a server challenge with their device key. A person's identity key can do the
same, which a recovering device uses before it has a registered device ([8](#8-recovery)).

`POST /v1/auth/challenge` `{"public_key": "<b64>"}` → `200 {"challenge": "<b64, 32 bytes>", "expires_ms": …,
"server_time_ms": …}`. A challenge is valid for 60 seconds and can be used once.

`POST /v1/auth/token`

```json
{"public_key": "<b64>", "challenge": "<b64>", "time_ms": 1761480000000,
 "server_url": "https://sync.example.com", "signature": "<b64>"}
```

The signature covers the authentication layout from [3](#3-signed-byte-layouts). → `200 {"token": "<opaque
string>", "expires_ms": …, "person_id": "<b64>", "kind": "device" | "identity"}`. `401` when the key is unknown,
the device is revoked, the challenge is unknown or used, or the signature is wrong.

Tokens are valid for one hour and are lost when the server restarts; on `401` a client fetches a new one. A
`device` token can do everything below that the device's person may do. An `identity` token can only read and
append the person's device list and read keyboxes and recovery bundles of that person; it can't sync.

The server does not reject a mismatching `server_url` or device clock; the challenge alone prevents replay. It
returns its own time so clients can warn about a wrong clock (SYN-12).

### 4.3 Persons and the device list

`POST /v1/persons` registers a person with its first device.

```json
{
  "identity_pk": "<b64>",
  "invite": "<invite token, when registration is invite>",
  "device_entry": {"entry": "<b64 DeviceListEntry idx 0, ADD>", "sig": "<b64 by identity key>"},
  "challenge": "<b64, from /v1/auth/challenge for the device key>",
  "time_ms": 1761480000000,
  "server_url": "https://sync.example.com",
  "device_sig": "<b64, authentication layout signed by the device key>"
}
```

→ `201 {"person_id": "<b64>", "token": "…", "expires_ms": …}`. Repeating the same request (same identity key and
same entry 0) returns `200` with a new token, so a client can retry safely. `403` when registration is closed or
the invite is missing, unknown, expired or used. `409` when the device key or identity key is already registered
differently. `507` when `max_persons` is reached.

Registration modes (`registration` setting): `open` (anyone), `invite` (the default; an admin creates invite
tokens), `closed`. Invite links have the form `inkstead://server?u=<percent-encoded server URL>&t=<token>`. Apps
accept such a link (or `https://host/…?invite=<token>`) wherever they accept a server URL and send `t` as
`invite`.

`GET /v1/persons/{pid}/devices` (token of that person) →

```json
{
  "entries": [{"entry": "<b64>", "sig": "<b64>"}],
  "devices": [{"device_pk": "<b64>", "box_pk": "<b64>", "added_idx": 0, "last_seen_ms": 1761480000000,
               "revoked_at_ms": null, "online": true}]
}
```

`PUT /v1/persons/{pid}/devices` (token of that person) `{"entries": [{"entry", "sig"}, …]}` appends entries.
Each must have the next `idx`, the right `prev_hash` and a valid identity signature. `ADD` registers `device_pk`
with `box_pk` (a device key can belong to one person only, `409` otherwise). `REMOVE` revokes the device at once:
its connections receive `Revoked` and close, its tokens stop working, and the server refuses it from then on.
Removing the last active device is refused (`409`). The response is the same as the `GET`. Every connected device
of the person receives `DevicesChanged`.

### 4.4 Spaces

`POST /v1/spaces` (device token)

```json
{"space_id": "<b64, 16 bytes>", "kind": "library" | "profile" | "note",
 "membership": {"entry": "<b64 MembershipEntry idx 0>", "sig": "<b64>"}}
```

Entry 0 must be `ADD` with `ROLE_OWNER`, `person_id` and `signer` equal to the caller's person, signed by that
identity key. → `201 {"space_id", "kind", "head_seq": 0, "key_epoch": 0, "role": "owner"}`; the same request
again returns `200`; a different space with the same id is `409`.

`GET /v1/spaces/{sid}` (member) → `200 {"space_id", "kind", "head_seq", "key_epoch", "bytes_used",
"bytes_limit", "role"}`.

`DELETE /v1/spaces/{sid}` (owner) → `204`. Deletes the log, snapshots, keyboxes, membership and blobs at once.

`GET /v1/spaces/{sid}/membership` (member) → `{"entries": [{"entry", "sig"}]}`.

`POST /v1/spaces/{sid}/membership` (member) `{"entry", "sig"}` → `201` with the full list. The signer must be
the caller's person and have role owner or admin at the previous entry; an admin can't add, remove or change an
owner. The server derives the members table from the log. `REMOVE` and role changes take effect immediately for
new messages. `409` when `idx` or `prev_hash` don't follow the newest entry ("membership changed in the meantime",
SYN-25).

Roles: owner, admin and editor may write (push, snapshots, blobs, keyboxes); reader may only read.

### 4.5 Keyboxes

A keybox is the space key of one epoch sealed for one device (`crypto_box_seal` to its box key). Opaque to the
server.

- `GET /v1/spaces/{sid}/keyboxes` (member) → `{"key_epoch": 3, "keyboxes": [{"device": "<b64>", "epoch": 3}]}`
  (no sealed bytes; lets a device see which devices still need a box).
- `GET /v1/spaces/{sid}/keyboxes/{device}` (member, or an identity token of the device's person) →
  `{"keyboxes": [{"epoch": 1, "sealed": "<b64>"}, …]}`, oldest first.
- `PUT /v1/spaces/{sid}/keyboxes/{device}` (writer) `{"epoch": 3, "sealed": "<b64>"}` → `204`. The target device
  must be an active device of a member. Overwrites the box for that device and epoch.
- `PUT /v1/spaces/{sid}/keyboxes` (writer) `{"epoch": 4, "keyboxes": [{"device", "sealed"}, …]}` → `204`. Stores
  all boxes in one transaction. This is how a rotation is published ([9](#9-revocation-and-key-rotation)).

The space's `key_epoch` is the highest epoch with at least one keybox. When it rises, every subscribed device
receives `SpaceInfo` with the new epoch.

### 4.6 Recovery bundles

- `PUT /v1/recovery/{rid}` (device or identity token), body: the encrypted bundle (`application/octet-stream`, at
  most 1 MiB) → `204`. The first write binds the id to the caller's person; later writes and deletes must come
  from the same person.
- `GET /v1/recovery/{rid}` (no auth) → `200` with the bytes, or `404`. Limited to 10 requests per hour per IP
  address and per `rid` (SYN-08).
- `DELETE /v1/recovery/{rid}` (same person) → `204`. Used when the code is regenerated.

### 4.7 Blobs

See [11](#11-blobs).

### 4.8 Administration

All under `/v1/admin`, with `Authorization: Bearer <admin token>` (setting `admin_token` or `admin_token_file`;
without one, the admin API is off and returns `404`).

- `POST /v1/admin/invites` `{"name": "Ali", "valid_hours": 24}` → `{"token", "link", "expires_ms"}`. Single use.
- `GET /v1/admin/usage` → `{"persons", "devices", "spaces", "log_messages", "log_bytes", "blobs", "blob_bytes"}`.
- `POST /v1/admin/devices/{device_pk}/block` → `204`. Revokes the device on the server side (it is not removed
  from the signed device list; its person's devices see it as revoked in `GET …/devices`).

The same actions are available from the command line: `inkstead-sync admin invite --name Ali`,
`inkstead-sync admin backup <dir>`.

### 4.9 Not implemented in this version

`POST /v1/push/register` returns `501` (push is not part of M2b). `/account/*` and `/billing/*` exist only in
the hosted build (M8).

## 5. Live sync over WebSocket

### 5.1 Connection

`GET /v1/sync`, upgraded to WebSocket. Every binary frame is one `ClientMsg` or `ServerMsg`. Text frames are not
used and close the connection. One connection per device and server carries all of the device's spaces.

### 5.2 Handshake

```text
device → Hello { protocol_versions: [1], client: "inkstead-core/0.2.0" }
server → Challenge { nonce: 32 bytes, server_time_ms, protocol_version: 1 }
device → Auth { device_pk, time_ms, server_url, signature }
server → Welcome { protocol_version, server_version, person_id, server_time_ms, token, token_expires_ms, limits }
```

The signature covers the authentication layout with `challenge = nonce` and `public_key = device_pk`. If the
device is revoked the server answers `Revoked` and closes; on any other failure `Error { AUTH_FAILED }` and
close. No other message is accepted before `Welcome`. When the device's versions and the server's don't
overlap: `Error { UNSUPPORTED_VERSION }` and close. The server allows 10 seconds for the handshake.

### 5.3 Subscribing and catching up

`Subscribe { space_id, since_seq }` for each space the device syncs (the device's person must be a member).
`since_seq` is the `last_seq` the device stored for the space (0 the first time). The server answers with:

1. If `since_seq` is behind a compaction ([10](#10-snapshots-and-compaction)): the snapshots of the affected
   documents (envelopes with `kind = KIND_SNAPSHOT` and `seq = upto_seq`).
2. All stored messages with `seq > since_seq`, in order, in `Entries` batches of at most 1 MiB. Each batch has
   `through_seq`: after applying the batch the device has everything up to that seq, and stores it as `last_seq`.
3. `SpaceInfo { head_seq, key_epoch, live: true, role }`.
4. From then on, every new message in the space, as an `Entries` with one envelope (or a few, when they arrive
   together), and `Awareness` messages from other devices.

Messages the device pushed itself are not forwarded back to it (it gets an `Ack` instead), but they are included
in a catch-up. Applying a message twice is harmless (CRDT updates are idempotent), so a device never needs to
deduplicate.

`Unsubscribe { space_id }` stops forwarding for that space.

A device that is not a member gets `Error { FORBIDDEN, space_id }`; an unknown space gives `Error { NOT_FOUND }`.

### 5.4 Sending

`Push { env }` stores one message. The envelope has `seq = 0`, `sender_device` equal to the authenticated device,
`space_id` of a space where the person may write, `doc_tag` of 16 bytes, a `client_msg_id` that increases per
device, a 24-byte `nonce`, and a valid signature ([3](#3-signed-byte-layouts)). `kind` is `UPDATE`,
`CHECKPOINT` or `MEMBERSHIP`.

The server assigns the next `seq` of the space, stores the message, then answers `Ack { space_id, client_msg_id,
seq }` and forwards it to the space's other subscribers. **An `Ack` is only sent after the message is durably
stored** (group commit, at most 5 ms wait or 256 messages per transaction).

Resending a message with the same `(space_id, sender_device, client_msg_id)` stores nothing new and is acked with
the original `seq`. After a reconnect, a device resends everything in its outbox that has no `Ack` yet.

`PushBundle { envs }` (at most 4 MiB encoded) is the same as one `Push` per envelope, acked in order, but cheaper
for a first upload or an import.

Rejections come as `Error` with `space_id` and `client_msg_id`:

| Code | Meaning | What the device does |
|---|---|---|
| `BAD_MESSAGE` | wrong sizes, `seq` not 0, wrong sender, unknown kind | drop the message and report it (client bug) |
| `BAD_SIGNATURE` | signature does not verify | same |
| `FORBIDDEN` | not a member, or a reader | keep the change locally; show it in sync status |
| `NOT_FOUND` | unknown space | recreate or stop syncing the space |
| `TOO_LARGE` | ciphertext over `max_message_bytes` | split the update and resend |
| `QUOTA` | space over its quota (SYN-16 rules) | keep locally; show "Storage full" |
| `STALE_EPOCH` | `key_epoch` is not the space's current epoch | fetch the new keybox, re-encrypt, resend |
| `RATE_LIMITED` | too many messages | wait `retry_after_ms` |
| `UNAVAILABLE` | storage failed | retry later; nothing was stored |

A push is accepted when `key_epoch` equals the space's `key_epoch`, or when the space has no keybox yet
(`key_epoch` 0, during the first upload).

### 5.5 Ephemeral messages

`Awareness { space_id, data }` is forwarded to the other devices subscribed to the space with `sender_device` set
by the server, and never stored. `data` is opaque (encrypted by the client with the space's `aw` key, and padded).
At most `awareness_per_second` per device and space (60); the rest are dropped without an error. Awareness is
dropped too when a receiver is slow; it is never retried.

The device must be subscribed to the space to send awareness for it. Readers may send awareness.

Presence: every device sends one awareness message when it is live and then every 30 s while it stays connected.
`data` is the key epoch (u32, little-endian) followed by the padded plaintext `presence` (32 bytes) sealed with
the epoch's `aw` subkey and the space id as associated data. Receivers set the sender's "last seen" to now; the
device list from the server is only as fresh as its last fetch.

### 5.6 Keepalive and other server messages

- `Ping { time_ms }` → `Pong { time_ms, server_time_ms }`. Devices ping every 25 s. The server closes a
  connection that sent nothing for 90 s.
- `SpaceInfo` also arrives when the key epoch of a subscribed space rises, or the device's role changes.
- `DevicesChanged { person_id, head_idx }`: the person's device list changed.
- `Quota { space_id, bytes_used, bytes_limit }`: sent after a push when the space is above 80 percent of a limit.
- `Revoked { revoked_at_ms }`: this device was revoked; the connection closes right after.

### 5.7 Close codes

| Code | Meaning |
|---|---|
| 1000 | normal |
| 1009 | frame larger than `max_frame_bytes` |
| 4000 | protocol violation (undecodable frame, message before `Welcome`, text frame) |
| 4001 | authentication failed or handshake timeout |
| 4003 | device revoked |
| 4008 | the device fell too far behind on live messages; reconnect and resume from `last_seq` |
| 4009 | idle for 90 s |
| 4029 | rate limited |
| 1012 | server restarting |

### 5.8 Reconnecting

The first retry after 0.25 s, then doubling up to 2 s for the first minute of an outage (a server restart) and up
to 30 s after that, each wait plus up to a quarter of jitter. Immediately on a network change, when the app comes
back to the foreground and on "Sync now" (SYN-04). On reconnect: handshake,
`Subscribe` with the stored `last_seq` for every space, then resend unacked outbox messages. Nothing is lost on
a server restart, because nothing is acked before it is stored.

## 6. Long polling fallback

`POST /v1/sync/poll` with a device token, `Content-Type: application/x-protobuf`, body `PollRequest { msgs,
wait_ms }`, response `PollResponse { msgs }`. The request may hold `Subscribe` (meaning "everything after
`since_seq`", no state is kept between requests), `Push`, `PushBundle`, `SnapshotPut`, `Awareness` and `Ping`.
The response holds the `Ack`s and `Error`s for the pushes, then `Entries` and `SpaceInfo` for the subscriptions.
When no subscription has anything new, the server waits up to `wait_ms` (at most 25 000) for a new message
before answering. Awareness received through polling is forwarded to WebSocket subscribers, but polling clients
receive no awareness.

## 7. Pairing

### 7.1 Rendezvous

`GET /v1/pair/{pair_id}?role=offer|join`, upgraded to WebSocket. The server relays binary frames between exactly
two connections and never reads them.

- `role=offer` (the device that already syncs and shows the code) needs a device token, as
  `Authorization: Bearer` or `?token=`. It creates the slot, valid for 5 minutes. An existing slot with the same
  id is `409`.
- `role=join` (the new device) needs no auth. It is accepted once per slot; a second join, an unknown, expired or
  used slot are refused (`404` before the upgrade, or close code 4404).
- The server sends JSON text frames for events: `{"event": "peer_joined"}`, `{"event": "peer_left"}`,
  `{"event": "expired"}`. Binary frames from one side go to the other unchanged. Frames over 64 KiB or more than
  64 frames per side close the slot.
- When either side disconnects after the join, or the 5 minutes pass, the slot is closed and its id can't be used
  again. Close codes: 4404 (unknown or used slot), 4409 (id in use), 4410 (expired), 1009 (frame limits).

### 7.2 Codes (client side)

QR payload (SYN-06):

```text
inkstead://pair?v=1&s=<percent-encoded server URL>&p=<b64 pair id, 16 bytes>&k=<b64 secret, 32 bytes>&f=<b64 fingerprint, 8 bytes>
```

`f` is the first 8 bytes of BLAKE3 over the offering device's `device_pk`.

Typed code, for devices without a camera: 8 groups of 4 Crockford base32 characters (`7KQ2-M9XA-…`, 160 bits),
typed together with the server URL. Let `c` be the 20 decoded bytes. Then `pair_id = BLAKE3-derive-key(
"inkstead pair id v1", c)[0..16]` and `secret = BLAKE3-derive-key("inkstead pair secret v1", c)` (32 bytes).
The server only ever sees `pair_id`.

### 7.3 Channel (client side)

Channel key: `crypto_kdf_derive_from_key(32, subkey_id = 1, context = "inkpair1", secret)`. Every binary frame is
`nonce(24) ‖ XChaCha20-Poly1305(PairFrame)` with no associated data. Flow:

1. The joiner sends `PairRequest { device_pk, box_pk, name, platform }`.
2. Both show a 6-digit code: the first 4 bytes of `BLAKE3(secret ‖ encrypted PairRequest frame)` as a big-endian
   u32, modulo 1 000 000, zero-padded.
3. After the user confirms, the offerer appends a device list `ADD` entry for the joiner
   (`PUT /v1/persons/{pid}/devices`), stores keyboxes for it (`PUT …/keyboxes/{device}`) and sends
   `PairAccept { person_id, server_url, keys, extra }`. On cancel it sends `PairReject`.
4. The joiner authenticates on `/v1/sync` with its own key and subscribes from seq 0.

### 7.4 Six words (client side)

The same offer also carries six words (SYN-06 step 10) from the EFF short word list (CC BY 3.0 US, kept in the
core as `sync/eff_short_wordlist_1.txt`). Words are matched on their lowercase letters, so the list's `yo-yo` and
`yoyo` are one word (shown as `yoyo`): 1,295 words in list order, six of them 62 bits. Let `w[0..6]` be their
indices in that deduplicated list. Numbering, punctuation and case do not matter.

- Slots. Try `t` (0, 1, 2) uses `pair_id = BLAKE3-derive-key("inkstead pair words id v1", u16be(w[0]) ‖
  u16be(w[1]) ‖ u8(t))[0..16]`. Only the first two words reach the server. The offerer opens slot 0; whenever a
  try ends without a `PairRequest` it opens the next one; after three tries it gives up ("Wrong words were typed
  too often"). The joiner probes slots 0, 1, 2 (up to three rounds, 750 ms apart) and takes the first that
  accepts it.
- Exchange. SPAKE2 over Ed25519 (`spake2` crate, RustCrypto) with password `"inkstead pair words v1:" ‖
  u16be(w[0..6])`, identity A `"inkstead offer " ‖ pair_id` (offerer) and B `"inkstead join " ‖ pair_id`. Frames
  are plain binary: the joiner sends `"ikw1" ‖ msg_B(33)`; the offerer answers `"ikw1" ‖ msg_A(33) ‖
  tag(16)`.
- Secret. `secret = BLAKE3-derive-key("inkstead pair words secret v1", K ‖ pair_id)`, with `K` the SPAKE2 key, and
  `tag = BLAKE3-keyed(secret, "inkstead pair words offer")[0..16]`. A joiner whose tag does not match typed
  other words; it closes the slot and says so. Otherwise it continues exactly as in [7.3](#73-channel-client-side)
  with this `secret`: same channel key, frames and 6-digit code.

Neither the server nor anyone reading the frames can test words offline; each guess costs one of the offer's three
tries, within its 5 minutes. A library without a server has no relay to meet on, so its offer has no words.

## 8. Recovery

The client derives `rid` and the recovery key from the recovery code (SYN-08) and stores the encrypted bundle with
`PUT /v1/recovery/{rid}`. To recover: `GET /v1/recovery/{rid}`, decrypt, then authenticate with the identity key
(`/v1/auth/challenge` and `/v1/auth/token` with `public_key = identity key`), read the device list, append an
`ADD` entry for the new device, authenticate with the new device key and sync. Keyboxes for the new device are
written by the recovering device itself from the keys in the bundle (it is a member through its person).

## 9. Revocation and key rotation

1. A device of the person appends a `REMOVE` entry to the device list. The server revokes the device at once
   (SYN-08: no message from or to it after that).
2. That device creates a new key for each space, with epoch `key_epoch + 1`, and stores the keyboxes for all
   remaining devices in one `PUT /v1/spaces/{sid}/keyboxes` per space.
3. Subscribed devices receive `SpaceInfo` with the new epoch, fetch their keybox and use the new epoch for every
   new message. Pushes with the old epoch get `STALE_EPOCH`.
4. The device updates the recovery bundle.
5. Optional re-encryption: snapshots in the new epoch per document ([10](#10-snapshots-and-compaction)).

## 10. Snapshots and compaction

Clients drive compaction because the server can't read messages. When a document has more than 1,000 messages
or 4 MiB since its last snapshot, a writer device sends `SnapshotPut { upto_seq, env }`: `env` is a normal signed
envelope with `kind = KIND_SNAPSHOT` and the document's `doc_tag`, holding the full state including everything up
to `upto_seq`. Rules:

- `upto_seq` must be at most the space's head and higher than the stored snapshot's (`SNAPSHOT_STALE`
  otherwise). The server keeps only the newest snapshot per document. It answers `Ack { client_msg_id, seq =
  upto_seq }`.
- Messages of that document with `seq ≤ upto_seq` are deleted once they are older than `log_retention_days`
  (default 30). From then on, a device subscribing with a lower `since_seq` gets the snapshot first
  ([5.3](#53-subscribing-and-catching-up)).
- Snapshots have the same size limit as messages; a larger state is split by the client into several updates
  pushed normally.

## 11. Blobs

Blob paths: `/v1/spaces/{sid}/blobs/{bid}`. All need a device token of a member; writes need a writer.

**Upload** (resumable):

- `PUT` with header `Upload-Length: <total bytes>` creates (or restarts) an upload and writes the body from
  offset 0. The body may be shorter than the total. → `201` with `Upload-Offset` and `Upload-Complete: ?1` when
  the blob is complete, else `202` with the offset reached. When the blob already exists and is complete: `200`
  and the body is ignored (deduplication).
- `PATCH` with `Upload-Offset: <offset>` appends the body at that offset. The offset must equal the stored offset,
  otherwise `409` with the stored `Upload-Offset`. → `204` with the new `Upload-Offset` and `Upload-Complete`.
- `HEAD` → `200` with `Upload-Length`, `Upload-Offset` and `Upload-Complete: ?0 | ?1` (and `Content-Length` when
  complete), or `404`.
- Clients set the manifest entry from the content as soon as they have the file, before any upload; the blob id is the same on every transport, and devices without the blob get it from the server, other devices on the LAN or a cloud folder ([formats/sync-client.md](formats/sync-client.md#files-syn-18)). A client uploads every blob it has once (`HEAD` first), so devices that only use the server get it too.

**Download:** `GET` returns the complete blob (`application/octet-stream`), or one byte range with `Range:
bytes=a-b` (`206`, `Content-Range`), or `416` for a range outside the blob. Incomplete blobs are `404`.

**Cleanup:** `POST /v1/spaces/{sid}/blobs/live` `{"blob_ids": ["<b64>", …]}` (writer) marks blobs as still
referenced; it may be sent in several requests. Blobs not marked (nor uploaded) for 7 days are deleted, as are
incomplete uploads untouched for 7 days.

Limits: `max_blob_bytes` per blob; the space quota counts complete blobs. Quota rules (SYN-16): at 100 percent of
`max_space_bytes` new blobs are refused (`507`), messages are accepted up to 110 percent.

## 12. Limits and rate limits

| Limit | Default |
|---|---|
| Envelope ciphertext | 4 MiB (`TOO_LARGE`) |
| `PushBundle` encoded | 4 MiB |
| WebSocket frame | 5 MiB (close 1009) |
| `Entries` batch | about 1 MiB |
| Awareness | 60 per second per device and space |
| Pushed messages | 500 per second per device, burst 2,000 |
| HTTP requests | 50 per second per IP address, burst 200 |
| Auth challenges and tokens | 60 per minute per IP address |
| Recovery `GET` | 10 per hour per IP address and per recovery id |
| Pairing slots | 30 per hour per IP address |
| Live queue per connection | 4,096 messages, then close 4008 |

## 13. What the server stores and sees

Tables (SYN-14): persons (identity key), devices (device key, box key, person, last seen, revoked), spaces (id,
kind, owner, head seq, key epoch, bytes used), membership log and derived members, keyboxes, the message log
(ids, sizes, times, ciphertext, signatures), snapshots, blobs, recovery bundles, invites. It never sees names of
notes, libraries, people or devices, nor any content. Logs contain no ids of persons, spaces or documents, only
error codes, times and counts (SYN-28).

## 14. Client checklist

- Store `last_seq` per space from `Entries.through_seq` only after the batch is applied and persisted.
- Keep the outbox until each message is acked; resend after reconnect with the same `client_msg_id`.
- Verify the envelope signature, that `sender_device` belongs to a member who could write at that time (device
  list and membership), and decrypt with the epoch's key. Ignore messages that fail.
- Never trust `seq` order for CRDT correctness; it is only a resume position.
- Treat `Revoked` as final for this device.

## Deviations

Differences from [08-sync.md](spec/08-sync.md), by the server track:

1. **Person id.** The person id is the identity public key, not a separate id.
2. **Additions to the messages.** `Unsubscribe`, `SpaceInfo`, `DevicesChanged`, `Limits` in `Welcome`,
   `Entries.through_seq`, and a token in `Welcome` were added. `SnapshotPut` carries a whole envelope.
3. **Additions to the API.** `GET /v1/persons/{pid}/devices`, `GET /v1/spaces/{sid}`, keybox listing and a batch
   keybox `PUT`, `DELETE /v1/recovery/{rid}`, identity-key tokens (needed for recovery before a device is
   registered), and the `role` query parameter on `/v1/pair/{pairId}`.
4. **Typed pairing code.** Besides the six `spake2` words ([7.4](#74-six-words-client-side)) an offer keeps the
   typed code of 8 groups of 4 characters (160 bits, no PAKE needed). Both need the server URL typed with them.
5. **Auth time.** The signed time and server URL are not enforced by the server (the single-use challenge already
   prevents replay); the server returns its time so the app can warn about a wrong clock.
6. **Storage and dependencies (M2b).** SQLite only, behind a storage trait so PostgreSQL can follow; blobs in a
   local folder (no `object_store`, no S3 yet); rate limits and Prometheus metrics are written in the server
   rather than with `tower_governor` and `metrics-exporter-prometheus`; no ACME; push returns `501`.
7. **Configuration.** An extra `data_dir` setting (default `/data` in the Docker image, `./data` otherwise); the
   database and blob defaults derive from it.
8. **Compaction.** A snapshot is accepted at any time; the server does not track the 1,000 messages or 4 MiB
   threshold (clients do).
9. **Self-hosting example.** `docker-compose.yml` uses a named volume for `/data` instead of `./data`, because the
   image runs as an unprivileged user and a bind-mounted folder would be owned by root. The image is a static
   binary on `scratch` (about 6 MB).
10. **Invite tokens in the app.** The app contract's `enable_sync(server_url, …)` has no invite parameter, so the
    server URL the app passes may be an invite link (`inkstead://server?u=…&t=…` or `https://…?invite=…`); the
    client extracts the token ([4.3](#43-persons-and-the-device-list)).

## Without a server (M2b part 2)

The same envelopes also travel without a server: directly between devices on the local network (SYN-09) and through a folder in the person's Google Drive or Dropbox (SYN-29). The server is not involved and its protocol does not change. The formats are in [formats/lan-sync.md](formats/lan-sync.md) and [formats/cloud-sync.md](formats/cloud-sync.md); how a client combines the transports is in [formats/sync-client.md](formats/sync-client.md#transports-syn-09-syn-29).

What a server-side implementer needs to know:

- A client may receive an envelope from the server that it already got over the LAN or from a cloud folder; it skips it by `(sender_device, client_msg_id)` and still advances `last_seq`.
- `client_msg_id` values are assigned when an update is sealed, before it is pushed; a reconnecting client pushes the same envelope ids again, as before.
- A device added through a cloud folder to a library that has a server is registered on the server by the device that approved it (`ADD` entry and keyboxes), exactly as in a server pairing.

## Collaboration (M8)

Shared libraries use this protocol unchanged: other people are members of the space with a role (4.4), their devices get keyboxes (4.5), and presence travels as `Awareness` (5.5). The additions for invites, join requests and the member list (`/v1/spaces/{sid}/invites`, `/v1/invites/{iid}`, `/v1/spaces/{sid}/requests`, `/v1/spaces/{sid}/members`, and `space_invite` in `POST /v1/persons`) and the presence plaintext are specified in [collaboration.md](collaboration.md#server-additions). `GET /v1/info` lists `"collaboration": true`.
