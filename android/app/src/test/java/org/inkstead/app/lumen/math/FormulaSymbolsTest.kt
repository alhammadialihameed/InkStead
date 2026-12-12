// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import org.junit.Assert.assertEquals
import org.junit.Test

class FormulaSymbolsTest {
    @Test
    fun insertAtSelectionAndEnterFirstSlot() {
        val field = TextFieldValue("2+xy+1", TextRange(4, 2))
        val root = field.insertSymbol(formulaKeys[1].second)
        assertEquals("2+\\sqrt{}+1", root.text)
        assertEquals(TextRange(8), root.selection)
        assertEquals("2+\\sqrt{\\pi }+1", root.insertSymbol(formulaKeys.first().second).text)
        assertEquals("2+\\frac{5}{}+1", field.insertSymbol(formulaKeys[3].second).insertSymbol("5").text)
    }
}
