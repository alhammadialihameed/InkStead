// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanOrigin
import org.inkstead.app.scan.scanShotFile
import org.inkstead.app.scan.writeScanPagePhoto
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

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
    fun aCaptureSnapshotListsBothTargetsAndKeepsOneRowWhenATargetChanges() {
        fun keep(target: String, at: Long, library: String = "/lib/a"): PendingPhotos.Photo {
            val photo = begin(target = target, library = library, at = at)
            camera.writeBytes(byteArrayOf(1))
            return requireNotNull(PendingPhotos.cameraDone(dir, photo))
        }

        val notebook = keep(PendingPhotos.NOTEBOOK, 1_000L)
        val capture = keep(PendingPhotos.CAPTURE, 1_001L)
        keep(PendingPhotos.SCAN, 1_002L)
        keep(PendingPhotos.NOTEBOOK, 1_003L, library = "/lib/b")
        val targets = setOf(PendingPhotos.CAPTURE, PendingPhotos.NOTEBOOK)
        assertEquals(listOf(notebook, capture), PendingPhotos.waiting(dir, "/lib/a", targets, 2_000L))

        val claimed = PendingPhotos.setInto(dir, notebook, "Inbox/Capture", target = PendingPhotos.CAPTURE)
        assertEquals(listOf(claimed, capture), PendingPhotos.waiting(dir, "/lib/a", targets, 2_000L))
    }

    @Test
    fun aCaptureClaimPersistsTheStableNotebookIdInsteadOfTheOldDestination() {
        val record = begin()
        camera.writeBytes(byteArrayOf(1))
        val taken = requireNotNull(PendingPhotos.cameraDone(dir, record))
        val claimed = PendingPhotos.claimCapture(dir, taken, "b-capture")

        assertEquals(taken.copy(target = PendingPhotos.CAPTURE, into = null, captureNotebookId = "b-capture"), claimed)
        assertEquals(claimed, PendingPhotos.find(dir, taken.id))
        assertEquals(claimed, PendingPhotos.decode(PendingPhotos.encode(claimed)))
        assertFalse(claimed.hasLegacyCaptureClaim)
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
        assertNull(PendingPhotos.parse("{not json"))
    }

    /** Records that can't be read are never written over, and the photos they named still show, as found files. */
    @Test
    fun unreadableRecordsAreKeptAsideAndTheirPhotosStillShow() {
        dir.mkdirs()
        File(dir, "records.json").writeText("{garbled")
        File(dir, "p5-1.jpg").writeBytes(byteArrayOf(1, 2))
        File(dir, "empty.jpg").createNewFile()
        val found = PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 2_000L)
        assertEquals(listOf("p5-1"), found.map { it.id })
        assertEquals(PendingPhotos.FOUND, found.single().target)
        // The next save keeps the unreadable file aside, whole, and the found photo gets a record.
        val started = begin()
        val aside = dir.listFiles()!!.filter { it.name.startsWith("records.unread-") }
        assertEquals(1, aside.size)
        assertEquals("{garbled", aside.single().readText())
        assertTrue(PendingPhotos.all(dir).any { it.id == "p5-1" })
        assertEquals(setOf("p5-1", started.id), PendingPhotos.all(dir).map { it.id }.toSet())
        // Remove deletes the record first, then the file.
        PendingPhotos.done(dir, found.single())
        assertFalse(File(dir, "p5-1.jpg").exists())
        assertTrue(PendingPhotos.all(dir).none { it.id == "p5-1" })
        assertEquals(listOf(started), PendingPhotos.all(dir))
    }

    /** A camera that comes back after its record was settled away still keeps its picture, with a record again. */
    @Test
    fun aCameraThatComesBackLateGetsItsRecordAgain() {
        val started = begin(at = 0L)
        // Settled while the camera was still open: nothing written yet, so the record goes.
        PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, PendingPhotos.SETTLE_MS + 1)
        assertNull(PendingPhotos.find(dir, started.id))
        // Then the camera writes and comes back, with the photo as it was when it started.
        camera.writeBytes(byteArrayOf(3, 1, 4))
        val kept = PendingPhotos.cameraDone(dir, PendingPhotos.decode(PendingPhotos.encode(started))!!)!!
        assertEquals(kept, PendingPhotos.find(dir, started.id))
        assertTrue(File(kept.file).exists())
    }

    /** After a crash between the move and the record, the record finds the moved file. */
    @Test
    fun aRecordFindsItsMovedFileAfterACrash() {
        camera.writeBytes(byteArrayOf(8))
        val photo = begin()
        // The move happened, the record didn't.
        dir.mkdirs()
        assertTrue(camera.renameTo(File(dir, photo.id + ".jpg")))
        val found = PendingPhotos.find(dir, photo.id)!!
        assertEquals(File(dir, photo.id + ".jpg").absolutePath, found.file)
        assertTrue(found.moved)
        assertTrue(found.taken)
        assertEquals(listOf(found), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 1_001L))
        assertEquals(1, PendingPhotos.all(dir).size)
    }

    /** A scan's shots stay while its pages are only in the scan, and go with that scan alone. */
    @Test
    fun aScansShotsGoOnlyWithTheirScan() {
        camera.writeBytes(byteArrayOf(1))
        val a = PendingPhotos.setInto(dir, PendingPhotos.cameraDone(dir, begin(target = PendingPhotos.SCAN))!!, "scan-a")
        camera.writeBytes(byteArrayOf(2))
        val b = PendingPhotos.setInto(dir, PendingPhotos.cameraDone(dir, begin(target = PendingPhotos.SCAN))!!, "scan-b")
        camera.writeBytes(byteArrayOf(3))
        val notebook = PendingPhotos.setInto(dir, PendingPhotos.cameraDone(dir, begin())!!, "scan-a")
        PendingPhotos.doneFor(dir, PendingPhotos.SCAN, "scan-a")
        assertNull(PendingPhotos.find(dir, a.id))
        assertFalse(File(a.file).exists())
        assertEquals(b, PendingPhotos.find(dir, b.id))
        assertEquals(notebook, PendingPhotos.find(dir, notebook.id))
        assertArrayEquals(byteArrayOf(3), File(notebook.file).readBytes())
    }

    @Test
    fun aNotebookPhotoClaimedFromQuickCaptureKeepsTheNewTargetAndPathTogether() {
        camera.writeBytes(byteArrayOf(7))
        val photo = PendingPhotos.cameraDone(dir, begin())!!
        val claimed = PendingPhotos.setInto(dir, photo, "Inbox/Capture 1", target = PendingPhotos.CAPTURE)
        assertEquals(PendingPhotos.CAPTURE, claimed.target)
        assertEquals("Inbox/Capture 1", claimed.into)
        assertEquals(listOf(claimed), PendingPhotos.read(File(dir, "records.json")))
        assertEquals(listOf(claimed), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.CAPTURE, 1_001L))
        assertTrue(PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 1_001L).isEmpty())
    }

    @Test
    fun aForegroundRestartSettlesOnlyPicturesFromEarlierProcesses() {
        fun start(name: String, session: String?, bytes: ByteArray): PendingPhotos.Photo {
            val file = File(camera.parentFile, name).apply { writeBytes(bytes) }
            return PendingPhotos.begin(dir, file, PendingPhotos.NOTEBOOK, "/lib/a", "nb-1", 1_000L, session)
        }
        val previous = start("previous.jpg", "old", byteArrayOf(1))
        val legacy = start("legacy.jpg", null, byteArrayOf(2))
        val current = start("current.jpg", "current", byteArrayOf(3))
        val empty = start("empty.jpg", "old", ByteArray(0))

        PendingPhotos.settleAfterRestart(dir, "current")

        val waiting = PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 1_001L).associateBy { it.id }
        assertEquals(setOf(previous.id, legacy.id), waiting.keys)
        for ((photo, value) in listOf(previous to 1, legacy to 2)) {
            val kept = waiting.getValue(photo.id)
            assertTrue(kept.moved)
            assertTrue(kept.taken)
            assertEquals(photo.session, kept.session)
            assertFalse(File(photo.file).exists())
            assertArrayEquals(byteArrayOf(value.toByte()), File(kept.file).readBytes())
        }
        assertEquals(current, PendingPhotos.find(dir, current.id))
        assertEquals(empty, PendingPhotos.find(dir, empty.id))
        // The restored result may still arrive with the original file path.
        PendingPhotos.rename = { _, _ -> error("an already-moved picture needs no rename") }
        val recovered = waiting.getValue(previous.id)
        assertEquals(recovered, PendingPhotos.cameraDone(dir, previous))
        assertEquals(recovered, PendingPhotos.find(dir, previous.id))
    }

    @Test
    fun aRecoveredEmptyFileIsNotTaken() {
        val pending = begin()
        File(dir, "${pending.id}.jpg").createNewFile()
        assertEquals(pending, PendingPhotos.find(dir, pending.id))
        assertTrue(PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.NOTEBOOK, 1_001L).isEmpty())
    }

    @Test
    fun failingToSaveTheRecordLeavesItsPhotoOnDisk() {
        camera.writeBytes(byteArrayOf(5))
        val kept = PendingPhotos.cameraDone(dir, begin())!!
        File(dir, "records.json.tmp").mkdir()
        assertThrows(IOException::class.java) { PendingPhotos.done(dir, kept) }
        assertEquals(listOf(kept), PendingPhotos.read(File(dir, "records.json")))
        assertArrayEquals(byteArrayOf(5), File(kept.file).readBytes())
    }

    @Test
    fun anUnreadableRecordIsNeverOverwrittenWhenMovingItAsideFails() {
        dir.mkdirs()
        val records = File(dir, "records.json").apply { writeText("{garbled") }
        PendingPhotos.rename = { from, _ ->
            assertEquals(records, from)
            false
        }
        assertThrows(IOException::class.java) { begin() }
        assertEquals("{garbled", records.readText())
        assertEquals(listOf("records.json"), dir.listFiles()!!.map { it.name })
    }

    @Test
    fun aScanShotIsKeptWhenItsScreenAndScanFolderAreGone() = runBlocking {
        val cache = File(temp.root, "cache")
        val flow = ScanFlow(ScanOrigin.Library(""), File(cache, "scan/one").apply { mkdirs() }, system = false)
        val file = scanShotFile(cache)
        val shot = PendingPhotos.begin(dir, file, PendingPhotos.SCAN, "/lib/a", null, 1_000L)
        file.writeBytes(byteArrayOf(6, 8))
        val screenScope = CoroutineScope(Dispatchers.Unconfined)
        screenScope.cancel()
        flow.clear()
        assertFalse(flow.dir.exists())

        val settled = CompletableDeferred<PendingPhotos.Photo?>()
        val imported = AtomicBoolean(false)
        PendingPhotos.finishCamera(dir, shot) { kept ->
            screenScope.launch { imported.set(true) }
            settled.complete(kept)
        }
        val kept = withTimeout(5_000) { settled.await() }!!
        assertEquals(listOf(kept), PendingPhotos.waiting(dir, "/lib/a", PendingPhotos.SCAN, 1_001L))
        assertTrue(kept.moved)
        assertNull(kept.into)
        assertArrayEquals(byteArrayOf(6, 8), File(kept.file).readBytes())
        assertFalse(imported.get())
        assertTrue(flow.pages.isEmpty())
    }

    @Test
    fun aScanEncoderThatReportsSuccessWithNoBytesHasNotWrittenAPage() {
        val page = File(temp.root, "page.jpg")
        assertFalse(writeScanPagePhoto(page) { true })
        assertTrue(page.isFile)
        assertEquals(0L, page.length())
        assertTrue(writeScanPagePhoto(page) { out ->
            out.write(byteArrayOf(1))
            true
        })
        assertEquals(1L, page.length())
    }

    @Test
    fun twoRetriesOfTheSamePhotoRunOnlyOneImportAtATime() = runBlocking {
        val photo = begin()
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val first = launch {
            PendingPhotos.addOnce(photo) {
                entered.complete(Unit)
                release.await()
            }
        }
        entered.await()
        try {
            PendingPhotos.addOnce(photo) { error("a second import started while the first was running") }
        } finally {
            release.complete(Unit)
            first.join()
        }
        var retried = false
        PendingPhotos.addOnce(photo) { retried = true }
        assertTrue(retried)
    }
}
