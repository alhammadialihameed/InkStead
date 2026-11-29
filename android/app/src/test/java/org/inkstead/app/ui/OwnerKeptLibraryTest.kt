// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Owner-kept rows, flow 1: the name clash and Move here. */
class OwnerKeptLibraryTest {
    @Test
    fun theNextFreeNameCountsOn() {
        assertTrue(NameClash.isTaken("biology", listOf("Biology")))
        assertEquals("Biology (2)", NameClash.nextFree("Biology", listOf("Biology")))
        assertEquals("Biology (4)", NameClash.nextFree("Biology", listOf("Biology", "Biology (2)", "biology (3)")))
        assertEquals("Lab (3)", NameClash.nextFree("Lab (2)", listOf("Lab", "Lab (2)")))
    }

    private fun item(path: String, kind: ItemKind = ItemKind.Note) =
        LibraryItem(path, path.substringAfterLast('/').substringBeforeLast('.'), kind, path.substringBeforeLast('/', ""), 0, 0, 0)

    @Test
    fun moveHereLeavesOutWhatIsThereAndWhatHoldsIt() {
        assertFalse(MoveHere.offered(item("Physics/Waves.md"), "Physics"))
        assertTrue(MoveHere.offered(item("Biology/Cells.md"), "Physics"))
        assertFalse(MoveHere.offered(item("School", ItemKind.Folder), "School/Physics"))
        assertFalse(MoveHere.offered(item("School/Physics", ItemKind.Folder), "School/Physics"))
        assertTrue(MoveHere.offered(item("Biology", ItemKind.Folder), "School/Physics"))
    }
}
