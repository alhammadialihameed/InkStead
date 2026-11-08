# WebDAV, Nextcloud and folder backups, version 1

How a library is backed up to WebDAV, Nextcloud or a folder (SYN-19) and restored (SYN-22), as written in `core/crates/inkstead-core/src/backup/`. This is the backup mode of SYN-19; folder sync over WebDAV is described in [cloud-sync.md](cloud-sync.md#webdav-and-nextcloud). Encrypting a backup as a whole with `age` is described in [backup-encryption.md](backup-encryption.md).

## Setting up

On Nextcloud the person signs in with Login Flow v2 (below); on any other server they type the address, the user name and an app password (on Nextcloud also possible: Settings › Security › Devices and sessions › Create new app password).

- `webdav_check(url, user, password)` finds the WebDAV folder: the address as typed (`https://` added when there is no scheme) if it answers a `PROPFIND` with `207`; otherwise, for an address without a path or with `/remote.php/webdav`, the Nextcloud files folder `<origin>/remote.php/dav/files/<user>/`.
- `connect_webdav(url, user, password)` does the same, makes the folder `Inkstead/` there with `MKCOL`, and keeps the address that answered, the user name and the schedule in `<app-data>/libraries/<id>/backup.json`.

The core never writes the password. The apps keep it in the Keychain (iPad), the Android Keystore (an AES key that encrypts it in the app's private preferences) or the HarmonyOS Asset Store, and pass it to every call.

### Nextcloud Login Flow v2

`nextcloud_login_start(server)` takes any address of the server (a WebDAV address or `index.php/…` is cut back to the root), sends `POST <root>/index.php/login/v2` with the user agent `Inkstead` (Nextcloud names the app password after it) and returns the login page and the poll endpoint with its token. The app opens the page in the browser, where the person signs in with whatever the server asks (two-factor included) and grants access. `nextcloud_login_poll(endpoint, token)` posts `token=…` and returns nothing while the server answers 404; once access is granted it returns the server, the login name and a new app password, and the files folder `<root>/remote.php/dav/files/<login>/`. The apps poll every 3 seconds and stop after 20 minutes, when the server forgets the login. The app password then goes to `connect_webdav` (backups) or `enable_webdav_sync` (folder sync) as a typed one would.

### A folder

`set_backup_folder(folder, label, direct)` makes a folder the backup place instead of a server; it replaces a server set up before and keeps the schedule and the encryption switch. With `direct` the core writes there itself: it makes the folder when needed, checks that it takes a file, and refuses a folder inside the library (the next backup would hold the earlier ones). The backups sit right in the folder, with the same names as on a server. iPad: Inkstead's folder in iCloud Drive (`<container>/Documents/Backups`) or any folder picked in Files, kept as a bookmark; HarmonyOS: a folder from the document picker, with its permission persisted where the app may.

Android's document trees are not paths, so there `direct` is false, `folder` holds the tree URI, and the app copies: `make_backup_in(dir)` writes the next backup's files into a folder of the app's (key files first, the zip last, returned in that order), the app copies them into the tree, and `finish_backup(newest, error, present)` keeps the result and returns which of the names in the tree (`present`) to delete: this library's backups beyond the ones kept, with their key files. Restoring copies the backup and its key files out of the tree into a folder of the app's for `restore_folder_backup`.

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
| `folder` | the backup folder when backups go to a folder (a path, or an Android tree URI); absent otherwise |
| `folder_label` | the folder's name as the app shows it |
| `folder_direct` | the core writes into `folder` itself |
| `recipient` | the library's age recipient, kept for encrypted backups made without opening the library |

## A backup

`back_up_now(password)` writes the whole library into one zip and uploads it as `Inkstead/Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip`, the time in UTC and `<library>` the library name made safe for a file name. The zip holds the readable files and `.inkstead/` with the CRDT logs, so a restore keeps the full history; `.inkstead/local/`, which belongs to one copy of the library, stays out. Entries over 4 GiB use zip64.

The zip is written to the app data folder first and deleted after the upload. On Nextcloud a zip over 10 MiB goes up with chunked upload v2 (`MKCOL` of `remote.php/dav/uploads/<user>/<random>` with a `Destination` header, `PUT` of the numbered chunks, `MOVE` of `.file`); other servers get one `PUT`.

Afterwards the backups of this library (the same `<library>` in the name) are pruned: the newest of each of the last 7 days, 4 ISO weeks and 12 months that have one are kept, the rest are deleted. Other files in `Inkstead/` are left alone.

Only one backup of a library runs at a time. The result is kept in `backup.json`; the apps show it.

## Schedule

`backup_due()` is true when a server or folder is set up, the schedule is not `off`, and the last backup is at least a day (or a week) old, less an hour so the time does not drift. After a failed attempt it waits an hour. The apps ask it when they come to the foreground and in their background work, and then make the backup:

- iPad: a `BGProcessingTask` while the iPad charges on a network.
- Android: WorkManager twice a day while charging, on an unmetered network for a server.
- HarmonyOS: a WorkScheduler job (`BackupWorkAbility`) while the tablet charges, on Wi-Fi for a server. It runs in its own process, so it calls `back_up_closed_library(root, app_data_dir, password)`, which makes the backup from the library folder without opening the library (its sync stays with the app). An encrypted backup there uses the recipient kept in `backup.json` and the wrapped keys in `.inkstead/keys/`.

A lock file `backup.lock` next to `backup.json` keeps two processes from backing up the same library at once; one older than two hours is taken over.

## Restoring

`list_webdav_backups(url, user, password)` (or `list_backups(password)` on a library) lists every `Inkstead-*.zip` and `Inkstead-*.zip.age` in the folder, newest first, with its size, the time from its name and whether it is encrypted.

`restore_webdav_backup(url, user, password, name, target_dir)` downloads the zip next to `target_dir`, checks that it holds `.inkstead/library.json`, unpacks it into `target_dir` (which must be empty), skipping paths that would leave the folder, and gives the library a new id. It is a new library next to the one it came from: its own cache and no sync setup. When anything fails the folder is emptied again. The apps restore into a fresh folder and switch to it; the library that was open is kept aside as when joining another library.
