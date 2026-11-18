// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * More › Open side by side (#278; flow 2 `e2-more`, `e2-narrow`): on a tablet the row asks the
 * workspace to choose what opens beside this notebook; phones have no row (e2-phone-more).
 */
@RunWith(AndroidJUnit4::class)
class SideBySideTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun theRowOpensTheChooserForThisNotebook() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Beside").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        val asked = mutableListOf<String>()
        compose.setContent {
            CompositionLocalProvider(LocalOpenBeside provides { path: String -> asked += path }) {
                InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        val phone = compose.onAllNodes(hasTestTag("moreSheet")).fetchSemanticsNodes().isNotEmpty()
        val rows = compose.onAllNodes(hasTestTag("openSideBySide")).fetchSemanticsNodes()
        if (phone) {
            assertTrue("a phone has no side by side", rows.isEmpty())
            return
        }
        assertEquals(1, rows.size)
        compose.onNodeWithTag("openSideBySide").performClick()
        compose.waitForIdle()
        assertEquals(listOf(controller.notebookPath), asked)
    }
}
