// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.test.platform.app.InstrumentationRegistry
import androidx.compose.material3.adaptive.WindowAdaptiveInfo
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The app laid out in the window it runs in, on every device (phone, tablet, foldable folded and unfolded, a
 * half-open fold): the layout the window class asks for, no control cut off by the window or covered by another,
 * and none on a fold that separates the screen. Lists that scroll are left out: their rows pass under the edges.
 */
@RunWith(AndroidJUnit4::class)
class WindowLayoutTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)
    private var info: WindowAdaptiveInfo? = null

    private fun app() {
        compose.setContent {
            val now = currentWindowAdaptiveInfo()
            info = now
            LumenTestTheme { AppFrame(AppLayout.from(now.windowSizeClass)) { version } }
        }
        waitForTag("newButton")
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun create(kind: String, opened: String) {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-$kind").performClick()
        compose.waitForIdle()
        // The first notebook opens at once; the rest ask for a name first.
        if (compose.onAllNodesWithTag("nameConfirm").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("nameConfirm").performClick()
        }
        waitForTag(opened)
    }

    private fun back(tag: String) {
        if (compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag(tag).performClick()
        } else {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            repeat(2) {
                if (compose.onAllNodesWithTag("markdownEditor").fetchSemanticsNodes().isNotEmpty()) {
                    instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                    compose.waitForIdle()
                }
            }
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("markdownEditor").fetchSemanticsNodes().isEmpty() }
        }
        waitForTag("newButton")
    }

    private class Control(val node: SemanticsNode, val name: String, val scrolls: Boolean)

    /** The controls a finger can press on the main screen (popups aside), and whether a scrolling list holds them. */
    private fun controls(): List<Control> {
        val found = mutableListOf<Control>()
        fun visit(node: SemanticsNode, inScroll: Boolean) {
            val c = node.config
            val scroll = inScroll || c.contains(SemanticsActions.ScrollBy)
            val pressable = c.contains(SemanticsActions.OnClick) || c.contains(SemanticsActions.OnLongClick)
            val hidden = c.contains(SemanticsProperties.InvisibleToUser) || c.contains(SemanticsProperties.HideFromAccessibility)
            if (pressable && !hidden && node.size.width > 0 && node.size.height > 0) {
                val name = c.getOrNull(SemanticsProperties.TestTag)
                    ?: c.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
                    ?: c.getOrNull(SemanticsProperties.Text)?.joinToString()
                    ?: "#${node.id}"
                found += Control(node, name, inScroll)
            }
            node.children.forEach { visit(it, scroll) }
        }
        visit(compose.onRoot().fetchSemanticsNode(), inScroll = false)
        return found
    }

    private fun Rect.overlapArea(other: Rect): Float {
        val i = intersect(other)
        return if (i.width > 0f && i.height > 0f) i.width * i.height else 0f
    }

    private fun SemanticsNode.isAncestorOf(other: SemanticsNode): Boolean {
        var p = other.parent
        while (p != null) {
            if (p.id == id) return true
            p = p.parent
        }
        return false
    }

    /** What is wrong with the layout of the screen now, one line per fault. */
    private fun faults(screen: String): List<String> {
        compose.waitForIdle()
        val density = compose.density.density
        val where = "[$screen, $TestWindow]"
        val all = controls()
        assertTrue("$where no controls found", all.size >= 3)
        val fixed = all.filter { !it.scrolls }
        val problems = mutableListOf<String>()
        // Cut off: the window (or a parent's clip) shows less of it than it is.
        for (c in fixed) {
            val shown = c.node.boundsInRoot
            val cutW = c.node.size.width - shown.width
            val cutH = c.node.size.height - shown.height
            if (cutW > density || cutH > density) {
                problems += "$where cut off: ${c.name} shows ${"%.0f".format(shown.width / density)}×${"%.0f".format(shown.height / density)} " +
                    "of ${"%.0f".format(c.node.size.width / density)}×${"%.0f".format(c.node.size.height / density)} dp"
            }
        }
        // Covered: two controls (neither inside the other) on the same spot.
        for (i in fixed.indices) for (j in i + 1 until fixed.size) {
            val a = fixed[i].node
            val b = fixed[j].node
            if (a.isAncestorOf(b) || b.isAncestorOf(a)) continue
            val area = a.boundsInRoot.overlapArea(b.boundsInRoot) / (density * density)
            if (area > 16f) problems += "$where covered: ${fixed[i].name} and ${fixed[j].name} share ${"%.0f".format(area)} dp²"
        }
        // On the fold: a hinge that splits the screen (half open) or hides part of it.
        val hinges = info?.windowPosture?.hingeList.orEmpty().filter { it.isSeparating || it.isOccluding }
        // A hinge can be a line (0 px wide on the emulated Pixel Fold): a control is on it when it reaches over it.
        for (h in hinges) for (c in fixed) {
            val r = c.node.boundsInWindow
            if (r.left < h.bounds.right && r.right > h.bounds.left && r.top < h.bounds.bottom && r.bottom > h.bounds.top) {
                problems += "$where on the fold: ${c.name}"
            }
        }
        return problems
    }

    private fun assertClean(problems: List<String>) = assertTrue(problems.joinToString("\n", "layout faults:\n"), problems.isEmpty())

    /**
     * A run that says the device is half open (`-e expectSeparatingHinge true`, set by the device script) must see a
     * hinge that splits the window; otherwise the fold checks above check nothing and the run proves nothing.
     */
    @Test
    fun aHalfOpenRunSeesTheHinge() {
        val expected = InstrumentationRegistry.getArguments().getString("expectSeparatingHinge") == "true"
        org.junit.Assume.assumeTrue("not a half-open run", expected)
        app()
        val hinges = info?.windowPosture?.hingeList.orEmpty()
        assertTrue("no separating hinge in a half-open run: $hinges", hinges.any { it.isSeparating })
        android.util.Log.i("WindowLayoutTest", "half open, hinges: $hinges")
    }

    @Test
    fun theAppTakesTheLayoutOfItsWindowClass() {
        app()
        val wide = TestWindow.layout == AppLayout.Sidebar
        assertEquals("rail from 840 dp ($TestWindow)", wide, compose.onAllNodesWithTag("rail").fetchSemanticsNodes().isNotEmpty())
        assertEquals("bottom bar under 840 dp ($TestWindow)", !wide, compose.onAllNodesWithTag("bottomBar").fetchSemanticsNodes().isNotEmpty())
    }

    // Each editor starts from the start screen: after Back the phone shows the place the item is in, whose New
    // menu differs, so one test per editor.
    @Test
    fun theStartScreenAndTheNotebookEditorFitTheWindow() {
        app()
        val problems = faults("start").toMutableList()
        create("Notebook", "notebookEditor")
        problems += faults("notebook editor")
        back("notebookBack")
        problems += faults("back from the notebook")
        assertClean(problems)
    }

    @Test
    fun theNoteEditorFitsTheWindow() {
        app()
        create("Note", "markdownEditor")
        val problems = faults("markdown editor").toMutableList()
        back("noteBack")
        problems += faults("back from the note")
        assertClean(problems)
    }
}
