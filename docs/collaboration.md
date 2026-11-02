# Real-time collaboration, version 1

How several people work in the same note or notebook at once and see each other's changes, cursors and pens live
(SYN-24, SYN-25, SYN-26, M8). It builds on live sync between one person's devices: the protocol is in
[sync-protocol.md](sync-protocol.md), the client side in [formats/sync-client.md](formats/sync-client.md). Code:
`core/crates/inkstead-core/src/sync/collab.rs`, `sync/presence.rs`, `sync/follow.rs`, `sync/authors.rs`,
`sync/mount.rs`, and for libraries without a server `sync/memberlog.rs` and `sync/lan/invite.rs`; the server side is in
`sync-server/src/api/invites.rs`; the bindings are `collab.rs` in `inkstead-ffi` and `inkstead-ohos`.

What this document adds to the protocol is listed under [Server additions](#server-additions). Everything else
(spaces, the signed membership log, roles, keyboxes, `Awareness`) already exists in protocol version 1 and is used
as it is.

## Contents

1. [Model](#1-model)
2. [Sharing a library, a folder or a note](#2-sharing-a-library-a-folder-or-a-note)
3. [Invitations](#3-invitations)
4. [Roles and checks](#4-roles-and-checks)
5. [Transport and latency](#5-transport-and-latency)
6. [Presence: who is here, cursors and pens](#6-presence-who-is-here-cursors-and-pens)
7. [Per-file encryption](#7-per-file-encryption)
8. [Offline](#8-offline)
9. [Removing people and stopping sharing](#9-removing-people-and-stopping-sharing)
10. [Server additions](#server-additions)
11. [Where Inkstead Sync (hosted) plugs in](#11-where-inkstead-sync-hosted-plugs-in)
12. [Not in version 1](#12-not-in-version-1)

## 1. Model

**A shared space is a library.** Sync already works per library: one space on the server, one library key per
epoch, one CRDT log, one engine. A shared note, folder or library is therefore a library of its own, and everyone
who takes part has it as a library on their device. Nothing in the document model, the merge or the materializer
changes: two people writing in the same note are, to the core, two devices writing in the same library, and the
CRDT merge that already keeps one person's iPad and Android tablet in step does the same for them.

**A person per library.** In this client a person (the identity key that signs device lists) already belongs to one
library: `enable_sync` makes a new identity for each library. Joining someone else's library therefore makes a new
person for that library, with the joining device as its first device. Nobody's identity key is shared between
libraries, so a member of one shared library learns nothing about the other libraries of the person who invited
them.

**Members** are the persons in the space's membership log ([sync-protocol.md 4.4](sync-protocol.md#44-spaces)),
each with a role: owner, admin, editor or reader. The owner is the person that created the space.

**Names and colors** of members live in the shared library itself, as synced settings (SYN-10), one per person:

```text
collab.person.<person id, base64url> = {"name": "Sara", "color": 4280391411}
```

Each member writes their own entry when they share and when they change their name; the admin who accepts a join
request writes the newcomer's entry from the request, so readers (who can't write) have a name too. The server
never sees a name; it sees the roles and public keys it needs to enforce writes (SYN-28). `color` is an ARGB integer
picked from a fixed palette of 12 by the first byte of the person id.

## 2. Sharing a library, a folder or a note

| Share | What happens |
|---|---|
| A whole library | The library's own space gets other members. Library settings > Share. Needs sync with a server, or sync over the local network ([3.3](#33-without-a-server)). |
| A folder or a note (Markdown or notebook) | The core makes a new library from it (`share_item`) and the item moves there. |

Sharing a folder or a note (`Library::share_item(path, target_dir, name)`):

1. The core exports the item with its attachments as a `.zip` (the same export as SYN-21), makes a new library in
   `target_dir` and imports the archive into it (SYN-22). Content, folder structure and attachments come along;
   version history stays in the original library.
2. It turns on sync for the new library on the same server as the original library, so the space, keys and
   recovery bundle are made as for any library. The new library's person is new (see [1](#1-model)).
3. It writes the sharer's name (see [1](#1-model)) and moves the original item to the trash of the original
   library, so it is not edited in two places. Restoring it from the trash gives the unshared copy back.
4. The app adds the new library to its list of libraries, in a "Shared" section, and opens it.

After sharing, a mount of the shared copy takes the original's place (see [2.1](#21-mounts)), so the item still
shows where it was.

### 2.1 Mounts

A mount shows a shared library, or a folder, note or notebook in one, inside another library's tree. It is a synced
setting of the library it is shown in:

```text
collab.mount.<16 hex> = {"at": "<item id of the folder, empty for the root>", "name": "Biology",
                         "library": "<library id>", "item": "<path in the shared library, empty for all of it>",
                         "kind": "library" | "folder" | "note" | "notebook"}
```

- The folder is named by its item id, so the mount moves along when the folder is renamed or moved. A mount whose
  folder is gone is not shown.
- Being a synced setting, a mount goes to this person's other devices. On a device that has the shared library
  (found by its library id among the app's shared libraries, `resolve_mount`) tapping it opens that library and the
  item; on one that doesn't, the app says it is shared on another device. Joining it there needs an invite, since a
  person is per library ([1](#1-model)).
- Removing a mount (`remove_mount`, an empty value) changes nothing in the shared library.
- `share_item` adds a mount where the item was. Someone who joined a shared library can show it in a folder of
  their own library: `add_mount(folder, shared, item, name)` with the shared library open, or
  `add_library_mount(folder, library_id, name)` from the list of libraries. `move_mount` moves or renames one.

A mount is a pointer, not a copy: search, links and the graph of the library it is shown in don't reach into the
shared library.

## 3. Invitations

An admin (or the owner) creates an invite, picks a role and sends the link. The other person opens it in Inkstead,
the admin confirms, and the other person's device gets the library.

### 3.1 The link

```text
inkstead://join?v=1&s=<percent-encoded server URL>&k=<b64 invite secret, 32 bytes>&n=<percent-encoded library name>
```

`k` is a random 32-byte secret made by the inviting device. From it:

- `invite_id = BLAKE3-derive-key("inkstead invite id v1", k)[0..16]` names the invite on the server;
- `invite_key = BLAKE3-derive-key("inkstead invite key v1", k)` encrypts the join request and the answer.

The server only ever sees `invite_id`. The inviting device keeps the secret as a synced setting
`collab.invite.<invite_id> = {"k": <secret>, "role", "exp"}`, so every admin device of the library can open the
requests and show the link again; revoking an invite empties the setting. `n` is only for the screen that opens the link ("Join *Biology*?") and is
not trusted. The hosted service adds `https://inkstead.app/i/#<the same query>`: everything after `#` stays in the
browser, so the web server never sees the secret (SYN-25). Apps accept both forms.

Invite settings: role (editor by default), expiry (7 days by default), how many people may use it (default 1), and
whether an admin must confirm each request (default on). "Anyone with the link can join as reader" is an invite with
role reader, no confirmation and more uses (a class).

### 3.2 Joining

```text
inviter  → server   POST /v1/spaces/{sid}/invites {invite_id, role, expires_ms, max_uses, confirm}
invitee  → server   POST /v1/persons {..., space_invite: invite_id}          (new person for this library)
invitee  → server   POST /v1/invites/{iid}/requests {request_id, sealed: JoinRequest}
admin    ← server   GET  /v1/spaces/{sid}/requests                           (polled while live)
admin    → server   POST /v1/spaces/{sid}/membership   ADD person, role      (signed entry)
admin    → server   PUT  /v1/spaces/{sid}/keyboxes/{device}                  (library keys for the device)
admin    → server   POST /v1/spaces/{sid}/requests/{rid} {accept, sealed: JoinAnswer}
invitee  ← server   GET  /v1/invites/{iid}/requests/{rid}                    (polled until answered)
invitee  → server   GET  keyboxes, then /v1/sync Subscribe from seq 0
```

1. The invitee's device makes a new identity, device and box key, and registers that person on the server with the
   invite id in `space_invite`. On a server whose registration is `invite`, an open space invite counts as an
   invitation for one new person, so the people a member invites don't need an admin token.
2. It sends a `JoinRequest`, JSON encrypted with XChaCha20-Poly1305 under `invite_key`, with the associated data
   `"inkstead-join-v1" ‖ invite_id ‖ request_id`:
   `{ "v": 1, "person": <b64 identity key>, "device": <b64 device key>, "box": <b64 box key>, "name": "Sara",
   "platform": "ipados" }`. The server stores it with the person id from the caller's token.
3. Both screens show the same 6-digit code: the first 4 bytes of `BLAKE3(k ‖ request_id ‖ person)` as a big-endian
   u32 modulo 1 000 000. The admin sees "Sara wants to join as editor" with the code, and confirms. With
   `confirm: false` an admin device accepts on its own as soon as it sees the request.
4. On accept the admin's device checks that the request's `person` is the person the server reports, appends a
   signed `ADD` entry with the invite's role, reads the new member's device list from `GET /v1/spaces/{sid}/members`
   and checks that `device` and `box` are in it (signed by `person`), seals every library key it has for that
   device's box key and stores the keyboxes. Then it stores a `JoinAnswer` under the same key with the associated
   data `"inkstead-join-answer-v1" ‖ invite_id ‖ request_id`:
   `{ "v": 1, "accept": true, "space": <b64>, "library": <library id>, "name": <library name>, "owner": <b64 person> }`.
5. The invitee's device opens its keyboxes with its box key, writes `sync.json` for the library with its own new
   identity and recovery code, and syncs from seq 0 like a device that was just paired. An editor or admin then
   writes their own name.

A rejected request gets `{ "v": 1, "accept": false }`. The invitee's screen says so and keeps nothing.

The admin's confirmation is what makes this safe against someone who intercepts the link: the 6 digits only match
on the two screens of the people who actually talk to each other, and the server can't make a request that opens
under `invite_key`.

### 3.3 Without a server

A library that syncs over the local network only (sync turned on without a server address) can be shared too. Two
people on the same network invite and join with the same link and 6-digit check, get the library key, and keep
editing together over the LAN ([5](#5-transport-and-latency)), with no server anywhere. Code:
`sync/memberlog.rs` (the members) and `sync/lan/invite.rs` (the join connection).

**The members, kept by the devices.** Without a server nobody stores the membership log, so every device of every
member keeps it, in its sync store (`lan_members`):

```json
{ "entries": [{"entry": "<b64 MembershipEntry>", "sig": "<b64>"}],
  "rosters": {"<b64 person id>": <roster>},
  "keyboxes": [{"epoch": 2, "device": "<b64>", "sealed": "<b64>", "signer": "<b64 person>", "sig": "<b64>"}] }
```

- `entries` are the same signed entries as on a server and are replayed with the same checks
  ([4](#4-roles-and-checks)). The log starts when the owner makes the first invite. Its first entry has `at_ms` 0,
  so it is the same bytes on every device of the owner (Ed25519 signatures are deterministic).
- `rosters` are the members' own device lists: the roster each person's devices already keep for LAN sync
  ([formats/lan-sync.md](formats/lan-sync.md)), signed by that person's identity key. A list is taken only for a
  person the log added, and only entries that person signed.
- `keyboxes` carry a new library key to other people's devices after someone was removed ([9](#9-removing-people-and-stopping-sharing)):
  the key sealed for a device's box key, signed by the person who sealed it
  (`keybox_signing_bytes`, as in the roster). A device takes one only from a person who is an owner or admin in the
  log now, so a removed admin can't hand out a key.

Devices pass these on in every LAN session: in `Hello` (field `members`), before each side checks who the other
device is, so a device that joined lately is let in by a member who has not met the admin since; and in message type
11 whenever they change. A device merges what it is shown and keeps one log:

- a log whose first entry differs from its own is never taken (someone else's library);
- of two logs where one extends the other, the longer;
- otherwise (two admins changed the members while apart) the branch whose first entry of its own was signed by the
  higher role (owner over admin), then the one whose entry has the smaller BLAKE3 hash. Every device picks the same
  branch. The device whose entries lost writes them again on top of the winner, as far as they still change
  something and its person still may: a join confirmed on the losing side is not lost.

**The link** has `s=lan` and the inviting device's addresses (`ip:port`, comma-separated, as in a LAN pairing offer;
loopback last):

```text
inkstead://join?v=1&s=lan&k=<b64 secret>&n=<library name>&a=<addresses>
```

The invite is a synced setting `collab.invite.<invite_id>` as with a server, with `"lan": true`, `"max"` (uses
allowed) and `"used"`, since no server counts the uses; it expires the same way and revoking empties it. An admin
always confirms a LAN request (`confirm` is ignored). `Library::invites()` gives each link with the device's
addresses as they are now, so a link made before the address changed can be sent again.

**Joining.** The person who joins:

1. makes a new identity, device and box key (a person per library, [1](#1-model)) and a roster with an `ADD` for
   this device, signed by the new identity;
2. connects to the first address that answers, sends `J` and the 16-byte `invite_id`, and runs
   `Noise_NNpsk0_25519_ChaChaPoly_BLAKE2s` with the PSK `BLAKE3-derive-key("inkstead invite lan v1", k)` and the
   prologue `"inkstead-lan-join-v1" ‖ invite_id`. A device that has no open invite with that id closes the
   connection, and without `k` the handshake fails, so only someone with the link gets through;
3. sends the request, JSON: `{"v": 1, "request": <b64, 16 bytes>, "person", "device", "box", "name", "platform",
   "roster"}`.

The inviting device (any device of an owner or admin that has the invite in its settings and LAN sync on) checks that
the roster is signed by `person` and lists `device` with `box`, answers `{"v": 1, "wait": true, "role", "name"}`, and
shows the request in `join_requests()`, with the 6-digit code computed as for a server (`k`, `request`, `person`). On
`answer_join_request(id, true)` it appends the signed `ADD` with the invite's role, keeps the newcomer's roster,
writes their name and color (`collab.person.*`), counts the use, and answers on the same connection:

```json
{"v": 1, "accept": true, "space": "<b64>", "library": "<id>", "name": "Biology", "owner": "<b64 person>",
 "keys": [{"epoch": 1, "sealed": "<b64, sealed to the new box key>"}], "members": { ... as above ... }}
```

or `{"v": 1, "accept": false}`. The joining device checks that the members' log lists its person, opens the keys,
stores the members, its roster and the address that answered (`lan_hints`), and opens the library, which connects
to the inviting device directly and syncs from nothing, as after a LAN pairing. An editor or admin then writes their
own name.

A request lives as long as its connection: when the person who joins cancels, or the inviting app goes to the
background (LAN sync stops), the connection closes, the request leaves the admin's screen and the joining screen says
the connection was lost. The invite (unused) can be opened again. A request waits at most 10 minutes.

**Roles, removing and leaving** work as with a server, from the log the devices keep: owners and admins change roles
(`set_member_role`) and remove people (`remove_member`), which appends `REMOVE` and makes a new library key (epoch +
1) sealed for every remaining device in `keyboxes`. Devices end LAN sessions with devices that are no longer in the
library. A removed person's devices learn it from the next device that still talks to them (the members in its
`Hello`), say so in the sync status, and keep a copy of what they had.

**Safety.** The members travel inside Noise, between devices that know the library's space id; everything in them is
signed, and checked against a log whose first entry is fixed, so a device can't make itself a member or another
person's device. A device that keeps no log yet (the owner's other devices before the first invite, or a device a
member adds later) takes one only from a device of its own person; a person who joined gets the log with the
answer. What a passer-by learns is what LAN discovery already shows: nothing ([formats/lan-sync.md](formats/lan-sync.md)).

## 4. Roles and checks

| Role | Read | Edit | Invite, change roles, remove | Delete the space |
|---|---|---|---|---|
| Owner | yes | yes | yes | yes |
| Admin | yes | yes | yes, not owners | no |
| Editor | yes | yes | no | no |
| Reader | yes | no | no | no |

The server enforces this already: it rejects pushes, snapshots, blobs and keyboxes from readers, and membership
entries from anyone but owners and admins (and from admins about owners).

Every client checks it again, so a server can't slip in changes from a person who may not write:

- it reads the membership log and replays it itself: entry 0 must add its signer as owner; every later entry must
  be signed by a person whose role at that point was owner or admin (admins not about owners), with the right
  `idx` and `prev_hash`. The role it uses is the one it computed, not the role the server reports;
- it reads each member's signed device list and accepts an envelope only from an active device of a member whose
  role can write, signed by that device;
- a member's own device list is signed by that member's identity key, so the person that confirmed the invite
  knows which devices are theirs, and nobody else can add one.

Version 1 checks the role a sender has now, not the role they had when the message was made (SYN-25 asks for the
latter). A change made by an editor who later becomes a reader, and that arrives after the change of role, is
dropped. See [12](#12-not-in-version-1).

Readers can open everything, send presence and keep their own highlights locally; the apps hide editing tools for
them. A change a reader makes anyway stays on that device: the server refuses it (`FORBIDDEN`), the client drops it
from the outbox and says so in the sync status, and the other members never see it.

## 5. Transport and latency

Edits travel as they do between one person's devices, so there is nothing new on the wire:

- **Sync server**: one WebSocket per device. A local change is sealed after a batching window of 30 ms, pushed, and
  forwarded by the server to the other subscribers right after it is stored (group commit, at most 5 ms). On a
  normal connection another person sees a typed letter or a finished stroke within 100 to 200 ms; the p95 goal is
  under 1 s (SYN-24).
- **Local network**: LAN sync (SYN-09, [formats/lan-sync.md](formats/lan-sync.md)) connects the devices of a
  shared library directly, of all its members. The service is found with the hourly tag of the library's first key,
  which every member has. In the handshake a device accepts the box key of a device of this person (the roster) or
  of an active device of another member, as checked from the membership log and cached for offline use
  ([4](#4-roles-and-checks)). Envelopes from another person's device are applied only when that person may write,
  so a reader's changes stay on the reader's device over the LAN too. Presence goes over the LAN in message type 10
  while the server connection is not live; with both, the server sends it and the LAN gets the same messages, which
  a receiver takes once (`s`). With the server gone, members on one network keep editing and seeing each other;
  what changed reaches the server when it is back. A library without a server is joined over the LAN too
  ([3.3](#33-without-a-server)).
- **Cloud folders** (SYN-29) are too slow for live work; a shared library doesn't use them.

Ephemeral messages (presence, cursors, pens) go through the server's `Awareness` relay, which forwards without
storing and drops when a receiver is slow ([sync-protocol.md 5.5](sync-protocol.md#55-ephemeral-messages)).

## 6. Presence: who is here, cursors and pens

### 6.1 Messages

`Awareness.data` is, as before, the key epoch (u32, little-endian) followed by the plaintext sealed with the epoch's
`aw` subkey and the space id as associated data. Version 1 of the presence plaintext is

```text
"inkp" ‖ u8(version = 1) ‖ u8(flags) ‖ len16(json) ‖ json ‖ zero padding to a multiple of 64 bytes
```

with this JSON (absent fields are absent):

```json
{
  "p": "<b64 person id>", "s": 7, "item": "Notes/Plan.md", "page": "<page id>",
  "cur": [12, 18],
  "ptr": [104.5, 220.0],
  "tool": "pen",
  "stroke": {"id": "<16 hex>", "color": 4280391411, "width": 2.5, "from": 120, "pts": [x, y, pressure, …]},
  "end": "<16 hex>",
  "vp": [0.0, 300.0, 600.0, 800.0],
  "top": 412,
  "fol": "<b64 person id>",
  "bye": true
}
```

- `s` counts the device's messages, so a receiver can drop an older one that arrives after a newer one.
- `item` is the library-relative path of the open note or notebook; `page` the notebook page.
- `cur` is the Markdown cursor and selection as `[anchor, head]` in UTF-16 units, the offsets the editors use
  (SYN-01).
- `ptr` is where the pen or finger hovers or writes, in page coordinates, so following works across screen sizes.
- `stroke` is a stroke in progress: the points from index `from` on, as (x, y, pressure) in page coordinates. A
  receiver appends them when `from` equals the points it already has, and otherwise keeps what it has (the real
  stroke follows through the CRDT at pen lift, SYN-01 item 6). `end` says the stroke with that id is finished.
- `vp` is the part of the notebook page on screen, `[x, y, width, height]` in page coordinates; `top` the first
  visible place of a Markdown note in UTF-16 units. Both are for Follow ([6.5](#65-follow)).
- `fol` is the person this device follows, so the leader sees who follows them.
- `bye` says the device leaves the note or the library.

The old plaintext `presence` (padded, from M2b) is still read as "online, no details".

Names and colors are not in the messages: receivers take them from the `collab.person.*` settings.

### 6.2 Rates

- A device sends when something changes, at most every 50 ms (20 per second); a stroke in progress every 33 ms.
  The core coalesces: the app may report every pen sample.
- With no change, a device repeats its last state every 10 s. A person not heard from for 30 s has left.
- The server allows 60 awareness messages per second per device and space; the rates above stay under it.

### 6.3 Core API

The app reports what it shows and where the pen is; the core seals, rates and sends:

- `presence_view(item, page)`, `presence_cursor(anchor, head)`, `presence_pointer(x, y)`,
  `presence_viewport(rect)`, `presence_scroll(top)`;
- `presence_stroke_begin(color, width)`, `presence_stroke_points(points)`, `presence_stroke_end()`;
- `presence_leave()`.

Receivers ask `peers()` after a `Presence` change: one entry per other person (a person's own devices don't show
up as separate people, SYN-26), with name, color, item, page, cursor, pointer and the stroke in progress.

### 6.4 On screen

- Top of a note or notebook: a row of avatars (initials in the person's color) of who has it open.
- Markdown: other people's cursors as a colored bar with a name label, selections as a colored highlight.
- Notebook: a colored dot with the name where the other person's pen is, and their stroke in progress as a
  semi-transparent line in their color.
- "Show my presence" off sends nothing but `bye`; edits still sync, of course.

### 6.5 Follow

"Follow Sara" makes this screen show what Sara has open: the same note or notebook, the same page, and the same
part of it (`vp`, fitted to this screen; `top` for a note). It is a choice on this device only; the core keeps it:

- `follow(person)` needs another person who is here now; `unfollow()`; `following()`;
- `follow_target()` gives the item, page, viewport and first visible place to show, from the leader's newest
  presence. When the leader leaves (`bye`, or not heard from for 30 s) following ends and it gives `None`;
- following ends too when this person opens another item or page than the leader's (`presence_view`), starts a
  stroke (`presence_stroke_begin`), or, in the apps, scrolls or zooms by hand;
- `followers()` lists the people who follow this person (their `fol`).

A leader with nothing open keeps the follower where they are. An encrypted note carries no `vp` or `top`
([7](#7-per-file-encryption)), so following shows the note but not the place.

### 6.6 Author colors

"Show authors" shows each person's text and strokes in their color: Markdown text with a light wash and an
underline, strokes drawn again in the color. It is a choice of each device (`set_show_authors`, kept in the cache,
off by default).

Who made what comes from the Yrs client ids: every change carries the client id of the document session that made
it. The core records which device a client id belongs to from what it can check: this device's own changes when it
seals them, and other devices' changes from their signed envelopes as they arrive (updates only; a snapshot holds
everyone's). The envelopes already stored are read once, so text written before this version shows its authors
too. A device belongs to a person through the roster (this person) or the checked member list, removed members'
devices included. So nothing new is written into the documents, and a server can't make text look like someone
else's: it can't sign envelopes.

- `text_authors(path)`: runs of text by one person, in UTF-16 units, with name and color; neighbouring runs of the
  same person are joined, text of nobody known (older than the device's knowledge) is left out;
- `stroke_authors(page_id)`: the person who drew each stroke, from the client id that inserted its map;
- both are empty in a library without sync and for encrypted items.

Moving a stroke or editing a word keeps its author; text pasted by someone is theirs.

## 7. Per-file encryption

A shared library is a library like any other, so per-file encryption (SYN-23,
[formats/encryption.md](formats/encryption.md)) works in it unchanged: the wrapped age identity is a synced setting,
so every member's device gets it, and opening an encrypted note needs the library's encryption password. The person
who set it tells the others in person; the core never sends it.

- Members without the password see that the note exists and that it is locked; changes to it still sync, sealed.
- Presence for an encrypted note carries `item` only, never `cur`, `ptr` or `stroke`: the presence key is the
  library key, which every member has, while the note's content is meant only for those with the password. The
  core leaves those fields out for any item under an encrypted path.
- Removing a member rotates the library key ([9](#9-removing-people-and-stopping-sharing)) but not the encryption
  password; the apps suggest changing it when someone who knew it is removed.

## 8. Offline

Collaboration does not change offline work:

- Edits made offline stay in the outbox and are pushed when the device is back; the CRDT merges them with what the
  others did meanwhile. A person who comes back after a week sees everything merged, nothing lost.
- Presence is never queued: offline devices simply don't appear, and stale peers disappear after 30 s.
- Invites need the server (or, for a library without one, the inviting device on the same network,
  [3.3](#33-without-a-server)): creating one, joining, and confirming. A join request made while the admin is offline
  waits on the server until an admin device comes online (it looks every 10 s while an invite is open; the app can
  ask at once with `check_join_requests`).
- The members as last checked are kept in the cache, so a shared library knows its people and their devices while
  offline.
- A member who was removed while offline is told by the server on reconnect (`FORBIDDEN` for the space) and keeps a
  read-only copy of the last state they had.

## 9. Removing people and stopping sharing

Removing a person (`remove_member`) appends a signed `REMOVE` entry; the server stops forwarding to that person's
connections at once. The removing device then makes a new library key (epoch + 1) and seals it for every active
device of every remaining member in one `PUT /v1/spaces/{sid}/keyboxes` (as for a revoked device,
[sync-protocol.md 9](sync-protocol.md#9-revocation-and-key-rotation)). New changes use the new key, so a former
member can't read them even from a copy of the log. Changing a role is a signed `SET_ROLE` entry; going down to
reader takes effect at once on the server and in every client.

Stopping sharing removes every other member. Everyone keeps a copy of what they had (SYN-24 item 5); "no copy when
sharing stops" is not in version 1.

## Server additions

All are additions to protocol version 1; old clients don't use them. JSON bodies, base64url values as elsewhere.

| Request | Who | What |
|---|---|---|
| `POST /v1/spaces/{sid}/invites` `{invite_id, role, expires_ms, max_uses, confirm}` | owner, admin | stores an invite (`201`; the same id again `200`). Roles `admin`, `editor`, `reader`; an admin can't invite owners. |
| `GET /v1/spaces/{sid}/invites` | owner, admin | `{"invites": [{invite_id, role, expires_ms, max_uses, uses, confirm}]}`, open ones only |
| `DELETE /v1/spaces/{sid}/invites/{iid}` | owner, admin | revokes an invite and its unanswered requests (`204`) |
| `GET /v1/invites/{iid}` | anyone | `{role, expires_ms, confirm}`, or `404` for an unknown, expired or used-up invite. Rate limited like recovery. |
| `POST /v1/persons` with `space_invite` | anyone | on a server with `registration = invite`, an open space invite allows registering one new person |
| `POST /v1/invites/{iid}/requests` `{request_id, sealed}` | device token | stores a join request (at most 4 KiB) with the caller's person; counts one use. `409` when the invite is used up. |
| `GET /v1/invites/{iid}/requests/{rid}` | the requesting person | `{"state": "waiting" \| "accepted" \| "rejected", "sealed"}` |
| `GET /v1/spaces/{sid}/requests` | owner, admin | `{"requests": [{request_id, invite_id, person_id, role, sealed, created_ms}]}`, unanswered ones |
| `POST /v1/spaces/{sid}/requests/{rid}` `{accept, sealed}` | owner, admin | stores the answer (`204`). Accepting needs the person to be a member already (the `ADD` comes first). |
| `GET /v1/spaces/{sid}/members` | member | `{"members": [{person_id, role, entries: [signed device list], devices: [{device_pk, box_pk, revoked_at_ms, online}]}]}` |

`PUT …/keyboxes/{device}` already requires the device to be an active device of a member, so keys can only be
sealed for a device after its person was added.

Invites, requests and answers are deleted 7 days after they expire or are answered. `GET /v1/info` lists
`"collaboration": true` in `features`.

## 11. Where Inkstead Sync (hosted) plugs in

The hosted service (accounts and subscriptions, not part of this work) needs only these hooks:

- **Who may share.** `POST /v1/spaces/{sid}/invites` is where the hosted build checks that the space's owner has
  Sync Plus and that the space stays under 10 members (SYN-16), answering `402` with code `quota` otherwise.
  Self-hosted servers have no such check.
- **Who pays.** A member's writes count toward the owner's space, as they already do: quotas are per space.
- **Invite links.** The hosted build serves `https://inkstead.app/i/` (a page with store links that hands the
  fragment to the app after install). The fragment format is the query above.
- **Owner cancels.** Turning a space read-only for members is a server-side refusal of pushes with `FORBIDDEN`,
  which clients already show; taking over a space is a `SET_ROLE` to owner by an admin, followed by the old owner's
  `REMOVE`.
- **Accounts.** A person stays per library; an account would group the person ids of one human for billing, on the
  server, without changing the protocol.

## 12. Not in version 1

- **Joining a library that has a server over the LAN alone.** A library without a server is joined over the LAN
  ([3.3](#33-without-a-server)); one with a server is joined through it, since its membership log lives there. Its
  members still work together over the LAN when the server is gone ([5](#5-transport-and-latency)).
- **Without a server: invites without a confirmation**, and invites answered by a device that isn't on the network.
  A LAN invite needs an owner's or admin's device with Inkstead open on the same network.
- **Without a server: a removal by an admin is not final against another admin who works apart.** Owners' entries
  win over admins' when the log branches ([3.3](#33-without-a-server)), but of two admins, a removed one who changes
  the members while apart from everyone can make a branch that wins on the hash. Only an owner's removal is final.
- **Without a server: a removed person still recognizes the LAN service of the library** (the hourly tag uses the
  first key) and can try to connect; the other devices refuse them.
- **A mount's content in the tree it is shown in**: search, links and the graph don't reach into a mount, and
  dragging a "Shared with me" item into a folder is done with "Show in My library" instead.
- **Roles at the time of a message** instead of the current role (needs the membership index in each envelope).
- **More than 20 people on one page**: all cursors are drawn; the batching of SYN-26 is not done.
- **"No copy when sharing stops"** and taking over a space.
