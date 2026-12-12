// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.semantics.SemanticsConfiguration
import androidx.compose.ui.semantics.SemanticsProperties
import org.inkstead.app.lumen.voice.cueSelection

class RoundSevenCueTest {
    @Test fun onlyCurrentCueIsSelectedWithoutLiveRegion() {
        for (active in listOf(true, false)) {
            val cue = SemanticsConfiguration().apply { cueSelection(active) }
            assertEquals(active, cue[SemanticsProperties.Selected])
            assertFalse(SemanticsProperties.LiveRegion in cue)
        }
    }
}
