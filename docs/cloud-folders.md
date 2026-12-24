# Libraries in cloud folders and iCloud sync (M8)

Two roadmap items share this design:

1. **Libraries in iCloud Drive, Google Drive, OneDrive and Huawei Drive.** The person opens or creates a library
   in a folder they pick with the system's file picker. The provider's own app moves the files between devices.
2. **iCloud for Apple-only libraries.** Sync through the app's own iCloud container, shown and handled like
   Google Drive, Dropbox and OneDrive sync ([formats/cloud-sync.md](formats/cloud-sync.md)).

They solve different problems. A library in a cloud folder is readable by other apps (Obsidian, a Mac, the
provider's web site) and needs no Inkstead account or key; the provider sees the notes. iCloud sync keeps the
library on the device, merges every edit through the CRDT log and stores only encrypted files in iCloud, like
the other own-cloud backends.

## What the core already does

A library is a plain folder, and the format was made for folders that a cloud drive syncs
([formats/library-format.md](formats/library-format.md)):

- Each device writes its CRDT log only to `.inkstead/crdt/<device>/`, so two devices never write the same log
  file. Readers read every device's folder.
- The device id lives in app storage, not in the library, so devices never share one.
- `resume()` reads the folder for changes made outside Inkstead (SYN-02): new, gone, renamed and changed
  items, with a three-way merge for notes.

What was missing, and what this milestone adds to the core:

| Problem in a cloud folder | What the core does now |
|---|---|
| Another device's log records arrive in the folder while the library is open | `rescan()` reads new records in every device folder and applies them like updates that came through sync, before it looks at the files. |
| A note's file arrives before the log record that made it | A new or changed file that the log does not explain waits until it has stayed the same for a settle time (20 s) before it becomes a new item or is merged in. Otherwise the same text could be merged twice, once from the file and once from the log. |
| Files that are not on the device yet (iCloud's `.Name.icloud` stand-ins, files a provider can't read right now) | Such an item counts as present: it is never trashed, and its content is not read. `cloud_folder_status()` lists them, so the app can ask the provider to download them. |
| Two devices write the same file from the same document | A device does not write a file whose content on disk is already what it would write, so the provider sees no change and makes no conflict copy. |
| The provider keeps two versions of a file (a conflict) | The app saves the other version as `Name (conflict <device> <date>).ext` with `conflict_copy_name()`, unless it is a file the core rebuilds from the log (notes, pages, `book.json`, everything in `.inkstead/`). |

This is the **cloud folder mode**, chosen when the library is opened (`open_library_in_cloud_folder`). A
library on the device works as before.

## iPad (iCloud Drive, Google Drive, OneDrive and other File Provider apps)

What works:

- **Open a folder** and **New library in a folder** with `UIDocumentPickerViewController(forOpeningContentTypes:
  [.folder])`. Every provider that has a File Provider extension shows up: iCloud Drive, Google Drive, OneDrive,
  Dropbox, Nextcloud and others.
- The app keeps a **security-scoped bookmark** of the folder (`bookmarkData(options: .minimalBookmark)` is not
  enough for File Provider folders; a plain bookmark from a security-scoped URL is). On launch it resolves the
  bookmark, renews it when it is stale, and calls `startAccessingSecurityScopedResource()` for as long as the
  library is open.
- Before the core opens or rescans the library, the app does a **coordinated read** of the folder
  (`NSFileCoordinator.coordinate(readingItemAt:options:[])`). For a folder that downloads what is missing and
  waits for writes of other presenters to finish. The core then reads the files inside the accessor block.
- An `NSFilePresenter` on the folder tells the app when the provider changed something; after a short pause
  the app calls `rescan()`. It also rescans when it comes to the foreground and every 30 seconds while the
  library is shown.
- For iCloud Drive the app also asks for the files in `cloud_folder_status().not_local` with
  `startDownloadingUbiquitousItem(at:)`.
- Conflicts: `NSFileVersion.unresolvedConflictVersionsOfItem(at:)` for files the presenter reports; the other
  versions become conflict copies as described above, then are marked resolved.
- The library on the device (the app's Documents folder) stays the default. Settings › Library shows where
  the library is and lets the person go back to it. Switching closes the library and opens the other one;
  nothing is copied or deleted.

What does not work, and why:

- The core writes with plain file calls, not inside a coordinated write per file: the core writes many small
  files and the File Provider and iCloud daemons pick up such writes in a folder the app has access to. The
  coordinated read before each rescan is what makes the files appear.
- iCloud Drive needs no capability for this: it is picked like any other folder. Only iCloud sync uses the
  app's own iCloud container; see below.

### iCloud sync (Apple-only libraries)

A fourth own-cloud backend, `CloudProvider::ICloud`, next to Google Drive, Dropbox and OneDrive. The mailbox
from [formats/cloud-sync.md](formats/cloud-sync.md) is a folder instead of a web API: the app passes
`<ubiquity container>/Sync`, the core writes `keys.bin`, log batches and blob parts there with plain file
calls, and lists the folder every 3 seconds to see what changed. iCloud moves the files. Nothing in the folder
is readable without the library key, and `Sync` is not under `Documents`, so it does not show in iCloud Drive.

- `enable_folder_sync(ICloud, folder, device name, platform)` starts it (it turns sync on first when it was
  off, like `cloud_auth_finish`); `disable_cloud_sync(ICloud)` stops it. The app calls `enable_folder_sync`
  again on each launch with the current container path; that only updates the path.
- Joining: `start_join_from_folder(ICloud, folder, target_dir, app_data_dir, device name, platform)` works like
  `start_join_from_cloud`, with the same 6-digit code and approval on the other device.
- Files iCloud has not downloaded yet appear as `.name.icloud`. The core skips them, and the app downloads
  everything under `Sync` with an `NSMetadataQuery` (scope `NSMetadataQueryUbiquitousDataScope`).
- Status: the same sync card and transport rows as the other backends, with the label "iCloud". When the
  device gives no iCloud (`ubiquityIdentityToken` is nil: no iCloud account, iCloud Drive off, or iCloud off for
  Inkstead) the choice shows "iCloud is off on this device or for Inkstead", and a tap says what to check in the
  Settings app; when the build has no iCloud container it shows "Not configured in this build".

Only Apple devices can join such a library, which is why it is offered only on iPad and iPhone. The other
platforms reach the same library through a server, the LAN, Google Drive, Dropbox or OneDrive at the same
time.

## Android (Storage Access Framework)

Android gives apps no file path for a folder from another app's provider: `ACTION_OPEN_DOCUMENT_TREE` returns a
tree URI that is read and written through `DocumentsContract`. The core reads and writes files by path, so the
library lives in a **working copy** in app storage (`filesDir/libraries/<name>`), opened in cloud folder mode,
and a **mirror** copies changes both ways:

1. The app lists the tree (path, size, last modified) and passes it to `mirror_plan(remote)`.
2. The core compares it with the working copy and with what it remembers of the last mirror run
   (`<app_data_dir>/libraries/<id>/mirror.json`) and returns steps: pull, push, delete here, delete there, make
   folder, keep both.
3. The app does the steps with `ContentResolver` streams and reports each with `mirror_done(step, ok)`.
4. The app calls `rescan()`.

Rules: a file changed only on one side goes to the other side. Deleted on one side and unchanged on the other:
deleted on both. Changed on both sides: a note, page or `book.json` is pulled, and the core merges it (three-way
for notes, and the log has the edits of other Inkstead devices); any other file keeps both, the local one under
a conflict name. This device's own log folder is only pushed, other devices' log folders are only pulled, and
`.inkstead/local/` stays on the device.

The app runs the mirror when the library opens, when it comes to the foreground, every 60 seconds while it is
shown, and a few seconds after a change the core reports.

What does not work, and why:

- Which providers appear in the folder picker is up to each provider app. Local storage, SD cards, Nextcloud
  and other providers that support document trees work. The Google Drive and OneDrive apps for Android offer
  single documents but, at the time of writing, not folders to other apps, so they do not appear. For those,
  Inkstead's own sync through Google Drive or OneDrive is the way; a sync app that keeps a real folder on the
  device (and syncs it with the drive) also works, by picking that folder.
- There is no change notification for most trees, hence the polling.
- The working copy takes space on the device equal to the library.

## HarmonyOS (DocumentViewPicker)

`picker.DocumentViewPicker.select({ selectMode: picker.DocumentSelectMode.FOLDER })` returns a folder URI
(`file://docs/storage/Users/currentUser/...`). With a persisted permission (`fileShare.persistPermission`) the
URI turns into a path through `new fileUri.FileUri(uri).path`, which the app and the core read and write like
any folder. So HarmonyOS opens the folder **directly** in cloud folder mode, as on iPad, with no working copy.
The app activates the permission (`fileShare.activatePermission`) on each launch, rescans on foreground and
every 30 seconds while the library is shown.

What does not work, and why:

- Keeping the permission across launches needs `ohos.permission.FILE_ACCESS_PERSIST`, which an app gets only
  when AppGallery Connect grants it. Without it the app asks for the folder again after a restart (it says so).
- Whether Huawei Drive folders appear in the picker, and whether their files are on the device, depends on
  the Files app of the device. Not tested on a device.

## For the owner

What the code can't do on its own. Nothing here needs a secret in the repository.

**Apple (iCloud sync and the app's iCloud Drive folder)**

1. In the developer account, Certificates, Identifiers & Profiles › Identifiers › `org.inkstead.app`: turn
   on **iCloud** with **iCloud Documents** (CloudKit is not used), and make the container
   `iCloud.org.inkstead.app` (or another name; it goes in step 2).
2. Build with `INKSTEAD_ICLOUD_CONTAINER=iCloud.org.inkstead.app apple/scripts/generate.sh`. That merges
   `apple/project.icloud.yml`, which adds the iCloud entitlements (`com.apple.developer.icloud-container-identifiers`,
   `com.apple.developer.ubiquity-container-identifiers`, `com.apple.developer.icloud-services` = `CloudDocuments`),
   and puts the container id in Info.plist (`InksteadICloudContainer`). Without the variable the app builds
   without iCloud and shows the option as "Not configured in this build".
3. Test on two real devices signed in to the same Apple account. The simulator can sign in to iCloud, but its
   iCloud Drive sync is slow and unreliable, and it needs a provisioning profile with the container.

**Android**: nothing to set up. The folder picker needs no permission.

**HarmonyOS**

1. In AppGallery Connect, request the ACL permission `ohos.permission.FILE_ACCESS_PERSIST` for the app and add
   it to the signing profile.
2. Then add it to `requestPermissions` in `harmony/entry/src/main/module.json5` (it is left out now, because a
   build that declares it without the profile fails to install).
