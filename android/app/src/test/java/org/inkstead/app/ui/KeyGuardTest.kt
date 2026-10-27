// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.input.key.Key
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Enter after Go to page never presses Back by itself (C7). */
class KeyGuardTest {
    @Test
    fun activationKeysWaitForADeliberateFocusMove() {
        for (key in listOf(Key.Enter, Key.NumPadEnter, Key.Spacebar, Key.DirectionCenter)) {
            assertTrue(KeyGuard.swallow(key, navigated = false))
            assertFalse(KeyGuard.swallow(key, navigated = true))
        }
    }

    @Test
    fun otherKeysPass() {
        assertFalse(KeyGuard.swallow(Key.A, navigated = false))
        assertFalse(KeyGuard.swallow(Key.Tab, navigated = false))
        assertTrue(KeyGuard.isNavigation(Key.Tab))
        assertTrue(KeyGuard.isNavigation(Key.DirectionDown))
        assertFalse(KeyGuard.isNavigation(Key.Enter))
    }
}
