// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.lumen.search.SearchCoverage

class RoundSevenCoverageTest {
    @Test fun eitherGapMakesEvenZeroHitsPartial() {
        assertTrue(SearchCoverage(0, 0).partial)
        assertTrue(SearchCoverage(null, 2).partial)
        assertTrue(SearchCoverage(50, 1).partial)
        assertFalse(SearchCoverage(null, 0).partial)
    }
}
