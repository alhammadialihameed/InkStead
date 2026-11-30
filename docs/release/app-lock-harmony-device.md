# HarmonyOS app lock: what only a device can show

Until November 2026, the lock screen in the main window was built inside the share sheet, so it never covered the app.
Now it lies over the page, and each window has two more covers over its sheets, dialogs and menus: the lock screen as
a dialog (`encryption/LockLayer.ets`) and a window of its own (`encryption/LockWindow.ets`). None of this has run on a
device. Use a test library and a device with a lock screen PIN.

Do each step on a phone, a tablet (also in split screen and as a free window) and a 2-in-1, on API 12 and on the newest
version. Use touch, a pen, a pointer and a hardware keyboard, and the screen reader. "Nothing behind the lock" means
that nothing of the app shows, can be tapped or takes a key, and that the screen reader reads only the lock screen.

1. **Lock on, Lock after: Immediately.** Go Home and come back. One prompt asks for the face, fingerprint or PIN. Cancel
   it: the lock screen stays, and nothing behind the lock. Unlock asks again. Pass: the app is as you left it, and takes
   taps and keys again.
2. **Cold start.** Close the app and open it. Record the screen and look at each frame: none may show the library
   before the lock.
3. **Something open before the lock.** Repeat step 1 with each of these open: a sheet, a full-screen cover, a dialog, a
   menu, a context menu, the time picker, the text selection menu, the soft keyboard, Settings, and a toast. Type
   something unsaved first, also in a note and in a dialog. Nothing behind the lock, also in a recording of the moment
   of the return, and all the text is still there after the unlock. On a 2-in-1, check that menus aren't above the lock.
4. **Something that opens while locked.** Lock, then let each of these arrive: a device that asks to be added (with
   Add a device closed and open), a request to join a shared library, an `inkstead://join` link, a reminder, a shared
   web page, and an assistant request. Nothing shows until the unlock. Then each one opens once.
5. **A request and the lock.** Open "Add this device?" and lock. After the unlock, the request is asked about again and
   Add works. Repeat with one that ends while locked (wait 5 minutes): after the unlock, a message says so, and the
   device wasn't added. Repeat with Let in and Decline in the share sheet.
6. **Size.** While locked, turn, fold, half fold and unfold the device. Change the split, and resize, move and maximize
   a free window. The lock always covers the whole window, also under the status bar.
7. **Two windows.** With "5 minutes" and full-screen windows: leave one, use the other for 6 minutes, then go back to
   the first one. Both are locked, and nothing of the first one shows before that, also in a recording. Do the same in
   the other order, and the control with 4 minutes: no lock. Then leave both and come back to the extra one only. Also
   try:
   - closing the extra window, and opening it again from the app after 6 minutes
   - letting the system bring back only the extra window (close the app from the task view with both open): it starts
     locked
   - turning the device and changing the split while one window is away
   - changing the device's clock and time zone forward and back, and letting the device sleep for 6 minutes
   After an unlock, no old time locks it again, and a window that's still away counts from the unlock. With
   "Immediately", each return locks, also from one full-screen window to another, and opening a new window may ask for
   the unlock. **Make the system's prompt go away in every way** (cancel, Home, a call,
   recent apps, locking the device, too many tries): Unlock always asks again. **Unlock 10 times in a row with each kind of check (PIN, face and fingerprint): it may never ask again
   right after a successful unlock.** If it does, write down the order of the events. It must be fixed before release.
8. **Back.** On the lock screen, Back (the gesture and the key) leaves the app. Coming back, it is still locked.
9. **Quick capture while locked, on.** First make another note with a name and a text you can recognize. Start a
   capture with a sheet open before the lock. Only an empty text page with Done shows. It has no toolbar, links,
   search or pictures. Try to find the other note's name and text: type `[[`, use the text menu, the soft keyboard and
   its toolbar, keyboard shortcuts, a pen, drag and drop, and the screen reader. Neither may show, and the text menu
   only has Cut, Copy, Paste and Select all. Done and Back go to the lock screen, which asks for the unlock. Lock again
   while the note is open: it closes, and its text is saved. Also try:
   - **Another device changes the note while you type in it:** its text never shows over the lock. After the unlock, its
     text is still in that note, and all of yours is in a new one. Do the same with a file that another app changes.
   - **The note is deleted on another device,** and another note gets its name: that note doesn't change or show.
   - **A full disk, Done and Back:** the first time keeps the note open with a message. The second goes to the lock
     screen, and Unlock works. Typing in between brings the message back first. Close the sheet after the unlock: it
     doesn't come back by itself, only after the next unlock or for another note. Close and open the main window while
     an extra one stays open: the sheet shows again.
   - **A full disk while typing:** the note stays open with a message. Lock again and unlock: a sheet shows the text. Save again and
     Copy work. Lock while that sheet is open: it doesn't show. Closing the app now loses the text, which is open before
     release.
   - **Paste:** it only pastes when you choose it. Write down what the system shows or asks. Also find out whether a
     capture can open **while the device itself is locked**. If it can, write down how. Paste must be off there.
   Off: the capture waits for the unlock. With an extra window open, only the main window shows the note.
   **All windows closed while the app still runs** (for example during a recording): after the time away, an assistant
   request counts as locked, and so does the next window.
10. **Task view and screenshots.** The app also didn't ask for the permission `ohos.permission.PRIVACY_WINDOW`, which
    hiding Inkstead there needs. With the lock on, with a locked notebook open, with the recovery code on screen and
    with a quick note over the lock: the task view shows nothing of Inkstead, also right after leaving, and a
    screenshot and a screen recording show nothing. The log has no "privacy mode failed". With the lock off and none of
    these open, they work as usual (the control).
    **When privacy mode fails** (`--ps applock.fail privacy` in a debug build, then open a recovery code, a locked
    notebook, and both at once): a warning comes first, and nothing shows before Show anyway. Back leaves it unseen, and
    it can be opened again in the usual way. The warning comes each time it's opened, and also when switching back to
    its tab. With Show anyway, open each sheet and menu in the notebook, such as the page overview. Then go Home, open
    recent apps, pull down notifications, use split screen, and lock the device, each 20 times. Record the screen and
    look at each frame and at the picture in recent apps: **any private part that shows after the window stops being
    active blocks the release.** Coming back to that window shows it again, with nothing lost. If it stays covered
    while its window is active, write down the device. Then use `--ps applock.fail none`: within a few seconds, a
    message says that it works. Make it fail again while it shows: the warning comes back. With two of these screens
    open, closing one changes nothing for the other, also in two windows. **Screenshots may work when privacy mode
    fails, and no text may promise otherwise.**
    **A locked notebook in a tab that came back at the start,** in the main and an extra window, and one that is locked
    while it's open: the task view and screenshots show nothing of it.
11. **The second display of a presentation.** Leave the app while presenting with the lock on, come back and let it
    lock: the other display is black from the moment you leave until the unlock, also in a recording. A presentation
    that starts while the app is covered starts black.
12. **A cover that can't open or goes away.** In a debug build: `aa start -a EntryAbility -b org.inkstead.app --ps
    applock.fail window --ps applock.test on`, then the same with `layer`, each with a sheet, a dialog, a menu and a
    toast open. The other cover hides all of them. With `layer,window`, the app goes to the background, and again each
    time you come back. Record the screen and look at **each frame**, at least 20 times, with each kind of layer and
    with many returns in a row. **Any frame that shows something private blocks the release.** Write down whether the
    person can reach Unlock: today that isn't solved, and it blocks the release. With `--ps applock.fail none` it comes
    back locked, and after `--ps applock.test off` everything that was open is still there. Also start the app with
    all of them failing (`aa force-stop org.inkstead.app` first): the lock screen shows, with Unlock. Then repeat this
    for an extra window, and for one window that comes back alone. Open and close many sheets and menus right before
    and after each lock, turn the device, and change the theme and language while locked: after each unlock, no lock
    screen stays behind. Also look for a layer whose content is gone while the layer stays, and for a step that never
    ends. **A cover that stays after the unlock or after a short absence blocks the release:** write down the events. In a build without these switches, also check that the log never says "a cover could not be
    shown or closed". If it does, write down the device: it must be fixed before release.
13. **Opening while locked, and closing the app.** While one of these runs, lock the app: joining a shared library,
    adding this device to a library, restoring a backup, and recovering with the code. The open library doesn't
    change until the unlock. Then it opens with every item. Repeat each one, but close the app from the task view
    before the unlock: the library opens after the next unlock, and nothing is missing. Then let two end while locked,
    for example a restore and then a join, and close the app: after the unlock, both were opened in that order, and
    the restored one is "My library". **An own library that was replaced can't be opened again from the app,** also on
    main, although its folder stays. That's open before release. Use test libraries only.
14. **Exports and sharing.** Start each export and share (a page, notebook, folder, the whole library, a PDF copy, a
    quiz, slides, an invite link and selected text) and lock the app right away, with a large library too. No save
    screen, share panel or preview opens before the unlock. Then it opens once, in the window where it started. With
    "5 minutes", go to the background, to the task view or to another window right after the start: it opens only once
    its own window is in front again. Close that window: nothing opens in another one, and a message says that it
    didn't work. If one never opens although its window is in front, write down the device and the log. Also lock the
    app while a save screen or share panel is open, and write down what it shows: that screen is the system's own, so
    the lock can't cover it. If the app ends while one waits, its copy can stay in the app's cache. The app doesn't
    remove it, because another app could still be using a copy.
15. **The setting can't be read.** Today a read error at the start counts as off, so the app opens unlocked. Ali has
    to decide what should happen instead, also on a device without a PIN. This stays open before release. Don't pass
    this step before that decision and its tests are in. With the lock on and a read error at the start, change Lock
    after: the app locks straight away in every window, with unsaved text kept, and nothing changes. After the unlock,
    changes work.
16. **Outside the app while the lock is on,** also while it is unlocked. Play a recording and a voice note, and run
    the study timer with a subject. The media controls say "Inkstead", and the notification doesn't name the subject,
    also after turning the lock on while they run. Turn the lock off: both name them again. Look at reminders, live
    views, service cards and recent documents too, and write down each one that shows a name or text.

17. **Saving the setting.** In a debug build, use `--ps applock.fail open`, then `put`, then `flush`. With each, turn
    the lock on, and on another run off, and change Lock after and quick capture. After a check that passes, a message
    says that the change couldn't be saved, and the screen keeps showing the old choice. Close the app and start it
    again: the old choice still applies. Repeat with a full disk. Then use `--ps applock.fail none`: the same changes
    work, and still apply after a restart. Change two things quickly, also while one is still being saved: both are
    still there after a restart. The switch may move for a moment after a tap (at most 0.15 seconds in the code), but
    it shows the new choice only once that is saved.

The device tests in `ohosTest/ets/test/AppLock.test.ets` (debug builds) also run the real lock screens and covers, but
without the prompt. They don't replace these steps. Show once, in a copy that you throw away, that they fail:

- without the lock screens in Index and WindowPage **and** without `LockCovers.add`: the tests that tap on what was
  open before the lock;
- with `MarkdownEditor` instead of `LockedNote` in LockPage: `theQuickNoteOverTheLockShowsNothingElse`;
- with one shared time for all windows, as in 08d686f3f:
  `aWindowAwayTooLongLocksAllWhileTheOtherWasUsed_main` and `_extra`;
- without the `AppLockCenter` calls in WindowAbility, as on main: `onlyTheExtraWindowComesBackAndLocks`;
- without `LockState.whileUnlocked` in `saveExports`: `anExportThatTheLockOvertakesWaitsForTheUnlock`;
- without `coverFailed`: `withoutAnyCoverInksteadLeavesAndLosesNothing`;
- with the way main saved the setting (memory first, without waiting for `flush`) in `LockSetting.apply`: the tests in
  the local suite `LockSetting`.

Main has no `applock.test`, so the tests can't show this there. Both windows must be full screen, over each other, for
the tests with two windows. On a device that shows them next to each other, they fail, and that doesn't prove anything.
