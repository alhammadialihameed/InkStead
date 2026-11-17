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
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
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
 * The note's ⋯ menu on Android (#174, flow 2 `e2-more` and `e2-phone-more`; docs/spec/tools/note-menu.md
 * T1, T4, T6, T7): every row at least 48 dp high (Material 3 accessibility) and Delete page last. On a
 * tablet every row is inside the window without scrolling, in two columns when it is wide; on a phone
 * More is a bottom sheet of cards, where Delete page may be one short scroll away. Also at 1.5x text.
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

    private val isPhone get() = compose.onAllNodes(hasTestTag("moreSheet")).fetchSemanticsNodes().isNotEmpty()

    private fun rowMatcher() = (hasAnyAncestor(hasTestTag("moreMenu")) or hasAnyAncestor(hasTestTag("moreSheet"))) and hasClickAction()

    private fun rows(): List<SemanticsNode> = compose.onAllNodes(rowMatcher()).fetchSemanticsNodes()
        .filter { label(it) != "Done" }

    private fun label(n: SemanticsNode): String =
        n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            ?: n.config.getOrNull(SemanticsProperties.TestTag) ?: "?"

    private fun check(fontScale: Float?) {
        open(fontScale)
        val rows = rows()
        assertTrue("the menu did not open", rows.isNotEmpty())
        val window = Rect().also { compose.activity.window.decorView.getWindowVisibleDisplayFrame(it) }
        val minHeight = 48 * compose.activity.resources.displayMetrics.density - 1
        val problems = mutableListOf<String>()
        val labels = rows.map { label(it) }
        if (labels.last() != "Delete page") problems += "Delete page is not last: ${labels.last()} is"
        // Moved out of More by the design: the page's settings to the page menu, the tools to Insert.
        for (gone in listOf("Lock page", "Duplicate page", "Measure", "Laser pointer", "Start study timer")) {
            if (gone in labels) problems += "$gone is still in More"
        }
        for (row in rows) {
            if (row.size.height < minHeight) problems += "${label(row)} is ${row.size.height} px high (< 48 dp)"
            if (!isPhone) {
                val top = row.positionOnScreen.y
                val bottom = top + row.size.height
                if (top < window.top || bottom > window.bottom) problems += "${label(row)} is outside the window ($top..$bottom of ${window.top}..${window.bottom})"
            }
        }
        if (isPhone) {
            // Delete page is reachable in the sheet.
            compose.onNodeWithTag("deletePage").performScrollTo()
        }
        assertTrue("${rows.size} rows ($labels); " + problems.joinToString("; "), problems.isEmpty())
    }

    @Test
    fun everyRowFitsAndIsLargeEnough() = check(null)

    @Test
    fun everyRowFitsAtLargeText() = check(1.5f)

    /** Holding a page opens the page menu with its own settings (`e2-page-menu`, `f12-toggle`). */
    @Test
    fun holdingAPageOpensThePageMenu() {
        open()
        // Close More first: the page menu opens from the Pages panel.
        if (isPhone) compose.onNodeWithTag("moreDone").performClick() else compose.onNodeWithTag("notebookTitle").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("togglePanel").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("pageThumb-0").performTouchInput { longClick() }
        compose.waitForIdle()
        assertTrue("no Lock page in the page menu", compose.onAllNodes(hasTestTag("pageMenuLock")).fetchSemanticsNodes().isNotEmpty())
        assertTrue("no Delete page in the page menu", compose.onAllNodes(hasTestTag("pageMenuDelete")).fetchSemanticsNodes().isNotEmpty())
    }
}
