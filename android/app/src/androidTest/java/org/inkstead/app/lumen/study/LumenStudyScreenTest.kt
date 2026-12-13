// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

import android.os.Handler
import android.os.Looper
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.study.StudyScreen
import org.inkstead.app.study.study
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class LumenStudyScreenTest {
    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(context.filesDir, "study-lumen-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun tearDown() {
        dir.deleteRecursively()
    }

    private fun show(lumen: Boolean) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val library = repository.library
        for ((name, cards) in listOf(
            "Biology" to "Where is DNA stored?::Nucleus\nWhere is ATP made?::Mitochondria\nWhat carries oxygen?::Haemoglobin",
            "Chemistry" to "Atomic number of oxygen?::8\nAtomic number of carbon?::6\nWhat is NaCl?::Sodium chloride",
            "Geography" to "Capital of Japan?::Tokyo\nCapital of Norway?::Oslo\nCapital of Belgium?::Brussels",
        )) {
            val note = library.createNote("", name)
            library.openNote(note.path).apply {
                setText("#flashcards/$name\n\n$cards\n")
                save()
            }
        }
        val now = System.currentTimeMillis()
        val study = repository.study
        val cards = study.queue("", 0, now).cards
        cards.take(3).forEachIndexed { index, card ->
            study.rate(card.id, 3, 18_000, now - (2 - index) * 86_400_000L)
        }
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Study, lumen) }
        val snackbar = SnackbarHostState()
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { StudyScreen(repository, snackbar, {}, { _, _ -> }) }
            }
        }
        compose.waitUntil(15_000) { compose.onAllNodesWithTag("studyStart").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun flagOnShowsThePlanAndOpensExistingStatistics() {
        show(true)
        compose.onNodeWithTag("lumenStudy").assertIsDisplayed()
        compose.onNodeWithTag("studyCardsFromNote").assertDoesNotExist()
        for (tag in listOf("studyMakeCards", "studyQuiz", "studyTimer", "studyForecast", "studyNewDeck")) {
            compose.onNodeWithTag(tag).performScrollTo().assertIsDisplayed()
        }
        compose.onNodeWithTag("studyStatistics").performScrollTo().performClick()
        compose.onNodeWithTag("studyTabs").assertIsDisplayed()
    }

    @Test
    fun flagOffKeepsTheOriginalOverview() {
        show(false)
        compose.onNodeWithTag("studyTabs").assertIsDisplayed()
        compose.onNodeWithTag("studyMoreActions").assertExists()
        compose.onNodeWithTag("lumenStudy").assertDoesNotExist()
    }
}
