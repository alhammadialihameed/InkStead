// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.SvgPreview
import org.inkstead.app.library.ItemKind
import org.inkstead.app.scan.ScanDestination
import org.inkstead.app.scan.ScanSave
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** Scanned notebook pages read for search: which pictures wait, how many pages, where a hit's words sit. */
class NotebookPicturesTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun svg(vararg groups: String) =
        """<svg xmlns="http://www.w3.org/2000/svg" width="595.28pt" height="841.89pt" viewBox="0 0 595.28 841.89">
<rect width="595.28" height="841.89" fill="#FFFFFF"/>
${groups.joinToString("\n")}
<path d="M10 10L20 20" fill="#000000"/>
</svg>"""

    private fun image(src: String, y: Float = 63.71f, rotate: Boolean = false) =
        """<g data-id="o-1"${if (rotate) " transform=\"rotate(90 297.64 420.95)\"" else ""}><image href="$src" x="0" y="$y" width="595.28" height="714.47" preserveAspectRatio="xMidYMid meet"/></g>"""

    @Test
    fun picturesWithoutTheirTextWait() {
        val names = listOf("a.jpg", "a.jpg.ocr.json", "b.JPG", "c.png", "d.svg", "e.inkj", "f.webp.ocr.json")
        assertEquals(setOf("assets/b.JPG", "assets/c.png"), NotebookPictures.unread(names))
        assertTrue(NotebookPictures.isPicture("assets/scan.jpeg"))
        assertEquals(false, NotebookPictures.isPicture("assets/sticker.svg"))
        assertEquals(false, NotebookPictures.isPicture("p-1.jpg"))
        assertEquals(false, NotebookPictures.isPicture("assets/sub/x.jpg"))
    }

    @Test
    fun pagesComeInBookOrderWithoutDeletedOnes() {
        val book = """{"pages":[{"id":"p-b","order":"a1"},{"id":"p-x","order":"a0","deletedAt":17},{"id":"p-a","order":"a0"}]}"""
        assertEquals(listOf("p-a", "p-b"), NotebookPictures.pageOrder(book))
    }

    @Test
    fun theSvgPreviewSaysWhereEachPictureIs() {
        val found = NotebookPictures.inSvg(svg(image("assets/a.jpg"), image("assets/t.jpg", rotate = true), image("assets/s.svg")), "p-a", 2)
        assertEquals(2, found.size)
        assertEquals(PagePicture("p-a", 2, "assets/a.jpg", InkRect(0f, 63.71f, 595.28f, 714.47f)), found[0])
        assertTrue(found[1].turned)
    }

    @Test
    fun eachUnreadPictureIsReadOnceAndCountsItsPage() {
        val pictures = listOf(
            PagePicture("p-c", 2, "assets/c.jpg", InkRect(0f, 0f, 10f, 10f)),
            PagePicture("p-a", 0, "assets/a.jpg", InkRect(0f, 0f, 10f, 10f)),
            PagePicture("p-a", 0, "assets/a2.jpg", InkRect(0f, 0f, 10f, 10f)),
            // The same picture copied onto another page: read once.
            PagePicture("p-b", 1, "assets/a.jpg", InkRect(0f, 0f, 10f, 10f)),
            PagePicture("p-d", 3, "assets/done.jpg", InkRect(0f, 0f, 10f, 10f)),
        )
        val todo = NotebookPictures.toRead(pictures, setOf("assets/a.jpg", "assets/a2.jpg", "assets/c.jpg", "assets/cover.jpg"))
        assertEquals(listOf("assets/a.jpg", "assets/a2.jpg", "assets/c.jpg"), todo.pictures.map { it.src })
        assertEquals(2, todo.pages)
        assertEquals(0, NotebookPictures.toRead(pictures, emptySet()).pages)
    }

    @Test
    fun aWordOnThePictureIsBoxedOnThePage() {
        // A 1000 by 1200 px scan fitted into a 500 by 800 pt box: half size, 100 pt down to centre it.
        val picture = PagePicture("p-a", 0, "assets/a.jpg", InkRect(50f, 0f, 500f, 800f))
        assertEquals(InkRect(150f, 150f, 50f, 10f), NotebookPictures.toPage(InkRect(200f, 100f, 100f, 20f), picture, 1000f, 1200f))
        assertNull(NotebookPictures.toPage(InkRect(1f, 1f, 1f, 1f), picture.copy(turned = true), 1000f, 1200f))
        assertNull(NotebookPictures.toPage(InkRect(1f, 1f, 1f, 1f), picture, 0f, 1200f))
    }

    @Test
    fun aScanHitOpensThePageItsPictureIsOn() {
        val picture = PagePicture("p-b", 1, "assets/a.jpg", InkRect(0f, 0f, 500f, 600f))
        val hits = listOf(
            SourceHit("Lab.ink", "Lab", ItemKind.Notebook, HitSource.Scan, "\u0002pendulum\u0003", target = "assets/a.jpg", boxes = listOf(InkRect(100f, 100f, 200f, 50f))),
            SourceHit("Lab.ink", "Lab", ItemKind.Notebook, HitSource.Scan, "x", target = "assets/gone.jpg"),
            SourceHit("Lab.pdf", "Lab", ItemKind.File, HitSource.Scan, "x", page = 3),
        )
        val placed = NotebookPictures.place(hits) { path ->
            if (path == "Lab.ink") NotebookPlaces(mapOf("assets/a.jpg" to picture)) { 1000f to 1200f } else null
        }
        assertEquals("p-b", placed[0].pageId)
        assertEquals(1, placed[0].page)
        assertEquals(listOf(InkRect(50f, 50f, 100f, 25f)), placed[0].boxes)
        assertEquals(hits[1], placed[1])
        assertEquals(hits[2], placed[2])
        // It opens the page, the words boxed where they are.
        assertEquals(SearchTarget.NotebookPage("Lab.ink", "p-b", placed[0].boxes, placed = true), SearchTarget.of(placed[0]))
        assertEquals(HitPlace.Scan(2), HitPlace.of(placed[0]))
        // The find bar steps to it and boxes it.
        val matches = FindInNotebook.matches(placed, listOf("p-a", "p-b")) { _, _ -> false }
        assertEquals(listOf(FindMatch("p-b", 1, InkRect(50f, 50f, 100f, 25f))), matches)
    }

    @Test
    fun aNotebookFolderSaysWhatIsLeftToRead() {
        val dir = tmp.newFolder("Lab.ink")
        File(dir, "book.json").writeText("""{"pages":[{"id":"p-a","order":"a0"},{"id":"p-b","order":"a1"}]}""")
        File(dir, "p-a.svg").writeText(svg(image("assets/a.jpg")))
        File(dir, "p-b.svg").writeText(svg(image("assets/b.jpg")))
        val assets = File(dir, "assets").apply { mkdirs() }
        File(assets, "a.jpg").writeBytes(ByteArray(4))
        File(assets, "b.jpg").writeBytes(ByteArray(4))
        // A cover picture is on no page: nothing to read for it.
        File(assets, "cover.jpg").writeBytes(ByteArray(4))
        assertEquals(listOf("assets/a.jpg", "assets/b.jpg"), NotebookPictureFiles.toRead(dir).pictures.map { it.src })
        assertEquals(2, NotebookPictureFiles.toRead(dir).pages)

        File(assets, "a.jpg.ocr.json").writeText("""{"format":"inkstead-ocr/1","pages":[{"page":0,"unit":"px","width":1000,"height":1200,"words":[]}]}""")
        assertEquals(1, NotebookPictureFiles.toRead(dir).pages)
        assertEquals(1000f to 1200f, NotebookPictureFiles.readSize(dir, "assets/a.jpg"))
        assertNull(NotebookPictureFiles.readSize(dir, "assets/b.jpg"))
        assertEquals("p-b", NotebookPictureFiles.places(dir).pictures["assets/b.jpg"]?.pageId)

        File(assets, "b.jpg.ocr.json").writeText("{}")
        assertEquals(PicturesToRead.None, NotebookPictureFiles.toRead(dir))
    }

    @Test
    fun aPageWithoutAnUpToDatePreviewIsReadFromItsObjects() {
        val dir = tmp.newFolder("Synced.ink")
        File(dir, "book.json").writeText("""{"pages":[{"id":"p-a","order":"a0"}]}""")
        File(dir, "assets").mkdirs()
        File(dir, "assets/a.jpg").writeBytes(ByteArray(4))
        // A page that came through sync, without its preview: the core's objects say where the picture is.
        val asked = ArrayList<String>()
        val found = NotebookPictureFiles.toRead(dir) { id ->
            asked += id
            emptyList()
        }
        assertEquals(listOf("p-a"), asked)
        assertEquals(0, found.pages)
    }

    @Test
    fun onlyNotebooksWithWorkAreVisited() {
        val a = QueueNotebook("A.ink", "a", 1)
        val b = QueueNotebook("B.ink", "b", 2)
        val locked = QueueNotebook("L.ink", "l", 3, isClosed = true)
        val all = listOf(a, b, locked)
        assertEquals(listOf(b, locked), HandwritingQueueRules.waiting(all, handwritingWaits = false, withPictures = setOf("B.ink", "L.ink")))
        assertEquals(all, HandwritingQueueRules.waiting(all, handwritingWaits = true, withPictures = emptySet()))
        assertEquals(listOf(locked), HandwritingQueueRules.waiting(all, handwritingWaits = false, withPictures = emptySet()))
        // A locked notebook is never read, whatever waits in it.
        assertEquals(listOf(b), HandwritingQueueRules.order(HandwritingQueueRules.waiting(all, false, setOf("B.ink", "L.ink")), emptyList()))
    }

    @Test
    fun notebookPagesAreReadAtSaveWhenRecognizeTextIsOn() {
        assertEquals(3, ScanSave.picturesReadAtSave(ScanDestination.NotebookPages, recognize = true, readerAvailable = true, pageCount = 3))
        assertEquals(0, ScanSave.picturesReadAtSave(ScanDestination.NotebookPages, recognize = false, readerAvailable = true, pageCount = 3))
        // F-Droid: no reader, so nothing is read and no toast says so.
        assertEquals(0, ScanSave.picturesReadAtSave(ScanDestination.NotebookPages, recognize = true, readerAvailable = false, pageCount = 3))
        // A PDF is read by the reader's bar.
        assertEquals(0, ScanSave.picturesReadAtSave(ScanDestination.Pdf, recognize = true, readerAvailable = true, pageCount = 3))
    }

    @Test
    fun thumbnailsKnowThePicturesOnThePage() {
        val parsed = SvgPreview.parse(svg(image("assets/a.jpg"), """<g><image href="https://example.com/x.jpg" x="0" y="0" width="5" height="5"/></g>"""))!!
        assertEquals(listOf(SvgPreview.Picture("assets/a.jpg", 0f, 63.71f, 595.28f, 714.47f, after = 1)), parsed.pictures)
        assertEquals(2, parsed.shapes.size)
    }
}
