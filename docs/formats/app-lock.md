# App lock and locked notebooks, version 1

How Inkstead locks its interface (UI-26, M9) and what the apps do around locked notebooks (PAG-25, M9). Locked notebooks themselves are part of per-file encryption: see "Locked notebooks" in [encryption.md](encryption.md). Code: `core/crates/inkstead-core/src/applock.rs` and `vault/locked.rs`.

## The app lock

The app lock covers the interface only. The files in the library stay as they are, and sync and recordings keep running while Inkstead is locked. For content that must stay unreadable, a notebook is locked instead.

### The setting

The setting belongs to one device, so locking a tablet doesn't lock a phone. The apps keep it in their own storage under the key `privacy.appLock` (`UserDefaults` on iPad, `SharedPreferences` on Android, `@ohos.data.preferences` on HarmonyOS) as JSON that the core reads and writes:

```json
{ "on": true, "after": 5, "quickCapture": true }
```

| Key | Values | Default |
|---|---|---|
| `on` | true, false | false |
| `after` | minutes away before it locks: 0, 1, 5 or 15 (0: as soon as Inkstead leaves the screen) | 0 |
| `quickCapture` | a widget or shortcut opens a blank note without unlocking | true |

Missing or damaged JSON reads as off. A value of `after` that isn't offered becomes the next shorter choice, so a damaged setting never locks later than asked.

Inkstead stores no secret for the lock: the system checks the person, with biometrics and the device passcode as the way back.

| Platform | Check | App switcher |
|---|---|---|
| iPad | `LAContext.evaluatePolicy(.deviceOwnerAuthentication)` | a window above the app's windows, shown when the scene leaves the screen |
| Android | `BiometricPrompt` with `BIOMETRIC_STRONG or DEVICE_CREDENTIAL` (API 30 and later; `BIOMETRIC_WEAK or DEVICE_CREDENTIAL` before) | `setRecentsScreenshotEnabled(false)` (API 33 and later; `FLAG_SECURE` before) while the lock is on or a locked notebook is open |
| HarmonyOS | User Authentication Kit, face and fingerprint at ATL1 with the PIN as the way back | `window.setWindowPrivacyMode(true)` while the lock is on or a locked notebook is open |

Turning the lock on asks once, so nobody locks themselves out. Without a device passcode the switch is off and disabled, with a short explanation.

### When it locks

`locks_on_return(left_at_ms, now_ms)`:

- when the app starts (`left_at_ms` is null) and the lock is on;
- when the app comes back after being away from the screen (in the background) for `after` minutes or longer; with 0, every time;
- when the clock went back while it was away.

A system sheet over the app (the Face ID prompt, Control Center) doesn't count as being away. `hides_in_app_switcher` is true while the lock is on and while a locked notebook is open, also with the lock off.

On iPad and iPhone, the timer starts when the last Inkstead window leaves the foreground. Returning to any window checks the time away before lifting the covers.

### The lock screen

A full-screen cover over every window of the app, in front of sheets and dialogs too: a lock in a circle, "Inkstead is locked", a line saying how to unlock and an "Unlock" button. It asks once when it shows; the button asks again. Touches and pen input stop at the cover. It mirrors in Arabic like any other screen.

On iPad and iPhone, the cover also takes keyboard focus. The library, editors and their sheets are hidden from VoiceOver while locked. VoiceOver can read the heading and explanation and activate Unlock.

With `quickCapture` on, a capture from a widget, the shortcut or the Control Center control makes a blank typed note and shows only that note's editor over the lock screen: no tabs, no library, no Back to anything else. Closing it goes back to the lock screen. With `quickCapture` off, the lock screen comes first: on iPad and HarmonyOS the capture follows after unlocking, on Android the capture activity opens Inkstead at its lock screen. On Android the capture activity (which shows only the capture) is used as it is. While locked a capture is always a typed note, also when a notebook was asked for, and the system's prompt is taken away while it shows. On HarmonyOS other launches (a reminder, the daily note, an invite link) also wait for the unlock.

The Today widget (iPad) shows "Open Inkstead to see today." instead of tasks and events while the app lock is on.

## Locked notebooks in the apps

- The item menu of a notebook offers "Lock notebook" (not locked) or "Remove lock" (locked). A locked notebook's menu doesn't offer "Remove encryption"; the lock and its encryption go together. Without a password the set-up sheet comes first; while the library is locked, its lock screen.
- Confirm "Lock this notebook?" / "It is encrypted, and opening it asks for Face ID or your passcode each time, also on your other devices. If you forget the password and have no recovery code, it can't be opened." Remove: "Remove the lock?" / "The notebook is stored as plain files again." Toasts "Notebook locked" and "Lock removed".
- The tile of a locked notebook shows the encrypted notebook's lock tile with a shield lock, and "Locked notebook" for screen readers.
- Titles: while a locked notebook may not open, the library, Recent, Pinned, the quick switcher, tabs and the graph show "Locked notebook" instead of its title (`LibraryItem.title_hidden`, `GraphNode.title_hidden`), and its menu offers no Rename. Search and the quick switcher don't find it by its name then, since that would give the title away. "Show titles of locked notebooks" in Settings › Encrypted notes turns this off; it is synced (`showLockedTitles` in the setting `encryption`, see [encryption.md](encryption.md)) and off by default, so titles are hidden unless asked for. The folder name on disk (`Name.ink`) still carries the title.
- Opening asks `notebook_access`: on `Authenticate` the system check (reason "Open “Name”", or "Open “Locked notebook”" while its title is hidden, since the system shows the reason before anyone is checked), on `Unlock` the password screen for encrypted notes; then `grant_notebook` and open. Cancel stays in the library. Search hits, links, the quick switcher, Recent, Pinned and restored tabs all open this way.
- A tab of a locked notebook that may not open shows a shield lock and an "Unlock" button instead of the notebook, and no page preview (iPad, HarmonyOS); on Android the tab closes.
- The notebook's menu has "Lock now", which closes it (`lock_notebooks`).
- When a grant ends (the observer gets `Settings` with path `encryption` and `notebook_access` is no longer `Open`), an open locked notebook closes and a toast says "Notebook locked".

## Strings (en / nl / ar)

App lock / App-vergrendeling / قفل التطبيق · Lock Inkstead / Inkstead vergrendelen / قفل Inkstead · Lock after / Vergrendelen na / القفل بعد ·
Immediately / Direct / فورًا · Quick capture while locked / Snel noteren als vergrendeld / التدوين السريع أثناء القفل ·
Inkstead is locked / Inkstead is vergrendeld / Inkstead مقفل · Unlock / Ontgrendelen / فتح القفل · Unlock Inkstead / Inkstead ontgrendelen / فتح قفل Inkstead ·
Lock notebook / Notitieboek vergrendelen / قفل الدفتر · Remove lock / Vergrendeling verwijderen / إزالة القفل · Lock now / Nu vergrendelen / القفل الآن ·
Notebook locked / Notitieboek vergrendeld / تم قفل الدفتر · Lock removed / Vergrendeling verwijderd / تمت إزالة القفل · Locked notebook / Vergrendeld notitieboek / دفتر مقفل ·
Show titles of locked notebooks / Titels van vergrendelde notitieboeken tonen / إظهار عناوين الدفاتر المقفلة.
