# Sync and devices

The one design of Settings › Sync and devices (flow 7) on iPad, Android and HarmonyOS. The behavior is in
the spec (SYN-06, SYN-09, SYN-17, SYN-29); this page says what the screen shows and in which order.

## Sync off

From the top:

1. **Status card**: an icon, "Sync is off" and one line: "Your notes are saved as files on this device. Turn on
   sync to have them on your other tablets and phones too, within a second of writing."
2. Group label **This is my first device**, then the title **Choose how to sync** and the ways to sync, each
   with an icon, a name and speed and price in a few words:
   - Inkstead Sync (shown, not available until the hosted service exists),
   - Your own cloud (Google Drive, OneDrive, Dropbox; iCloud only between Apple devices),
   - Your own server,
   - Same Wi-Fi only.

   Under them: "Every option is end-to-end encrypted. Nobody, including us, can read your notes." A way that
   this build cannot offer is dimmed with the reason, never hidden.
3. Group label **I use Inkstead on another device**:
   - Join a library from another device (scan the code that Add a device shows there, or type it),
   - Restore with a recovery code ("When you no longer have your other devices").

Choosing a way opens what it needs (the provider's sign-in, the server address, the device name) and one
"Turn on sync" button. The iPad opens it as a page of its own, as every row of an iPad settings list does;
Android and HarmonyOS open it under the list. The words, the order and the parts are the same.

The first run's "From another device" and "Set up sync" open this page.

## Sync on

1. Status card: the state, the last sync, how many devices, through which ways, and Sync now.
2. The ways in use (same Wi-Fi, your own cloud) with their own switches.
3. Devices: this device first, then the others with Revoke; Add a device.
4. Shared libraries (where the build has them): Share library.
5. Options: the recovery code, Diagnostics, Turn off sync on this device (asks first).

## Words

Add a device on the old device says what to tap on the new one: "Join a library from another device", in
Settings › Sync and devices. That row has the same name on all three apps.
