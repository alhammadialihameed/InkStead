// SPDX-License-Identifier: GPL-3.0-or-later

@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package org.inkstead.app.lumen.knowledge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.graph.GraphNode
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.graph.NoteGraph

@Composable
internal fun GraphSurface(
    graph: NoteGraph, folder: String, embedded: Boolean, reset: Int,
    tap: (GraphNode) -> Unit, open: (GraphNode) -> Unit,
) {
    val ink = LocalInkColors.current
    BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()) {
        val width = maxWidth.value
        val height = maxHeight.value
        val font = LocalDensity.current.fontScale
        key(graph, width, height, font, folder) {
            val scene by produceState<GraphScene?>(null) {
                value = withContext(Dispatchers.Default) { graphScene(graph, width, height, font, folder) }
            }
            // No early return out of key(): the compiler writes it as a method name that dex cannot hold.
            val layout = scene
            if (layout != null) {
                var zoom by remember(reset) { mutableFloatStateOf(1f) }
                var translation by remember(reset) { mutableStateOf(Offset.Zero) }
                val half = Offset(constraints.maxWidth / 2f, constraints.maxHeight / 2f)
                val state = rememberTransformableState { centroid, change, pan, _ ->
                    val next = (zoom * change).coerceIn(1f, 6f)
                    val shift = translation + (centroid - half - translation) * (1f - next / zoom) + pan
                    val slack = if (embedded) next - 1f else next
                    translation = Offset(shift.x.coerceIn(-half.x * slack, half.x * slack), shift.y.coerceIn(-half.y * slack, half.y * slack))
                    zoom = next
                }
                // At fit a vertical swipe belongs to the page. Pan only after zooming, or in full screen.
                Box(Modifier.fillMaxSize().transformable(state, canPan = { !embedded || zoom > 1f })
                    .pointerInput(reset) { detectTapGestures(onDoubleTap = { zoom = 1f; translation = Offset.Zero }) }
                    .graphicsLayer {
                        scaleX = zoom
                        scaleY = zoom
                        translationX = translation.x
                        translationY = translation.y
                    }, contentAlignment = AbsoluteAlignment.TopLeft) {
                    Canvas(Modifier.fillMaxSize()) {
                        val dashed = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx()))
                        val curve = Path()
                        for (edge in graph.edges) {
                            val a = graph.nodes[edge.from]
                            val b = graph.nodes[edge.to]
                            val start = layout.points[edge.from] * density
                            val end = layout.points[edge.to] * density
                            val delta = end - start
                            val mid = (start + end) / 2f + Offset(-delta.y, delta.x) * 0.08f
                            val missing = a.kind == GraphNodeKind.Missing || b.kind == GraphNodeKind.Missing
                            val hot = a.depth == 0 || b.depth == 0
                            curve.reset()
                            curve.moveTo(start.x, start.y)
                            curve.quadraticTo(mid.x, mid.y, end.x, end.y)
                            drawPath(curve, if (hot) ink.accent else ink.outlineStrong, alpha = if (hot) 0.7f else 0.48f,
                                style = Stroke((if (hot) 1.8.dp else 1.3.dp).toPx(), pathEffect = if (missing) dashed else null))
                        }
                    }
                    graph.nodes.forEachIndexed { index, node ->
                        val point = layout.points[index]
                        val centre = node.depth == 0
                        val daily = node.path in layout.daily
                        val kind = stringResource(if (daily) R.string.lk_daily_kind else node.kind.label())
                        val action = stringResource(if (node.kind == GraphNodeKind.Missing) R.string.graph_create_note else R.string.graph_open)
                        Box(Modifier.absoluteOffset((point.x - 24).dp, (point.y - 24).dp).size(48.dp)
                            .clip(CircleShape).combinedClickable(role = Role.Button, onClick = { tap(node) },
                                onLongClickLabel = action, onLongClick = { open(node) })
                            .semantics { contentDescription = node.title; stateDescription = kind }
                            .testTag(if (centre) "graphCenter" else "graphNode-${node.title}"),
                            contentAlignment = Alignment.Center) {
                            GraphMark(node.kind, centre, daily = daily)
                        }
                        layout.captions[index]?.let { box ->
                            val missing = node.kind == GraphNodeKind.Missing
                            Text(node.title, Modifier.absoluteOffset(box.left.dp, box.top.dp)
                                .width(box.width.dp).heightIn(max = box.height.dp).clipToBounds()
                                .background(ink.surfaceRaised, RoundedCornerShape(6.dp)).clearAndSetSemantics {},
                                style = MaterialTheme.typography.labelMedium, color = if (missing) ink.onSurfaceMuted else ink.onSurface,
                                fontSize = if (centre) 13.sp else 12.sp, lineHeight = 15.sp,
                                fontWeight = if (centre) FontWeight.Bold else FontWeight.Medium,
                                fontStyle = if (missing) FontStyle.Italic else FontStyle.Normal,
                                maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
}
