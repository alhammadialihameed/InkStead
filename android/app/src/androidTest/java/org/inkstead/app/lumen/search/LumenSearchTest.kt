// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performImeAction
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.editor.LocalInkRepository
import androidx.compose.ui.test.hasText
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SearchScreen
import org.inkstead.app.ui.SearchState
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Search with lumen.search on is the Lumen screen on the same search; off, the screen stays as it was. */
@RunWith(AndroidJUnit4::class)
class LumenSearchTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private var dir: File? = null

    @After
    fun cleanUp() {
        dir?.deleteRecursively()
    }

    private val state = SearchState()

    private fun show(lumen: Boolean, shot: ReadingShot = ReadingShot.Light): InkRepository {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val root = File(context.filesDir, "lumen-search-${System.nanoTime()}").apply { mkdirs() }
        dir = root
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(root, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Search, lumen) }
        compose.activityRule.scenario.onActivity {
            it.enableEdgeToEdge(statusBarStyle = SystemBarStyle.auto(0, 0) { shot == ReadingShot.Dark })
        }
        compose.setContent {
            shot.Theme {
                CompositionLocalProvider(LocalAppSettings provides settings, LocalInkRepository provides repository) {
                    SearchScreen(repository, state, onOpenHit = {}, onOpen = {})
                }
            }
        }
        return repository
    }

    private fun waitFor(matcher: androidx.compose.ui.test.SemanticsMatcher, ms: Long = 10_000) =
        compose.waitUntil(ms) { compose.onAllNodes(matcher, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    @Test
    fun flagOnShowsTheLumenSearchWithItsHomeAndResults() {
        val repository = show(lumen = true)
        waitFor(hasTestTag("lumenSearch"))
        // An empty field shows the home (a new library may already hold the welcome notebook) or, when the library
        // holds nothing at all, the empty state; never a blank screen.
        waitFor(hasTestTag("lumenSearchHome") or hasTestTag("lumenSearchNothingYet"), 30_000)

        repository.library.createNote("", "Carnot cycle")
        repository.changed()
        compose.onNodeWithTag("searchField").performTextInput("carnot")
        waitFor(hasTestTag("lumenSearchCount"))
        waitFor(hasText("Carnot cycle", substring = true), 30_000)
        // In the app's own language: the count reads "1 result" in English.
        val one = InstrumentationRegistry.getInstrumentation().targetContext.resources.getQuantityString(R.plurals.search_result_count, 1, 1)
        waitFor(hasText(one))
        // The source tabs show with one source too: All and Typed text, each with its count.
        waitFor(hasTestTag("lumenSearchTab-All"))
        waitFor(hasTestTag("lumenSearchTab-Typed"))
    }

    @Test fun mixedResults() = results(ReadingShot.Light)
    @Test fun mixedResultsDark() = results(ReadingShot.Dark)
    @Test fun mixedResultsArabic() = results(ReadingShot.Arabic)

    private fun results(shot: ReadingShot) {
        val repository = show(true, shot)
        val library = repository.library
        val folder = library.createFolder("", "Physics").path
        for ((title, text) in listOf(
            "Thesis outline" to "2.3 Finite-time Carnot engines and the optical trap. #physics",
            "Kinetic theory" to "The efficiency of a Carnot engine depends only on the temperatures of the two reservoirs.",
            "Thermodynamics" to "The Carnot cycle is the upper bound for a heat engine. [[Thesis outline]]",
        )) {
            library.openNote(library.createNote(folder, title).path).apply { setText(text); save() }
        }
        library.createNotebookIn(folder, "Carnot lecture")
        val pdf = File(requireNotNull(dir), "Carnot diagrams.pdf")
        val document = android.graphics.pdf.PdfDocument()
        try {
            val page = document.startPage(android.graphics.pdf.PdfDocument.PageInfo.Builder(612, 792, 1).create())
            page.canvas.drawText("Carnot cycle and heat transfer", 40f, 60f, android.graphics.Paint().apply { textSize = 24f })
            document.finishPage(page)
            pdf.outputStream().use { document.writeTo(it) }
        } finally {
            document.close()
        }
        library.importFile(pdf.path, folder)
        repository.changed()
        compose.onNodeWithTag("searchField").performTextInput("carnot")
        compose.onNodeWithTag("searchField").performImeAction()
        waitFor(hasTestTag("lumenSearchCount"))
        waitFor(hasTestTag("media-Pdf"))
        compose.onNodeWithTag("searchBack").assertExists()
        for (chip in listOf("media-Pdf", "searchScopeAllLibraries")) {
            compose.onNode(hasTestTag(chip) and hasAnyAncestor(hasTestTag("searchFilters"))).assertExists()
        }
        compose.onNodeWithTag("lumenSearchKind-All").assertDoesNotExist()
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            compose.waitForIdle()
            android.os.SystemClock.sleep(950)
            shot.save("search", "results")
        }
        compose.onNodeWithTag("media-Pdf").performScrollTo().performClick()
        compose.onNodeWithTag("searchScopeAllLibraries").performScrollTo().performClick()
        compose.runOnIdle { assertTrue(state.libraryScope == org.inkstead.app.library.SearchLibraryScope.AllLibraries) }
        waitFor(hasTestTag("lumenSearchCount"))
        compose.onNodeWithTag("searchClear").performClick()
        compose.runOnIdle { assertTrue(state.query.isEmpty()) }
    }

    @Test
    fun pendingReplacesOldHitsDuringDebounce() {
        val repository = show(lumen = true)
        repository.library.createNote("", "Carnot cycle")
        repository.changed()
        compose.onNodeWithTag("searchField").performTextInput("carnot")
        waitFor(hasTestTag("lumenSearchCount"))
        compose.mainClock.autoAdvance = false
        try {
            compose.onNodeWithTag("searchField").performTextReplacement("xyzzy")
            compose.mainClock.advanceTimeBy(48)
            compose.onNodeWithTag("searchPending").assertExists()
            compose.onNodeWithTag("lumenSearchCount").assertDoesNotExist()
            org.inkstead.app.holdRoundSevenShot("pending")
        } finally {
            compose.mainClock.autoAdvance = true
        }
        waitFor(hasTestTag("lumenSearchNoResults"))
    }

    @Test
    fun flagOffKeepsTheSearchAsItWas() {
        show(lumen = false)
        waitFor(hasTestTag("searchLibraryScope"))
        assertTrue(compose.onAllNodes(hasTestTag("lumenSearch")).fetchSemanticsNodes().isEmpty())
    }
}
