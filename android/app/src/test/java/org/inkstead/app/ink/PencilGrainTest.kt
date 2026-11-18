// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import kotlin.math.roundToInt

class PencilGrainTest {
    @Test
    fun matchesTheCoresReferenceValues() {
        // core/crates/inkstead-core/src/ink/grain.rs: shaders_can_check_themselves_against_these_values
        assertEquals(0x811c9dc5.toInt(), PencilGrain.seed(""))
        val seed = PencilGrain.seed("s-test")
        assertEquals(0xf5298b5d.toInt(), seed)
        val cells = listOf(0.0 to 0.0, 0.5 to 0.0, 0.0 to 0.5, 123.4 to 567.8)
            .map { (x, y) -> (PencilGrain.at(seed, x, y) * 16_777_215f).roundToInt() }
        assertEquals(listOf(4_058_969, 7_832_548, 12_091_307, 5_114_111), cells)
    }

    @Test
    fun sitsOnThePaper() {
        val seed = PencilGrain.seed("s-test")
        assertEquals(PencilGrain.at(seed, 10.0, 20.0), PencilGrain.at(seed, 10.49, 20.49))
        assertNotEquals(PencilGrain.at(seed, -0.25, -0.25), PencilGrain.at(seed, 0.25, 0.25))
    }
}
