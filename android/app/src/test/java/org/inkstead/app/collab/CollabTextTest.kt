// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CollabTextTest {
    private fun peer(id: String, name: String, item: String?, page: String? = null, cursor: CursorRange? = null) = Peer(
        personId = id,
        name = name,
        color = 0xFF3366CC.toInt(),
        item = item,
        page = page,
        cursor = cursor,
        pointer = null,
        tool = "pen",
        stroke = null,
        lastSeenMs = 0,
    )

    private fun member(name: String, role: MemberRole, me: Boolean = false) =
        Member(personId = name, name = name, color = 0, role = role, thisPerson = me, online = true)

    private fun item(kind: ItemKind) = LibraryItem("a/b", "b", kind, "a", 0, 0, 0)

    @Test
    fun initialsTakeTheFirstLetterOfTwoWords() {
        assertEquals("SJ", CollabText.initials("Sara Jansen"))
        assertEquals("S", CollabText.initials("  sara "))
        assertEquals("AB", CollabText.initials("Anna Bea Carla"))
        assertEquals("مع", CollabText.initials("محمد علي"))
        assertEquals("J", CollabText.initials("(Jan)"))
        assertEquals("?", CollabText.initials(""))
        assertEquals("?", CollabText.initials("--- ..."))
    }

    @Test
    fun invitesAreRecognisedInBothForms() {
        assertTrue(CollabText.looksLikeInvite("inkstead://join?v=1&s=https%3A%2F%2Fsync.example&k=abc&n=Biology"))
        assertTrue(CollabText.looksLikeInvite("  https://inkstead.app/i/#v=1&s=x&k=y&n=z"))
        assertFalse(CollabText.looksLikeInvite("inkstead://open?path=Plan.md"))
        assertFalse(CollabText.looksLikeInvite("inkstead://daily"))
        assertFalse(CollabText.looksLikeInvite("https://inkstead.app/download"))
    }

    @Test
    fun theLibraryNameComesFromTheLink() {
        assertEquals("Biology 2", CollabText.nameInLink("inkstead://join?v=1&s=x&k=y&n=Biology%202"))
        assertEquals("Klas", CollabText.nameInLink("https://inkstead.app/i/#v=1&s=x&k=y&n=Klas"))
        assertNull(CollabText.nameInLink("inkstead://join?v=1&s=x&k=y"))
    }

    @Test
    fun onlyFoldersNotesAndNotebooksCanBeShared() {
        assertTrue(CollabText.canShareItem(item(ItemKind.Folder)))
        assertTrue(CollabText.canShareItem(item(ItemKind.Note)))
        assertTrue(CollabText.canShareItem(item(ItemKind.Notebook)))
        assertFalse(CollabText.canShareItem(item(ItemKind.File)))
    }

    @Test
    fun newFolderNamesAreNotTaken() {
        assertEquals("lib-5", CollabText.newFolderName(emptySet(), 5))
        assertEquals("lib-5-3", CollabText.newFolderName(setOf("lib-5", "lib-5-2"), 5))
    }

    @Test
    fun peersAreMatchedToTheOpenItemAndPage() {
        val peers = listOf(
            peer("1", "zoë", "Notes/Plan.md"),
            peer("2", "Anna", "Notes/Plan.md"),
            peer("3", "Bram", "Bio.ink", page = "p1"),
            peer("4", "Cas", "Bio.ink", page = "p2"),
            peer("5", "Dirk", null),
        )
        assertEquals(listOf("Anna", "zoë"), CollabText.peersOn(peers, "Notes/Plan.md").map { it.name })
        assertEquals(listOf("Bram"), CollabText.peersOnPage(peers, "Bio.ink", "p1").map { it.name })
        assertTrue(CollabText.peersOnPage(peers, "Bio.ink", null).isEmpty())
        assertTrue(CollabText.peersOn(peers, null).isEmpty())
    }

    @Test
    fun caretsAreOrderedAndClamped() {
        val back = CollabText.caretOf(CursorRange(anchor = 9, head = 3), length = 20)!!
        assertEquals(3, back.head)
        assertEquals(3, back.start)
        assertEquals(9, back.end)
        assertTrue(back.hasSelection)
        val past = CollabText.caretOf(CursorRange(anchor = 40, head = 40), length = 12)!!
        assertEquals(12, past.head)
        assertFalse(past.hasSelection)
        assertNull(CollabText.caretOf(null, 5))
    }

    @Test
    fun strokePointsConvert() {
        assertArrayEquals(floatArrayOf(1f, 2f, 4f, 5f), CollabText.strokeXY(floatArrayOf(1f, 2f, 0.3f, 4f, 5f, 0.6f, 7f)), 0f)
        assertArrayEquals(
            floatArrayOf(1f, 2f, 0.5f, 3f, 4f, 0.9f),
            CollabText.strokeTriples(floatArrayOf(1f, 3f), floatArrayOf(2f, 4f), floatArrayOf(Float.NaN, 0.9f)),
            0f,
        )
        assertEquals(0x40112233, CollabText.withAlpha(0xFF112233.toInt(), 0.25f))
    }

    @Test
    fun ownersAndAdminsManageEveryoneButOwners() {
        val owner = member("Olga", MemberRole.Owner)
        val editor = member("Eva", MemberRole.Editor)
        val me = member("Ik", MemberRole.Admin, me = true)
        assertEquals(MemberRole.INVITABLE, CollabText.rolesFor(editor, MemberRole.Admin))
        assertTrue(CollabText.rolesFor(owner, MemberRole.Admin).isEmpty())
        assertTrue(CollabText.rolesFor(me, MemberRole.Admin).isEmpty())
        assertTrue(CollabText.rolesFor(editor, MemberRole.Editor).isEmpty())
        assertTrue(CollabText.canRemove(editor, MemberRole.Owner))
        assertFalse(CollabText.canRemove(owner, MemberRole.Admin))
        assertFalse(CollabText.canRemove(editor, MemberRole.Reader))
        assertFalse(CollabText.canRemove(editor, null))
        assertTrue(MemberRole.Admin.canManage)
        assertFalse(MemberRole.Reader.canWrite)
    }
}
