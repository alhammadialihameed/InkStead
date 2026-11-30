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
        assertEquals("without the camera's answer, the person is asked", listOf(photo), photos.waiting())
        assertEquals(emptyList<File>(), photos.left())
        photos.taken(photo)
        assertEquals(listOf(photo), photos.left())
        // Also after a restart, and when Android emptied the cache.
        photo.delete()
        val afterRestart = PendingPhotos(records)
        assertEquals(listOf(photo), afterRestart.left())
        assertNotNull(afterRestart.save(photo, ::make))
        assertEquals(listOf("picture widget"), made)
        assertNothingLeft(photo)
    }

    /** However long ago the file changed, only the camera's answer says that a photo was taken. */
    @Test
    fun withoutTheCamerasAnswerThePersonIsAsked() {
        val photo = cameraFile()
        photos.begin(photo, "tile", SCREEN)
        photo.writeText("half a pic")
        photo.setLastModified(1_000)
        assertEquals("the screen still waits", emptyList<File>(), photos.waiting())
        photos.ownerGone("other")
        assertEquals(emptyList<File>(), photos.waiting())
        photos.ownerGone(SCREEN)
        for (again in 1..2) {
            assertEquals(listOf(photo), photos.waiting())
            assertEquals("it never becomes a note by itself", emptyList<File>(), photos.left())
        }
        assertTrue("it stays where the camera may still write it", photo.exists())
        // The screen was made again, and its camera is still open.
        photos.waitFor(photo, SCREEN)
        assertEquals(emptyList<File>(), photos.waiting())
        photos.ownerGone(SCREEN)
        photos.taken(photo)
        assertEquals(listOf(photo), photos.left())
        assertNotNull(photos.save(photo, ::make))
        assertNothingLeft(photo)
    }

    /** AQ-11: some cameras write the photo before the person confirms it. */
    @Test
    fun aCancelledPhotoNeverBecomesANoteByItself() {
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
        assertEquals(emptyList<File>(), photos.left())
        assertEquals(emptyList<File>(), PendingPhotos(records).left())
        assertEquals("the person decides", listOf(full), photos.waiting())
        assertTrue(photos.remove(full))
        assertFalse(full.exists())
        assertEquals(emptyList<File>(), photos.waiting())
        assertEquals(emptyList<String>(), records.list().orEmpty().toList())
        assertNull(photos.save(full, ::make))
    }

    /** A photo that can't be read yet fails, and nothing of it goes. */
    @Test
    fun aHalfWrittenPhotoStaysUntilItIsWhole() {
        val photo = cameraFile()
        photos.begin(photo, "tile", SCREEN)
        photo.writeText("half")
        photos.taken(photo)
        fun tryIt() = runCatching {
            photos.save(photo) { file, via ->
                check(file.readText() == "half and the rest") { "can't be read" }
                make(file, via)
            }
        }
        assertTrue(tryIt().isFailure)
        // The camera still had it open, so it goes on in the same file.
        File(records, photo.name).appendText(" and the rest")
        assertEquals(listOf(photo), photos.left())
        assertNotNull(tryIt().getOrThrow())
        assertNothingLeft(photo)
    }

    @Test
    fun theSameSaveTwiceAtOnceMakesOneNote() {
        val photo = cameraFile()
        photos.begin(photo, "tile", SCREEN)
        photo.writeText("picture")
        photos.save(photo) { file, via ->
            assertNull("it is being saved", photos.save(photo, ::make))
            assertEquals(emptyList<File>(), photos.waiting())
            assertFalse("nor can it be removed now", photos.remove(photo))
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
        assertEquals(emptyList<File>(), photos.waiting())
    }

    private companion object {
        const val SCREEN = "screen"
    }
}
