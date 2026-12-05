// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The recording's notification names nothing from the library while the app lock is on. */
class RecordingTitleTest {
    @Test
    fun theAppLockHidesTheTitle() {
        assertEquals("Diary", RecordingService.shownTitle("Diary", appLockOn = false))
        assertNull(RecordingService.shownTitle("Diary", appLockOn = true))
        assertNull(RecordingService.shownTitle(null, appLockOn = false))
    }
}
