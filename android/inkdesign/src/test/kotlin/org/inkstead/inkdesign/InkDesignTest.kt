// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import org.junit.Assert.assertEquals
import org.junit.Test

class InkDesignTest {
    @Test
    fun followsTheElementPages() {
        assertEquals("design/elements", InkDesign.ELEMENTS_DIR)
    }
}
