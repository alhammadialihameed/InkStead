// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.looks.LooksPalette
import org.inkstead.app.ui.plainCoverColor
import org.junit.Assert.assertEquals
import org.junit.Test

class NotebookJacketTest {
    private val book = LibraryItem("Lecture 14.ink", "Lecture 14", ItemKind.Notebook, "", 0, 0, 0)

    @Test fun everyStoredSwatchUsesItsOwnLightAndDarkInk() {
        for (name in LooksPalette.colorNames) for (dark in listOf(false, true)) {
            assertEquals(LooksPalette.color(name, dark), jacketColor(book.copy(color = name), dark))
        }
    }

    @Test fun noSwatchOrAnUnknownSwatchKeepsTheOriginalPathColor() {
        assertEquals(plainCoverColor(book), jacketColor(book, false))
        assertEquals(plainCoverColor(book), jacketColor(book.copy(color = "unknown"), true))
    }
}
