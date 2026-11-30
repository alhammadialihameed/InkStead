// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InksteadTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Flow 12's owner-kept row: Insert result gives the answer or the solutions, and isn't there without one. Where the
 * text box goes on the page is checked by hand.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptMathUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun insertResultGivesTheOutcome() {
        var outcome by mutableStateOf<MathOutcome?>(null)
        val inserted = mutableListOf<String>()
        compose.setContent { InksteadTheme { Column { InsertResultButton(outcome) { inserted += it } } } }
        compose.onNodeWithTag("mathInsertResult").assertDoesNotExist()
        compose.runOnIdle { outcome = MathOutcome.Answer("12.5") }
        compose.onNodeWithTag("mathInsertResult").performClick()
        compose.runOnIdle { outcome = MathOutcome.Solutions("t", listOf("−2", "3"), exact = true) }
        compose.onNodeWithTag("mathInsertResult").performClick()
        compose.runOnIdle { assertEquals(listOf("= 12.5", "t = −2; t = 3"), inserted) }
        compose.runOnIdle { outcome = MathOutcome.Failed("undefined", "") }
        compose.onNodeWithTag("mathInsertResult").assertDoesNotExist()
    }
}
