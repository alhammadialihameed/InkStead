// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * The scratch area of a review (flow 6 "Review" A1): write the answer before turning the card.
 * Nothing is saved; the strokes go with the card.
 */
class ScratchModel {
    val strokes: SnapshotStateList<List<Offset>> = mutableStateListOf()
    val isEmpty: Boolean get() = strokes.isEmpty()

    fun clear() = strokes.clear()
}

@Composable
fun ScratchPad(model: ScratchModel, ink: Color, line: Color, modifier: Modifier = Modifier, height: Dp = 150.dp) {
    Canvas(
        modifier
            .fillMaxWidth()
            .height(height)
            .testTag("studyScratch")
            .pointerInput(model) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    val points = mutableListOf(down.position)
                    model.strokes += listOf(down.position)
                    val index = model.strokes.lastIndex
                    while (true) {
                        val event = awaitPointerEvent()
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) break
                        points += change.position
                        change.consume()
                        model.strokes[index] = points.toList()
                    }
                }
            },
    ) {
        // Ruled lines, as on paper.
        var y = 36.dp.toPx()
        while (y < size.height) {
            drawLine(line, Offset(0f, y), Offset(size.width, y), strokeWidth = 1f)
            y += 36.dp.toPx()
        }
        val stroke = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        for (points in model.strokes) {
            if (points.size == 1) {
                drawCircle(ink, radius = stroke.width / 2, center = points[0])
                continue
            }
            val path = Path().apply {
                moveTo(points[0].x, points[0].y)
                for (i in 1 until points.size) {
                    // Midpoints smooth the line between samples.
                    val a = points[i - 1]
                    val b = points[i]
                    quadraticTo(a.x, a.y, (a.x + b.x) / 2, (a.y + b.y) / 2)
                }
                lineTo(points.last().x, points.last().y)
            }
            drawPath(path, ink, style = stroke)
        }
    }
}
