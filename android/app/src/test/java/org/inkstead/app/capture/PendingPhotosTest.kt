// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** A photo for a quick capture is never lost, and becomes one note. */
class PendingPhotosTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val library = StubCore().openLibrary("memory", null)
    private val records by lazy { File(folder.root, "records") }
    private val photos by lazy { PendingPhotos(records) }
    private val made = ArrayList<String>()

    /** Long after any file here was written. */
    private val later get() = System.currentTimeMillis() + 60_000

    @After
    fun noScreenWaits() {
        photos.ownerGone(SCREEN)
    }

    /** Where the camera app writes. */
    private fun cameraFile(name: String = "camera-1.jpg") = File(folder.root, name)

    private fun make(photo: File, via: String): LibraryItem {
        made += "${photo.readText()} $via"
        return library.createNote("", "Photo ${made.size}")
    }

    private fun assertNothingLeft(photo: File) {
        assertFalse(photo.exists())
        assertEquals(emptyList<String>(), records.list().orEmpty().toList())
        assertNull("only once", photos.save(photo, ::make))
        assertEquals(1, made.size)
    }

    @Test
    fun aPhotoBecomesOneNoteAndThenGoes() {
        val photo = cameraFile()
        photos.begin(photo, "widget", SCREEN)
        photo.writeText("picture")
        val item = photos.save(photo) { file, via ->
            assertTrue("it is still there while its note is made", file.exists())
            assertEquals("out of the shared cache first", records, file.parentFile)
            make(file, via)
        }
        assertNotNull(item)
        assertEquals(listOf("picture widget"), made)
        assertNothingLeft(photo)
    }

    @Test
    fun aFailedSaveKeepsThePhotoForALaterTry() {
        val photo = cameraFile()
        photos.begin(photo, "widget", SCREEN)
        photo.writeText("picture")
        val failed = runCatching { photos.save(photo) { _, _ -> error("disk full") } }
        assertEquals("disk full", failed.exceptionOrNull()?.message)
        assertEquals(listOf(photo), photos.left(System.currentTimeMillis()))
        // Also after a restart, and when Android emptied the cache.
        photo.delete()
        val afterRestart = PendingPhotos(records)
        assertEquals(listOf(photo), afterRestart.left(System.currentTimeMillis()))
        assertNotNull(afterRestart.save(photo, ::make))
        assertEquals(listOf("picture widget"), made)
        assertNothingLeft(photo)
    }

    @Test
    fun aPhotoWhoseScreenIsGoneIsFoundButNotWhileItsCameraIsOpen() {
        val photo = cameraFile()
        photos.begin(photo, "tile", SCREEN)
        photo.writeText("picture")
        assertEquals("the screen still waits", emptyList<File>(), photos.left(later))
        photos.ownerGone("other")
        assertEquals(emptyList<File>(), photos.left(later))
        photos.ownerGone(SCREEN)
        assertEquals("it may still be being written", emptyList<File>(), photos.left(photo.lastModified() + 1))
        assertEquals(listOf(photo), photos.left(later))
        // The screen was made again, and its camera is still open.
        photos.waitFor(photo, SCREEN)
        assertEquals(emptyList<File>(), photos.left(later))
        photos.ownerGone(SCREEN)
        assertNotNull(photos.save(photo, ::make))
        assertNothingLeft(photo)
    }

    @Test
    fun cancellingRemovesOnlyAnEmptyFile() {
        val empty = cameraFile("empty.jpg")
        photos.begin(empty, "tile", SCREEN)
        empty.createNewFile()
        photos.cancelled(empty)
        assertFalse(empty.exists())
        assertEquals(emptyList<String>(), records.list().orEmpty().toList())

        val full = cameraFile("full.jpg")
        photos.begin(full, "tile", SCREEN)
        full.writeText("picture")
        photos.cancelled(full)
        assertTrue(full.exists())
        assertEquals(listOf(full), photos.left(later))
    }

    @Test
    fun theSameSaveTwiceAtOnceMakesOneNote() {
        val photo = cameraFile()
        photos.begin(photo, "tile", SCREEN)
        photo.writeText("picture")
        photos.save(photo) { file, via ->
            assertNull("it is being saved", photos.save(photo, ::make))
            assertEquals(emptyList<File>(), photos.left(later))
            photos.cancelled(photo)
            make(file, via)
        }
        assertNothingLeft(photo)
    }

    @Test
    fun aPhotoWithoutARecordIsNeverTaken() {
        val photo = cameraFile().apply { writeText("picture") }
        assertNull(photos.save(photo, ::make))
        assertTrue(photo.exists())
        assertEquals(emptyList<File>(), photos.left(later))
    }

    private companion object {
        const val SCREEN = "screen"
    }
}
