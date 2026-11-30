// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember

/**
 * True while the app lock covers the app. The app provides it for everything it shows. Only the lock
 * screen itself sets it back to false (WindowsWaitForTheLockTest checks that).
 */
val LocalAppLocked = compositionLocalOf { false }

/**
 * Asked by everything that opens a window of its own (a dialog, sheet, menu or popup): a window that
 * opens while the app is locked would come up above the lock screen, so it waits for the unlock.
 *
 * A window that was open before the lock stays composed, so nothing typed in it is lost. The app
 * hides that window itself while it is locked (AppLockCover). [open] is for windows that are
 * always composed and only sometimes open, such as a menu's `expanded`.
 */
@Composable
fun mayOpenWindow(open: Boolean = true): Boolean {
    val locked = LocalAppLocked.current
    val opened = remember(open) { BooleanArray(1) }
    if (open && !locked) opened[0] = true
    return open && opened[0]
}
