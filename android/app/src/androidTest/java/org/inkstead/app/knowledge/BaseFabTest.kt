// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import android.os.Handler
import android.os.Looper
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.InkRepository
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * New note in a Base (#312, decision P3 A, design `base-phone`): a FAB on a phone, the button in
 * the view bar on a tablet. The phone layout is asked for directly, so this runs on either emulator.
 */
@RunWith(AndroidJUnit4::class)
class BaseFabTest {

    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var dir: File
    private lateinit var repository: InkRepository
    private lateinit var base: String

    @Before
    fun library() {
        dir = File(context.filesDir, "base-fab-${System.nanoTime()}").apply { mkdirs() }
        val handler = Handler(Looper.getMainLooper())
        repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        base = repository.knowledge.newBase("", "Lab notes", "all").path
    }

    @After
    fun tearDown() {
        if (::dir.isInitialized) dir.deleteRecursively()
    }

    private fun show(newAsFab: Boolean) {
        compose.setContent {
            LumenTestTheme { BaseScreen(repository, base, onBack = {}, onOpen = {}, newAsFab = newAsFab) }
        }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("baseScreen").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun onAPhoneNewNoteIsTheFab() {
        show(newAsFab = true)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().isNotEmpty() }
        // One New: the FAB, not the bar's button as well.
        assertTrue(compose.onAllNodesWithTag("baseNewNote").fetchSemanticsNodes().isEmpty())
        // One thing to make, so the FAB makes it: the name of the new note.
        compose.onNodeWithTag("newButton").assertIsDisplayed().performClick()
        compose.onNodeWithTag("promptField").assertIsDisplayed()
    }

    @Test
    fun onATabletNewNoteStaysInTheBar() {
        show(newAsFab = false)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("baseNewNote").fetchSemanticsNodes().isNotEmpty() }
        assertTrue(compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().isEmpty())
    }
}
