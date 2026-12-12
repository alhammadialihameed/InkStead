// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.lumen.shell.LumenShell
import org.inkstead.app.lumen.shell.LumenTab
import org.junit.Assert.*
import org.junit.Test

class RoundSevenATest {
    @Test fun searchTemporarilyCoversEveryFiveTabDestination() {
        val tabs = LumenShell.phoneTabs(true)
        for (origin in tabs) {
            assertEquals(LumenTab.Search, LumenShell.phoneSelection(origin, Place.Search, tabs))
            assertEquals(origin, LumenShell.phoneSelection(origin, Place.Folder("Labs"), tabs))
        }
    }
}
