// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Rect
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The note's ⋯ menu on Android (#174, docs/spec/tools/note-menu.md T1, T4, T6): every row is
 * inside the window without scrolling, at least 48 dp high (Material 3 accessibility), and
 * Delete page is last; also at a large font scale.
 */
@RunWith(AndroidJUnit4::class)
class MoreMenuTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private fun open(fontScale: Float? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Menu").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, fontScale ?: density.fontScale)) {
                InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
    }

    private fun rows(): List<SemanticsNode> =
        compose.onAllNodes(hasAnyAncestor(isPopup()) and hasClickAction()).fetchSemanticsNodes()

    private fun label(n: SemanticsNode): String =
        n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            ?: n.children.firstNotNullOfOrNull { c -> c.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text } }
            ?: n.config.getOrNull(SemanticsProperties.TestTag) ?: "?"

    private fun check(fontScale: Float?) {
        open(fontScale)
        val rows = rows()
        assertTrue("the menu did not open", rows.isNotEmpty())
        val window = Rect().also { compose.activity.window.decorView.getWindowVisibleDisplayFrame(it) }
        val minHeight = 48 * compose.activity.resources.displayMetrics.density - 1
        val problems = mutableListOf<String>()
        for (row in rows) {
            val top = row.positionOnScreen.y
            val bottom = top + row.size.height
            if (row.size.height < minHeight) problems += "${label(row)} is ${row.size.height} px high (< 48 dp)"
            if (top < window.top || bottom > window.bottom) problems += "${label(row)} is outside the window ($top..$bottom of ${window.top}..${window.bottom})"
        }
        val last = rows.maxBy { it.positionOnScreen.y }
        if (label(last) != "Delete page") problems += "Delete page is not last: ${label(last)} is"
        assertTrue("${rows.size} rows (${rows.joinToString { label(it) }}); " + problems.joinToString("; "), problems.isEmpty())
    }

    @Test
    fun everyRowFitsAndIsLargeEnough() = check(null)

    @Test
    fun everyRowFitsAtLargeText() = check(1.5f)
}
