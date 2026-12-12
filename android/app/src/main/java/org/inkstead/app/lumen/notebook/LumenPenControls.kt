// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.editor.PenBoxActions
import org.inkstead.app.editor.mmLabel
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkSlider
import kotlin.math.abs

/** Keep width, opacity and ink together before the saved pens and the tool-specific settings. */
@Composable
internal fun LumenPenControls(style: StrokeStyle, actions: PenBoxActions, onWheel: () -> Unit) {
    val pen = style.tool
    val widths = when (pen) {
        PenTool.Ballpoint, PenTool.Fountain -> listOf(.3f, .5f, .7f, 1f).map { PenDefaults.mm(it) }
        else -> PenDefaults.widthOptions(pen)
    }
    // A pen saved at another width must display its actual width, also in the large-text menu.
    val choices = if (widths.any { abs(it - style.width) < .05f }) widths else (widths.take(3) + style.width).sorted()
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.width), style = MaterialTheme.typography.labelLarge)
        InkSegmented(
            options = choices.map { stringResource(R.string.width_mm, mmLabel(it)) },
            selected = choices.indexOfFirst { abs(it - style.width) < .05f },
            onSelect = { actions.onWidth(choices[it]) },
            modifier = Modifier.fillMaxWidth().testTag("widthPicker"),
        )
    }
    val opacity = actions.opacity
    val changeOpacity = actions.onOpacity
    if (opacity != null && changeOpacity != null) {
        InkSlider(
            label = stringResource(R.string.pen_opacity), value = opacity, onValue = changeOpacity,
            valueText = stringResource(R.string.nb_percent, Math.round(opacity * 100)),
            valueRange = .1f..1f, modifier = Modifier.fillMaxWidth().testTag("opacitySlider"),
        )
    }
    val colors = when (pen) {
        PenTool.Highlighter, PenTool.Tape -> PenDefaults.paletteFor(pen)
        else -> penCardColors
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(stringResource(R.string.cv_color), style = MaterialTheme.typography.labelLarge)
        FlowRow(Modifier.testTag("penColors")) {
            colors.forEach { color -> Swatch(color, color.equals(style.color, true)) { actions.onColor(color) } }
            Swatch(null, colors.none { it.equals(style.color, true) }, "lumen.penWheel", onWheel)
        }
    }
}
