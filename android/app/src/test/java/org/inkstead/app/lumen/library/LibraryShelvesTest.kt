// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.junit.Assert.*
import org.junit.Test

class LibraryShelvesTest {
    private fun item(path: String, kind: ItemKind = ItemKind.Note) =
        LibraryItem(path, path.substringAfterLast('/'), kind, path.substringBeforeLast('/', ""), 0, 0, 0)

    @Test fun flatResultsAndShelfCountOnlyAccessibleChildren() {
        val access = ShelfAccess(EncryptionStatus.NONE.copy(
            encryptedFolders = listOf("Lab/Secret"), lockedNotebooks = listOf("Lab/Private.ink"),
            encryptedNotes = listOf("Lab/Secret.md.age"),
        ))
        val result = access.shelves(SortOrder.Default) {
            when (it) {
                "" -> listOf(item("Lab", ItemKind.Folder).copy(color = "pink", childCount = 8))
                "Lab" -> listOf(item("Lab/Secret", ItemKind.Folder), item("Lab/Private.ink", ItemKind.Notebook),
                    item("Lab/Secret.md.age"), item("Lab/Visible.md"), item("Lab/Hidden.ink").copy(titleHidden = true),
                    item("Lab/Group", ItemKind.Folder))
                "Lab/Group" -> listOf(item("Lab/Group/Work.md"))
                else -> error("Read inside hidden folder")
            }
        }
        assertEquals(2, result.roots.single().childCount)
        assertEquals("pink", result.roots.single().color)
        assertEquals(listOf("Visible.md", "Work.md"), result.listing.items.map { it.name })
        assertFalse(access.allows("Lab/Secret/Journal.md"))
        assertTrue(access.allows("Lab/Secret project/Journal.md"))
    }

    @Test fun emptyFolderRemainsReachableWithoutFlatFiles() {
        val result = ShelfAccess(EncryptionStatus.NONE).shelves(SortOrder.Default) {
            if (it.isEmpty()) listOf(item("Journal", ItemKind.Folder)) else emptyList()
        }
        assertTrue(result.listing.items.isEmpty())
        assertEquals(0, result.roots.single().childCount)
    }
}
