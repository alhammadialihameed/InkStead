// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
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
class LumenSearchTest {
    @get:Rule
    val compose = createComposeRule()

    private var dir: File? = null

    @After
    fun cleanUp() {
        dir?.deleteRecursively()
    }

    private fun show(lumen: Boolean): InkRepository {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val root = File(context.filesDir, "lumen-search-${System.nanoTime()}").apply { mkdirs() }
        dir = root
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(root, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Search, lumen) }
        compose.setContent {
            InksteadTheme {
                CompositionLocalProvider(LocalAppSettings provides settings) {
                    SearchScreen(repository, SearchState(), onOpenHit = {}, onOpen = {})
                }
            }
        }
        return repository
    }

    private fun waitFor(matcher: androidx.compose.ui.test.SemanticsMatcher, ms: Long = 10_000) =
        compose.waitUntil(ms) { compose.onAllNodes(matcher, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    @Test
    fun flagOnShowsTheLumenSearchWithItsEmptyStateAndResults() {
        val repository = show(lumen = true)
        waitFor(hasTestTag("lumenSearch"))
        waitFor(hasTestTag("lumenSearchNothingYet"))

        repository.library.createNote("", "Carnot cycle")
        repository.changed()
        compose.onNodeWithTag("searchField").performTextInput("carnot")
        waitFor(hasTestTag("lumenSearchCount"))
        waitFor(hasText("Carnot cycle", substring = true))
        waitFor(hasText("1 result"))
    }

    @Test
    fun flagOffKeepsTheSearchAsItWas() {
        show(lumen = false)
        waitFor(hasTestTag("searchLibraryScope"))
        assertTrue(compose.onAllNodes(hasTestTag("lumenSearch")).fetchSemanticsNodes().isEmpty())
    }
}
