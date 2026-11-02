# Per-file encryption, version 1

How `inkstead-core` encrypts single notes and folders (SYN-23, M8). Code: `core/crates/inkstead-core/src/vault/`. The library itself, the CRDT log and sync are described in [library-format.md](library-format.md) and [sync-client.md](sync-client.md).

Sync already encrypts everything end to end per library (SYN-07): a server or a cloud folder used for sync only ever holds ciphertext. Per-file encryption adds a second layer for single notes, so that they are also unreadable on the device itself (in the library folder, which may live in iCloud Drive or another cloud folder), in backups, in exports of the library and to anyone who can open the app. Locked notebooks (PAG-25, M9, see "Locked notebooks" below) build on it; the app lock (UI-26, M9) is described in [app-lock.md](app-lock.md).

Version 1 covers Markdown notes and handwritten notebooks. PDFs, EPUBs, their annotations and other files in an encrypted folder stay as they are; the apps say so when a folder is encrypted.

## Choices

**One password per library, not per file.** The first time someone encrypts a note, they choose a password for the library's encrypted notes. Every later note or folder uses the same one. A password per file would mean a scrypt run for every note that opens, and people would forget which password goes with which note. The spec's "or reuses the one already set" is the only case.

**The `age` format.** Encrypted files are [age v1](https://age-encryption.org/v1) files, so they open with the official `age` tool and nothing from Inkstead (see "Opening a file without Inkstead"). The core uses the `age` crate (the Rust implementation by the format's co-author).

**An X25519 identity, wrapped with the password.** age can't mix a passphrase (scrypt) stanza with other recipients, so the spec's "recovery key as a second recipient" can't be done per file. Instead every library with encrypted notes has one age X25519 identity (`AGE-SECRET-KEY-1…`), and every encrypted file is encrypted to its recipient (`age1…`). The identity itself is stored encrypted with age's scrypt passphrase stanza, once with the password and optionally once with a recovery code. This also means:

- Unlocking costs one scrypt run, however many notes there are.
- Changing the password rewraps one small file; no note is encrypted again.
- Writing an encrypted file needs only the recipient (a public key), so a device can write an encrypted note's file from changes that arrive by sync while it is locked.

**scrypt with work factor 18,** the `age` default and the spec's value (256 MiB, about a second on the reference tablets). Tests use a lower one.

**The password strength meter** is `zxcvbn`. The core refuses a password below score 2 ("fair").

## Keys

| Key | What | Where |
|---|---|---|
| Identity `I` | age X25519 identity, made once per library | only wrapped: `identity`, `recovery` below |
| Recipient | `I`'s public key, `age1…` | in the clear in the synced setting |
| Record key `K` | 32 bytes, BLAKE3 `derive_key("inkstead 2026-10 sealed crdt record v1", I as text)` | memory only, while unlocked |
| Password | chosen by the person | never stored by the core; see biometrics |
| Recovery code | 24 characters from 120 random bits (Crockford base32, six groups of four) | shown once, kept by the person |

A recovery code is typed in any case, with or without dashes; `O` reads as `0` and `I` and `L` as `1`. The passphrase for the scrypt stanza is the code without dashes, in capitals.

`I` and `K` stay in the core's memory while the library is unlocked, and are dropped (zeroed) when it locks.

### Where the wrapped identity lives

In the synced setting `encryption` (SYN-10), so every device of the library gets it through sync:

```json
{
  "v": 1,
  "recipient": "age1…",
  "identity": "<armored age file: I encrypted with the password>",
  "recovery": "<armored age file: I encrypted with the recovery code>",
  "autoLockMinutes": 5,
  "folders": ["<item id>", "…"]
}
```

`recovery` is absent without a recovery code. `autoLockMinutes` is 1, 5, 15 or 60, or 0 for "when you leave Inkstead". `folders` lists encrypted folders: notes created in them are encrypted.

The core also writes the two age files into the library, as `.inkstead/keys/identity.age` and `.inkstead/keys/recovery.age`, so the library folder alone is enough to read the notes with `age`.

### Biometrics and the system keystore

The core never stores the password or the identity on the device. With "Unlock with Face ID" (iPad; Touch ID or Optic ID by device) or "Unlock with fingerprint or face" (Android, HarmonyOS) on, the app asks the core for the identity while unlocked (`encryption_key`) and keeps it in the system keystore behind biometric access control, per library id (`InkLibrary.id`), on this device only:

- iPad: a Keychain item with `SecAccessControlCreateWithFlags(.biometryCurrentSet)` and `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (biometrics need a passcode already).
- Android: encrypted with an AES-GCM key from the Android Keystore with `setUserAuthenticationRequired(true)` and `setInvalidatedByBiometricEnrollment(true)` (strong biometrics), through `BiometricPrompt.CryptoObject`; the ciphertext is in the app's private preferences.
- HarmonyOS: an Asset Store item with `AUTH_TYPE: ANY`, `ACCESSIBILITY: DEVICE_FIRST_UNLOCKED` and `REQUIRE_PASSWORD_SET`, read with an auth token from User Authentication Kit (fingerprint or face at ATL3). The enrolment state is kept with the "on" flag, and a change counts as invalidation.

The lock screen asks for a face or finger once when it opens and keeps a button for it; the password always works. The app passes the key back with `encryption_unlock_with_key`. A new fingerprint or face invalidates the item: the app deletes it, turns the setting off and asks for the password. So does a key the core refuses (the library was set up again). Turning the setting off deletes the item. Changing the password or using the recovery code keeps the identity, so the stored key stays valid.

## Files

An encrypted note `Diary.md` is stored as `Diary.md.age`: the note's Markdown text, encrypted to the library's recipient. Its item path in the library ends in `.md.age`; the apps show the name without it and a lock.

The core rewrites the file whenever the note's document changes, as for any note. Because age output is random, it first decrypts the file on disk and leaves it alone when the text is the same.

A change made to `Diary.md.age` outside Inkstead (with `age`, say) is merged as for a plain note (SYN-02) once the library is unlocked; while it is locked the change waits.

## Notebooks

An encrypted notebook keeps its folder name `X.ink/`; every file in it is stored as `<name>.age`, encrypted to the library's recipient: `book.json.age`, `p-<id>.inkj.age`, the previews `p-<id>.svg.age`, handwriting text `p-<id>.text.json.age`, images in `assets/`, recordings and their metadata and transcripts in `audio/`. The folder and file names stay readable, as a note's file name does; they hold no content (page ids and content hashes).

The setting `encryption` lists encrypted notebooks by id (`notebooks`), so every device knows them before their files arrive. A device that sees a notebook added to the list encrypts its own copy of the folder at once (that needs only the recipient); one removed from the list is decrypted when that device is unlocked.

The core writes notebook files through two helpers (`util::write_atomic`, `util::write_if_changed`); for a path inside an encrypted notebook they write `<path>.age` instead and remove a plain copy. Reads that need the content (opening the notebook and its pages, previews, images, transcripts, handwriting text, sync of images and recordings) decrypt. Code that only scans folders for search, tasks, links and the AI index reads the plain names, finds nothing and so leaves an encrypted notebook out: only its folder name can be found.

The apps get files by path. For an encrypted notebook, `asset_path` and the notebook's audio folder return decrypted copies in the app's private storage (`<app-data>/libraries/<id>/unlocked/`); a recording is made there and encrypted into the notebook when it stops. The copies are removed when the library locks and when it opens. Transcribing a recording in an encrypted notebook is not offered yet.

The notebook's document (`book:<notebook-id>`) and its pages (`page:<page-id>`) are sealed in the log like a note's. Page ids come from the file names, so they are known while locked; a page made in an encrypted notebook is sealed from its first record.

## The CRDT log

A note's document (`md:<item-id>`) and its version history (`hist:<item-id>`, `hist:<item-id>:<version-id>`) are sealed: their records in the log use a new record kind.

| Kind | Name | Data |
|---|---|---|
| 5 | Sealed | 24-byte nonce ‖ XChaCha20-Poly1305 of (inner kind ‖ inner data) with key `K` and the document id as associated data |

The inner kind is 1 (Update), 3 (Snapshot) or 4 (Packed, zstd as usual). The associated data stops a record from being moved to another document. Reading a sealed document while the library is locked fails with `Locked`; a record that doesn't decrypt fails with `Format` ("damaged sealed record").

Compaction keeps sealed records as they are, and drops plain records of a sealed document (encrypting a note writes a sealed snapshot first, see below).

## Encrypting and decrypting

`encrypt_item(path)` needs the library to be unlocked (or set up first). For a note:

1. Its document and history are read in full and appended to the log as sealed snapshots.
2. The documents are added to the sealed set; the file `X.md` is written as `X.md.age` and the plain file is removed; the manifest renames the item.
3. This device's log is compacted, which drops the plain records.
4. The sealed snapshots go to the sync outbox, and the search index forgets the note.

For a folder, every Markdown note inside it is encrypted and the folder is added to `folders`.

`decrypt_item(path)` does the reverse: `X.md`, compaction (which opens the sealed records into plain ones), and the whole state in the clear to the outbox. For a folder, every encrypted note in it is decrypted and the folder leaves `folders`.

Renaming or moving an encrypted note keeps `.md.age`. A note created in an encrypted folder is encrypted at once; while locked, creating one there fails with `Locked`.

Wikilinks to an encrypted note by its name (`[[Diary]]`) don't resolve, and an encrypted note's links and tasks are not read: that would need the text.

When the first note is encrypted, the person chooses the password (and whether they want a recovery code). When the last encrypted note is decrypted, the key stays, so the password still works for the next one.

## Sync

On the wire a sealed document is sent under the id `sealed:<document id>`, with the sealed record as the update. The sync engine passes it through without decoding it as Yrs, and never merges it with other updates. The space encryption (SYN-07) is still applied on top, so a server sees exactly what it sees for any other change.

A device that receives `sealed:<doc>` stores it in its log as a sealed record. If it is unlocked, it opens it and continues as for any update: the note's file is written, an open note gets the edit. If it is locked, the document is marked and its file is written at the next unlock.

A device that learns that a note became encrypted (through the manifest) still has the note's plain records in its own log. At its next unlock it seals them and compacts. Until then they stay readable on that device; this window is shown in the encryption settings ("Other devices finish encrypting when they unlock").

Two devices editing an encrypted note at the same time merge as usual: the CRDT works on the decrypted updates.

## Locking

The library starts locked. It is unlocked with the password, the recovery code (which also sets a new password) or the key from the system keystore.

It locks:

- when the app calls `encryption_lock`;
- when the app calls `encryption_lock_if_idle(in_background)` and no encrypted note was read or written for `autoLockMinutes` (the apps call it every 30 seconds and when they come back to the foreground), or, with 0, the app is in the background.

Before it locks, open encrypted notes are saved. Then their editors are told (`Settings` change with path `encryption`) and close, and the keys are dropped.

## Locked notebooks (M9)

A locked notebook (PAG-25) is an encrypted notebook that also asks for the face, finger or device passcode each time it opens, even while the library's encrypted notes are unlocked. Code: `core/crates/inkstead-core/src/vault/locked.rs`.

- `lock_notebook(path)` encrypts the notebook if it isn't yet (as `encrypt_item`) and adds its id to `locked` in the setting `encryption`, so the lock follows the notebook to every device:

  ```json
  { "v": 1, "…": "…", "notebooks": ["b-…"], "locked": ["b-…"] }
  ```

  Every id in `locked` is also in `notebooks`. The key is left out while no notebook is locked, so an M8 core reads the setting as before (and treats a locked notebook as an encrypted one). `"showLockedTitles": true` (PAG-25 "Show title in library", `set_show_locked_titles`) shows the titles of locked notebooks that may not open; it is left out while off, which is the default.
- `notebook_access(path)` tells the app what has to happen first: `Open`, `Authenticate` (a locked notebook while the library is unlocked: ask the system for the face, finger or passcode) or `Unlock` (the library is locked: the lock screen for encrypted notes, with the password or the key from the keystore). After either, the app calls `grant_notebook(path)`.
- Grants are kept in memory only. One ends with `lock_notebooks()` ("Lock now"), when the notebook wasn't opened or used for the auto-lock time (`lock_encryption_if_idle` checks; an open notebook counts as used while anything encrypted is read or written), with auto-lock 0 when the app goes to the background, and when the library locks. Unlocking the library grants nothing: a locked notebook still asks.
- Without a grant `open_notebook` fails with `Locked`, and with it every call that opens a notebook: export, the AI sources, audio, links into the notebook. Open locked notebooks are saved and closed when their grant ends, and the observer gets a `Settings` change with path `encryption`.
- `remove_notebook_lock(path)` needs a grant and removes the lock and the encryption, as `decrypt_item` does. Decrypting a folder leaves a locked notebook in it locked and encrypted.
- `LibraryItem.locked` is true for a locked notebook (also `encrypted`), and `EncryptionStatus.locked_notebooks` lists them. `LibraryItem.title_hidden` and `GraphNode.title_hidden` are true for one that may not open while titles are hidden; the apps then show "Locked notebook". Granting, ending a grant and locking the library send a `Tree` change, so lists rename it. `EncryptionStatus.show_locked_titles` has the setting.

What stays hidden, on top of "What stays encrypted" above: the search index and system search hold only the folder name (the files are `.age`, so nothing is read from them even while granted); the quick switcher returns the item with `locked`, and while titles are hidden search and the quick switcher don't match a closed locked notebook by its name (Recent still lists it, as "Locked notebook"); the local graph shows a locked notebook without a grant as a locked node with its name only; `notebook_cover` returns nothing. The apps also leave locked and encrypted notebooks out of widgets, show no page previews for them in tabs, and blank the app switcher while one is open (see [app-lock.md](app-lock.md)).

The check of the person is the system's (`LAContext` with `.deviceOwnerAuthentication`, `BiometricPrompt` with `BIOMETRIC_STRONG or DEVICE_CREDENTIAL`, User Authentication Kit with face, fingerprint and PIN). It is a gate in the app, not a key: the content is protected by the notebook's encryption, and a grant only lets the core open what the unlocked library can read.

## What stays encrypted

| Where | What it holds for an encrypted note |
|---|---|
| Library folder | `X.md.age`, `X.ink/*.age`, sealed log records, `.inkstead/keys/*.age` |
| Sync server, own cloud, local network | sealed records inside the space encryption |
| Version history | sealed `hist:` documents; the history opens only after unlocking |
| Search index | the title only, which is the file name and not encrypted either. The text is never indexed; after encrypting, the index is optimized and vacuumed so removed words don't stay in its pages |
| Caches (app data) | no text and no thumbnail; the library list shows a lock. Decrypted copies of a notebook's images and recordings only while unlocked. The cache keeps the last text the core wrote of plain notes (for merging outside edits); it uses `secure_delete` and is checkpointed after encrypting, so the old text doesn't stay in the file |
| Spotlight, AppSearch, widgets | nothing (they only ever take plain notes) |
| WebDAV backup | the same as the library folder: the `.zip` holds the `.age` files and sealed records. With "Encrypt backup" on, the whole zip is encrypted too ([backup-encryption.md](backup-encryption.md)) |
| Export as `.zip` | the same; the note stays encrypted |
| Export as PDF, PNG or Markdown | only after unlocking, and the apps warn that the export is not encrypted |

A backup can also be encrypted as a whole ("Encrypt backup"): the zip is encrypted to the library's recipient as `….zip.age`, with the wrapped identity uploaded next to it, so restoring needs only the password or the recovery code. See [backup-encryption.md](backup-encryption.md).

## Forgotten password

Without a recovery code, nobody can open the notes: not the person, not us. The app says so when the password is set, and asks the person to confirm it.

With a recovery code, `encryption_recover(code, new_password)` unwraps the identity with the code and wraps it again with the new password. The recovery code stays valid; making a new one (`encryption_new_recovery_code`) replaces it.

## Opening a file without Inkstead

```sh
age -d -i .inkstead/keys/identity.age Courses/Diary.md.age > Diary.md
```

`age` asks for the password to open the identity file, then decrypts the note. With the recovery code, use `recovery.age` instead.

## Errors

| Error | When |
|---|---|
| `Locked` | an encrypted note or its history is read while the library is locked |
| `WrongPassword` | unlocking with a wrong password or recovery code |
| `WeakPassword` | the new password scores below "fair" |
| `Format` | an `.age` file or sealed record that doesn't decrypt or parse (damaged) |
