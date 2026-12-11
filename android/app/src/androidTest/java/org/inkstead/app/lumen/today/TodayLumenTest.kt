// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Today switches on its Lumen flag: on, the Lumen Today; off, the Today screen as it was. */
@RunWith(AndroidJUnit4::class)
class TodayLumenTest {
    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(context.filesDir, "today-lumen-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun tearDown() {
        dir.deleteRecursively()
    }

    private fun show(lumen: Boolean) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { this.lumen.set(LumenArea.Today, lumen) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { TodayPlace(repository, onOpenPath = { _, _ -> }) }
            }
        }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun flagOnShowsTheLumenTodayWithItsEmptyState() {
        show(lumen = true)
        waitForTag("todayLumen")
        // A new library has nothing to continue, no note, no task and no agenda.
        waitForTag("todayLumenEmpty")
        assertTrue(compose.onAllNodesWithTag("todayScreen").fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun flagOffKeepsTheTodayScreen() {
        show(lumen = false)
        waitForTag("todayScreen")
        assertTrue(compose.onAllNodesWithTag("todayLumen").fetchSemanticsNodes().isEmpty())
    }
}
