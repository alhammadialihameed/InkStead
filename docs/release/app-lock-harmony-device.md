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
7. **Two windows.** With "Immediately" and with "1 minute": leave both windows and come back to the extra one only. It
   locks. Unlock in one window: both open. Switching between the windows doesn't lock. Let the system bring back only
   the extra window (close the app from the task view with both open): it starts locked.
8. **Back.** On the lock screen, Back (the gesture and the key) leaves the app. Coming back, it is still locked.
9. **Quick capture while locked, on.** First make another note with a name and a text you can recognize. Start a
   capture with a sheet open before the lock. Only an empty text page with Done shows. It has no toolbar, links,
   search or pictures. Try to find the other note's name and text: type `[[`, use the text menu, the soft keyboard and
   its toolbar, keyboard shortcuts, drag and drop, and the screen reader. Neither may show, and the text menu only has
   Cut, Copy, Paste and Select all. Done and Back go to the lock screen, which asks for the unlock. Lock again while
   the note is open: it closes, and its text is saved. Do the same with a full disk: the note stays open with a
   message, and no text is lost. Off: the capture waits for the unlock. With an extra window open, only the main
   window shows the note.
10. **Task view and screenshots.** The app also didn't ask for the permission `ohos.permission.PRIVACY_WINDOW`, which
    hiding Inkstead there needs. With the lock on, with a locked notebook open, with the recovery code on screen and
    with a quick note over the lock: the task view shows nothing of Inkstead, also right after leaving, and a
    screenshot and a screen recording show nothing. The log has no "privacy mode failed". With the lock off and none of
    these open, they work as usual (the control).
11. **The second display of a presentation.** Leave the app while presenting with the lock on, come back and let it
    lock: the other display is black from the moment you leave until the unlock, also in a recording. A presentation
    that starts while the app is covered starts black.
12. **A cover that can't open.** In a debug build: `aa start -a EntryAbility -b org.inkstead.app --ps applock.fail
    window --ps applock.test on`, then the same with `layer`, each with a sheet, a dialog, a menu and a toast open.
    The other cover hides all of them. With `layer,window`, the app goes to the background without showing anything,
    also in a recording, and again each time you come back. With `--ps applock.fail none` it comes back locked, and
    after `--ps applock.test off` everything that was open is still there. Also start the app with all of them
    failing (`aa force-stop org.inkstead.app` first): the lock screen shows and stays. Then repeat this for an extra
    window, and for one window that comes back alone. In a build without these switches, also check that the log
    never says "a cover could not be shown". If it does, write down the device: it must be fixed before release.
13. **Opening while locked, and closing the app.** While one of these runs, lock the app: joining a shared library,
    adding this device to a library, restoring a backup, and recovering with the code. The open library doesn't
    change until the unlock. Then it opens with every item. Repeat each one, but close the app from the task view
    before the unlock: the library opens after the next unlock, and nothing is missing.
14. **Exports and sharing.** Start each export and share (a page, notebook, folder, the whole library, a PDF copy, a
    quiz, slides, an invite link and selected text) and lock the app right away, with a large library too. No save
    screen, share panel or preview opens before the unlock. Then it opens once, in the window where it started.
    Close the app while one waits, and start it again: the app's cache has no copy left. Also lock the app while a
    save screen or share panel is open, and write down what it shows: that screen is the system's own, so the lock
    can't cover it.
15. **The setting can't be read.** Today a read error counts as off, so the app opens unlocked. Ali has to decide what
    should happen instead, also on a device without a PIN. This stays open before release. Don't pass this step
    before that decision and its tests are in.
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
- without `LockState.whileUnlocked` in `saveExports`: `anExportThatTheLockOvertakesWaitsForTheUnlock`;
- without `coverFailed`: `withoutAnyCoverInksteadLeavesAndLosesNothing`;
- with the way main saved the setting (memory first, without waiting for `flush`) in `LockSetting.apply`: the tests in
  the local suite `LockSetting`.

Main has no `applock.test`, so the tests can't show this there.
