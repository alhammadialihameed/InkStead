// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.graph

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.StubMarkdown
import java.util.Collections
import java.util.WeakHashMap
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

// The local graph of a note (MD-22, M9) without Android imports: the note, what it links to and
// what links to it. The core walks the links and lays the graph out; the app only draws it.
// NativeGraph adapts the bindings and StubGraph fakes them.

enum class GraphNodeKind { Note, Notebook, File, Missing }

data class GraphNode(
    /** Item path; for a missing note the link target. */
    val path: String,
    val title: String,
    val kind: GraphNodeKind,
    /** 0 for the note itself. */
    val depth: Int,
    val encrypted: Boolean,
    /** Encrypted and locked: its links are not shown. */
    val locked: Boolean,
    /** Edges at this node. */
    val links: Int,
    /** The note is at (0, 0); about one dp per unit. */
    val x: Float,
    val y: Float,
    /** A locked notebook whose title is hidden: show "Locked notebook" instead of [title]. */
    val titleHidden: Boolean = false,
)

/** A link between [from] and [to], indexes into [NoteGraph.nodes]. */
data class GraphEdge(val from: Int, val to: Int, val both: Boolean)

data class NoteGraph(
    /** The note first. */
    val nodes: List<GraphNode> = emptyList(),
    val edges: List<GraphEdge> = emptyList(),
    /** What the filter menu offers, before filtering. */
    val tags: List<String> = emptyList(),
    /** What the filter menu offers, before filtering; "" is the root. */
    val folders: List<String> = emptyList(),
    val truncated: Boolean = false,
    /** Nodes left out by the node limit. */
    val hidden: Int = 0,
)

data class GraphOptions(
    /** Links away from the note, 1 to 3. */
    val depth: Int = 1,
    val showMissing: Boolean = true,
    /** Only items with one of these tags (or below); empty for all. */
    val tags: List<String> = emptyList(),
    /** Only items in one of these folders (or below); empty for all. */
    val folders: List<String> = emptyList(),
    /** Owner-kept rows (flow 3): daily notes, handwriting pages (notebooks) and PDFs and files; filters of the panel. */
    val showDaily: Boolean = true,
    val showHandwriting: Boolean = true,
    val showFiles: Boolean = true,
) {
    /** Depth and dead links as the synced setting (SYN-10); filters stay with the panel. */
    fun toJson(): String = """{"depth":$depth,"showMissing":$showMissing}"""

    companion object {
        /** The synced setting that keeps depth and dead links, the same key on all three apps. */
        const val SETTING_KEY = "graph.local"

        fun fromJson(json: String?): GraphOptions {
            if (json == null) return GraphOptions()
            val depth = Regex("\"depth\"\\s*:\\s*(\\d+)").find(json)?.groupValues?.get(1)?.toIntOrNull() ?: 1
            val missing = Regex("\"showMissing\"\\s*:\\s*(true|false)").find(json)?.groupValues?.get(1) != "false"
            return GraphOptions(depth = depth.coerceIn(1, 3), showMissing = missing)
        }
    }
}

private val DAILY_NAME = Regex("\\d{4}-\\d{2}-\\d{2}")

/**
 * The graph without the kinds [options] leaves out (owner-kept rows, flow 3, `3:md-graph-panel`): daily notes (in
 * [dailyFolder], or named by a date), handwriting pages and PDFs and files. The note itself always stays, and so do the
 * links between the nodes that are left.
 */
fun NoteGraph.withKinds(options: GraphOptions, dailyFolder: String): NoteGraph {
    if (options.showDaily && options.showHandwriting && options.showFiles) return this
    fun daily(n: GraphNode): Boolean {
        if (n.kind != GraphNodeKind.Note) return false
        val inFolder = dailyFolder.isNotEmpty() && n.path.startsWith("$dailyFolder/")
        return inFolder || DAILY_NAME.matches(LibraryPaths.stem(n.path))
    }
    val keep = nodes.mapIndexed { i, n ->
        i == 0 || when {
            n.kind == GraphNodeKind.Notebook -> options.showHandwriting
            n.kind == GraphNodeKind.File -> options.showFiles
            daily(n) -> options.showDaily
            else -> true
        }
    }
    val index = IntArray(nodes.size) { -1 }
    var next = 0
    for (i in nodes.indices) if (keep[i]) index[i] = next++
    return copy(
        nodes = nodes.filterIndexed { i, _ -> keep[i] },
        edges = edges.filter { keep[it.from] && keep[it.to] }.map { it.copy(from = index[it.from], to = index[it.to]) },
    )
}

interface GraphApi {
    /** Reads the index; call off the main thread. */
    fun localGraph(path: String, options: GraphOptions): NoteGraph
}

interface GraphFactory {
    /** The graph of [library], or null for a library this factory doesn't know (a stub next to a native core). */
    fun forLibrary(library: InkLibraryHandle): GraphApi?
}

object GraphBridge {
    internal const val NATIVE_GRAPH_CLASS = "org.inkstead.app.graph.NativeGraph"

    private val factory: GraphFactory? by lazy { load() }

    private val libraries: MutableMap<InkLibraryHandle, GraphApi> = Collections.synchronizedMap(WeakHashMap())

    fun of(library: InkLibraryHandle): GraphApi =
        libraries.getOrPut(library) { factory?.forLibrary(library) ?: StubGraph(library) }

    internal fun load(className: String = NATIVE_GRAPH_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): GraphFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as GraphFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}

/**
 * The graph without the core: the same walk over links both ways, with the nodes on rings by depth
 * instead of the core's force layout.
 */
class StubGraph(private val library: InkLibraryHandle) : GraphApi {
    override fun localGraph(path: String, options: GraphOptions): NoteGraph {
        val center = library.item(path)
        val tagsOf = HashMap<String, MutableList<String>>()
        for (tag in library.tags()) {
            for (item in library.itemsWithTag(tag.tag)) tagsOf.getOrPut(item.path) { mutableListOf() } += tag.tag
        }
        val wantTags = options.tags.map { it.lowercase() }
        fun kept(item: LibraryItem): Boolean {
            val tagOk = wantTags.isEmpty() || (tagsOf[item.path] ?: emptyList<String>()).any { t ->
                wantTags.any { t.lowercase() == it || t.lowercase().startsWith("$it/") }
            }
            val folderOk = options.folders.isEmpty() ||
                options.folders.any { it.isEmpty() || item.path == it || item.path.startsWith("$it/") }
            return tagOk && folderOk
        }
        val nodes = ArrayList<GraphNode>()
        val index = HashMap<String, Int>()
        val edges = LinkedHashSet<Pair<Int, Int>>()
        val allTags = sortedSetOf<String>()
        val allFolders = sortedSetOf<String>()
        fun add(item: LibraryItem, depth: Int): Int = index.getOrPut(item.path) {
            val kind = when (item.kind) {
                ItemKind.Note -> GraphNodeKind.Note
                ItemKind.Notebook -> GraphNodeKind.Notebook
                else -> GraphNodeKind.File
            }
            nodes += GraphNode(item.path, item.name, kind, depth, item.encrypted, false, 0, 0f, 0f)
            nodes.size - 1
        }
        fun seen(item: LibraryItem) {
            allTags += tagsOf[item.path] ?: emptyList()
            allFolders += item.parent
        }
        add(center, 0)
        val depth = options.depth.coerceIn(1, 3)
        var frontier = listOf(0)
        for (level in 0 until depth) {
            val next = ArrayList<Int>()
            for (i in frontier) {
                if (nodes[i].kind == GraphNodeKind.Missing) continue
                val from = nodes[i].path
                val linked = ArrayList<Pair<Int, Boolean>>()
                if (nodes[i].kind == GraphNodeKind.Note) {
                    val text = runCatching { library.openNote(from).text() }.getOrNull() ?: ""
                    for (target in StubMarkdown.linkTargets(text)) {
                        if (target.isEmpty()) continue
                        val resolved = library.resolveLink(target, from)
                        if (resolved != null) {
                            if (resolved == from) continue
                            val item = library.item(resolved)
                            seen(item)
                            if (kept(item)) linked += add(item, level + 1) to true
                        } else if (options.showMissing) {
                            val key = "?" + target.lowercase()
                            val at = index.getOrPut(key) {
                                nodes += GraphNode(target, LibraryPaths.fileName(target), GraphNodeKind.Missing, level + 1, false, false, 0, 0f, 0f)
                                nodes.size - 1
                            }
                            linked += at to true
                        }
                    }
                }
                for (ref in library.backlinks(from)) {
                    val item = library.item(ref.sourcePath)
                    seen(item)
                    if (kept(item)) linked += add(item, level + 1) to false
                }
                for ((j, outgoing) in linked) {
                    if (j == i) continue
                    edges += if (outgoing) i to j else j to i
                    if (nodes[j].depth == level + 1 && j !in next && j !in frontier) next += j
                }
            }
            frontier = next
        }
        val merged = ArrayList<GraphEdge>()
        for ((a, b) in edges) {
            val reverse = merged.indexOfFirst { it.from == b && it.to == a }
            if (reverse >= 0) merged[reverse] = merged[reverse].copy(both = true) else merged += GraphEdge(a, b, false)
        }
        val links = IntArray(nodes.size)
        for (e in merged) {
            links[e.from]++
            links[e.to]++
        }
        // Rings by depth.
        val placed = nodes.mapIndexed { i, n -> n.copy(links = links[i]) }.toMutableList()
        for (d in 1..depth) {
            val ring = placed.indices.filter { placed[it].depth == d }
            ring.forEachIndexed { k, i ->
                val angle = 2 * Math.PI * k / max(ring.size, 1) + d * 0.4
                placed[i] = placed[i].copy(x = (cos(angle) * 90 * d).toFloat(), y = (sin(angle) * 90 * d).toFloat())
            }
        }
        return NoteGraph(placed, merged, allTags.toList(), allFolders.toList())
    }
}

/** Fits the graph into a view and maps graph points to view pixels, with zoom and pan on top. */
data class GraphViewport(
    val width: Float,
    val height: Float,
    val minX: Float,
    val minY: Float,
    val maxX: Float,
    val maxY: Float,
    /** Pixels per dp. */
    val density: Float = 1f,
    val zoom: Float = 1f,
    val panX: Float = 0f,
    val panY: Float = 0f,
) {
    val fitScale: Float
        get() {
            val margin = MARGIN_DP * density
            val sx = (width - 2 * margin) / max(maxX - minX, 1f)
            val sy = (height - 2 * margin) / max(maxY - minY, 1f)
            return max(0.05f, min(min(sx, sy), 1.6f * density))
        }

    val scale: Float get() = fitScale * zoom

    fun x(gx: Float): Float = width / 2 + (gx - (minX + maxX) / 2) * scale + panX

    fun y(gy: Float): Float = height / 2 + (gy - (minY + maxY) / 2) * scale + panY

    /** Zooms by [factor] keeping the view point ([ax], [ay]) in place. */
    fun zoomed(factor: Float, ax: Float, ay: Float): GraphViewport {
        val next = (zoom * factor).coerceIn(MIN_ZOOM, MAX_ZOOM)
        val applied = next / zoom
        val cx = width / 2 + panX
        val cy = height / 2 + panY
        return copy(zoom = next, panX = panX + (ax - cx) * (1 - applied), panY = panY + (ay - cy) * (1 - applied))
    }

    companion object {
        const val MARGIN_DP = 48f
        const val MIN_ZOOM = 0.3f
        const val MAX_ZOOM = 6f

        fun of(nodes: List<GraphNode>, width: Float, height: Float, density: Float): GraphViewport =
            if (nodes.isEmpty()) {
                GraphViewport(width, height, 0f, 0f, 0f, 0f, density)
            } else {
                GraphViewport(
                    width, height,
                    nodes.minOf { it.x }, nodes.minOf { it.y }, nodes.maxOf { it.x }, nodes.maxOf { it.y },
                    density,
                )
            }
    }
}
