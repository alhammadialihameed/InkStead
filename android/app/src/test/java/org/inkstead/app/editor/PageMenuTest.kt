// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The page menu and More (docs/spec/tools/note-menu.md T5): Delete page is dimmed on the only page. */
class PageMenuTest {
    @Test
    fun deletePageIsDimmedOnlyOnTheOnlyPage() {
        assertFalse(canDeletePage(1))
        assertTrue(canDeletePage(2))
        assertTrue(canDeletePage(40))
    }
}
