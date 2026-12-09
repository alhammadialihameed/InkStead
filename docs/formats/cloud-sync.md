# Cloud folder sync, version 1

How a library syncs through the person's own Google Drive, Dropbox or OneDrive (SYN-29), as written in `core/crates/inkstead-core/src/sync/cloud/`. The provider is a dumb mailbox: devices put encrypted files in the app's own folder and read the others'. Nothing in it is readable without the library key; the provider sees file sizes, times and the hex ids below. A library can use a server, the LAN and one or both providers at once; what the transports share is in [sync-client.md](sync-client.md#transports-syn-09-syn-29).

## Signing in

OAuth 2 with PKCE (S256) and the app's own client id; there is no client secret in the app.

1. `cloud_auth_start(provider, client_id, redirect_uri)` on a library (or `cloud_auth_start_for_join` on a new device) returns `{url, state}`. The app opens `url` in the system browser or an auth session.
   - Google Drive: scope `https://www.googleapis.com/auth/drive.appdata` (the hidden app data folder only), `access_type=offline`, `prompt=consent`.
   - Dropbox: an app with the "App folder" access type, `token_access_type=offline`.
   - OneDrive: Microsoft Graph through the `common` tenant (personal, work and school accounts), scope `Files.ReadWrite.AppFolder offline_access` (the app folder `Apps/Inkstead` only).
2. The provider sends the person to `redirect_uri?code=...&state=...`. The app passes that whole URL to `cloud_auth_finish(redirect_url, device_name, platform)` (or `start_join_from_cloud`). The core exchanges the code with the verifier, keeps the access and refresh tokens, and refreshes them itself (before expiry and once on a `401`).

A sign-in waits at most 30 minutes and works once. An empty client id fails with "... is not configured in this build".

`cloud_auth_finish` turns sync on first when it was off (keys, no server, as `enable_sync("")`), then starts syncing through the provider. `disable_cloud_sync(provider)` stops on this device; the files stay in the provider.

The accounts live in `cloud.json` next to `sync.json` (mode 0600):

| Field | Meaning |
|---|---|
| `accounts[].provider` | `google_drive`, `dropbox` or `onedrive` |
| `accounts[].client_id`, `redirect_uri` | as signed in |
| `accounts[].endpoints` | the provider's URLs (a test can point them at a fake) |
| `accounts[].tokens` | `access_token`, `refresh_token`, `expires_ms` |

## Layout

Paths are relative to the app folder. On Google Drive there are no folders: each file's name is its whole path, with `appDataFolder` as its parent. On OneDrive the app folder is `special/approot`, and files are written with a simple upload to `approot:/<path>:/content`, which makes the folders on the way.

| Path | Content |
|---|---|
| `<space>/keys.bin` | the roster (JSON, below) |
| `<space>/log/<device>/<seq>.bin` | a batch of one device's envelopes |
| `<space>/pair/<device>.req` | a new device's join request |
| `<space>/pair/<device>.acc` | the answer to it |
| `<space>/blobs/<id>/<epoch>/<nnnnnn>.bin` | part `n` (from 0, 6 digits) of a sealed blob, 4 MiB each but the last |
| `<space>/blobs/<id>/<epoch>/done.json` | `{"v":1, "total", "parts", "part"}`, written after the last part |

`<space>` is the space id and `<device>` the device key, both in lowercase hex; `<seq>` counts from 1, as 20 digits. A device writes only its own `log/<device>/` files and never changes one once written.

A batch file is `IKL1` followed by `u32 BE length ‖ Envelope` (protobuf, `seq` 0) repeated, at most about 1 MiB.

The roster is `{"v":1, "entries":[{"entry","sig"}], "keyboxes":[{"epoch","device","sealed","sig"}]}` (base64url): device-list entries (`DeviceListEntry`, as on a server) signed with the person's identity key, and library keys sealed to each device's box key, signed with the identity key over `"inkstead-keybox-v1" ‖ u32 BE epoch ‖ u16 BE length ‖ device key ‖ sealed`. Entries form a set: merging two rosters keeps every valid entry, and a `REMOVE` entry wins over any `ADD`. Whoever can write to the folder can delete entries but not forge them.

## A round

A device runs a round when it starts, when it has new envelopes, and on a change in the folder: Dropbox's `list_folder/longpoll`, or every 3 seconds for Google Drive (`changes.list` from a page token) and OneDrive (`approot/delta` from the last delta link; `delta` names items by id, so the device keeps the folder tree of the app folder to turn ids into paths, and starts over with a full listing on `410 Gone`).

1. List what changed (the full listing on the first round).
2. Merge `keys.bin` into its roster when it changed; write it back when this device knows more entries or keyboxes. A device that finds itself removed stops.
3. Upload its own envelopes not uploaded yet as new batch files (store keys `cloud:<provider>:seq` and `:up`). After turning sync through a provider off and on again, numbering continues after the files already there.
4. Read every other device's new batches in order (store key `cloud:<provider>:read:<device>`), check and apply them as from any other transport, and skip those already applied.
5. Answer join requests (below).
6. Files (below), at most 16 parts per round; the next round follows at once.

Errors: `429`, `5xx` and rate-limit answers wait and try again with a growing pause (up to a minute); a full account shows "Your Google Drive is full. Changes stay on this device."; a refused refresh token shows "Sign in to ... again."

## Files

How files travel in general is in [sync-client.md](sync-client.md#files-syn-18). In the folder each blob is stored sealed, in parts (layout above), so neither the Drive multipart limit nor the Dropbox upload limit is reached and an interrupted upload or download goes on part by part:

- **Upload.** For every blob this device has whose `done.json` is not listed: the parts not listed yet, then `done.json`. A blob with a `done.json` is never uploaded again, by any device.
- **Download.** For every wanted blob with a `done.json` (and not being downloaded through another transport): read `done.json`, then the parts from where an earlier download stopped (`blobs/<id>.part` in the app data folder, when its total and epoch match), then check and keep the blob.

Part files are never changed once written; `<epoch>` keeps blobs sealed in different epochs apart. Readers ignore other files under `blobs/`, so a later version can add some.

## Joining through the cloud

On the new device: `cloud_auth_start_for_join`, the sign-in, then `start_join_from_cloud(provider, client_id, redirect_url, target_dir, app_data_dir, device_name, platform)`. It finds every `<space>/keys.bin` in the folder and writes `<space>/pair/<device>.req` in each:

`{"v":1, "device", "box", "at_ms", "sealed":[{"to": <box key>, "data": <crypto_box_seal of {"name","platform"}>}]}`

with the name sealed to every device in the roster, so the folder never holds it in plain text. Both devices show a 6-digit code: `BLAKE3(derive_key("inkstead cloud join code v1") ‖ request file)`, first 4 bytes as a big-endian number mod 1,000,000. There is no shared secret here; the code ties the request the person approves to the device that shows it.

A device of the library that reads a request less than 10 minutes old shows it through `pairing_request()` (the same call as a server or LAN pairing) and waits for `answer_pairing(id, accept)`. On yes it adds the device to the roster with a keybox for every epoch (and, when the library has a server, to the server's device list), writes the roster, and writes `<device>.acc`: `crypto_box_seal` to the new box key of `{"v":1, "person", "shared", "keys": {"<epoch>": <key>}}`, where `shared` is the shared part of `sync.json` without keys. On no it writes `{"v":1,"refused":true}` in plain text.

`JoinPending.finish()` on the new device looks for the answer every 2 seconds for 5 minutes, deletes its request and answer files, writes `sync.json` and `cloud.json`, opens the library and reads everything from the folder.

## WebDAV and Nextcloud

Folder sync over WebDAV (SYN-19) uses the same mailbox, in the folder `Inkstead Sync/` of the person's files on the server, with an app password instead of OAuth: `enable_webdav_sync(url, user, password, device_name, platform)` checks the sign-in the way backups do (a Nextcloud address becomes its files folder), makes the folder and keeps the address, user name and app password in `cloud.json` (mode 0600, like the other providers' refresh tokens). Called again with a new app password it signs in again without starting over. A new device joins with `start_join_from_webdav`, which leaves its request in the same folder. The provider key is `webdav`, the transport `WebDav`.

Changes are found with `PROPFIND` (depth 1) per folder. On Nextcloud a folder's ETag changes whenever anything below it changes, so a folder with the ETag seen last time is not listed again and a quiet library costs one request per check; the link looks every 15 seconds. Other servers don't promise that, so there every folder is listed each time and the link looks every 60 seconds. A file is known by its ETag, or by its size and time when the server sends none. A `PUT` into a folder that went away makes it again (`MKCOL`). A refused password shows as "Sign in to WebDAV again."

## Setting the OAuth client ids

Each app build brings its own client ids; the core takes them as arguments. With an empty id the app shows the option disabled with "Not configured in this build". How to get them:

- **Google Drive**: in the Google Cloud console make an OAuth client of type iOS (bundle id) or Android (package name and signing certificate SHA-1), enable the Drive API, and add the scope `drive.appdata` to the consent screen. The redirect URI is the reversed client id scheme (`com.googleusercontent.apps.<id>:/oauth2redirect`) on iOS and the package name scheme on Android.
- **Dropbox**: in the Dropbox App Console make a "Scoped access" app with "App folder" access, the permissions `files.content.read` and `files.content.write`, PKCE allowed, and the app's redirect URI (for example `org.inkstead.app:/oauth`) added.
- **OneDrive**: in the Microsoft Entra admin center register an application for "Accounts in any organizational directory and personal Microsoft accounts", add a "Mobile and desktop applications" platform with the app's redirect URI (`org.inkstead.app://oauth` on Android and HarmonyOS, as Entra only takes custom schemes as `scheme://`; on iPad Microsoft's form `msauth.<bundle id>://auth`), and add the delegated Graph permissions `Files.ReadWrite.AppFolder` and `offline_access`. No client secret.

Where the apps read the ids is in each app's README.
