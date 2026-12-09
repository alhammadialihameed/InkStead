// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Something opens only while its own window is in use, the device is too, and Inkstead isn't locked. */
class OpenGateTest {
    private val window = object : LifecycleOwner {
        override val lifecycle = LifecycleRegistry.createUnsafe(this)
    }

    private fun at(state: Lifecycle.State) = window.apply { lifecycle.currentState = state }.lifecycle

    /** STARTED is a paused window: the person may be leaving it, and nothing locks before it has stopped. */
    @Test
    fun onlyWithTheWindowAndTheDeviceInUseAndUnlocked() {
        for (state in listOf(Lifecycle.State.CREATED, Lifecycle.State.STARTED, Lifecycle.State.RESUMED)) {
            for (device in listOf(true, false)) for (locked in listOf(true, false)) {
                val expected = state == Lifecycle.State.RESUMED && device && !locked
                assertEquals("$state, device in use: $device, locked: $locked", expected, OpenGate(at(state), { device }) { locked }.isOpen())
            }
        }
    }

    /** A lock that is due comes on when the window comes back. Until then the window isn't in use. */
    @Test
    fun aLockThatIsDueKeepsItClosed() {
        val gate = OpenGate(at(Lifecycle.State.RESUMED), { true }) { false }
        assertTrue(gate.isOpen())
        for (state in listOf(Lifecycle.State.STARTED, Lifecycle.State.CREATED)) {
            at(state)
            assertFalse("$state", gate.isOpen())
        }
    }

    @Test
    fun whatCantBeReadKeepsItClosed() {
        val resumed = at(Lifecycle.State.RESUMED)
        assertFalse(OpenGate(resumed, { true }) { throw IllegalStateException("can't read it") }.isOpen())
        assertFalse(OpenGate(resumed, { throw IllegalStateException("can't read it") }) { false }.isOpen())
    }

    @Test
    fun inksteadsOwnLockIsReadLast() {
        val read = ArrayList<String>()
        OpenGate(at(Lifecycle.State.RESUMED), { read += "device"; true }) { read += "lock"; false }.isOpen()
        assertEquals(listOf("device", "lock"), read)
    }
}
