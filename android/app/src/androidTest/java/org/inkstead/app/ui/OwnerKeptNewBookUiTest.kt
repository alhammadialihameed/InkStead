// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.testing.BareFragmentActivity
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Text size for new books (flow 8), in the real ePub reader: a book opened for the first time has the chosen size in
 * its typography, and keeps it when the setting changes. What the page itself looks like is not measured.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptNewBookUiTest {
    @get:Rule
    val compose = createAndroidComposeRule<BareFragmentActivity>()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun openBook(name: String) {
        compose.openAllNotes()
        compose.waitOrSay("item-$name") { compose.onAllNodes(hasTagStarting("item-$name")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-$name")).performClick()
        compose.waitForTag("epubNavigator", 20_000)
    }

    private fun assertSize(percent: Int) {
        compose.onNodeWithTag("epubType").performClick()
        compose.waitForTag("typographySheet")
        val shown = compose.activity.getString(R.string.reader_percent, percent)
        compose.waitOrSay("$shown in the typography sheet") {
            compose.onAllNodes(hasText(shown) and hasAnyAncestor(hasTestTag("typographySheet"))).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithTag("epubType").performClick()
        compose.waitForNoTag("typographySheet")
    }

    @Test
    fun aNewBookOpensAtTheChosenSizeAndKeepsItsOwn() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("new-book-okr").also { library = it }
        // Sizes are kept by the book's path on this device, so each run has names of its own.
        val run = System.nanoTime()
        val first = "First$run"
        val second = "Second$run"
        listOf(first, second).forEach { epubOfOneWord(File(lib.root, "$it.epub"), it, "pendulum") }
        val settings = AppSettings.inMemory().apply { updateNewBookTextPercent(130) }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides lib.repository, LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        openBook(first)
        assertSize(130)
        compose.onNodeWithTag("epubBack").performClick()
        compose.waitForNoTag("epubNavigator")

        compose.runOnUiThread { settings.updateNewBookTextPercent(90) }
        openBook(second)
        assertSize(90)
        compose.onNodeWithTag("epubBack").performClick()
        compose.waitForNoTag("epubNavigator")
        openBook(first)
        assertSize(130)
    }
}
