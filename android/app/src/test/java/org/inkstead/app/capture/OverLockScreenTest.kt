// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Quick capture over the device's lock screen follows its setting. The real lock screen is checked on a device. */
class OverLockScreenTest {
    @Test
    fun offNothingShowsOverTheLockScreen() {
        assertEquals(OverLockScreen.Refused, OverLockScreen.of(deviceLocked = true, allowed = false))
        assertFalse(OverLockScreen.Refused.shows)
    }

    @Test
    fun onItShowsWhenItStartsThere() {
        assertEquals(OverLockScreen.Allowed, OverLockScreen.of(deviceLocked = true, allowed = true))
        assertTrue(OverLockScreen.Allowed.shows)
    }

    @Test
    fun aCaptureFromAnUnlockedDeviceGoesBehindTheLockScreen() {
        for (allowed in listOf(true, false)) assertEquals(OverLockScreen.NotLocked, OverLockScreen.of(deviceLocked = false, allowed = allowed))
        assertFalse(OverLockScreen.NotLocked.shows)
    }
}
