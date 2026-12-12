// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringArrayResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

internal val formulaKeys = listOf(
    "π" to "\\pi ", "√" to "\\sqrt{}", "x²" to "^{2}", "a/b" to "\\frac{}{}", "×" to "\\times ",
    "±" to "\\pm ", "θ" to "\\theta ", "Δ" to "\\Delta ", "≈" to "\\approx ", "≤" to "\\le ",
)

internal fun TextFieldValue.insertSymbol(token: String): TextFieldValue {
    val start = selection.min
    val hole = token.indexOf("{}")
    val cursor = start + if (hole < 0) token.length else hole + 1
    return TextFieldValue(text.replaceRange(start, selection.max, token), TextRange(cursor))
}

@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun FormulaSymbols(onInsert: (String) -> Unit) {
    val labels = stringArrayResource(R.array.lumen_math_key_names)
    Text(stringResource(R.string.lumen_math_symbols), style = MaterialTheme.typography.labelLarge)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        formulaKeys.forEachIndexed { index, (symbol, token) ->
            InkButton(
                symbol, { onInsert(token) }, style = InkButtonStyle.Secondary,
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .semantics { contentDescription = labels[index] }.testTag("mathSymbol-$index"),
            )
        }
    }
}
