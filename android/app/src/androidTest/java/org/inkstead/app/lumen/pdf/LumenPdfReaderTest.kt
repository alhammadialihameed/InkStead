// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.pdf

import org.inkstead.app.editor.assertAccessibleTray
import org.inkstead.app.lumen.lumenTestSettings
import android.content.res.Configuration
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.onNodeWithText
import java.util.Locale
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performCustomAccessibilityActionWithLabel
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.TestWindow
import org.inkstead.app.ui.hasTagStarting
import org.inkstead.app.ui.openAllNotes
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The Lumen PDF reader (LumenArea.Pdf) on a device, on the native core: Annotate brings out the notebook's tray, which
 * never covers the page in any dock; the page bar pages back and forth on clean installs and upgrades.
 */
@RunWith(AndroidJUnit4::class)
class LumenPdfReaderTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("lumen-pdf")
        pages(File(library.root, "Waves.pdf"), 3)
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun pages(file: File, count: Int) {
        val doc = PdfDocument()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 28f }
        for (n in 1..count) {
            val page = doc.startPage(PdfDocument.PageInfo.Builder(612, 792, n).create())
            var y = 60f
            while (y < 760f) {
                page.canvas.drawText("Page $n: a wave carries energy, not matter", 40f, y, paint)
                y += 36f
            }
            doc.finishPage(page)
        }
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
    }

    private fun open(cleanInstall: Boolean, textScale: Float = 1f, language: String = "en", dark: Boolean = false) {
        val settings = lumenTestSettings(cleanInstall)
        val config = Configuration(compose.activity.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val resources = compose.activity.createConfigurationContext(config).resources
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(
                LocalConfiguration provides config,
                LocalResources provides resources,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
                LocalAppSettings provides settings,
                LocalInkRepository provides library.repository,
                LocalDensity provides Density(density.density, density.fontScale * textScale),
            ) {
                InksteadTheme(darkTheme = dark) { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.openAllNotes()
        compose.waitUntil(10_000) { compose.onAllNodes(hasTagStarting("item-Waves")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-Waves")).performClick()
        compose.waitForTag("pdfReader", 20_000)
        compose.waitForTag("inkSurface", 20_000)
        compose.waitForIdle()
    }

    private fun annotatedShot(variant: String, language: String = "en", dark: Boolean = false) {
        val doc = DocumentBridge.documents.openDocument(library.repository.library, "Waves.pdf")
        val page = doc.openInkPage(1)
        page.addStroke(PenDefaults.defaultStyle(PenTool.Ballpoint),
            (0..20).map { InkPoint(50f + it * 5f, 90f, 0.5f, 1.2f, 0f, it * 8) })
        page.save()
        doc.save()
        open(true, language = language, dark = dark)
        compose.onNodeWithTag("lumen.pagePill").performClick()
        compose.waitForTag("tab-Pages")
        compose.onNodeWithTag("tab-Pages").performClick()
        compose.waitForTag("pdf.filter.Annotated")
        compose.onNodeWithTag("pdf.filter.Annotated").performClick()
        compose.waitForTag("pdf.grid.1")
        compose.onNodeWithTag("pdf.grid.0").assertDoesNotExist()
        compose.onNodeWithTag("pdf.grid.2").assertDoesNotExist()
        compose.onNodeWithTag("tab-Notes").assertIsDisplayed()
        compose.onNodeWithTag("pdf.filter.Bookmarked").performScrollTo().assertIsDisplayed()
        pdfShot("$variant-annotated")
        compose.onNodeWithTag("pdf.filter.All").performScrollTo().performClick()
        compose.waitForTag("pdf.grid.0")
    }

    @Test fun annotatedLight() = annotatedShot("light-en")
    @Test fun annotatedDark() = annotatedShot("dark-en", dark = true)
    @Test fun annotatedArabic() = annotatedShot("light-ar", language = "ar")

    private fun inspectorShot(variant: String, language: String = "en", dark: Boolean = false) {
        open(true, language = language, dark = dark)
        val page = bounds("inkSurface")
        compose.onNodeWithTag("pdfMoreButton").performClick()
        compose.waitForTag("pdfInspector")
        compose.onNodeWithTag("pdfInspector").performClick()
        compose.waitForTag("pdfInspectorBody")
        assertEquals(page, bounds("inkSurface"))
        compose.waitForTag("penBox")
        if (language == "ar") compose.onNodeWithText("قلم حبر جاف أسود", useUnmergedTree = true).assertExists()
        pdfShot("$variant-inspector-pen")
        compose.onNodeWithTag("inspector.info").performClick()
        compose.waitForIdle()
        pdfShot("$variant-inspector-info")
        compose.onNodeWithTag("inspector.page").performClick()
        compose.onNodeWithTag("pdf.paper").performScrollTo().performClick()
        compose.waitForTag("pdf.paper.1")
        compose.onNodeWithTag("pdf.paper.1").performClick()
        pdfShot("$variant-inspector-page")
        compose.onNodeWithTag("pdf.insert").performScrollTo().performClick()
        closeSheet("pdfInspectorBody")
        compose.waitForTag("insertedInk")
        pdfShot("$variant-inserted")
    }

    /** A sheet covers the page: one that stayed open after its action goes with Back. */
    private fun closeSheet(tag: String) {
        compose.waitForIdle()
        if (!gone(tag)) androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitUntil(5_000) { gone(tag) }
    }

    private fun infoShot(variant: String, language: String = "en", dark: Boolean = false) {
        open(true, language = language, dark = dark)
        compose.onNodeWithTag("pdfMoreButton").performClick()
        compose.waitForTag("pdfDocumentInfo")
        compose.onNodeWithTag("pdfDocumentInfo").performClick()
        compose.waitForTag("pdfInfo")
        compose.onNodeWithTag("pdf.info").assertExists()
        pdfShot("$variant-info")
        closeSheet("pdfInfo")
    }

    @Test fun infoLight() = infoShot("light-en")
    @Test fun infoDark() = infoShot("dark-en", dark = true)
    @Test fun infoArabic() = infoShot("light-ar", language = "ar")

    @Test fun inspectorLight() = inspectorShot("light-en")
    @Test fun inspectorDark() = inspectorShot("dark-en", dark = true)
    @Test fun inspectorArabic() = inspectorShot("light-ar", language = "ar")

    private fun bounds(tag: String): Rect = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow

    private fun gone(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty()

    private fun pill(): String = compose.onNodeWithTag("lumen.pagePill").fetchSemanticsNode().config
        .getOrNull(androidx.compose.ui.semantics.SemanticsProperties.ContentDescription)?.joinToString().orEmpty()

    @OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
    private fun dockBy(action: Int) {
        val label = compose.activity.getString(action)
        compose.onNodeWithTag("lumen.tray.grip").performCustomAccessibilityActionWithLabel(label)
        compose.waitForIdle()
    }

    @Test
    fun annotateBringsOutTheTrayAndADockedTrayNeverCoversThePage() {
        open(cleanInstall = true)
        compose.waitForTag("lumen.pdfBar")
        assertTrue("no tray while reading", gone("lumen.tray"))
        compose.onNodeWithTag("toolAnnotate").performClick()
        compose.waitForTag("lumen.tray")
        // One tray: the classic one at the bottom stays away.
        assertEquals(1, compose.onAllNodesWithTag("toolTray").fetchSemanticsNodes().size)
        listOf(
            R.string.lumen_nb_dock_bottom to "bottom",
            R.string.lumen_nb_dock_left to "left",
            R.string.lumen_nb_dock_top to "top",
            R.string.lumen_nb_dock_right to "right",
        ).forEach { (action, name) ->
            dockBy(action)
            if (name == "bottom") pdfShot("light-en-tray")
            val tray = bounds("lumen.tray")
            val page = bounds("inkSurface")
            assertFalse("the $name tray $tray covers the page $page", tray.overlaps(page))
            val window = compose.activity.window.decorView.width
            val edge = 8 * compose.density.density
            assertTrue("the $name tray $tray keeps off the screen's edges", tray.left >= edge && tray.right <= window - edge)
            // The bar's buttons keep their size, beside a rail too.
            val button = 40 * compose.density.density
            val buttons = if (gone("lumen.pdfBar")) {
                listOf("pdf.mode.read", "pdf.mode.write", "toolAnnotate")
            } else listOf("pdfPreviousPage", "pdfNextPage", "toolAnnotate")
            for (tag in buttons) {
                assertTrue("$tag is squeezed beside the $name tray: ${bounds(tag)}", bounds(tag).width >= button)
            }
            if (!gone("pdfBookmark")) assertTrue("the bookmark is squeezed beside the $name tray", bounds("pdfBookmark").width >= button)
            // The excerpt pen is in the tray, or behind its More tools on a phone.
            if (gone("tool-Excerpt")) {
                compose.onNodeWithTag("tool-More").performClick()
                compose.waitForTag("more-Excerpt")
                androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                compose.waitForIdle()
            } else {
                compose.onNodeWithTag("tool-Excerpt").performScrollTo().assertIsDisplayed()
                assertTrue("the excerpt pen in the $name tray", bounds("tool-Excerpt").let { it.width >= 48 * compose.density.density - 1 && it.height >= 48 * compose.density.density - 1 })
            }
        }
        // Reading again puts the tray away.
        compose.onNodeWithTag("toolAnnotate").performClick()
        compose.waitForIdle()
        assertTrue(gone("lumen.tray"))
    }

    @Test
    fun thePageBarPagesBackAndForth() {
        open(cleanInstall = true)
        compose.waitForTag("lumen.pdfBar")
        val first = compose.activity.getString(R.string.editor_context, 1, 3)
        val second = compose.activity.getString(R.string.editor_context, 2, 3)
        compose.waitUntil(5_000) { pill() == first }
        compose.onNodeWithTag("pdfPreviousPage").assertIsNotEnabled()
        compose.onNodeWithTag("pdfNextPage").assertIsEnabled().performClick()
        compose.waitUntil(5_000) { pill() == second }
        compose.onNodeWithTag("pdfPreviousPage").assertIsEnabled().performClick()
        compose.waitUntil(5_000) { pill() == first }
        // The pill opens the contents and pages.
        compose.onNodeWithTag("lumen.pagePill").performClick()
        compose.waitForTag("pdfSidebar")
    }

    private fun selectAWord() {
        val touches = SurfaceTouches(compose)
        touches.press(touches.at(0.5f, 0.3f), 900)
        compose.waitForTag("selectionMenu")
        compose.waitForIdle()
    }

    @Test
    fun theSelectionMenuIsOneRowOnAnOrdinaryPhone() {
        val screen = compose.activity.resources.configuration
        assumeTrue("needs 400 dp and English at the normal size", screen.screenWidthDp >= 400 && screen.fontScale == 1f && screen.locales[0].language == "en")
        open(cleanInstall = true)
        selectAWord()
        assertEquals(bounds("selCopy").top, bounds("selMore").top, 1f)
    }

    @Test
    fun everyActionOfTheSelectionMenuFitsWithLargeText() {
        open(cleanInstall = true, textScale = 1.5f)
        selectAWord()
        val least = 55 * compose.density.density
        for (tag in listOf("selCopy", "selNote", "clipToNote", "selFlashcard", "selMore")) {
            // The bounds are what shows: a squeezed button or one past the edge is narrower.
            assertTrue("$tag is cut off: ${bounds(tag)}", bounds(tag).width >= least)
        }
        compose.onNodeWithTag("selMore").performClick()
        compose.waitForTag("selUnderline")
    }

    @Test
    fun upgradedPdfReaderUsesLumen() {
        open(cleanInstall = false)
        compose.waitForTag("lumen.pdfBar")
        assertTrue(gone("lumen.tray"))
        compose.waitForTag("lumen.pagePill")
        compose.onNodeWithTag("toolAnnotate").performClick()
        compose.waitForTag("lumen.tray")
        compose.onNodeWithTag("tool-Highlighter").assertExists()
        compose.assertAccessibleTray()
    }
}
