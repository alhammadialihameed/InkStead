// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import java.io.ByteArrayOutputStream
import java.io.File
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class ScanDraftTest {
    @get:Rule val temp = TemporaryFolder()

    private fun page(dir: File, id: Long): ScanPage {
        val file = File(dir, "p$id.jpg").apply { writeBytes(byteArrayOf(1)) }
        return ScanPage(id, file.path, 2100, 2970, rotation = ((id % 4) * 90).toInt(),
            filter = ScanFilter.entries[(id % 4).toInt()], whiteboard = id % 2 == 0L)
    }

    @Test fun twentyPagesRecoverInOrderIncludingSharedPhotosAndTheNextFreeId() {
        val dir = temp.newFolder()
        val cover = page(dir, 1)
        val split = ScanQuad.WHOLE.splitAt(.48f)
        val pages = listOf(cover.copy(quad = split.first()), cover.copy(id = 2L, quad = split.last())) +
            (3L..20L).map { page(dir, it) }.reversed()
        page(dir, 24) // A deleted retake still has a file.
        ScanDraft(pages, 17).write(dir)
        val restored = requireNotNull(ScanDraft.restore(dir))
        assertEquals(ScanScreen.Review, restored.screen)
        assertEquals(pages, restored.pages)
        assertEquals(pages[17], restored.selectedPage)
        assertEquals(25L, restored.newId())
        assertNull(restored.notebook)
        assertFalse(restored.saving || restored.saveOpen)
        restored.clear()
        ScanDraft(pages, 1).write(dir)
        assertFalse(dir.exists())
    }

    @Test fun damagedOrMissingPagesCannotTurnIntoAPartialScan() {
        val dir = temp.newFolder()
        val pages = listOf(page(dir, 1), page(dir, 2))
        ScanDraft(pages, 0).write(dir)
        File(dir, "pages.tmp").writeText("incomplete")
        assertEquals(pages, ScanDraft.read(dir)?.pages)
        File(dir, "p2.jpg").delete()
        assertNull(ScanDraft.restore(dir))
        ScanDraft(listOf(pages.first().copy(file = "other.jpg")), 0).write(dir)
        assertNull(ScanDraft.restore(dir))
        File(dir, "pages").writeBytes(byteArrayOf(1))
        assertNull(ScanDraft.restore(dir))
    }

    @Test fun deletingTheLastPageClearsRestorationAndUndoRestoresIt() {
        val dir = temp.newFolder()
        val flow = ScanFlow(ScanOrigin.Library(""), dir, smartScan = true)
        flow.add(listOf(page(dir, 1)))
        assertEquals(ScanFilter.Colour, flow.selectedPage?.filter)
        ScanDraft(flow.pages, 0).write(dir)
        flow.delete()
        ScanDraft(flow.pages, 0).write(dir)
        assertNull(ScanDraft.restore(dir))
        flow.undoDelete()
        ScanDraft(flow.pages, 0).write(dir)
        assertEquals(flow.pages, ScanDraft.restore(dir)?.pages)
    }

    @Test fun recoveryIsScopedToTheLibraryAndDoesNotUseItsPathAsADirectory() {
        val root = temp.newFolder()
        val a = ScanDraft.root(root, "/data/School")
        val b = ScanDraft.root(root, "/data/Other")
        assertNotEquals(a, b)
        assertFalse(a.name.contains("School"))
        assertEquals(a, ScanDraft.root(root, "/data/School"))
    }

    @Test fun rollingThresholdMatchesClippedNeighbourhoodAtEdgesAndInside() {
        for ((w, h) in listOf(1 to 1, 2 to 11, 51 to 9, 171 to 95, 4 to 230)) {
            val gray = IntArray(w * h) { (it * 163 + it / 7) % 256 }
            val r = maxOf(4, maxOf(w, h) / 32)
            val actual = ScanThreshold.adaptive(gray, w, h)
            for (y in 0 until h) for (x in 0 until w) {
                var sum = 0
                var count = 0
                for (j in maxOf(0, y - r)..minOf(h - 1, y + r)) {
                    for (i in maxOf(0, x - r)..minOf(w - 1, x + r)) {
                        sum += gray[j * w + i]
                        count++
                    }
                }
                assertEquals(gray[y * w + x] < sum.toFloat() / count * ScanThreshold.DARKER, actual[y * w + x])
            }
        }
    }

    @Test fun exportRequestsEachPageOnlyAfterWritingThePreviousOne() {
        val out = ByteArrayOutputStream()
        val pages = List(20) { i -> ScanPdf.Page(byteArrayOf(1, i.toByte(), 2), 500, 700, 500f, 700f) }
        var previous = 0
        val order = mutableListOf<Int>()
        ScanPdf.write(20, "Pages", out) { index ->
            assertTrue(out.size() > previous)
            previous = out.size()
            order += index
            pages[index]
        }
        assertEquals(pages.indices.toList(), order)
        assertArrayEquals(ScanPdf.bytes(pages, "Pages"), out.toByteArray())
    }
}
