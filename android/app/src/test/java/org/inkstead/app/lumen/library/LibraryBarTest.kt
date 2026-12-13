// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.runtime.Composable
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

/** The library's buttons in the tablet's top bar, while one folder replaces another. */
class LibraryBarTest {
    private val first: @Composable () -> Unit = {}
    private val second: @Composable () -> Unit = { first() }

    @Test
    fun theNewFolderHasTheBar() {
        val bar = LibraryBar()
        assertNull(bar.actions)
        bar.show(first)
        bar.show(second)
        assertSame(second, bar.actions)
        bar.hide(first)
        assertSame(second, bar.actions)
        bar.hide(second)
        assertNull(bar.actions)
    }

    @Test
    fun goingBackBeforeTheSwitchEndsKeepsTheButtons() {
        val bar = LibraryBar()
        bar.show(first)
        bar.show(second)
        // Back during the fade: the first folder never left, only the second does.
        bar.hide(second)
        assertSame(first, bar.actions)
    }
}
