// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.math.parserDetail

class RoundSevenMathTest {
    @Test fun englishDetailsStayOutOfTranslatedSheets() {
        val raw = "Unexpected token"
        for (locale in listOf("nl", "ar")) assertNull(parserDetail(raw, locale, true))
        assertEquals(raw, parserDetail(raw, "en", true))
        assertEquals(raw, parserDetail(raw, "nl", false))
    }
}
