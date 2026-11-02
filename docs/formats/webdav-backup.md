# WebDAV and Nextcloud backups, version 1

How a library is backed up to WebDAV or Nextcloud (SYN-19) and restored (SYN-22), as written in `core/crates/inkstead-core/src/backup/`. This is the backup mode of SYN-19; folder sync over WebDAV and Nextcloud Login Flow v2 are not built yet. Encrypting a backup as a whole with `age` is described in [backup-encryption.md](backup-encryption.md).

## Setting up

The person types the server address, the user name and an app password (on Nextcloud: Settings › Security › Devices and sessions › Create new app password).

- `webdav_check(url, user, password)` finds the WebDAV folder: the address as typed (`https://` added when there is no scheme) if it answers a `PROPFIND` with `207`; otherwise, for an address without a path or with `/remote.php/webdav`, the Nextcloud files folder `<origin>/remote.php/dav/files/<user>/`.
- `connect_webdav(url, user, password)` does the same, makes the folder `Inkstead/` there with `MKCOL`, and keeps the address that answered, the user name and the schedule in `<app-data>/libraries/<id>/backup.json`.

The core never writes the password. The apps keep it in the Keychain (iPad), the Android Keystore (an AES key that encrypts it in the app's private preferences) or the HarmonyOS Asset Store, and pass it to every call.

`backup.json`:

| Field | Meaning |
|---|---|
| `v` | 1 |
| `url` | the WebDAV folder, ending in `/` |
| `user` | the user name |
| `schedule` | `off`, `daily` (default) or `weekly` |
| `last_backup_ms` | when the last backup finished; 0 for never |
| `last_error` | why the last attempt failed; empty after a success |
| `last_attempt_ms` | when the last attempt ended |
| `encrypt` | "Encrypt backup" is on (absent means off); see [backup-encryption.md](backup-encryption.md) |

## A backup

`back_up_now(password)` writes the whole library into one zip and uploads it as `Inkstead/Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip`, the time in UTC and `<library>` the library name made safe for a file name. The zip holds the readable files and `.inkstead/` with the CRDT logs, so a restore keeps the full history; `.inkstead/local/`, which belongs to one copy of the library, stays out. Entries over 4 GiB use zip64.

The zip is written to the app data folder first and deleted after the upload. On Nextcloud a zip over 10 MiB goes up with chunked upload v2 (`MKCOL` of `remote.php/dav/uploads/<user>/<random>` with a `Destination` header, `PUT` of the numbered chunks, `MOVE` of `.file`); other servers get one `PUT`.

Afterwards the backups of this library (the same `<library>` in the name) are pruned: the newest of each of the last 7 days, 4 ISO weeks and 12 months that have one are kept, the rest are deleted. Other files in `Inkstead/` are left alone.

Only one backup of a library runs at a time. The result is kept in `backup.json`; the apps show it.

## Schedule

`backup_due()` is true when a server is set up, the schedule is not `off`, and the last backup is at least a day (or a week) old, less an hour so the time does not drift. After a failed attempt it waits an hour. The apps ask it when they come to the foreground and in their background work (iPad: `BGProcessingTask`; Android: WorkManager on an unmetered network; HarmonyOS: only while the app is open for now), and then call `back_up_now`.

## Restoring

`list_webdav_backups(url, user, password)` (or `list_backups(password)` on a library) lists every `Inkstead-*.zip` and `Inkstead-*.zip.age` in the folder, newest first, with its size, the time from its name and whether it is encrypted.

`restore_webdav_backup(url, user, password, name, target_dir)` downloads the zip next to `target_dir`, checks that it holds `.inkstead/library.json`, unpacks it into `target_dir` (which must be empty), skipping paths that would leave the folder, and gives the library a new id. It is a new library next to the one it came from: its own cache and no sync setup. When anything fails the folder is emptied again. The apps restore into a fresh folder and switch to it; the library that was open is kept aside as when joining another library.
