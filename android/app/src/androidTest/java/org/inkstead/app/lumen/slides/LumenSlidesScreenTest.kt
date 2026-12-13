// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.slides

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.onNodeWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.Slide
import org.inkstead.app.knowledge.SlideDeck
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.slides.SlideBox
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.slides.SlidesScreen
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenSlidesScreenTest {
    companion object {
        @org.junit.BeforeClass @JvmStatic fun rotate() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.rotateTablet()
        @org.junit.AfterClass @JvmStatic fun restore() = org.inkstead.app.lumen.notebook.LumenNotebookTrayTest.restoreTablet()
    }

    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val library = FlowLibrary("slides")

    @After fun cleanUp() = library.delete()

    private fun open(enabled: Boolean, shot: ReadingShot? = null) {
        val slides = listOf(
            "Finite-time Carnot engines" to "How fast can a heat engine run? Work, heat and efficiency in a cycle.",
            "Why finite time?" to "A reversible process takes forever. A real engine must deliver power in finite time.",
            "The Carnot limit" to "η = 1 − Tc / Th",
            "The endoreversible model" to "The working fluid is reversible. Heat flows across a finite temperature difference.",
            "Heat flow on the hot side" to "Qh = Kh (Th − T₁) t₁",
            "Power and efficiency" to "Power vanishes at both ends of the efficiency range.",
            "Efficiency at maximum power" to "η = 1 − √(Tc / Th)",
            "Our example: 500 K and 300 K" to "Carnot limit 40% · At maximum power 22.5%",
            "Real power plants" to "Coal, geothermal and nuclear cycles lose heat at different rates.",
            "What changes at small scales?" to "Fluctuations matter when a single bead becomes the working substance.",
        )
        val path = "Finite-time Carnot engines.md"
        library.root.resolve(path).writeText(slides.mapIndexed { i, (heading, body) ->
            val level = if (i % 3 == 0) "#" else "##"
            "$level $heading\n\n$body" + if (i == 0) "\n\n%%Private cue%%" else ""
        }.joinToString("\n\n---\n\n"))
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Slides, enabled) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                (shot ?: ReadingShot.Light).Theme { SlidesScreen(library.repository, path, onClose = {}) }
            }
        }
        if (enabled) {
            compose.waitForTag("slidePick0")
            compose.onNodeWithTag("slidesChangeSplit").performClick()
            compose.waitForTag("presentSplitScrolling")
            compose.onNodeWithTag("presentSplitManual").assertIsSelected()
            if (shot != ReadingShot.Arabic) {
                compose.onNodeWithTag("presentSplitManual").assertTextContains("10 slides")
                compose.onNodeWithTag("presentSplitH1").assertTextContains("4 slides")
                compose.onNodeWithTag("presentSplitH2").assertTextContains("7 slides")
                compose.onNodeWithTag("presentSplitScrolling").assertTextContains("1 slide")
            }
        }
        compose.waitForTag("presentSplitManual")
        if (enabled) compose.onNodeWithTag("lumen.slideSplit").assertExists()
        else compose.onNodeWithTag("lumen.slideSplit").assertDoesNotExist()
        if (shot != null) {
            compose.waitForIdle()
            shot.save("slides", "split")
        }
        compose.onNodeWithTag("presentSplitManual").performClick()
        if (enabled) {
            compose.waitForTag("slidePick0")
            if (shot != null) {
                compose.waitForIdle()
                shot.save("slides", "overview")
                if (shot != ReadingShot.Dark) {
                    val card = compose.onNodeWithTag("slideCard0").captureToImage().toPixelMap()
                    // Sample the straight edge, away from the rounded corners and slide text.
                    assertTrue(card[0, card.height / 2] != card[card.width / 2, card.height / 2])
                }
            }
            val control = compose.onNodeWithTag("slidePick0").fetchSemanticsNode().config
            org.junit.Assert.assertEquals(androidx.compose.ui.semantics.Role.Button, control[androidx.compose.ui.semantics.SemanticsProperties.Role])
            org.junit.Assert.assertTrue(control[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription].isNotEmpty())
            compose.onNodeWithTag("slidePick0").assertIsSelected()
            compose.onNodeWithTag("slidesSource").assertIsDisplayed()
            compose.onNodeWithTag("slidePick1").performClick().assertIsSelected()
            compose.onNodeWithTag("slidePick0").performClick()
            compose.onNodeWithTag("slidesPresent").performClick()
        }
        compose.waitForTag("slideCounter")
        if (shot != null) {
            // The slide HTML loads asynchronously after the controls appear.
            android.os.SystemClock.sleep(1200)
            shot.save("slides", "stage")
            val end = compose.onNodeWithTag("slidesClose").assertIsDisplayed()
            val before = end.fetchSemanticsNode().boundsInRoot
            val tools = compose.onNodeWithTag("slideTools").fetchSemanticsNode().boundsInRoot
            assertTrue(tools.right < before.left || before.right < tools.left)
            compose.onNodeWithTag("stageTimer").performScrollTo().assertIsDisplayed()
            assertTrue(end.assertIsDisplayed().fetchSemanticsNode().boundsInRoot == before)
        }
    }

    private fun deck(name: String, text: String): java.io.File {
        val file = library.root.resolve("$name.md").apply { writeText(text) }
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Slides, true) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                ReadingShot.Light.Theme { SlidesScreen(library.repository, "$name.md", onClose = {}) }
            }
        }
        compose.waitForTag("slidePick0")
        compose.onNodeWithTag("slidesChangeSplit").performClick()
        compose.waitForTag("presentSplitH1")
        return file
    }

    @Test fun choosingWritesTheNotesPropertyAndTheDeckFollows() {
        val body = "# One\n\nA\n\n## Two\n\nB\n\n# Three\n\nC\n"
        val file = deck("Saved", "---\ntitle: Talk # keep\n---\n$body")
        compose.onNodeWithTag("presentSplitManual").assertIsSelected()
        compose.onNodeWithTag("presentSplitH1").assertTextContains("2 slides").performClick()
        compose.waitUntil(10_000) { file.readText() == "---\ntitle: Talk # keep\nslides: h1\n---\n$body" }
        compose.waitForTag("slidePick1")
        compose.onNodeWithTag("slidePick2").assertDoesNotExist()
        compose.onNodeWithTag("slidesChangeSplit").performClick()
        compose.waitForTag("splitNote")
        compose.onNodeWithTag("presentSplitH1").assertIsSelected()
        compose.onNodeWithTag("splitNote").assertTextContains("slides: h1", substring = true)
    }

    @Test fun aValueOfAnotherKindStaysInTheNote() {
        val text = "---\nslides: future\n---\n# One\n\n# Two\n"
        val file = deck("Future", text)
        compose.onNodeWithTag("presentSplitManual").assertIsSelected()
        compose.onNodeWithTag("presentSplitH1").performClick()
        compose.waitForTag("slidePick1")
        org.junit.Assert.assertEquals(text, file.readText())
    }

    @Test fun lightEnglish() = open(true, ReadingShot.Light)
    @Test fun darkEnglish() = open(true, ReadingShot.Dark)
    @Test fun lightArabic() = open(true, ReadingShot.Arabic)

    // Exercise the local presenter without attaching an audience display to the emulator.
    private fun presenter(shot: ReadingShot) {
        val deck = SlideDeck("16:9", "default", false, listOf(
            Slide(0, 0, "<h1>Waves</h1><p>Energy in motion</p>", "Ask where the energy goes when the water settles."),
            Slide(0, 0, "<h1>Frequency</h1><p>Cycles per second</p>", ""),
        ))
        compose.setContent {
            shot.Theme {
                CompositionLocalProvider(LocalInkColors provides InkTokens.Theme.DARK.colors) {
                    LumenPresenter(0, deck.slides.size, deck.rtl, 83_000, deck.slides.first().notes, {}, {}) { at, size ->
                        SlideBox(deck, at, size)
                    }
                }
            }
        }
        compose.waitForTag("speakerNotes")
        compose.onNodeWithTag("presenterTimer").assertExists()
        android.os.SystemClock.sleep(1200)
        shot.save("slides", "presenter")
    }

    @Test fun presenterLightEnglish() = presenter(ReadingShot.Light)
    @Test fun presenterDarkEnglish() = presenter(ReadingShot.Dark)
    @Test fun presenterLightArabic() = presenter(ReadingShot.Arabic)

    @Test fun manualPresenterClosesOnDisplayChangeAndDisconnect() {
        open(true)
        fun screens() = compose.onNodeWithTag("slideScreen").performScrollTo().performClick()
        fun toggle() {
            screens()
            compose.onNodeWithTag("togglePresenter").performClick()
        }
        toggle()
        compose.waitForTag("speakerNotes")
        toggle()
        compose.onNodeWithTag("speakerNotes").assertDoesNotExist()
        toggle()
        val manager = requireNotNull(compose.activity.getSystemService(android.hardware.display.DisplayManager::class.java))
        val sink = android.media.ImageReader.newInstance(720, 480, android.graphics.PixelFormat.RGBA_8888, 3)
        val display = requireNotNull(manager.createVirtualDisplay("Audience", 720, 480, 160, sink.surface,
            android.hardware.display.DisplayManager.VIRTUAL_DISPLAY_FLAG_PRESENTATION or
                android.hardware.display.DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY))
        try {
            compose.waitForTag("slidesPen")
            compose.onNodeWithTag("speakerNotes").assertDoesNotExist()
            screens()
            compose.onNodeWithText("Audience").performClick()
            compose.waitForTag("speakerNotes")
            toggle()
            compose.onNodeWithTag("speakerNotes").assertDoesNotExist()
            toggle()
            compose.waitForTag("speakerNotes")
        } finally {
            display.release()
            sink.close()
        }
        compose.waitForTag("slidesPen")
        compose.onNodeWithTag("speakerNotes").assertDoesNotExist()
    }

    @Test fun classicBarStaysByDefault() {
        open(false)
        compose.onNodeWithTag("lumen.slideBar").assertDoesNotExist()
        compose.onNodeWithTag("slidesClose").assertExists()
    }

    @Test fun sheetOpensDeckWithLumenTools() {
        open(true)
        compose.onNodeWithTag("lumen.slideBar").assertExists()
        compose.onNodeWithTag("slidesLaser").performClick()
        compose.onNodeWithTag("slidesPen").performClick()
    }
}
