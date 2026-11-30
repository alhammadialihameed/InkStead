# HarmonyOS app lock: what only a device can show

Until November 2026, the lock screen in the main window was built inside the share sheet, so it never covered the app.
Now it lies over the page, and each window also has its own lock window (`encryption/LockWindow.ets`) over its sheets,
dialogs and menus. None of this has run on a device. Use a test library and a device with a lock screen PIN.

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
9. **Quick capture while locked, on.** Start a capture with a sheet open before the lock. Only the note shows. Writing,
   the soft keyboard, the menus, pictures and recording work. Back goes to the lock screen, which asks for the unlock.
   Lock again while the note is open: the note closes and its text is saved. Off: the capture waits for the unlock.
10. **Task view and screenshots.** The app also didn't ask for the permission `ohos.permission.PRIVACY_WINDOW`, which
    hiding Inkstead there needs. With the lock on, with a locked notebook open, with the recovery code on screen and
    with a quick note over the lock: the task view shows nothing of Inkstead, also right after leaving, and a
    screenshot and a screen recording show nothing. The log has no "privacy mode failed". With the lock off and none of
    these open, they work as usual (the control).
11. **The second display of a presentation.** Lock while presenting. Write down what the other display shows: the lock
    doesn't cover it today.
12. **If the lock's window can't be made,** the log says "app lock: its window could not be shown". The lock screen in
    the page is still there, but a sheet that was open could be above it. Write down any device where this happens: it
    must be fixed before release.

The device tests `theLockCoversTheLibraryAndTakesItsTaps` and `theLockCoversAMenuThatWasOpen` (debug builds) also run
the real lock screens, but without the prompt. They don't replace these steps.
