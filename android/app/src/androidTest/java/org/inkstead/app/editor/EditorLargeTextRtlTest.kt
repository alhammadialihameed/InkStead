// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The parts of the editor that stay as they are in Phase 4 at the largest text (200 %, Android's largest font size)
 * and in a right-to-left layout: the tool tray, More, the page menu, More tools, the pen box (the M12 tools' settings)
 * and the shape panel. Nothing is cut off, clipped or overlapping, every control is at least 48 dp (Material 3
 * accessibility), and in right to left the bars mirror (Material 3 bidirectionality). Phone and tablet.
 */
@RunWith(AndroidJUnit4::class)
class EditorLargeTextRtlTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var controller: EditorController

    private fun open(rtl: Boolean, fontScale: Float = 2f) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Large text").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
            // A second page, so the page menu has Move earlier or Move later too.
            controller.addPage("lined")
            controller.goToPage(0)
        }
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(
                LocalDensity provides Density(density.density, fontScale),
                LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
            }
        }
        compose.waitForIdle()
    }

    private fun exists(tag: String) = compose.onAllNodes(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(vararg tags: String) = compose.waitUntil(5_000) { tags.any { exists(it) } }

    private fun tagOf(n: SemanticsNode) = n.config.getOrNull(SemanticsProperties.TestTag) ?: ""

    private fun nameOf(n: SemanticsNode): String = listOfNotNull(
        n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
        n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text },
    ).joinToString().ifEmpty { tagOf(n).ifEmpty { "?" } }

    private fun descendants(n: SemanticsNode): List<SemanticsNode> = n.children.flatMap { listOf(it) + descendants(it) }

    /** The node tagged [tag] in any window (the editor, a menu's popup or a sheet). */
    private fun container(tag: String): SemanticsNode? {
        for (root in compose.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes()) {
            if (tagOf(root) == tag) return root
            descendants(root).firstOrNull { tagOf(it) == tag }?.let { return it }
        }
        return null
    }

    /** The window that holds [tag]: a menu's popup is a window of its own. */
    private fun windowOf(tag: String): SemanticsNode? =
        compose.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes()
            .firstOrNull { root -> tagOf(root) == tag || descendants(root).any { tagOf(it) == tag } }

    /** Whether [n] is in a list that scrolls (its part out of view is clipped there on purpose). */
    @Suppress("UNUSED_PARAMETER")
    private fun scrollsInside(n: SemanticsNode, top: SemanticsNode): Boolean {
        var p = n.parent
        while (p != null) {
            if (p.config.contains(SemanticsActions.ScrollBy)) return true
            p = p.parent
        }
        return false
    }

    /**
     * Whether a text is cut off: an ellipsis, lines taller than its box, or a line wider than it. A text laid out in
     * a wider box than it takes (a menu row) counts its own width, not the box's.
     */
    private fun cutOff(r: TextLayoutResult): Boolean =
        r.didOverflowHeight || (0 until r.lineCount).any { r.isLineEllipsized(it) } ||
            (0 until r.lineCount).any { r.getLineRight(it) - r.getLineLeft(it) > r.size.width + 1f }

    /**
     * The large label's tooltip around a tray button (shown on a long press at large text): it shares the button's
     * touch target, so it is checked as the button.
     */
    private fun tooltipAround(n: SemanticsNode): Boolean =
        !n.config.contains(SemanticsActions.OnClick) && n.config.contains(SemanticsActions.OnLongClick) &&
            n.children.any { it.config.contains(SemanticsActions.OnClick) && it.boundsInRoot == n.boundsInRoot }

    /** Scrolled (partly) out of view in a list that scrolls. */
    private fun scrollsOutOfView(n: SemanticsNode, top: SemanticsNode): Boolean =
        scrollsInside(n, top) && (n.boundsInRoot.width < n.size.width - 1.5f || n.boundsInRoot.height < n.size.height - 1.5f)

    private fun Rect.overlaps(o: Rect, slack: Float) =
        left < o.right - slack && o.left < right - slack && top < o.bottom - slack && o.top < bottom - slack

    /**
     * What is wrong in [part]: a control under 48 dp, a text cut off or ellipsized, a node clipped by its parent
     * outside a scrolling list, two controls on top of each other, a control outside its window.
     */
    private fun audit(part: String, tag: String): List<String> {
        compose.waitForIdle()
        val top = container(tag) ?: return listOf("[$part] $tag is not on screen")
        return audit(part, top, (windowOf(tag) ?: top).boundsInRoot)
    }

    private fun audit(part: String, top: SemanticsNode, window: Rect): List<String> {
        val px = compose.activity.resources.displayMetrics.density
        val nodes = listOf(top) + descendants(top)
        val problems = mutableListOf<String>()
        val pressable = nodes.filter {
            (it.config.contains(SemanticsActions.OnClick) || it.config.contains(SemanticsActions.OnLongClick)) &&
                !it.config.contains(SemanticsProperties.InvisibleToUser) && it.size.width > 0 && it.size.height > 0 &&
                !tooltipAround(it)
        }
        if (pressable.isEmpty()) problems += "[$part] no controls in ${tagOf(top)}"
        for (n in pressable) {
            // Scrolled out of view in its list: reachable by scrolling, checked where it shows.
            if (scrollsOutOfView(n, top)) continue
            val t = n.touchBoundsInRoot
            if (t.width < 48 * px - 1 || t.height < 48 * px - 1) {
                problems += "[$part] '${nameOf(n)}' is ${"%.0f".format(t.width / px)}×${"%.0f".format(t.height / px)} dp"
            }
            val b = n.boundsInRoot
            if (!scrollsInside(n, top) && (b.left < window.left - 1 || b.right > window.right + 1 || b.top < window.top - 1 || b.bottom > window.bottom + 1)) {
                problems += "[$part] '${nameOf(n)}' is outside its window"
            }
        }
        for (n in nodes) {
            val layout = n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
            if (layout != null) {
                val results = mutableListOf<TextLayoutResult>()
                if (layout(results) && !scrollsOutOfView(n, top) && results.any { cutOff(it) }) {
                    problems += "[$part] '${nameOf(n)}' is cut off"
                }
            }
            val b = n.boundsInRoot
            if (n.size.width > 0 && n.size.height > 0 && !scrollsInside(n, top) &&
                (n.size.width - b.width > 1.5f || n.size.height - b.height > 1.5f)
            ) {
                problems += "[$part] '${nameOf(n)}' is clipped (${b.width.toInt()}×${b.height.toInt()} of ${n.size.width}×${n.size.height} px)"
            }
        }
        // Two controls on top of each other; a control inside another (a chip in a row) is fine.
        for (i in pressable.indices) for (j in i + 1 until pressable.size) {
            val a = pressable[i]
            val b = pressable[j]
            if (descendants(a).any { it.id == b.id } || descendants(b).any { it.id == a.id }) continue
            if (a.boundsInRoot.overlaps(b.boundsInRoot, 2 * px)) problems += "[$part] '${nameOf(a)}' and '${nameOf(b)}' overlap"
        }
        return problems.distinct()
    }

    private fun assertClean(problems: List<String>) = assertTrue(problems.joinToString("\n"), problems.isEmpty())

    private val isPhone get() = compose.activity.resources.configuration.screenWidthDp < 600

    private fun trayAndBars(rtl: Boolean) {
        open(rtl)
        waitFor("toolTray")
        assertClean(audit("tool tray", "toolTray"))
    }

    private fun more(rtl: Boolean) {
        open(rtl)
        compose.onNodeWithTag("more").performClick()
        waitFor("moreMenu", "moreSheet")
        assertClean(audit("More", if (exists("moreSheet")) "moreSheet" else "moreMenu"))
    }

    private fun pageMenu(rtl: Boolean) {
        open(rtl)
        compose.onNodeWithTag("togglePanel").performClick()
        waitFor("pageThumb-0")
        compose.onNodeWithTag("pageThumb-0", useUnmergedTree = true).performTouchInput { longClick() }
        waitFor("pageMenuDelete")
        // On a phone a sheet; on a tablet a menu in a popup window of its own.
        if (exists("pageMenuSheet")) {
            assertClean(audit("page menu", "pageMenuSheet"))
        } else {
            val popup = windowOf("pageMenuDelete")
            assertTrue("the page menu is not on screen", popup != null)
            assertClean(audit("page menu", popup!!, popup.boundsInRoot))
        }
    }

    private fun moreTools(rtl: Boolean) {
        open(rtl)
        compose.onNodeWithTag("tool-More").performClick()
        waitFor("moreToolsMenu", "moreToolsSheet")
        assertClean(audit("More tools", if (exists("moreToolsSheet")) "moreToolsSheet" else "moreToolsMenu"))
    }

    /** The pen box of [tool], the settings of the M12 pens among them (the pencil's grain, the watercolor's wetness). */
    private fun penBox(rtl: Boolean, tool: EditorTool) {
        open(rtl)
        compose.runOnUiThread { controller.selectTool(tool) }
        compose.waitForIdle()
        if (exists("phonePen")) {
            // A phone's docked toolbar: the pen in hand opens its pen box (A6).
            compose.onNodeWithTag("phonePen").performClick()
        } else {
            assumeTrue("${tool.name} is not in this tray", exists("tool-${tool.name}"))
            compose.onNodeWithTag("tool-${tool.name}").performClick()
        }
        waitFor("penBox")
        assertClean(audit("${tool.name} pen box", "penBox"))
    }

    private fun shapePanel(rtl: Boolean) {
        open(rtl)
        // Shapes is in the tray on a phone and in the title bar's insert group on a tablet (e2-write).
        // On a phone with the docked toolbar, Shape is in the Insert menu (A6).
        when {
            exists("tool-Shapes") -> compose.onNodeWithTag("tool-Shapes").performClick()
            exists("insertShapes") -> compose.onNodeWithTag("insertShapes").performClick()
            else -> {
                compose.onNodeWithTag("insert").performClick()
                waitFor("insertShape")
                compose.onNodeWithTag("insertShape").performClick()
            }
        }
        waitFor("shapePanel")
        assertClean(audit("shape panel", "shapePanel"))
    }

    @Test fun trayAtLargestText() = trayAndBars(rtl = false)
    @Test fun trayAtLargestTextRightToLeft() = trayAndBars(rtl = true)
    @Test fun moreAtLargestText() = more(rtl = false)
    @Test fun moreAtLargestTextRightToLeft() = more(rtl = true)
    @Test fun pageMenuAtLargestText() = pageMenu(rtl = false)
    @Test fun pageMenuAtLargestTextRightToLeft() = pageMenu(rtl = true)
    @Test fun moreToolsAtLargestText() = moreTools(rtl = false)
    @Test fun moreToolsAtLargestTextRightToLeft() = moreTools(rtl = true)
    @Test fun penBoxAtLargestText() = penBox(rtl = false, EditorTool.Ballpoint)
    @Test fun pencilBoxAtLargestTextRightToLeft() = penBox(rtl = true, EditorTool.Pencil)
    @Test fun watercolorBoxAtLargestText() = penBox(rtl = false, EditorTool.Watercolor)
    @Test fun watercolorBoxAtLargestTextRightToLeft() = penBox(rtl = true, EditorTool.Watercolor)
    @Test fun shapePanelAtLargestText() = shapePanel(rtl = false)
    @Test fun shapePanelAtLargestTextRightToLeft() = shapePanel(rtl = true)

    /**
     * In right to left the bars mirror (Material 3 bidirectionality): Back is on the right of the title bar, and the
     * tray's first tool on its right end (or at its top when the tray stands upright beside the page).
     */
    @Test
    fun theBarsMirrorRightToLeft() {
        open(rtl = true, fontScale = 1f)
        // A phone docks its tools across the whole width (A6): there is no tray to mirror.
        assumeTrue("the floating tray", !compose.hasPhoneToolbar())
        waitFor("toolTray")
        val root = compose.onAllNodes(isRoot()).fetchSemanticsNodes().first().boundsInRoot
        val back = compose.onNodeWithTag("notebookBack").fetchSemanticsNode().boundsInRoot
        assertTrue("Back is not on the right in right to left ($back in $root)", back.center.x > root.center.x)
        val tools = compose.onAllNodes(hasTestTag("toolTray"), useUnmergedTree = true).fetchSemanticsNodes().first()
            .let { tray -> descendants(tray).filter { tagOf(it).startsWith("tool-") } }
        assertTrue("the tray has ${tools.size} tools", tools.size >= 2)
        val first = tools.first().boundsInRoot.center
        val last = tools.last().boundsInRoot.center
        val across = kotlin.math.abs(last.x - first.x) >= kotlin.math.abs(last.y - first.y)
        if (across) {
            assertTrue("the tray's first tool (${tagOf(tools.first())}) is not on the right in right to left", first.x > last.x)
        } else {
            assertTrue("the upright tray's first tool is not at the top", first.y < last.y)
        }
    }
}
