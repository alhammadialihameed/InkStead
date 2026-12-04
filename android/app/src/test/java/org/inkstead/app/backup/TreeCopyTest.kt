// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

/**
 * A backup never replaces or deletes a file that was in the picked folder: a taken name copies nothing, and a failed
 * copy removes only this run's own documents (or leaves them as ".part"). Made-up files only.
 */
class TreeCopyTest {
    @get:Rule val temp = TemporaryFolder()

    /** A picked folder in memory: ids are "#1", "#2", ... */
    private class Folder : TreeDocs {
        val names = LinkedHashMap<String, String>() // id to name
        val bytes = HashMap<String, ByteArray>()
        var nextId = 0
        var creates = 0
        var failList = false
        var refuseCreate = false
        var failNameQuery = false
        var deleteError: Exception? = null
        var renameError: Exception? = null
        var failWrite = false
        var failDelete = false
        var failRename = false
        /** Names another device takes between the listing and the create, so the provider answers "name (1)". */
        val takenLater = HashSet<String>()

        /** A provider that answers with the name in NFD. */
        var answersNfd = false

        fun put(name: String, content: ByteArray): String = "#${++nextId}".also { names[it] = name; bytes[it] = content }

        fun named(name: String): ByteArray? = names.entries.firstOrNull { it.value == name }?.let { bytes[it.key] }

        override fun children(): Map<String, String> {
            if (failList) throw IllegalStateException("The backup folder can't be reached.")
            return names.entries.associate { it.value to it.key }
        }

        override fun create(name: String): Pair<String, String?>? {
            creates++
            if (refuseCreate) return null
            val given = if (name in takenLater || names.containsValue(name)) "$name (1)" else name
            val answered = if (answersNfd) java.text.Normalizer.normalize(given, java.text.Normalizer.Form.NFD) else given
            val id = put(answered, ByteArray(0))
            return createdTreeDocument(id) {
                if (failNameQuery) throw SecurityException("The folder blocked its name query.")
                answered
            }
        }

        override fun write(id: String, file: File) {
            if (failWrite) throw IllegalStateException("The folder is full.")
            bytes[id] = file.readBytes()
        }

        override fun delete(id: String): Boolean {
            deleteError?.let { throw it }
            if (failDelete) return false
            names.remove(id)
            bytes.remove(id)
            return true
        }

        override fun rename(id: String, name: String): Boolean {
            renameError?.let { throw it }
            if (failRename || id !in names) return false
            names[id] = name
            return true
        }
    }

    private fun file(name: String, content: String): File = temp.newFile(name).apply { writeText(content) }

    private fun refused(block: () -> Unit) {
        try {
            block()
            fail("it copied")
        } catch (e: AlreadyThere) {
            // Nothing was replaced.
        }
    }

    @Test
    fun aNameThatIsThereIsRefusedAndTheOldFileStays() {
        val folder = Folder()
        folder.put("Inkstead-Library-2026-12-03T0300.zip", byteArrayOf(1, 2, 3))
        refused { TreeCopy(folder).copyIn(file("new.zip", "new"), "Inkstead-Library-2026-12-03T0300.zip") }
        assertArrayEquals(byteArrayOf(1, 2, 3), folder.named("Inkstead-Library-2026-12-03T0300.zip"))
        assertEquals(1, folder.names.size)
    }

    @Test
    fun aTakenNameCopiesNothingOfTheBackup() {
        val folder = Folder()
        folder.put("b.zip.age", byteArrayOf(9))
        refused { TreeCopy(folder).requireFree(listOf("b.identity.age", "b.recovery.age", "b.zip.age")) }
        assertEquals(0, folder.creates)
    }

    @Test
    fun aFailedListingCopiesNothing() {
        val folder = Folder().apply { failList = true }
        try {
            TreeCopy(folder).requireFree(listOf("b.zip"))
            fail("it went on")
        } catch (e: IllegalStateException) {
            assertFalse(e is AlreadyThere)
        }
        assertEquals(0, folder.creates)
    }

    @Test
    fun caseAndUnicodeVariantsCountAsThere() {
        val folder = Folder()
        folder.put("INKSTEAD-CAFÉ-2026-12-03T0300.ZIP", byteArrayOf(1))
        refused { TreeCopy(folder).requireFree(listOf("Inkstead-Café-2026-12-03T0300.zip")) }
    }

    @Test
    fun aNameTakenMeanwhileIsRefusedAndItsOwnDocumentGoes() {
        val folder = Folder().apply { takenLater += "b.zip" }
        refused { TreeCopy(folder).copyIn(file("b.zip", "zip"), "b.zip") }
        assertTrue("nothing left: ${folder.names}", folder.names.isEmpty())
    }

    @Test
    fun aHalfCopyThatCantBeDeletedIsLeftAsPart() {
        val folder = Folder().apply {
            failWrite = true
            failDelete = true
        }
        try {
            TreeCopy(folder).copyIn(file("b.zip", "zip"), "b.zip")
            fail("it copied")
        } catch (e: IllegalStateException) {
            assertTrue(e.message!!.contains("b.zip.part"))
        }
        assertEquals(listOf("b.zip.part"), folder.names.values.toList())
        assertNull(BackupNames.parse("b.zip.part"))
    }

    @Test
    fun aFailureAfterTheKeyFilesRemovesOnlyThisRunsDocuments() {
        val folder = Folder()
        folder.put("Inkstead-Library-2026-12-02T0300.zip.age", byteArrayOf(5))
        val copy = TreeCopy(folder)
        copy.copyIn(file("i", "id"), "Inkstead-Library-2026-12-03T0300.identity.age")
        copy.copyIn(file("r", "rc"), "Inkstead-Library-2026-12-03T0300.recovery.age")
        folder.failWrite = true
        try {
            copy.copyIn(file("z", "zip"), "Inkstead-Library-2026-12-03T0300.zip.age")
            fail("it copied")
        } catch (e: IllegalStateException) {
            // The zip failed.
        }
        assertTrue(copy.undoAll().isEmpty())
        // Only the older backup is left, as it was.
        assertEquals(listOf("Inkstead-Library-2026-12-02T0300.zip.age"), folder.names.values.toList())
        assertArrayEquals(byteArrayOf(5), folder.named("Inkstead-Library-2026-12-02T0300.zip.age"))
    }

    @Test
    fun aRefusedCreateFailsBeforeWriting() {
        val folder = Folder().apply { refuseCreate = true }
        val error = assertThrows(IllegalStateException::class.java) {
            TreeCopy(folder).copyIn(file("b.zip", "zip"), "b.zip")
        }
        assertEquals("The backup folder does not take new files.", error.message)
        assertEquals(1, folder.creates)
        assertTrue(folder.names.isEmpty())
    }

    @Test
    fun aThrowingNameQueryStillLetsTheCopyRemoveTheCreatedDocument() {
        val folder = Folder().apply { failNameQuery = true }
        val name = "Inkstead-Library-2026-12-03T0300.zip"
        folder.put("notes.txt", byteArrayOf(7))
        val error = assertThrows(IllegalStateException::class.java) {
            TreeCopy(folder).copyIn(file("b.zip", "zip"), name)
        }
        assertTrue(error.message!!.contains("didn't say what it named the new file"))
        assertEquals(1, folder.creates)
        assertEquals(listOf("notes.txt"), folder.names.values.toList())
        assertArrayEquals(byteArrayOf(7), folder.named("notes.txt"))
    }

    @Test
    fun aThrowingDeleteStillLetsTheCopyRenameToPart() {
        val folder = Folder().apply {
            failWrite = true
            deleteError = SecurityException("The folder blocked deletion.")
        }
        val error = assertThrows(IllegalStateException::class.java) {
            TreeCopy(folder).copyIn(file("b.zip", "zip"), "b.zip")
        }
        assertTrue(error.message!!.contains("b.zip.part"))
        assertEquals(listOf("b.zip.part"), folder.names.values.toList())
    }

    @Test
    fun aThrowingRenameReportsTheUnchangedDocumentName() {
        val folder = Folder().apply {
            failWrite = true
            failDelete = true
            renameError = IOException("The folder blocked rename.")
        }
        val error = assertThrows(IllegalStateException::class.java) {
            TreeCopy(folder).copyIn(file("b.zip", "zip"), "b.zip")
        }
        assertTrue(error.message!!.contains("(b.zip)"))
        assertEquals("The folder is full.", error.cause?.message)
        assertEquals(listOf("b.zip"), folder.names.values.toList())
    }

    @Test
    fun whenNeitherDeleteNorRenameWorksUndoAllReportsTheRemainingFile() {
        val folder = Folder().apply {
            failDelete = true
            failRename = true
        }
        val copy = TreeCopy(folder)
        copy.copyIn(file("b.zip", "zip"), "b.zip")
        assertEquals(listOf("b.zip"), copy.undoAll())
        assertArrayEquals("zip".toByteArray(), folder.named("b.zip"))
    }

    @Test
    fun partNamesAreNeverBackups() {
        assertNull(BackupNames.parse("Inkstead-Library-2026-12-03T0300.zip.part"))
        assertNull(BackupNames.parse("Inkstead-Library-2026-12-03T0300.zip.part (1)"))
        assertNull(BackupNames.parse("Inkstead-Library-2026-12-03T0300.zip.age.part (1)"))
        assertNull(BackupNames.parse("Inkstead-Library-2026-12-03T0300.zip (1)"))
    }

    /** A provider that answers with the same name in NFD (accented or Arabic names) still takes the backup. */
    @Test
    fun theSameNameInAnotherUnicodeFormIsAccepted() {
        val folder = Folder().apply { answersNfd = true }
        TreeCopy(folder).copyIn(file("c.zip", "zip"), "Inkstead-Caf\u00e9-2026-12-03T0300.zip")
        assertEquals(1, folder.names.size)
        assertArrayEquals("zip".toByteArray(), folder.bytes.values.single())
    }
}
