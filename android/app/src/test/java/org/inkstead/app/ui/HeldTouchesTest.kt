// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** A tap right after closing an editor reaches the library (C5). */
class HeldTouchesTest {
    private data class Ev(val action: String, val n: Int)

    private val recycled = mutableListOf<Ev>()
    private val gate = HeldTouches<Ev>(isDown = { it.action == "down" }, copy = { it.copy() }, recycle = { recycled += it })

    @Test
    fun passesEverythingWhenOpen() {
        assertFalse(gate.offer(Ev("down", 1)))
        assertFalse(gate.offer(Ev("up", 1)))
    }

    @Test
    fun holdsATapThatStartsWhileClosingAndDeliversItInOrder() {
        gate.hold()
        assertTrue(gate.offer(Ev("down", 1)))
        assertTrue(gate.offer(Ev("move", 1)))
        assertTrue(gate.offer(Ev("up", 1)))
        val delivered = mutableListOf<Ev>()
        gate.release { delivered += it }
        assertEquals(listOf(Ev("down", 1), Ev("move", 1), Ev("up", 1)), delivered)
        assertEquals(3, recycled.size)
        assertFalse(gate.holding)
        // Open again: the next tap goes straight through.
        assertFalse(gate.offer(Ev("down", 2)))
    }

    @Test
    fun theEndOfAGestureThatBeganBeforeGoesThrough() {
        gate.hold()
        // The lift of the Back tap itself arrives after the gate shut.
        assertFalse(gate.offer(Ev("up", 0)))
        assertEquals(0, gate.heldCount)
    }

    @Test
    fun releaseWithoutHoldDoesNothing() {
        var calls = 0
        gate.release { calls++ }
        assertEquals(0, calls)
    }
}
