// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.inkdesign.LumenOrganise
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.lumenCard

internal val knowledgeOn: Boolean
    @Composable get() = LocalAppSettings.current?.lumen?.knowledge == true

@Composable
internal fun Modifier.knowledgeCard(): Modifier =
    if (knowledgeOn) padding(horizontal = 12.dp, vertical = 6.dp).lumenCard() else this

@Composable
internal fun Modifier.knowledgeCanvas(): Modifier =
    if (knowledgeOn) background(LocalInkColors.current.surfaceGrouped) else this

internal fun graphRadius(centre: Boolean) = if (centre) 17f else 9f

internal fun GraphNodeKind.label(): Int = when (this) {
    GraphNodeKind.Note -> R.string.lumen_graph_note
    GraphNodeKind.Notebook -> R.string.lumen_graph_book
    GraphNodeKind.File -> R.string.lumen_graph_file
    GraphNodeKind.Missing -> R.string.lumen_graph_missing
}

@Composable
internal fun GraphGrid() {
    val dot = LocalInkColors.current.outline
    if (LocalEink.current) return
    Canvas(Modifier.fillMaxSize()) {
        val step = 22.dp.toPx()
        var y = step / 2
        while (y < size.height) {
            var x = step / 2
            while (x < size.width) {
                drawCircle(dot, 1.dp.toPx(), Offset(x, y), alpha = 0.55f)
                x += step
            }
            y += step
        }
    }
}

@Composable
internal fun GraphMark(kind: GraphNodeKind, centre: Boolean, legend: Boolean = false, daily: Boolean = false) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val diameter = if (legend) 10f else graphRadius(centre) * 2
    Canvas(Modifier.size(diameter.dp)) {
        val radius = size.minDimension / 2
        if (centre) {
            drawCircle(if (eink) ink.onSurface else ink.accentContainer, radius + 7.dp.toPx())
        }
        if (!legend) drawCircle(ink.surfaceRaised, radius + 3.dp.toPx())
        when (kind) {
            GraphNodeKind.Note -> drawCircle(if (daily && !eink) LumenOrganise.daily else ink.accent)
            GraphNodeKind.Notebook -> drawRoundRect(if (eink) ink.onSurface else LumenTileHue.Orange.fill, cornerRadius = CornerRadius(radius * 0.66f))
            GraphNodeKind.File -> drawRoundRect(ink.onSurfaceMuted, cornerRadius = CornerRadius(radius * 0.4f))
            GraphNodeKind.Missing -> drawCircle(
                ink.onSurfaceMuted, radius - 1.dp.toPx(),
                style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 2.dp.toPx()))),
            )
        }
    }
}

@Composable
internal fun GraphLegend() {
    val ink = LocalInkColors.current
    FlowRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).testTag("lumenGraphLegend"),
        horizontalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterHorizontally),
    ) {
        val kinds = listOf(GraphNodeKind.Note, GraphNodeKind.Notebook, GraphNodeKind.File, null, GraphNodeKind.Missing)
        kinds.forEach { kind ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                GraphMark(kind ?: GraphNodeKind.Note, centre = false, legend = true, daily = kind == null)
                Text(stringResource(kind?.label() ?: R.string.lk_daily_kind), color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
            }
        }
    }
}
