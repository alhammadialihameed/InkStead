// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import org.inkstead.app.ui.openSidebar
import org.inkstead.app.ui.TestWindow
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.isRoot
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkSurfaceView
import org.inkstead.app.editor.NotebookEditorScreen
import org.inkstead.app.encryption.AppLockScreen
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The accessibility audit of the main screens on the stub core (UI-20): every control TalkBack
 * can press has a name, and a touch target of at least 48 dp. design/accessibility.md has the rules.
 */
@RunWith(AndroidJUnit4::class)
class AccessibilityAuditTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)


    /**
     * The sidebar layout, which the app uses from 840 dp: on a phone, or an unfolded foldable (which has the
     * bottom bar), these tests have nothing to check.
     */
    private fun tablet() {
        org.junit.Assume.assumeTrue("the sidebar layout needs an expanded window ($TestWindow)", TestWindow.layout == AppLayout.Sidebar)
        compose.setContent { InksteadTheme { AppFrame(AppLayout.Sidebar) { version } } }
    }

    /** The app as this window shows it: the sidebar or the bottom bar. */
    private fun frame() {
        compose.setContent { InksteadTheme { AppFrame(TestWindow.layout) { version } } }
        waitForTag("newButton")
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun create(kind: String) {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-$kind").performClick()
        // Flow 11: the first notebook on a device opens at once as "Untitled notebook".
        compose.waitForIdle()
        if (compose.onAllNodesWithTag("nameConfirm").fetchSemanticsNodes().isEmpty()) return
        compose.onNodeWithTag("nameConfirm").performClick()
    }

    /** What is wrong on the screen now, one line per control, popups (menus) included. */
    private fun audit(screen: String, atLeast: Int = 5): List<String> {
        compose.waitForIdle()
        val density = compose.density.density
        val problems = mutableListOf<String>()
        var checked = 0
        fun visit(node: SemanticsNode) {
            val config = node.config
            val pressable = config.contains(SemanticsActions.OnClick) || config.contains(SemanticsActions.OnLongClick)
            val hidden = config.contains(SemanticsProperties.InvisibleToUser) || config.contains(SemanticsProperties.HideFromAccessibility)
            val size = node.touchBoundsInRoot
            if (pressable && !hidden && size.width > 0 && size.height > 0) {
                checked++
                val name = listOfNotNull(
                    config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
                    config.getOrNull(SemanticsProperties.Text)?.joinToString(),
                    config.getOrNull(SemanticsProperties.EditableText)?.text,
                    config.getOrNull(SemanticsActions.OnClick)?.label,
                ).joinToString().trim()
                val tag = config.getOrNull(SemanticsProperties.TestTag) ?: "?"
                if (name.isEmpty()) problems += "[$screen] no label: $tag at $size"
                val w = size.width / density
                val h = size.height / density
                if (w < MIN_DP - 0.5f || h < MIN_DP - 0.5f) problems += "[$screen] ${"%.0f".format(w)}×${"%.0f".format(h)} dp: $tag '$name'"
            }
            node.children.forEach(::visit)
        }
        compose.onAllNodes(isRoot()).fetchSemanticsNodes().forEach(::visit)
        // An audit that saw no controls proves nothing.
        if (checked < atLeast) problems += "[$screen] only $checked controls found"
        return problems
    }

    /**
     * Closes the note's More: on a tablet the menu closes from its button, on a phone the sheet
     * closes with Done (its scrim covers the button) and is gone before the next step (#277).
     */
    private fun closeMore() {
        if (compose.onAllNodesWithTag("moreDone").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("moreDone").performClick()
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("moreSheet").fetchSemanticsNodes().isEmpty() }
        } else {
            compose.onNodeWithTag("more").performClick()
        }
        compose.waitForIdle()
    }

    private fun assertClean(problems: List<String>) = assertTrue(problems.joinToString("\n", "accessibility audit:\n"), problems.isEmpty())

    @Test
    fun libraryAndSettings() {
        tablet()
        waitForTag("library")
        val problems = audit("library").toMutableList()
        compose.openSidebar()
        problems += audit("sidebar")
        compose.onNodeWithTag("sidebarSettings").performClick()
        // Settings opens on General, then Accessibility with its TalkBack switches.
        waitForTag("settingsGroup-About")
        problems += audit("settings")
        compose.onNodeWithTag("settingsGroup-Accessibility").performScrollTo().performClick()
        waitForTag("settingsAnnounceRemote")
        problems += audit("settings, accessibility")
        assertClean(problems)
    }

    @Test
    fun notebookEditor() {
        frame()
        create("Notebook")
        waitForTag("notebookEditor")
        assertClean(audit("notebook editor"))
    }

    @Test
    fun markdownNoteAndGraph() {
        tablet()
        create("Note")
        waitForTag("markdownEditor")
        val problems = audit("markdown editor").toMutableList()
        compose.onNodeWithTag("toggleInfo").performClick()
        waitForTag("infoTab-Graph")
        compose.onNodeWithTag("infoTab-Graph").performClick()
        waitForTag("graphPanel")
        problems += audit("graph")
        assertClean(problems)
    }

    @Test
    fun lockScreen() {
        compose.setContent { InksteadTheme { AppLockScreen(onUnlock = {}) } }
        waitForTag("appLockScreen")
        assertClean(audit("app lock", atLeast = 1))
    }

    @Test
    fun largestFontScaleKeepsTheLibraryUsable() {
        compose.setContent {
            val base = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(base.density, fontScale = 2f),
            ) { InksteadTheme { AppFrame(TestWindow.layout) { version } } }
        }
        val problems = mutableListOf<String>()
        // The bottom bar opens on the Notes home (#255); its All notes row shows the library.
        if (TestWindow.layout == AppLayout.BottomBar) {
            waitForTag("notesHome")
            problems += audit("Notes home at 200 %")
            compose.onNodeWithTag("home-allNotes").performScrollTo().performClick()
        }
        waitForTag("library")
        problems += audit("library at 200 %")
        assertClean(problems)
    }

    /**
     * Pages that read "milk" with the recognizer and keep it, like the core with the Play build's
     * ML Kit (the stub has no recognizer).
     */
    private class RecognizingNotebook(private val inner: InkNotebookHandle) : InkNotebookHandle by inner {
        @Volatile private var stored: String? = null

        override fun openPage(pageId: String): InkPageHandle = object : InkPageHandle by inner.openPage(pageId) {
            override val canRecognize = true
            override fun recognizedText(): String? = stored
            override fun recognizePage(): String = "milk".also { stored = it }
        }
    }

    private fun View.inkSurface(): InkSurfaceView? = when (this) {
        is InkSurfaceView -> this
        is ViewGroup -> (0 until childCount).firstNotNullOfOrNull { getChildAt(it).inkSurface() }
        else -> null
    }

    private fun InkSurfaceView.recognizeAction(): AccessibilityNodeInfo.AccessibilityAction? {
        val label = context.getString(R.string.a11y_recognize_page)
        return accessibilityNodeProvider.createAccessibilityNodeInfo(View.NO_ID)?.actionList?.firstOrNull { it.label == label }
    }

    @Test
    fun recognizeThisPageIsAPageActionAndInTheMenu() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        org.inkstead.app.editor.TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("recognize", null)
        val nb = RecognizingNotebook(lib.openNotebook(lib.createNotebook("Groceries").id))
        lateinit var controller: EditorController
        lateinit var root: View
        compose.runOnUiThread { controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { root.post(it) }) }
        compose.setContent {
            root = LocalView.current
            InksteadTheme { NotebookEditorScreen(controller, onBack = {}) }
        }
        waitForTag("notebookEditor")
        val page = compose.runOnUiThread { root.rootView.inkSurface() }!!

        // An empty page offers nothing.
        compose.runOnUiThread { assertEquals(null, page.recognizeAction()) }
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        assertTrue(compose.onAllNodesWithTag("recognizePage").fetchSemanticsNodes().isEmpty())
        closeMore()

        compose.runOnUiThread { controller.commitStroke((0..20).map { InkPoint(100f + it * 10, 200f, 0.5f, Float.NaN, Float.NaN, it * 4) }) }
        compose.waitForIdle()
        compose.onNodeWithTag("more").performClick()
        waitForTag("recognizePage")
        assertClean(audit("page menu"))
        closeMore()

        // TalkBack's action runs it; the page then reads the handwriting, and the action is gone.
        val action = compose.runOnUiThread { page.recognizeAction() }
        assertTrue("no Recognize this page action", action != null)
        compose.runOnUiThread { page.accessibilityNodeProvider.performAction(View.NO_ID, action!!.id, null) }
        compose.waitUntil(5_000) { compose.runOnUiThread { controller.recognizedText() } == "milk" }
        compose.runOnUiThread {
            assertTrue(page.stateDescription.toString(), page.stateDescription.toString().contains("milk"))
            assertEquals(null, page.recognizeAction())
            assertFalse(controller.canRecognizePage)
        }
    }

    private companion object {
        const val MIN_DP = 48f
    }
}
