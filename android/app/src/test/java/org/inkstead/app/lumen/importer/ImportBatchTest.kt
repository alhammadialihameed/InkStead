// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import org.inkstead.app.library.ImportApp
import org.inkstead.app.library.ImportOutcome
import org.inkstead.app.library.ImportUnit
import org.junit.Assert.assertEquals
import org.junit.Test

class ImportBatchTest {
    @Test
    fun aPdfIsAnItemEvenWhenExportedFromAHandwritingApp() {
        val result = ImportOutcome(ImportApp.Noteful, "Course", files = 1, stopped = true, includesPdf = true)
        assertEquals(ImportUnit.Items, result.unit)
        assertEquals(1, result.count)
        assertEquals(ImportUnit.Notebooks, result.copy(includesPdf = false).unit)
    }
}
