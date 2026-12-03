// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/**
 * A camera photo waits until it is safely in a note: its record is there before the camera writes, it is moved by
 * rename only (never a second copy), an empty camera file cleans up, and nothing removes a waiting photo by itself.
 */
class PendingPhotosTest {
    @get:Rule val temp = TemporaryFolder()

    private lateinit var dir: File
    private lateinit var camera: File

    @Before
    fun setUp() {
        PendingPhotos.changed = {}
        PendingPhotos.rename = { from, to -> from.renameTo(to) }
        dir = File(temp.root, "no_backup/pending-photos")
        camera = File(temp.newFolder("cache", "export"), "camera-1.jpg")
    }

    @After
    fun tearDown() {
        PendingPhotos.rename = { from, to -> from.renameTo(to) }
    }

    private fun begin(target: String = PendingPhotos.NOTEBOOK, library: String = "/lib/a", at: Long = 1_000L) =
        PendingPhotos.begin(dir, camera, target, library, "nb-1", at)

    @Test
    fun theRecordIsThereBeforeTheCameraWrites() {
        val photo = begin()
        assertEquals(listOf(photo), PendingPhotos.all(dir))
        assertFalse(photo.taken)
        // Not taken yet: it isn't shown as waiting.
        assertTrue(PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 2_000L).isEmpty())
    }

    @Test
    fun aCancelledCameraCleansUp() {
        val photo = begin()
        assertNull(PendingPhotos.cameraDone(dir, photo))
        assertTrue(PendingPhotos.all(dir).isEmpty())
        camera.writeBytes(ByteArray(0))
        val again = begin()
        assertNull(PendingPhotos.cameraDone(dir, again))
        assertFalse(camera.exists())
        assertTrue(PendingPhotos.all(dir).isEmpty())
    }

    @Test
    fun aTakenPhotoIsMovedByRenameOnly() {
        val bytes = byteArrayOf(1, 2, 3, 4)
        camera.writeBytes(bytes)
        val photo = begin()
        val kept = PendingPhotos.cameraDone(dir, photo)
        assertNotNull(kept)
        kept!!
        assertTrue(kept.moved)
        assertTrue(kept.taken)
        assertFalse(camera.exists())
        // Exactly one file for this photo, in the private folder, with the same bytes.
        val files = temp.root.walkTopDown().filter { it.isFile && it.name != "records.json" }.toList()
        assertEquals(listOf(File(kept.file)), files)
        assertTrue(File(kept.file).parentFile == dir)
        assertTrue(File(kept.file).readBytes().contentEquals(bytes))
        assertEquals(listOf(kept), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 2_000L))
    }

    @Test
    fun aFailedRenameLeavesThePhotoWhereTheCameraWroteIt() {
        camera.writeBytes(byteArrayOf(9))
        PendingPhotos.rename = { _, _ -> false }
        val kept = PendingPhotos.cameraDone(dir, begin())!!
        assertFalse(kept.moved)
        assertEquals(camera.absolutePath, kept.file)
        assertTrue(camera.exists())
        // Never copied: no file in the private folder.
        assertTrue(dir.listFiles().orEmpty().none { it.name != "records.json" })
        // The move is tried again later.
        PendingPhotos.rename = { from, to -> from.renameTo(to) }
        val moved = PendingPhotos.retryMove(dir, kept)
        assertTrue(moved.moved)
        assertFalse(camera.exists())
        assertTrue(File(moved.file).exists())
    }

    @Test
    fun aCameraThatNeverCameBackIsSettledLaterWithoutLosingThePicture() {
        val empty = begin(at = 0L)
        camera = File(camera.parentFile, "camera-2.jpg").apply { writeBytes(byteArrayOf(4, 2)) }
        val picture = begin(at = 0L)
        // While the camera may still be open, nothing changes.
        assertTrue(PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, PendingPhotos.SETTLE_MS).isEmpty())
        assertEquals(2, PendingPhotos.all(dir).size)
        // Later: the empty one goes, the picture waits.
        val waiting = PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, PendingPhotos.SETTLE_MS + 1)
        assertEquals(listOf(picture.id), waiting.map { it.id })
        assertNull(PendingPhotos.find(dir, empty.id))
        assertTrue(File(waiting.single().file).exists())
    }

    @Test
    fun aCameraThatSaidNoButWroteBytesKeepsThePhoto() {
        camera.writeBytes(byteArrayOf(7, 7))
        val kept = PendingPhotos.cameraDone(dir, begin())
        assertNotNull(kept)
        assertTrue(File(kept!!.file).exists())
    }

    @Test
    fun aWaitingPhotoStaysUntilDoneOrRemoved() {
        camera.writeBytes(byteArrayOf(5))
        val kept = PendingPhotos.cameraDone(dir, begin(at = 1L))!!
        // Read again much later, as after a restart: still there, nothing expired.
        assertEquals(listOf(kept), PendingPhotos.read(File(dir, "records.json")))
        PendingPhotos.done(dir, kept)
        assertFalse(File(kept.file).exists())
        assertTrue(PendingPhotos.all(dir).isEmpty())
    }

    @Test
    fun waitingPhotosAreOnlyThoseOfTheirLibraryAndTarget() {
        camera.writeBytes(byteArrayOf(1))
        val a = PendingPhotos.cameraDone(dir, begin(library = "/lib/a"))!!
        camera.writeBytes(byteArrayOf(2))
        val b = PendingPhotos.cameraDone(dir, begin(library = "/lib/b"))!!
        camera.writeBytes(byteArrayOf(3))
        val scan = PendingPhotos.cameraDone(dir, begin(target = PendingPhotos.SCAN))!!
        assertEquals(listOf(a), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 2_000L))
        assertEquals(listOf(b), PendingPhotos.waiting(dir, "/lib/b", PendingPhotos.NOTEBOOK, 2_000L))
        assertEquals(listOf(scan), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.SCAN, 2_000L))
    }

    @Test
    fun whereAPhotoGoesIsKept() {
        camera.writeBytes(byteArrayOf(1))
        val kept = PendingPhotos.cameraDone(dir, begin(target = PendingPhotos.CAPTURE))!!
        val into = PendingPhotos.setInto(dir, kept, "Inbox/Capture 1")
        assertEquals("Inbox/Capture 1", PendingPhotos.find(dir, kept.id)?.into)
        assertEquals(into, PendingPhotos.find(dir, kept.id))
    }

    @Test
    fun recordsReadBackAsWritten() {
        val list = listOf(
            PendingPhotos.Photo("p1", "/a/p1.jpg", PendingPhotos.NOTEBOOK, "/lib/a", 10L, moved = true, taken = true, into = "nb"),
            PendingPhotos.Photo("p2", "/c/camera.jpg", PendingPhotos.SCAN, "/lib/a", 20L, moved = false, taken = false),
        )
        assertEquals(list, PendingPhotos.parse(PendingPhotos.write(list)))
        assertTrue(PendingPhotos.parse("{not json").isEmpty())
    }
}
