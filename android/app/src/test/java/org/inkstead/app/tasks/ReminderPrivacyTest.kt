// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

/** Reminders while the app lock is on (UI-26, security review): no task text and no writing. */
class ReminderPrivacyTest {
    @Test
    fun whileTheAppLockIsOnARemindersTextIsHiddenAndItHasNoButtons() {
        assertEquals(ReminderPrivacy.Policy(hidesText = true, actions = false), ReminderPrivacy.of(appLockOn = true))
    }

    @Test
    fun withoutTheAppLockARemindersShowsItsTaskAndItsButtons() {
        assertEquals(ReminderPrivacy.Policy(hidesText = false, actions = true), ReminderPrivacy.of(appLockOn = false))
    }
}
