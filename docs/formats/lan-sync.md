# LAN sync, version 1

How devices of one library sync directly over the local network (SYN-09), with or without a server, as written in `core/crates/inkstead-core/src/sync/lan/`. The envelopes are the same as with a server ([sync-client.md](sync-client.md)); only the way they travel differs. What every transport shares is in [Transports](sync-client.md#transports-syn-09-syn-29).

## Discovery

The core never sends multicast itself (iPadOS allows Bonjour only through Network.framework). The app passes a `LanAdapter`:

| Call from the core | What the app does |
|---|---|
| `start_advertising(service_name, port, txt)` | Advertise `service_name` of type `_inkstead._tcp` on `port` with the TXT entries. Called again each hour with a new TXT record; replace the old advertisement. |
| `stop_advertising()` | Stop advertising. |
| `start_browsing()`, `stop_browsing()` | Browse for `_inkstead._tcp`; report results with `lan_service_found(service_name, host, port, txt)` and `lan_service_lost(service_name)`. |

`service_name` is `inkstead-` and 12 random hex digits, new each time LAN sync starts. TXT holds only:

- `v=1`;
- `h=<tag>`: the first 8 bytes, base64url, of keyed BLAKE3 over `"inkstead-lan-h1" ‖ hour` (hour = Unix time / 3600 as a big-endian i64). The key is subkey 7 (`crypto_kdf`, context `inkstlk1`) of the library key of the first epoch.

A device accepts a service whose tag matches the current hour, the one before or the one after. Devices without the library key cannot tell which library a service belongs to, and the tag changes every hour. No names, ids or library names are advertised (SYN-28).

Besides discovery, a device that joined over the LAN keeps the address it joined through (store key `lan_hints`) and tries it every 20 seconds while no LAN peer is connected.

## Connection

TCP to the advertised port (the core listens on IPv4 and, when possible, IPv6 on the same port). The connecting device sends one byte: `L` for sync, `P` for pairing, `J` for joining another person's library ([collaboration.md 3.3](../collaboration.md#33-without-a-server)).

Every Noise message travels as a 2-byte big-endian length and the message. After the handshake, an application message is a 4-byte big-endian length and its bytes, split into Noise transport messages of at most 65,519 bytes of plaintext. Messages above 64 MiB are refused.

Sync uses `Noise_XX_25519_ChaChaPoly_BLAKE2s` with each device's box key (X25519) as the static key and the prologue `"inkstead-lan-v1" ‖ space id`. A device from another library fails the handshake. After the handshake each side looks up the other's static key among the active devices of the library (the roster and, with a server, its device list) and closes the connection when it is not there.

In a shared library ([collaboration.md 5](../collaboration.md#5-transport-and-latency)) the other side may also be an active device of another member, as checked from the membership log and cached on this device; envelopes from it are applied only when that member may write.

When two devices connect to each other at the same time, they keep the connection started by the device whose key sorts first.

## Messages

The first byte is the type; JSON bodies use base64url for keys.

| Type | Body |
|---|---|
| 1 `Hello` | `{"v":1, "blobs":1, "device", "have": {sender: highest client_msg_id}, "roster"}` (`blobs`: version of the file messages below; absent in older builds) |
| 2 `Envelopes` | repeated `u32 BE length ‖ Envelope` (protobuf, `seq` 0), up to about 1 MiB |
| 3 `Ack` | `{"have": {sender: highest client_msg_id}}` for the senders just received |
| 4 `CaughtUp` | empty: the sender has sent everything it had when the session started |
| 5 `Roster` | the roster, sent again when it changes |
| 6 `Ping` | empty, every 15 seconds; a session silent for 45 seconds ends |
| 7 `BlobWant` | `{"v":1, "id", "from", "total", "epoch"}`: send the sealed blob `id` from byte `from`; `total` and `epoch` describe the part already here (0 when none) |
| 8 `BlobPart` | `id` (32 bytes) ‖ `u64 BE offset` ‖ `u64 BE total` ‖ sealed bytes, at most 4 MiB (256 KiB from this version) |
| 9 `BlobNone` | `{"v":1, "id"}`: this device does not have the blob |
| 10 `Presence` | a presence plaintext ([collaboration.md 6.1](../collaboration.md#61-messages)), not sealed again: Noise already encrypts it. Sent while the server connection is not live; the sender is the device of the session |
| 11 `Members` | the members of a library shared without a server: the membership log, each member's roster and the keyboxes sealed for other people's devices ([collaboration.md 3.3](../collaboration.md#33-without-a-server)), sent again when they change |

A device ignores message types it does not know, so a newer peer can add types; a peer whose `Hello` has no `blobs` (or a lower version) is not sent file messages.

Both sides send `Hello` first and merge the roster they receive (a device that finds itself removed stops syncing). In a library shared without a server `Hello` also has `members` (as in message 11), merged before the check of the other device, so a member who joined lately is known. Then each sends, per sender, the envelopes above the other's `have`, then `CaughtUp`, and from then on every envelope that reaches its store, its own and those it got from others. A device sends envelopes of every sender except the peer itself, so a LAN of three devices relays changes even when two of them never meet.

Envelopes are checked as from a server: the space, a known sender, the signature, the key epoch, then decrypted. A `(sender, client_msg_id)` already in the store is skipped, so a change that arrives through the server and the LAN is applied once.

## Files

How files travel in general is in [sync-client.md](sync-client.md#files-syn-18). Over the LAN they are pulled, one request at a time per session:

1. A device that wants a blob (and is not downloading it through another transport) sends `BlobWant` with `from` set to the bytes it kept from an earlier, cut-off download, and the `total` and `epoch` of those bytes.
2. The peer reads the file (from `blobs/<id>`, or a library file whose reference is `id`, checking the keyed hash), seals it and answers with one `BlobPart` from `from`. If `total` or `epoch` do not match its sealed bytes (the key was rotated meanwhile) it starts from 0. If it does not have the blob it answers `BlobNone`; that blob is asked of that peer again after 15 seconds.
3. The receiver writes the part at its offset (offset 0 starts over) and asks for the next one. When it has `total` bytes it checks the blob, keeps it and writes the file.

The transfer is encrypted twice: by Noise and by the blob's own encryption, so the bytes are those of the server and cloud folders. A request without an answer in 30 seconds is given up. A part is 256 KiB, far below the 64 MiB message limit: envelopes travel over the same connection, so a change made during a transfer waits behind one part at most (about 0.1 s on a 3 MB/s network; with 4 MiB parts it was about 1.5 s). A receiver takes parts of any size up to 4 MiB, so older devices interoperate. Each session buffers up to 256 Noise frames, so two devices sending each other parts at the same time do not block.

## Adding a device over the LAN

On a device whose library has no server, `pairing_offer()` makes a LAN offer:

`inkstead://pair?v=1&s=lan&p=<pair id>&k=<secret>&f=<fingerprint>&a=<addresses>`

with pair id, secret and fingerprint as for a server offer ([sync-client.md](sync-client.md#adding-a-device-syn-06)) and `a` the device's addresses (`ip:port`, comma-separated, percent-encoded; the loopback address last). The typed code alone is not enough: it carries no address.

The new device (`start_join` with the QR payload) tries each address, sends `P`, and runs `Noise_NNpsk0_25519_ChaChaPoly_BLAKE2s` with the PSK `crypto_kdf(secret, 1, "inkpair1")` and the prologue `"inkstead-lan-pair-v1" ‖ pair id`. It then sends a `PairFrame` with `PairRequest`. Both devices show the 6-digit code `BLAKE3(secret ‖ request frame)`, first 4 bytes as a big-endian number mod 1,000,000. The offering device asks its user through `pairing_request()` and `answer_pairing(id, accept)`, as with a server. On yes it adds the device to the roster with a keybox for every epoch and answers `PairAccept` (keys sealed to the new box key, `extra` = the shared part of `sync.json` without keys); on no, `PairReject`. The new device writes `sync.json`, keeps the address in `lan_hints`, opens the library, and receives everything over the LAN.

## Settings

`set_lan_enabled(bool)` turns LAN sync on or off on this device (stored in the cache, on by default); `lan_enabled()` reads it. `pause()` stops it and `resume()` starts it again. `lan_peers()` lists the library's other devices with `connected`; `sync_status().lan_peers` counts the connected ones and `transports` contains `Lan` while one is connected. A LAN exchange counts as a sync: `sync_status().last_synced_ms` moves when the other device has caught this one up, when changes from it are applied, and when it acknowledges this device's changes; in `devices()` a device's `last_seen_ms` is now while a LAN session with it is open and the end of the last session otherwise (with a server, the newer of that and the server's time). With a server that cannot be reached, `state` is `online` while the LAN or a cloud folder carries the changes.
