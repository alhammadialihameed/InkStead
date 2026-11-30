// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.BitmapFactory
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.exchange.ExchangeBridge
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Format: Images (flow 13 Export), from the real editor on the native core up to the share sheet: one PNG per page at
 * 300 dpi, with a line drawn just before the export on its page.
 */
@RunWith(AndroidJUnit4::class)
class ExportImagesTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val touches by lazy { SurfaceTouches(compose) }
    private var library: FlowLibrary? = null

    /** The files the share sheet would get. */
    @Volatile
    private var shared: List<File>? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun everyPageBecomesAPngWithItsInk() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        assumeTrue("needs the core's export", ExchangeBridge.support != null)
        val lib = FlowLibrary("export-images").also { library = it }
        val item = lib.repository.library.createNotebookIn("", "Sketch")
        val book = lib.repository.library.openNotebook(item.notebookId!!)
        // Two pages on the same paper: only the first gets ink.
        val paper = book.pages().single()
        book.addPage(1, paper.template)
        assertEquals(2, book.pages().size)
        val ports = ExchangePorts(ExchangeBridge.support) { _, files -> shared = files }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides lib.repository, LocalExchangePorts provides ports) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.waitForTag("item-Sketch")
        compose.onNodeWithTag("item-Sketch").performClick()
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()

        // The export once before: it makes each page's picture, so the next one must not use the old one.
        val (_, plain) = export()
        touches.drag(touches.at(0.3f, 0.35f), touches.at(0.7f, 0.35f), tool = MotionEvent.TOOL_TYPE_STYLUS)
        val (files, drawn) = export()

        assertEquals(listOf("png", "png"), files.map { it.extension })
        assertTrue("not in page order: ${files.map { it.name }}", files[0].name < files[1].name)
        assertFalse("the new line isn't on page 1", plain[0].contentEquals(drawn[0]))
        assertTrue("page 2 changed", plain[1].contentEquals(drawn[1]))
        // 300 dpi: the page's size in points (72 to the inch) times 300/72, give or take rounding.
        files.forEach { file ->
            val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, size)
            assertEquals(paper.width * 300f / 72f, size.outWidth.toFloat(), 3f)
            assertEquals(paper.height * 300f / 72f, size.outHeight.toFloat(), 3f)
        }
        assertNotNull(BitmapFactory.decodeFile(files[0].path, BitmapFactory.Options().apply { inSampleSize = 4 }))
    }

    /** More › Export › Images, with the two buttons people tap; the files and what is in them. */
    private fun export(): Pair<List<File>, List<ByteArray>> {
        shared = null
        compose.onNodeWithTag("more").performClick()
        compose.waitForTag("exportPdf")
        compose.onNodeWithTag("exportPdf").performScrollTo().performClick()
        compose.waitForTag("exportImages")
        compose.onNode(hasClickAction() and hasAnyAncestor(hasTestTag("exportImages"))).performClick()
        compose.onNode(hasText(text(R.string.cv_export)) and hasClickAction()).performClick()
        compose.waitOrSay("the exported pages", 60_000) { shared != null }
        val files = shared.orEmpty()
        assertEquals(2, files.size)
        return files to files.map { it.readBytes() }
    }
}
