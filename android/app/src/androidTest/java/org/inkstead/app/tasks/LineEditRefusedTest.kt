// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * A line edit refused because the line changed keeps what was typed. Show the file's line finds the line by its
 * exact text; when that isn't certain, it says so and only Copy is left. Made-up tasks only.
 */
@RunWith(AndroidJUnit4::class)
class LineEditRefusedTest {
    @get:Rule val compose = createComposeRule()

    @Test
    fun aRefusedEditKeepsTheTypingAndShowsTheFileLine() {
        var notSaved by mutableStateOf(false)
        var found: Int? = 4
        compose.setContent {
            LumenTestTheme {
                LineEditDialog(
                    title = "Edit task",
                    initial = "Buy milk",
                    line = 1,
                    onDismiss = {},
                    onDelete = { _, _ -> },
                    onSave = { _, _, _ -> notSaved = true },
                    notSaved = notSaved,
                    reload = { _, _ -> found },
                )
            }
        }
        compose.onNodeWithTag("lineEdit").performTextReplacement("Buy oat milk")
        compose.onNodeWithTag("lineSave").performClick()
        compose.waitForIdle()
        // Refused: the typing stays.
        compose.onNodeWithTag("lineEdit").assertTextContains("Buy oat milk")
        compose.onNodeWithTag("lineCopyMine").assertExists()
        // The line, moved: found by its text and shown.
        compose.onNodeWithTag("lineShowFile").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("lineInFile").assertTextContains("Buy milk")
        compose.onNodeWithTag("lineEdit").assertTextContains("Buy oat milk")
        // Not found for certain: only Copy, Done is off, and the typing is still there.
        found = null
        compose.onNodeWithTag("lineShowFile").performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("lineSave").assertIsNotEnabled()
        compose.onNodeWithTag("lineEdit").assertTextContains("Buy oat milk")
    }
}
