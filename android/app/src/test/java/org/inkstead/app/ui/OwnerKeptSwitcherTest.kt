// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Test

/** Owner-kept rows, flow 5: the quick switcher's commands are found by their names, or all after ">". */
class OwnerKeptSwitcherTest {
    private val dark = SwitcherCommand("Dark theme", 0) {}
    private val record = SwitcherCommand("Start recording", 0) {}
    private val all = listOf(dark, record)

    @Test
    fun commandsMatchEveryWordOrAllAfterTheMark() {
        assertEquals(emptyList<SwitcherCommand>(), SwitcherCommand.matching(all, ""))
        assertEquals(listOf(dark), SwitcherCommand.matching(all, "dark"))
        assertEquals(listOf(record), SwitcherCommand.matching(all, "start rec"))
        assertEquals(all, SwitcherCommand.matching(all, ">"))
        assertEquals(listOf(dark), SwitcherCommand.matching(all, "> theme"))
        assertEquals(emptyList<SwitcherCommand>(), SwitcherCommand.matching(all, "physics"))
    }
}
