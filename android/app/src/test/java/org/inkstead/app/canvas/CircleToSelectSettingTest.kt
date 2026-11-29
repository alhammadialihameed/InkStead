// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.R
import org.inkstead.app.ui.SETTINGS_INDEX
import org.inkstead.app.ui.SettingsEntry
import org.inkstead.app.ui.SettingsTarget
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** PEN-35: the "Circle to select" switch under Settings › Pen, as Apple's CircleToLassoTests and HarmonyOS have it. */
class CircleToSelectSettingTest {
    @Test
    fun itIsOnUntilTurnedOffAndStaysOff() {
        assertTrue(CanvasPrefs().circleToSelect)
        assertTrue(CanvasPrefs.fromMap(emptyMap()).circleToSelect)
        val off = CanvasPrefs().copy(circleToSelect = false, circleTipsShown = 2)
        val back = CanvasPrefs.fromMap(off.toMap())
        assertFalse(back.circleToSelect)
        assertEquals(2, back.circleTipsShown)
        assertTrue(CanvasPrefs.fromMap(mapOf("circleToSelect" to "maybe")).circleToSelect)
    }

    @Test
    fun settingsSearchFindsItUnderPen() {
        assertTrue(SettingsEntry(R.string.cv_set_circle_select, SettingsTarget.Pen, R.string.syn_circle_select) in SETTINGS_INDEX)
    }
}
