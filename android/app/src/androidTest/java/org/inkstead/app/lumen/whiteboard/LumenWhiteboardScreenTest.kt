// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import org.inkstead.app.editor.SurfaceTouches
import org.inkstead.app.editor.assertAccessibleTray
import org.inkstead.app.lumen.lumenTestSettings
import android.content.res.Configuration
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.LayoutDirection
import java.util.Locale
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.ink.EditorController
import org.inkstead.app.canvas.NewCanvasKind
import org.inkstead.app.canvas.NewCanvasState
import org.inkstead.app.canvas.pick
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ink.StickyNote
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkRect
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.Rule
import org.junit.Test

class LumenWhiteboardScreenTest {
    companion object {
        @org.junit.BeforeClass @JvmStatic fun rotate() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.rotateTablet()
        @org.junit.AfterClass @JvmStatic fun restore() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.restoreTablet()
    }

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val notes = FlowLibrary("whiteboard")
    private var editor: EditorController? = null

    @org.junit.After fun close() {
        compose.runOnIdle { editor?.close() }
        val args = androidx.test.platform.app.InstrumentationRegistry.getArguments()
        if (args.getString("boardReview") != "fresh-install") {
            notes.delete()
            return
        }
        // Only on a disposable install for recording real MainActivity launches.
        // Leave the fixture in app-private storage until that install is removed.
        val context = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
        val settings = AppSettings.forApp(context)
        check(!settings.onboardingCompleted)
        val repo = org.inkstead.app.editor.InkRepository.shared(context)
        val library = notes.repository.library
        library.markOpened(library.listNotebooks().single().let { library.notebookItem(it.id).path })
        kotlinx.coroutines.runBlocking { repo.adopt(notes.root, library) }
        settings.tips.turnOff()
        settings.updateReadyCard(false)
        settings.updateOnboardingCompleted(true)
    }

    private fun open(cleanInstall: Boolean, board: Boolean = true, language: String = "en", dark: Boolean = false, landscape: Boolean = false) {
        val repo = notes.repository
        val id = if (board) {
            var created: String? = null
            NewCanvasState().pick(NewCanvasKind.Whiteboard, "", if (language == "ar") "خطة البحث" else "Thesis plan") { create ->
                created = create(repo.library).notebookId
            }
            requireNotNull(created)
        } else repo.createNotebook("Paper").id
        val controller = compose.runOnIdle { repo.openEditor(id).also { editor = it } }
        if (board) compose.runOnIdle {
            org.junit.Assert.assertEquals("blank", controller.state.currentPage.template)
            org.junit.Assert.assertFalse(controller.state.canUndo)
            val canvas = CanvasController(controller)
            val ar = language == "ar"
            checkNotNull(canvas.addObjectJson(frameJson(InkRect(-95f, -95f, 915f, 638f),
                if (ar) "الفصل الثالث · المنهج" else "Chapter 3 · Method")))
            fun note(x: Float, y: Float, color: Int, en: String, arabic: String) {
                checkNotNull(canvas.addObjectJson(StickyNote.newJson(x, y, StickyNote.COLORS[color], false, if (ar) arabic else en)))
            }
            note(0f, 0f, 0, "Is the Carnot bound tight for a tiny engine?", "هل حد كارنو دقيق لمحرك صغير؟")
            note(275f, 0f, 2, "Design optical trap and bead. Heat bath + laser noise", "تصميم مصيدة ضوئية وخرزة وحمام حراري")
            note(550f, 0f, 3, "Data: 500 cycles per run", "البيانات: ٥٠٠ دورة في كل تجربة")
            note(275f, 261f, 1, "Analysis: Reconstruct work and efficiency per cycle", "تحليل الشغل والكفاءة لكل دورة")
            fun arrow(x: Float, y: Float, endX: Float, endY: Float) {
                checkNotNull(canvas.connect(null, "auto", x, y, null, "auto", endX, endY))
            }
            arrow(171f, 85f, 275f, 85f)
            arrow(446f, 85f, 550f, 85f)
            arrow(635f, 171f, 635f, 276f)
            arrow(530f, 346f, 446f, 346f)
            arrow(360f, 260f, 360f, 171f)
            controller.selectTool(EditorTool.Fountain)
            controller.setColor("#1B2547FF")
            fun line(vararg xy: Int) {
                controller.commitStroke(xy.toList().chunked(2).mapIndexed { i, (x, y) ->
                    InkPoint(x.toFloat(), y.toFloat(), .58f, 1.2f, 0f, i * 8)
                })
            }
            // Draw the four diamond edges separately so shape snapping does not tilt a closed 5-point loop.
            line(530,346, 635,276)
            line(635,276, 740,346)
            line(740,346, 635,416)
            line(635,416, 530,346)
            canvas.addTextBox(574f, 328f, if (ar) "بيانات كافية؟" else "Enough data?", 140f)
            canvas.addTextBox(0f, 515f, if (ar) "العدسة تركز الليزر على خرزة واحدة" else "Sketch: lens focuses the laser on one bead", 310f)
            canvas.stopEditing()
            line(134,595, 123,606, 116,637, 118,681, 125,708, 136,720, 148,708, 155,679, 155,632, 148,604, 134,595)
            controller.setColor("#C8372DFF")
            line(0,657, 45,656, 110,658)
            line(157,657, 213,641, 270,626)
            line(157,658, 216,674, 270,691)
            controller.setColor("#2457C5FF")
            line(305,643, 290,646, 286,660, 295,673, 312,670, 318,657, 312,646, 305,643)
            controller.setColor("#1B2547FF")
        }
        val settings = lumenTestSettings(cleanInstall).apply { tips.turnOff() }
        val config = Configuration(compose.activity.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val resources = compose.activity.createConfigurationContext(config).resources
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    if (landscape) {
                        androidx.compose.foundation.layout.BoxWithConstraints {
                            val scale = minOf(constraints.maxWidth / 915f, constraints.maxHeight / 411f)
                            CompositionLocalProvider(LocalDensity provides Density(scale)) {
                                NotebookEditorScreen(controller, onBack = {}, modifier = Modifier.size(915.dp, 411.dp))
                            }
                        }
                    } else NotebookEditorScreen(controller, onBack = {})
                }
            }
        }
    }

    @Test fun landscapeMapClearsPenAndSelection() = checkLandscapeMap("en")
    @Test fun landscapeMapClearsPenAndSelectionRtl() = checkLandscapeMap("ar")

    private fun checkLandscapeMap(language: String) {
        open(true, language = language, landscape = true)
        fun bounds(tag: String) = compose.onNodeWithTag(tag).assertIsDisplayed().fetchSemanticsNode().boundsInWindow
        fun checkMap() {
            val map = bounds("minimap")
            org.junit.Assert.assertFalse(map.overlaps(bounds("whiteboard.actions")))
            org.junit.Assert.assertFalse(map.overlaps(bounds("whiteboard.zoom")))
        }
        compose.onNodeWithTag("whiteboard.pen").performClick().assertIsSelected()
        checkMap()
        org.junit.Assert.assertFalse(bounds("minimap").overlaps(bounds("lumen.tray")))
        compose.onNodeWithTag("whiteboard.select").performClick().assertIsSelected()
        compose.onNodeWithTag("lumen.tray").assertDoesNotExist()
        checkMap()
        compose.onNodeWithTag("whiteboard.minimap").performClick()
        compose.onNodeWithTag("minimap").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.minimap").performClick()
        checkMap()
    }

    private fun boardAction(action: String) {
        if (compose.activity.resources.configuration.screenWidthDp < 600) {
            compose.onNodeWithTag("more").performClick()
            compose.onNodeWithTag("whiteboard.$action").performScrollTo()
        }
        compose.onNodeWithTag("whiteboard.$action").assertIsDisplayed().performClick()
    }

    @Test fun syncedDottedBoardAcceptsInkAndShowsItsThumbnail() {
        val repo = notes.repository
        val library = requireNotNull(org.inkstead.app.canvas.CanvasBridge.support.library(repo.library))
        val id = requireNotNull(library.createWhiteboard("", "Synced").notebookId)
        val book = repo.library.openNotebook(id)
        val pageId = book.pages().single().id
        book.setTemplate(pageId, "dotted")
        val controller = compose.runOnIdle { repo.openEditor(id).also { editor = it } }
        val page = controller.state.currentPage
        check(page.isWhiteboard && page.template == "dotted")
        val saved = java.util.concurrent.atomic.AtomicReference<Boolean>()
        compose.runOnIdle {
            controller.selectTool(EditorTool.Fountain)
            controller.setColor("#C8372DFF")
            controller.setWidth(8f)
            checkNotNull(controller.commitStroke(List(10) { i ->
                InkPoint(20f + i * 40f, 30f + i * 35f, .8f, 1.2f, 0f, i * 8)
            }))
            check(controller.scene.strokes().isNotEmpty())
            controller.savePageNow(pageId) { saved.set(it) }
        }
        compose.waitUntil(10_000) { saved.get() != null }
        check(saved.get() == true)
        compose.setContent {
            InksteadTheme {
                org.inkstead.app.editor.PageThumbnail(
                    page, 1, controller::pageSvg, Modifier.size(192.dp).testTag("boardThumbnail"),
                )
            }
        }
        val thumbnail = compose.onNodeWithTag("boardThumbnail").assertIsDisplayed()
        // The preview loads asynchronously. Look for actual red ink, not just the paper.
        compose.waitUntil(10_000) {
            val pixels = thumbnail.captureToImage().toPixelMap()
            val x = pixels.width / 3
            (0 until pixels.height).any { y ->
                val color = pixels[x, y]
                color.red > color.green + .2f && color.red > color.blue + .2f
            }
        }
        org.junit.Assert.assertEquals("dotted", book.pages().single().template)
    }

    @Test fun noteTextDrawsOnOpenAndAfterSheetDismissal() {
        open(true)
        compose.awaitBoard().recycle()
        boardAction("frames")
        compose.onNodeWithTag("whiteboard.export").performClick()
        compose.onNodeWithTag("whiteboard.whole").assertIsDisplayed()
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
        compose.awaitBoard().recycle()
    }

    @Test
    fun boardUsesNotebookTrayAndFit() {
        open(true)
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        compose.assertAccessibleTray()
        compose.onNodeWithTag("whiteboard.select").performClick().assertIsSelected()
        compose.onNodeWithTag("lumen.tray").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.pen").performClick().assertIsSelected()
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
        compose.assertAccessibleTray()
        compose.onNodeWithTag("whiteboard.zoom").assertIsDisplayed()
        compose.onNodeWithTag("fitContent").assertDoesNotExist()
        boardAction("fit")
        if (compose.activity.resources.configuration.screenWidthDp >= 600) compose.onNodeWithTag("minimap").assertIsDisplayed()
        else compose.onNodeWithTag("minimap").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.actions").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.empty").assertDoesNotExist()
        boardAction("frames")
        compose.onNodeWithTag("whiteboard.add").performClick()
        boardAction("frames")
        compose.onNodeWithTag("whiteboard.export").performClick()
        compose.onNodeWithTag("whiteboard.frame.2").performScrollTo().performClick().assertIsSelected()
    }

    @Test fun exportActionsRemainReachableWithLargeText() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, 2f)) {
                InksteadTheme {
                    BoardExportSheet(List(12) { null }, false, false, { _, _ -> }, {}, {})
                }
            }
        }
        for (action in listOf("save", "share", "notebook", "whole")) {
            compose.onNodeWithTag("whiteboard.$action").performScrollTo().assertIsDisplayed()
        }
    }

    private fun shot(variant: String, language: String = "en", dark: Boolean = false) {
        open(true, language = language, dark = dark)
        boardAction("fit")
        if (compose.activity.resources.configuration.screenWidthDp >= 600) compose.onNodeWithTag("minimap").assertIsDisplayed()
        else compose.onNodeWithTag("minimap").assertDoesNotExist()
        compose.onNodeWithTag("whiteboard.actions").assertIsDisplayed()
        compose.waitForIdle()
        compose.boardShot(variant)
        compose.onNodeWithTag("whiteboard.connector").performClick()
        compose.onNodeWithTag("whiteboard.pen").performClick()
        compose.onNodeWithTag("whiteboard.zoomIn").performClick()
        compose.onNodeWithTag("whiteboard.zoomOut").performClick()
        boardAction("frames")
        compose.onNodeWithTag("whiteboard.present").performClick()
        compose.onNodeWithTag("whiteboard.end").assertIsDisplayed()
        compose.boardShot("$variant-present")
        compose.onNodeWithTag("whiteboard.end").performClick()
        boardAction("frames")
        compose.onNodeWithTag("whiteboard.export").performClick()
        compose.onNodeWithTag("whiteboard.whole").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.notebook").assertExists()
        compose.boardShot("$variant-export")
        compose.onNodeWithTag("whiteboard.png").performClick()
        compose.onNodeWithTag("whiteboard.view").performClick().assertIsSelected()
        compose.onNodeWithTag("whiteboard.paper").performScrollTo().performClick()
        compose.onNodeWithTag("whiteboard.share").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.save").assertIsDisplayed()
        compose.boardShot("$variant-export-view")
    }

    @Test fun lightEnglish() = shot("light-en")
    @Test fun darkEnglish() = shot("dark-en", dark = true)
    @Test fun lightArabic() = shot("light-ar", language = "ar")

    @Test
    fun upgradedWhiteboardScreenUsesLumen() {
        open(false)
        compose.onNodeWithTag("whiteboard.zoom").assertIsDisplayed()
        if (compose.activity.resources.configuration.screenWidthDp >= 600) compose.onNodeWithTag("minimap").assertIsDisplayed()
        else compose.onNodeWithTag("minimap").assertDoesNotExist()
        val surface = SurfaceTouches(compose)
        boardAction("fit")
        compose.waitForIdle()
        val fitted = surface.transform()
        compose.onNodeWithTag("whiteboard.zoomIn").assertIsDisplayed().performClick()
        compose.waitUntil(5_000) { surface.transform().scale > fitted.scale }
        boardAction("fit")
        compose.waitUntil(5_000) { surface.transform() == fitted }
        compose.onNodeWithTag("whiteboard.zoom").assertIsDisplayed()
        compose.onNodeWithTag("lumen.tray").assertExists()
    }

    @Test
    fun paperUsesTheNotebookTray() {
        open(true, board = false)
        compose.onNodeWithTag("inkSurface").assertIsDisplayed()
        compose.onNodeWithTag("whiteboard.fit").assertDoesNotExist()
        compose.onNodeWithTag("lumen.tray").assertIsDisplayed()
    }
}
