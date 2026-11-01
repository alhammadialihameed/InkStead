// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.looks

import androidx.compose.ui.graphics.Color
import org.inkstead.app.R
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.StubLibrary
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class LooksTest {
    private val library = StubCore().openLibrary("memory", null)
    private val support = StubLooks()
    private val looks = support.service(library)!!

    private fun item(kind: ItemKind, pinned: Boolean = false, encrypted: Boolean = false, cover: String? = null) =
        LibraryItem(
            path = "x", name = "x", kind = kind, parent = "", modifiedMs = 0, createdMs = 0, size = 0,
            encrypted = encrypted, cover = cover, pinned = pinned,
        )

    @Test
    fun paletteNamesMapToTheSpecColors() {
        assertEquals(Color(0xFFD62828), LooksPalette.color("red", dark = false))
        assertEquals(Color(0xFFF06A6A), LooksPalette.color("red", dark = true))
        assertEquals(Color(0xFF1F5FBF), LooksPalette.color("blue", dark = false))
        assertEquals(Color(0xFFA0A0A0), LooksPalette.color("gray", dark = true))
        // Every name the core offers has both colors and a label.
        support.folderColors().forEach { name ->
            assertNotNull(name, LooksPalette.color(name, dark = false))
            assertNotNull(name, LooksPalette.color(name, dark = true))
            assertNotNull(name, LooksPalette.colorLabel(name))
        }
        assertEquals(support.folderColors(), LooksPalette.colorNames)
    }

    @Test
    fun unknownColorsAndSymbolsDrawAsNone() {
        assertNull(LooksPalette.color(null, dark = false))
        assertNull(LooksPalette.color("chartreuse", dark = false))
        assertNull(LooksPalette.symbolIcon(null))
        assertNull(LooksPalette.symbolIcon("rocket"))
        assertEquals(R.drawable.ic_folder, LooksPalette.smallFolderIcon(null))
        assertEquals(R.drawable.ic_folder, LooksPalette.smallFolderIcon("rocket"))
    }

    @Test
    fun symbolNamesMapToIcons() {
        assertEquals(R.drawable.ic_sym_star, LooksPalette.symbolIcon("star"))
        assertEquals(R.drawable.ic_sym_heart, LooksPalette.symbolIcon("heart"))
        assertEquals(R.drawable.ic_sym_school, LooksPalette.symbolIcon("school"))
        assertEquals(R.drawable.ic_sym_pencil, LooksPalette.symbolIcon("pencil"))
        assertEquals(R.drawable.ic_sym_globe, LooksPalette.smallFolderIcon("globe"))
        support.folderSymbols().forEach { name ->
            assertNotNull(name, LooksPalette.symbolIcon(name))
            assertNotNull(name, LooksPalette.symbolLabel(name))
        }
        assertEquals(support.folderSymbols(), LooksPalette.symbolNames)
        support.builtinCovers().forEach { assertNotNull(it.id, LooksPalette.coverLabel(it.id)) }
    }

    @Test
    fun menuOffersPinColorAndCoverWhereTheyApply() {
        assertEquals(listOf(LooksMenuEntry.Pin, LooksMenuEntry.ColorAndSymbol), LooksText.menuEntries(item(ItemKind.Folder), true))
        assertEquals(listOf(LooksMenuEntry.Unpin), LooksText.menuEntries(item(ItemKind.Note, pinned = true), true))
        assertEquals(listOf(LooksMenuEntry.Pin, LooksMenuEntry.Cover), LooksText.menuEntries(item(ItemKind.Notebook), true))
        // An encrypted notebook has no cover; it can still be pinned.
        assertEquals(listOf(LooksMenuEntry.Pin), LooksText.menuEntries(item(ItemKind.Notebook, encrypted = true), true))
        assertEquals(listOf(LooksMenuEntry.Pin), LooksText.menuEntries(item(ItemKind.File), true))
        assertTrue(LooksText.menuEntries(item(ItemKind.Folder), available = false).isEmpty())
    }

    @Test
    fun coverChoicesAndTilesFollowTheCoverValue() {
        assertEquals(CoverChoice.Plain, LooksText.coverChoice(null))
        assertEquals(CoverChoice.FirstPage, LooksText.coverChoice("page"))
        assertEquals(CoverChoice.Builtin("kraft"), LooksText.coverChoice("builtin:kraft"))
        assertEquals(CoverChoice.Picture, LooksText.coverChoice("image:assets/cover.jpg"))
        assertEquals(CoverChoice.Plain, LooksText.coverChoice("something-new"))
        assertEquals("kraft", LooksText.builtinId("builtin:kraft"))
        assertNull(LooksText.builtinId("page"))
        assertTrue(LooksText.drawsCover(item(ItemKind.Notebook, cover = "page")))
        assertFalse(LooksText.drawsCover(item(ItemKind.Notebook)))
        assertFalse(LooksText.drawsCover(item(ItemKind.Notebook, cover = "page", encrypted = true)))
        assertFalse(LooksText.drawsCover(item(ItemKind.Note, cover = "page")))
        // A new cover or new ink loads the cover again.
        val a = item(ItemKind.Notebook, cover = "page")
        assertFalse(LooksText.coverKey(a, 300) == LooksText.coverKey(a.copy(modifiedMs = 5), 300))
        assertFalse(LooksText.coverKey(a, 300) == LooksText.coverKey(a.copy(cover = "builtin:kraft"), 300))
    }

    @Test
    fun picturesAreScaledToTheLongSide() {
        assertEquals(1200 to 900, LooksText.scaledSize(4000, 3000))
        assertEquals(675 to 1200, LooksText.scaledSize(2250, 4000))
        assertEquals(800 to 600, LooksText.scaledSize(800, 600))
        assertEquals(0 to 0, LooksText.scaledSize(0, 10))
        assertEquals(2, LooksText.sampleSize(4000, 3000))
        assertEquals(1, LooksText.sampleSize(1000, 800))
        assertEquals(0xFFB88A5A.toInt(), LooksText.parseHex("#B88A5A"))
        assertNull(LooksText.parseHex("B88"))
        assertNull(LooksText.parseHex(null))
    }

    @Test
    fun stubKeepsColorsSymbolsAndPins() {
        val school = library.createFolder("", "School")
        library.createNote("", "Alpha")
        val zeta = library.createNote("", "Zeta")
        looks.setFolderColor(school.path, "blue")
        val updated = looks.setFolderSymbol(school.path, "school")
        assertEquals("blue", updated.color)
        assertEquals("school", updated.symbol)
        assertEquals("blue", library.item(school.path).color)

        // Pinned items come first in their folder, and on home in the order they were pinned.
        assertTrue(looks.setPinned(zeta.path, true).pinned)
        looks.setPinned(school.path, true)
        val names = library.listFolder("", SortOrder.Default).map { it.name }
        assertEquals(listOf("School", "Zeta", "Alpha"), names)
        assertEquals(listOf("Zeta", "School"), looks.pinnedItems().map { it.name })

        // Looks follow a rename.
        val renamed = library.renameItem(school.path, "Classes")
        assertEquals("blue", renamed.color)
        assertTrue(renamed.pinned)

        looks.setPinned(zeta.path, false)
        looks.setFolderColor(renamed.path, null)
        assertEquals(listOf("Classes"), looks.pinnedItems().map { it.name })
        assertNull(library.item(renamed.path).color)
    }

    @Test
    fun stubRefusesWhatTheCoreRefuses() {
        val folder = library.createFolder("", "F")
        val note = library.createNote("", "N")
        val book = library.createNotebookIn("", "Book")
        expectFailure { looks.setFolderColor(folder.path, "chartreuse") }
        expectFailure { looks.setFolderColor(note.path, "red") }
        expectFailure { looks.setNotebookCover(folder.path, "page") }
        expectFailure { looks.setNotebookCover(book.path, "builtin:nope") }
        assertEquals("builtin:kraft", looks.setNotebookCover(book.path, "builtin:kraft").cover)
        assertEquals("page", looks.setNotebookCover(book.path, "page").cover)
        assertTrue(looks.setNotebookCoverImage(book.path, byteArrayOf(1, 2, 3), "jpg").cover!!.startsWith("image:"))
        assertNull(looks.setNotebookCover(book.path, null).cover)
        (library as StubLibrary).setEncrypted(book.path, true)
        expectFailure { looks.setNotebookCover(book.path, "page") }
    }

    private fun expectFailure(block: () -> Unit) {
        try {
            block()
            fail("expected a failure")
        } catch (e: IllegalArgumentException) {
            // expected
        }
    }
}
