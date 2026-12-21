# A device's secrets live in the system keystore

Spec 08 (privacy point 6) and SYN-03 say a device's keys live only in the system keystore. Until now the core kept
them in files in the app's private folder: `sync.json` held the identity, device and box seeds, the library keys and
the recovery secret, and `cloud.json` held the cloud accounts' refresh tokens and WebDAV app passwords. The files are
left out of backups and are mode 0600, but anything that can read the app's container can read them, and they rely on
each app getting the backup flags right. We decided that the apps give the core a keystore and the core keeps the
secrets there: the Keychain on Apple, the Android Keystore, HUKS on HarmonyOS.

## Considered Options

- **Files in the app's private folder (as it was).** Simple and the same on every platform, but against the spec,
  and one backup or migration mistake carries the keys to another device; rejected.
- **The app reads and writes the keystore itself, and passes keys into each core call.** Keeps the core free of
  platform code, but every sync entry point would need new parameters, and the apps would each re-implement which
  secret belongs where; rejected.
- **A keystore callback the app registers once (chosen).** The core asks a `SecretStore` (`get`, `set`, `remove`)
  for named items: `sync/<library id>` (one JSON item with the seeds, library keys and recovery secret) and
  `cloud/<library id>` (the cloud accounts). The files keep only what is not secret. Without a registered store the
  core keeps today's files, so a platform can adopt it on its own schedule.

## Consequences

- **Moving existing keys.** On load, secrets still in a file are written to the keystore, read back and compared, and
  only then removed from the file. A failure at any step leaves the file as it was, and the next load tries again.
  Moving twice changes nothing.
- **Never silently regenerate.** When `sync.json` says a library syncs but neither the file nor the keystore has its
  secrets (the keystore was reset), the core returns `SecretsMissing`. The app offers the recovery-code path when the
  library has a server (the status still names it from `sync.json`). Without a server there is no recovery bundle, so
  it offers turning sync off here, to add the device again from another one. The core never makes new keys there,
  which would orphan the library on the server and on the other devices.
- **Locked is not lost.** The store answers found, not found, or unavailable. Unavailable (Apple:
  `errSecInteractionNotAllowed` before the first unlock) is `SecretsUnavailable`: the library opens without sync and
  tries again when the app comes back (`resume`), and the status says to unlock the device; nothing offers the
  recovery code. Turning sync on while this device is set up to sync but not running is refused (turn sync off
  first), and cloud accounts are not saved while the keystore cannot be read, so nothing saves new keys or a shorter
  account list over the ones the keystore still holds. After a reset the cloud accounts are gone, so connecting one
  again starts a new list.
- **A refused write keeps the keys.** When the keystore refuses on save, the secrets go into the file rather than be
  lost; the next load moves them.
- **Restores.** Items are stored so that they never leave the device (Apple: a `ThisDeviceOnly` accessibility, not
  synchronizable). A restore onto a new device finds neither files (left out of backups) nor items, and the person
  joins as a new device, as before. The device id moved out of the preferences for the same reason (#879).
- **Hard to reverse.** Once the files no longer hold the secrets, an app version without the keystore cannot read
  them. Older versions are not supported after the update.
- The recovery secret moves too; nothing new shows in the UI.

## Follow-ups

- **Apple:** the Keychain store (`kSecClassGenericPassword`, service `org.inkstead.sync`,
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` because sync runs in the background after the first unlock, not
  synchronizable), registered at launch before any library opens; `SecretsMissing` offers the recovery code.
- **Android:** a `SecretStore` on the Android Keystore: an AES-GCM key in `AndroidKeyStore`
  (`setUserAuthenticationRequired(false)`, so background sync works), each item encrypted with it and kept in the app's
  no-backup files (`noBackupFilesDir`) or EncryptedSharedPreferences; register it before a library opens; map
  `SecretsMissing` to the recovery-code screen.
- **HarmonyOS:** a `SecretStore` on HUKS: an AES key generated in HUKS, items encrypted with it and kept in the app's
  private, non-backed-up storage (the core's napi layer needs the same `set_secret_store` export); map
  `SecretsMissing` the same way.
- **Tests on each platform:** the store's round trip, the attributes that keep items on the device, and an end-to-end
  move of an existing library's keys.
