# Encrypted backups, version 1

How a WebDAV or Nextcloud backup ([webdav-backup.md](webdav-backup.md)) is encrypted as a whole with "Encrypt backup" on, and how it is restored. Code: `core/crates/inkstead-core/src/backup/mod.rs`. The keys come from per-file encryption ([encryption.md](encryption.md)).

Per-file encryption already keeps encrypted notes and notebooks unreadable inside a backup. An encrypted backup also hides everything else: the plain notes, the PDFs and pictures, every file and folder name, the manifest, the settings and the CRDT logs with the full history.

## Which password

An encrypted backup uses the **password for encrypted notes** of the library, not a password of its own. The backup is encrypted to the library's age recipient, and the identity wrapped with that password goes next to it.

- **Scheduled backups need no password.** Encrypting to a recipient needs only the public key, which is in the synced setting `encryption`. A daily backup in `BGProcessingTask` or WorkManager runs while the library is locked and the person is away, and the app stores no second secret for it. A separate backup password would have to sit in the Keychain, Keystore or Asset Store next to the WebDAV app password, so whoever could read one could read both.
- **One password to remember.** People who encrypt their backups are the people who already encrypt notes; a second password would be one more to forget, and a forgotten backup password can't be recovered.
- **The recovery code works too,** for the same reason: the identity is also wrapped with it when the library has one.
- **Changing the password doesn't touch old backups,** and needs no new upload: each backup carries the wrapped identity of the moment it was made, so an old backup opens with the password that was set then (or the recovery code of then). The identity itself never changes, so after a password change the current wrap would open old backups as well, but nothing relies on that.

The cost: "Encrypt backup" needs the password for encrypted notes to be set up. When it isn't, the apps open "Choose a password" (with the optional recovery code) first and turn the switch on once it is chosen. Nothing in the library has to be encrypted for that.

## Files on the server

With "Encrypt backup" on, a backup `Inkstead-<library>-<YYYY-MM-DDTHHMM>` is three files in `Inkstead/` instead of one `.zip`:

| File | What |
|---|---|
| `….zip.age` | The backup zip as for an unencrypted backup, encrypted with age to the library's X25519 recipient (binary age v1) |
| `….identity.age` | The library's identity wrapped with the password for encrypted notes: the armored age file of `.inkstead/keys/identity.age` (scrypt) |
| `….recovery.age` | The same wrapped with the recovery code; only when the library has one |

The key files are uploaded first, so a backup on the server can always be opened. Listing shows only the `.zip` and `.zip.age` files; `BackupEntry.encrypted` is true for a `.zip.age`. Pruning (7 daily, 4 weekly, 12 monthly) treats `.zip` and `.zip.age` backups of the library alike and deletes a pruned backup's key files with it.

The server still sees the library's name and the time in the file name, the size, and when backups are made. The name stays readable so the list on another device shows which library a backup belongs to, and pruning keeps working.

## Making one

`set_backup_encryption(true)` checks that the setting `encryption` exists (`InvalidArgument` "choose a password for encrypted notes first" otherwise) and keeps `encrypt` in `backup.json`. The library doesn't need to be unlocked. Backups made earlier stay as they were.

`back_up_now` then writes the zip straight into an age stream: the zip writer runs in streaming mode (data descriptors after each entry) on top of the age encryptor, so no unencrypted zip is ever written to disk, not even in the app data folder. The encrypted file is uploaded like any backup (chunked on Nextcloud above 10 MiB) and deleted locally afterwards.

## Restoring

The apps know from `BackupEntry.encrypted` that a backup needs a password. They ask for it after the person confirmed the restore: "This backup is encrypted" / "Enter the password for encrypted notes of the library it came from, or its recovery code."

1. `check_webdav_backup_password(url, user, password, name, backup_password)` downloads only `….identity.age` and unwraps it. A wrong password fails with `WrongPassword` before anything else happens, so the app can ask again without switching libraries. If the password doesn't fit and there is a `….recovery.age`, the text is tried as a recovery code (typed loosely, as in [encryption.md](encryption.md)).
2. `restore_webdav_backup_with_password(url, user, password, name, backup_password, target_dir)` does the same check, downloads the `.zip.age` next to the target folder, decrypts it into a zip there, unpacks it as for any backup and deletes both downloads. For a backup that isn't encrypted the password is ignored.

`restore_webdav_backup` (without a password) still restores unencrypted backups exactly as before, and fails with `Locked` for an encrypted one. Backups made before this version are plain `.zip` files and are never asked for a password.

The restored library is the library as it was, including its setting `encryption`: its encrypted notes stay encrypted and open with the same password.

## Damage and tampering

age authenticates every 64 KiB chunk with ChaCha20-Poly1305, and the last chunk is marked as last. So a changed byte anywhere, a backup cut short and a backup with bytes added all fail while decrypting, before anything is unpacked.

| Error | When |
|---|---|
| `WrongPassword` | Neither the password nor the recovery code opens the key file |
| `Locked` | An encrypted backup restored with `restore_webdav_backup`, without a password |
| `Sync` "The backup's key file is missing or damaged." | No `….identity.age`, or one that isn't a valid wrapped identity |
| `Sync` "The backup's key file does not fit the backup." | The key file opens, but the backup was encrypted to another identity |
| `Sync` "The backup is damaged (…)." | The `.zip.age` doesn't decrypt to the end, or the zip in it is broken |

In every case the target folder is left empty.

## Opening a backup without Inkstead

```sh
age -d -i Inkstead-Biology-2026-11-01T0300.identity.age \
  Inkstead-Biology-2026-11-01T0300.zip.age > backup.zip
```

`age` asks for the password for encrypted notes (or use the `.recovery.age` file with the recovery code), then writes the zip. Encrypted notes inside it are still `.md.age` files and open the same way with `.inkstead/keys/identity.age`.

## Tests

`core/crates/inkstead-core/tests/backup.rs` (`encrypted_backup`, against an in-test Nextcloud): a backup made while locked; nothing of the content, file names or manifest readable on the server; the list and its flags; refused without a password and with a wrong one; the right password and the recovery code; an encrypted note still encrypted after restoring; old `.zip` backups with and without a password; a changed byte, a cut end, added bytes, a missing and a broken key file; pruning with key files; turning it off again. `backup::tests` covers the names and the stream round trip with a key that doesn't fit.
