// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/** Something opens only while its own window is on screen and Inkstead isn't locked. */
class OpenGateTest {
    private val window = object : LifecycleOwner {
        override val lifecycle = LifecycleRegistry.createUnsafe(this)
    }

    private fun at(state: Lifecycle.State) = window.apply { lifecycle.currentState = state }.lifecycle

    @Test
    fun onlyOnScreenAndUnlocked() {
        for (state in listOf(Lifecycle.State.CREATED, Lifecycle.State.STARTED, Lifecycle.State.RESUMED)) {
            for (locked in listOf(true, false)) {
                val expected = !locked && state != Lifecycle.State.CREATED
                assertEquals("$state, locked: $locked", expected, OpenGate(at(state)) { locked }.isOpen())
            }
        }
    }

    /** A lock that is due comes on when the window comes back. Until then the window isn't on screen. */
    @Test
    fun aLockThatIsDueKeepsItClosed() {
        val gate = OpenGate(at(Lifecycle.State.RESUMED)) { false }
        at(Lifecycle.State.CREATED)
        assertFalse(gate.isOpen())
    }

    @Test
    fun aLockThatCantBeReadKeepsItClosed() {
        assertFalse(OpenGate(at(Lifecycle.State.RESUMED)) { throw IllegalStateException("can't read it") }.isOpen())
    }
}
