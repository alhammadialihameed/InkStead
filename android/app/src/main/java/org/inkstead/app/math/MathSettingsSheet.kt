// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.math.MathSettingRow
import org.inkstead.app.lumen.math.mathOptions
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSegmented

/** The decimal places the sheet offers (`f12_math_settings`). */
private val DECIMALS = listOf(2, 3, 4)

/**
 * Live math settings (flow 12, `f12_math_settings`; Ali 2026-11-26, A1): one place for what changes every answer, from
 * the page menu's "Math settings…" and the formula sheet. The answer color (ink blue or the pen's color), decimal
 * places and angles; each choice is saved at once for this device, and Done closes the sheet.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MathSettingsSheet(onDone: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var settings by remember { mutableStateOf(MathPrefs.settings) }
    var penColor by remember { mutableStateOf(MathPrefs.answerPenColor) }
    InkBottomSheet(onDismissRequest = onDone, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.navigationBarsPadding().padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4).testTag("mathSettingsSheet").mathOptions(),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(R.string.live_math),
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                InkButton(stringResource(R.string.done), onDone, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("mathSettingsDone"))
            }
            Label(stringResource(R.string.math_answer_color))
            InkSegmented(
                options = listOf(stringResource(R.string.math_ink_blue), stringResource(R.string.math_pen_color)),
                selected = if (penColor) 1 else 0,
                onSelect = { i ->
                    penColor = i == 1
                    MathPrefs.saveAnswerPenColor(context, penColor)
                },
                modifier = Modifier.fillMaxWidth(),
                tags = listOf("mathAnswerBlue", "mathAnswerPen"),
            )
            Label(stringResource(R.string.math_decimal_places))
            InkSegmented(
                options = DECIMALS.map { it.toString() },
                selected = DECIMALS.indexOf(settings.decimals).coerceAtLeast(0),
                onSelect = { i ->
                    settings = settings.copy(decimals = DECIMALS[i])
                    MathPrefs.save(context, settings)
                },
                modifier = Modifier.fillMaxWidth(),
                tags = DECIMALS.map { "mathDecimals-$it" },
            )
            Label(stringResource(R.string.math_angles))
            InkSegmented(
                options = listOf(stringResource(R.string.math_degrees), stringResource(R.string.math_radians)),
                selected = if (settings.degrees) 0 else 1,
                onSelect = { i ->
                    settings = settings.copy(degrees = i == 0)
                    MathPrefs.save(context, settings)
                },
                modifier = Modifier.fillMaxWidth(),
                tags = listOf("mathDegrees", "mathRadians"),
            )
            Text(stringResource(R.string.math_settings_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** The same settings as rows of Lumen's Math sheet; [onChange] gets what now holds, saved for this device. */
@Composable
internal fun MathSettingRows(settings: MathSettings, onChange: (MathSettings) -> Unit) {
    val context = LocalContext.current
    var penColor by remember { mutableStateOf(MathPrefs.answerPenColor) }
    fun save(next: MathSettings) {
        MathPrefs.save(context, next)
        onChange(next)
    }
    MathSettingRow(
        stringResource(R.string.math_angles), listOf(stringResource(R.string.math_radians), stringResource(R.string.math_degrees)),
        if (settings.degrees) 1 else 0, listOf("mathRadians", "mathDegrees"),
    ) { save(settings.copy(degrees = it == 1)) }
    MathSettingRow(
        stringResource(R.string.math_decimal_places), DECIMALS.map { it.toString() },
        DECIMALS.indexOf(settings.decimals), DECIMALS.map { "mathDecimals-$it" },
    ) { save(settings.copy(decimals = DECIMALS[it])) }
    MathSettingRow(
        stringResource(R.string.math_answer_color), listOf(stringResource(R.string.math_ink_blue), stringResource(R.string.math_pen_color)),
        if (penColor) 1 else 0, listOf("mathAnswerBlue", "mathAnswerPen"),
    ) {
        penColor = it == 1
        MathPrefs.saveAnswerPenColor(context, penColor)
    }
}

@Composable
private fun Label(text: String) {
    Text(text, style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.semantics { heading() })
}
