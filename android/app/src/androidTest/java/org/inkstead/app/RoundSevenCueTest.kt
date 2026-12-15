// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Rule
import androidx.compose.ui.semantics.SemanticsActions
import org.inkstead.app.lumen.voice.LumenCue

class RoundSevenCueTest {
    @get:Rule val compose = createComposeRule()

    @Test fun seekHasTimeAndSelection() {
        var sought = false
        compose.setContent { LumenTestTheme { LumenCue("1:23", true, { sought = true }) {
                androidx.compose.material3.Text("Pendulum experiment")
            } } }
        val cue = compose.onNodeWithText("1:23").assertIsSelected()
        holdRoundSevenShot("cue")
        assertTrue(cue.fetchSemanticsNode().config[SemanticsActions.OnClick].label!!.contains("1:23"))
        cue.performClick()
        compose.runOnIdle { assertTrue(sought) }
    }
}
