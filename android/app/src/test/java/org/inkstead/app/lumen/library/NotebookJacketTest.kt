// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.ui.unit.dp
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.looks.LooksPalette
import org.inkstead.app.ui.plainCoverColor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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

    @Test fun pinnedNotePreviewClearsTopBadge() {
        assertEquals(10.dp, notePreviewTopPadding(pinned = false, encrypted = false))
        assertTrue(notePreviewTopPadding(pinned = true, encrypted = false) >= 28.dp)
        assertTrue(notePreviewTopPadding(pinned = false, encrypted = true) >= 28.dp)
    }

    @Test fun lumenLibraryStripsDocumentExtensionsAndOmitsCoverPillsAndPromoCard() {
        assertEquals("Kinetic theory", lumenDisplayName("Kinetic theory.pdf", ItemKind.File))
        assertEquals("The Orchard", lumenDisplayName("The Orchard.epub", ItemKind.File))
        assertEquals("Kinetic theory", lumenDisplayName("Kinetic theory.PDF", ItemKind.File))
        assertEquals("notes.txt", lumenDisplayName("notes.txt", ItemKind.File))
        assertEquals("Folder.pdf", lumenDisplayName("Folder.pdf", ItemKind.Folder))
        val art = java.io.File("src/main/java/org/inkstead/app/lumen/library/LumenShelfArt.kt").readText()
        assertTrue(art.contains("kindLabel = false"))
        val lib = java.io.File("src/main/java/org/inkstead/app/ui/LibraryScreen.kt").readText()
        assertTrue(lib.contains("if (!lumen && folder.isEmpty() && aiTurnOn.showsCard"))
    }
}
