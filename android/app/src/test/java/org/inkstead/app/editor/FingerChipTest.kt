// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.R
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.inktools.FingerModifiers
import org.junit.Assert.assertEquals
import org.junit.Test

/** The chip of a held finger (docs/spec/tools/held-finger.md T2): what it says and where it goes. */
class FingerChipTest {

    @Test
    fun theChipNamesWhatWillHappen() {
        assertEquals(R.string.finger_straight_line, chipLabelRes(FingerModifiers.STRAIGHT_LINE, EraserMode.Precise))
        assertEquals(R.string.finger_fill, chipLabelRes(FingerModifiers.FILL, EraserMode.Precise))
        assertEquals(R.string.finger_add_selection, chipLabelRes(FingerModifiers.ADD_TO_SELECTION, EraserMode.Precise))
        assertEquals(R.string.finger_keep_proportions, chipLabelRes(FingerModifiers.KEEP_PROPORTIONS, EraserMode.WholeStroke))
        // The eraser's chip names the other mode.
        assertEquals(R.string.eraser_whole, chipLabelRes(FingerModifiers.OTHER_ERASER, EraserMode.Precise))
        assertEquals(R.string.eraser_precise, chipLabelRes(FingerModifiers.OTHER_ERASER, EraserMode.WholeStroke))
    }

    @Test
    fun nearTheEdgeTheChipMovesInwardToStayWhole() {
        // A 1000 px wide page, a 180 px chip, 64 px above the finger, 8 px from the edges.
        fun at(x: Float, y: Float) = chipOffset(x, y, 1000f, 180f, above = 64f, below = 36f, margin = 8f)
        assertEquals(410f to 236f, at(500f, 300f))
        assertEquals(8f, at(10f, 300f).first)
        assertEquals(812f, at(995f, 300f).first)
        // No room above the finger: the chip goes below it.
        assertEquals(66f, at(500f, 30f).second)
    }
}
