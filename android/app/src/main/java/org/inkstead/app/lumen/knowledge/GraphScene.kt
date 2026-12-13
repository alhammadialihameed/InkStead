// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import org.inkstead.app.graph.GraphNodeKind
import org.inkstead.app.graph.GraphViewport
import org.inkstead.app.graph.NoteGraph
import org.inkstead.app.knowledge.dailyDateOf

/** Remove hidden endpoints before fitting, counting or offering targets in the accessible list. */
internal fun NoteGraph.visibleGraph(locked: (String) -> Boolean): NoteGraph {
    val index = IntArray(nodes.size) { -1 }
    var next = 0
    val visible = nodes.filterIndexed { i, node ->
        val keep = !node.locked && !node.titleHidden && !locked(node.path)
        if (keep) index[i] = next++
        keep
    }
    if (visible.none { it.depth == 0 }) return NoteGraph()
    val links = IntArray(visible.size)
    val connections = edges.mapNotNull {
        val from = index.getOrNull(it.from) ?: return@mapNotNull null
        val to = index.getOrNull(it.to) ?: return@mapNotNull null
        if (from < 0 || to < 0) return@mapNotNull null
        links[from]++
        links[to]++
        it.copy(from = from, to = to)
    }
    return copy(nodes = visible.mapIndexed { i, node -> node.copy(links = links[i]) },
        edges = connections, folders = folders.filterNot(locked))
}

internal data class GraphScene(val points: List<Offset>, val captions: List<Rect?>, val daily: Set<String>)

/** Use the core's positions. Reserve every dot before placing any caption, with the centre first. */
internal fun graphScene(graph: NoteGraph, width: Float, height: Float, scale: Float, folder: String): GraphScene {
    val viewport = GraphViewport.of(graph.nodes, width, height, density = 1f)
    val points = graph.nodes.map { Offset(viewport.x(it.x), viewport.y(it.y)) }
    val occupied = points.mapIndexed { i, p ->
        val r = if (graph.nodes[i].depth == 0) 24f else 12f
        Rect(p.x - r, p.y - r, p.x + r, p.y + r)
    }.toMutableList()
    val daily = graph.nodes.filter { it.kind == GraphNodeKind.Note && dailyDateOf(it.path, folder) != null }
        .mapTo(mutableSetOf()) { it.path }
    val captions = MutableList<Rect?>(points.size) { null }
    for (i in points.indices.sortedBy { graph.nodes[it].depth }) {
        val node = graph.nodes[i]
        val p = points[i]
        val gap = if (node.depth == 0) 25f else 14f
        val h = 32f * scale + 2f
        val w = minOf(width - 8f, (node.title.length * 8f + 14f).coerceIn(56f, 108f) * scale)
        if (w <= 0f || h >= height) continue
        val left = (p.x - w / 2).coerceIn(4f, width - w - 4f + 0.001f)
        fun candidate(x: Float, y: Float) = Rect(x, y, x + w, y + h)
        val label = listOf(
            candidate(left, p.y + gap), candidate(left, p.y - gap - h),
            candidate(p.x + gap, p.y - h / 2), candidate(p.x - gap - w, p.y - h / 2),
        ).firstOrNull { box ->
            box.left >= 0 && box.top >= 0 && box.right <= width && box.bottom <= height &&
                occupied.none { it.overlaps(box) }
        } ?: continue
        captions[i] = label
        occupied += label
    }
    return GraphScene(points, captions, daily)
}
