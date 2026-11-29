// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.window.core.layout.WindowSizeClass
import org.junit.Assert.assertEquals
import org.junit.Test

/** The layout per device window: the sidebar from 840 dp, the bottom bar below, the unfolded foldable included. */
class AppLayoutWindowsTest {
    private fun layout(width: Int, height: Int) = AppLayout.from(WindowSizeClass(width, height))

    @Test
    fun eachDeviceWindowGetsItsLayout() {
        assertEquals("phone", AppLayout.BottomBar, layout(412, 915))
        assertEquals("foldable, folded", AppLayout.BottomBar, layout(360, 748))
        assertEquals("foldable, unfolded", AppLayout.BottomBar, layout(673, 841))
        assertEquals("tablet, portrait", AppLayout.BottomBar, layout(800, 1280))
        assertEquals("tablet, landscape", AppLayout.Sidebar, layout(1280, 800))
        assertEquals("phone, landscape", AppLayout.Sidebar, layout(915, 412))
    }

    @Test
    fun theSidebarStartsAtExactly840() {
        assertEquals(AppLayout.BottomBar, layout(839, 900))
        assertEquals(AppLayout.Sidebar, layout(840, 900))
    }
}
