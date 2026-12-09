// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The working copies that were kept are stored as they are, each once, and never lost on a bad read. */
class KeptCopiesTest {
    private val first = LibraryLocation("content://tree/a", "", "/data/libraries/Inkstead", "Inkstead", "Nextcloud")
    private val second = LibraryLocation("content://tree/b", "Notes", "/data/libraries/Notes", "Notes", null)

    @Test
    fun aKeptCopyIsStoredAsItIs() {
        val list = KeptCopies.add(KeptCopies.add(emptyList(), first, 10L), second, 20L)
        val back = KeptCopies.read(KeptCopies.write(list))!!
        assertEquals(list, back)
        assertTrue(back.all { it.permissionKept })
    }

    @Test
    fun theSameWorkingCopyIsKeptOnce() {
        val list = KeptCopies.add(KeptCopies.add(emptyList(), first, 10L), first.copy(name = "Renamed"), 20L)
        assertEquals(1, list.size)
        assertEquals(10L, list.single().keptAtMs)
    }

    @Test
    fun givingUpAccessKeepsTheEntry() {
        val list = KeptCopies.withoutAccess(KeptCopies.add(KeptCopies.add(emptyList(), first, 10L), second, 20L), first.workingCopy)
        val back = KeptCopies.read(KeptCopies.write(list))!!
        assertEquals(2, back.size)
        assertEquals(false, back.first { it.location == first }.permissionKept)
        assertEquals(true, back.first { it.location == second }.permissionKept)
    }

    /** A stored list that can't be read is never written over: the next change keeps it aside first. */
    @Test
    fun aKeptListThatCantBeReadIsKeptAside() {
        assertTrue(KeptCopies.read(null)!!.isEmpty())
        assertEquals(null, KeptCopies.read("{not json"))
        val (text, aside) = KeptCopies.update("{not json") { KeptCopies.add(it, first, 10L) }
        assertEquals("{not json", aside)
        assertEquals(listOf(first), KeptCopies.read(text)!!.map { it.location })
        // A list that reads keeps nothing aside.
        val (_, none) = KeptCopies.update(text) { KeptCopies.add(it, second, 20L) }
        assertEquals(null, none)
    }

    @Test
    fun oneMalformedEntryMakesTheWholeKeptListUnreadable() {
        val valid = """{"tree":"content://tree/a","copy":"/data/libraries/Inkstead"}"""
        val badElements = listOf("null", """{"copy":"/data/libraries/Notes"}""", """{"tree":"content://tree/b"}""")
        for (bad in badElements) {
            assertNull(KeptCopies.read("[$valid,$bad]"))
        }
    }

    /** Leaving without a copy needs the proof again in the same hold as the switch; anything else keeps the copy. */
    @Test
    fun aSwitchKeepsTheCopyUnlessTheProofStillHolds() = kotlinx.coroutines.runBlocking {
        var asked = 0
        assertEquals(false, KeptCopies.keepsCopy(false) { asked++; true })
        assertEquals(true, KeptCopies.keepsCopy(false) { asked++; false })
        assertEquals(true, KeptCopies.keepsCopy(false) { asked++; throw IllegalStateException("can't list the folder") })
        assertEquals(3, asked)
        // The person chose to keep it: kept, without reading again.
        assertEquals(true, KeptCopies.keepsCopy(true) { asked++; true })
        assertEquals(3, asked)
    }
}
