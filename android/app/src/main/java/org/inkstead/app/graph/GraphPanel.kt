// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.graph

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.foundation.layout.absoluteOffset
import org.inkstead.app.lumen.knowledge.label
import org.inkstead.app.lumen.knowledge.visibleGraph
import org.inkstead.app.lumen.knowledge.GraphSurface
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.encryption.LocalEncryption
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.lumen.knowledge.graphRadius
import org.inkstead.app.lumen.knowledge.GraphMark
import org.inkstead.app.lumen.knowledge.GraphGrid
import org.inkstead.app.lumen.knowledge.GraphLegend
import org.inkstead.app.lumen.knowledge.knowledgeCard
import org.inkstead.app.lumen.knowledge.knowledgeCanvas
import org.inkstead.app.lumen.knowledge.knowledgeOn
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import kotlin.math.roundToInt
import kotlin.math.sqrt
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSegmented

/**
 * The local graph of a note (MD-22): the note in the middle, what it links to and what links to it
 * around it. Tap a node to open it, long-press for its title and links, pinch to zoom, drag to pan,
 * double-tap to fit. Depth and filters sit above the graph.
 */
@Composable
fun GraphPanel(
    repository: InkRepository,
    path: String,
    onOpen: (GraphNode) -> Unit,
    modifier: Modifier = Modifier,
    onExpand: (() -> Unit)? = null,
    onCentre: ((String) -> Unit)? = null,
    onPickCentre: (() -> Unit)? = null,
    embedded: Boolean = false,
) {
    val ink = LocalInkColors.current
    val lumen = knowledgeOn
    if (lumen && org.inkstead.app.design.LocalAppLocked.current) return
    var centre by remember(path, lumen) { mutableStateOf(path) }
    val api = remember(repository.library) { GraphBridge.of(repository.library) }
    var options by remember { mutableStateOf<GraphOptions?>(null) }
    var failed by remember { mutableStateOf(false) }
    val protection = if (lumen) LocalEncryption.current?.model?.status ?: EncryptionStatus.NONE else null
    val lock = if (lumen) repository.encryptionRevision else 0
    var graph by remember(protection, lock, if (lumen) centre else null) { mutableStateOf<NoteGraph?>(null) }
    var reset by remember { mutableStateOf(0) }
    val context = LocalContext.current
    val dailyFolder = if (lumen) remember(context) { KnowledgeSettings.forApp(context) }[KnowledgeSettings.DAILY_FOLDER] else ""
    var view by remember { mutableStateOf(ViewState()) }
    val scope = rememberCoroutineScope()
    val lockedNotebook = stringResource(R.string.applock_locked_notebook)
    LaunchedEffect(Unit) {
        options = GraphOptions.fromJson(runCatching { repository.io { setting(GraphOptions.SETTING_KEY) } }.getOrNull())
    }
    val current = options
    // A finished reindex does not change revision: key on indexRevision too, or a graph read while
    // the core was still filling its index keeps showing one node.
    LaunchedEffect(centre, repository.revision, repository.indexRevision, current, protection, lock) {
        if (current == null) return@LaunchedEffect
        val filling = repository.indexFilling()
        val result = runCatching {
            repository.io {
                val raw = api.localGraph(centre, current)
                if (protection == null) raw else raw.visibleGraph { path ->
                    path in protection.lockedNotebooks ||
                        (!protection.unlocked && EncryptionText.isEncryptedNote(protection, path)) ||
                        LibraryPaths.ancestry(path).any {
                            it in protection.lockedNotebooks || (!protection.unlocked && it in protection.encryptedFolders)
                        }
                }
            }
        }
        if (result.exceptionOrNull() is kotlinx.coroutines.CancellationException) return@LaunchedEffect
        failed = lumen && result.isFailure
        val loaded = result.getOrDefault(NoteGraph())
        val next = if (lumen) loaded else loaded.copy(nodes = loaded.nodes.map {
            if (it.titleHidden) it.copy(title = lockedNotebook) else it
        })
        if (next.nodes.map { it.path } != graph?.nodes?.map { it.path }) view = ViewState()
        graph = next
        if (filling) repository.awaitIndex()
    }
    fun change(next: GraphOptions, synced: Boolean) {
        options = next
        if (synced) scope.launch { runCatching { repository.io { setSetting(GraphOptions.SETTING_KEY, next.toJson()) } } }
    }

    fun tap(node: GraphNode) {
        if (lumen && node.depth > 0 && node.kind == GraphNodeKind.Note) {
            centre = node.path
            onCentre?.invoke(node.path)
        } else onOpen(node)
    }
    Column(modifier.knowledgeCanvas().testTag("graphPanel")) {
        if (current != null && lumen) {
            LumenGraphBar(centre, graph, current, ::change, { reset++ }, onPickCentre, onExpand, dailyFolder, ::tap)
        } else if (current != null) {
            GraphControls(
                options = current,
                graph = graph,
                onOptions = ::change,
                onFit = { view = ViewState() },
                onExpand = onExpand,
            )
        }
        if (!lumen) HorizontalDivider(color = ink.outline)
        BoxWithConstraints(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .then(if (lumen) Modifier.knowledgeCard().testTag("lumenGraph") else Modifier.background(ink.surfaceSunken))
                .clipToBounds(),
        ) {
            if (lumen) GraphGrid()
            val g = graph
            if (failed) {
                org.inkstead.app.knowledge.KbNotice(stringResource(R.string.kb_action_failed), warning = true)
            } else if (g == null) {
                CircularProgressIndicator(Modifier.align(Alignment.Center))
            } else if (lumen) {
                GraphSurface(g, dailyFolder, embedded, reset, ::tap, onOpen)
                if (g.nodes.size <= 1) {
                    // While the core fills its index the links are not known yet.
                    Text(stringResource(if (repository.indexWaiting) R.string.lk_indexing else R.string.graph_no_links), color = ink.onSurfaceMuted,
                        modifier = Modifier.align(Alignment.BottomCenter).padding(12.dp).testTag("graphEmpty"))
                }
            } else {
                val density = LocalDensity.current.density
                val w = constraints.maxWidth.toFloat()
                val h = constraints.maxHeight.toFloat()
                val viewport = GraphViewport.of(g.nodes, w, h, density).copy(zoom = view.zoom, panX = view.panX, panY = view.panY)
                GraphCanvas(
                    graph = g,
                    viewport = viewport,
                    onOpen = onOpen,
                    onTap = ::tap,
                    onTransform = { centroid, pan, zoom ->
                        val next = viewport.zoomed(zoom, centroid.x, centroid.y)
                        view = ViewState(next.zoom, next.panX + pan.x, next.panY + pan.y)
                    },
                    onFit = { view = ViewState() },
                )
                if (g.nodes.size <= 1) {
                    Text(
                        stringResource(R.string.graph_no_links),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.align(Alignment.Center).offset(y = 48.dp).testTag("graphEmpty"),
                    )
                }
            }
        }
        if (lumen && graph != null) GraphLegend()
        val hidden = graph?.hidden ?: 0
        if (hidden > 0) {
            Text(
                pluralStringResource(R.plurals.graph_hidden, hidden, hidden),
                style = MaterialTheme.typography.labelSmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(Spacing.s2).align(Alignment.CenterHorizontally).testTag("graphHidden"),
            )
        }
    }
}

private data class ViewState(val zoom: Float = 1f, val panX: Float = 0f, val panY: Float = 0f)

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun GraphControls(
    options: GraphOptions,
    graph: NoteGraph?,
    onOptions: (GraphOptions, Boolean) -> Unit,
    onFit: () -> Unit,
    onExpand: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    var filterMenu by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier.fillMaxWidth().then(if (knowledgeOn) Modifier.horizontalScroll(rememberScrollState()) else Modifier)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s1),
    ) {
        Text(stringResource(R.string.graph_depth), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
        InkSegmented(
            options = listOf("1", "2", "3"),
            selected = options.depth - 1,
            onSelect = { onOptions(options.copy(depth = it + 1), true) },
            modifier = Modifier.width(168.dp).testTag("graphDepth"),
            tags = listOf("graphDepth1", "graphDepth2", "graphDepth3"),
        )
        Box(Modifier.weight(1f))
        Box {
            val filtering = options.hasActiveFilters
            InkIconButton(painterResource(R.drawable.ic_sliders), stringResource(R.string.graph_filter), { filterMenu = true }, modifier = Modifier.testTag("graphFilter"), tint = if (filtering) ink.accent else ink.onSurface)
            InkDropdownMenu(expanded = filterMenu, onDismissRequest = { filterMenu = false }) {
                GraphChoices(options, graph, onOptions)
            }
        }
        InkIconButton(painterResource(R.drawable.ic_cv_fit), stringResource(R.string.graph_fit), onFit, modifier = Modifier.testTag("graphFit"), tint = ink.onSurface)
        if (onExpand != null) {
            InkIconButton(painterResource(R.drawable.ic_expand), stringResource(R.string.graph_full_screen), onExpand, modifier = Modifier.testTag("graphExpand"), tint = ink.onSurface)
        }
    }
}

@Composable
private fun MenuLabel(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1),
    )
}

@Composable
private fun CheckItem(text: String, checked: Boolean, tag: String, onChange: (Boolean) -> Unit) {
    DropdownMenuItem(
        text = { Text(text, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        leadingIcon = { InkCheckbox(checked = checked, onCheckedChange = null) },
        onClick = { onChange(!checked) },
        modifier = Modifier.testTag(tag),
    )
}

private const val LABEL_WIDTH = 140f

private fun radiusDp(node: GraphNode, lumen: Boolean): Float = if (lumen) graphRadius(node.depth == 0) else if (node.depth == 0) 14f else 6f + minOf(node.links, 12) * 0.6f

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun GraphCanvas(
    graph: NoteGraph,
    viewport: GraphViewport,
    onOpen: (GraphNode) -> Unit,
    onTap: (GraphNode) -> Unit,
    onTransform: (Offset, Offset, Float) -> Unit,
    onFit: () -> Unit,
) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val lumen = knowledgeOn
    val showLabels = graph.nodes.size <= 40 || viewport.scale >= 0.9f * density.density
    val transform by rememberUpdatedState(onTransform)
    val fit by rememberUpdatedState(onFit)
    Box(
        Modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                detectTransformGestures { centroid, pan, zoom, _ -> transform(centroid, pan, zoom) }
            }
            .pointerInput(Unit) { detectTapGestures(onDoubleTap = { fit() }) },
        // Edge coordinates are physical. Only the surrounding controls and label text follow RTL.
        contentAlignment = if (lumen) AbsoluteAlignment.TopLeft else Alignment.TopStart,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            for (edge in graph.edges) {
                val a = graph.nodes.getOrNull(edge.from) ?: continue
                val b = graph.nodes.getOrNull(edge.to) ?: continue
                val central = a.depth == 0 || b.depth == 0
                drawEdge(
                    Offset(viewport.x(a.x), viewport.y(a.y)),
                    Offset(viewport.x(b.x), viewport.y(b.y)),
                    radiusDp(a, lumen) * density.density,
                    radiusDp(b, lumen) * density.density,
                    edge.both,
                    if (central) ink.accent else ink.outlineStrong,
                )
            }
        }
        graph.nodes.forEach { node ->
            androidx.compose.runtime.key(node.path) {
                NodeView(
                    node = node,
                    showLabel = showLabels || node.depth <= 1,
                    x = viewport.x(node.x),
                    y = viewport.y(node.y),
                    onTap = { onTap(node) },
                    onOpen = { onOpen(node) },
                )
            }
        }
    }
}

/** A line between two nodes, ending at their rims, with an arrowhead at the linked node. */
/** An edge at 70 %, so the nodes over it stay the stronger shapes. */
private fun DrawScope.drawEdge(p: Offset, q: Offset, r0: Float, r1: Float, both: Boolean, color: Color, alpha: Float = 0.7f) {
    val dx = q.x - p.x
    val dy = q.y - p.y
    val length = sqrt(dx * dx + dy * dy)
    if (length <= r0 + r1 + 2) return
    val ux = dx / length
    val uy = dy / length
    val start = Offset(p.x + ux * (r0 + 1), p.y + uy * (r0 + 1))
    val end = Offset(q.x - ux * (r1 + 1), q.y - uy * (r1 + 1))
    val stroke = 1.2f * density
    drawLine(color, start, end, strokeWidth = stroke, alpha = alpha)
    fun head(tip: Offset, x: Float, y: Float) {
        val s = 7f * density
        val path = Path().apply {
            moveTo(tip.x, tip.y)
            lineTo(tip.x - x * s - y * s * 0.5f, tip.y - y * s + x * s * 0.5f)
            lineTo(tip.x - x * s + y * s * 0.5f, tip.y - y * s - x * s * 0.5f)
            close()
        }
        drawPath(path, color, alpha = alpha)
    }
    head(end, ux, uy)
    if (both) head(start, -ux, -uy)
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun NodeView(node: GraphNode, showLabel: Boolean, x: Float, y: Float, onTap: () -> Unit, onOpen: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val lumen = knowledgeOn
    val r = radiusDp(node, lumen)
    val hit = if (lumen) 48f else maxOf(2 * r, 32f)
    var details by remember { mutableStateOf(false) }
    val density = LocalDensity.current.density
    // The column is LABEL_WIDTH wide with the circle at its top centre, on the node's point.
    val links = context.resources.getQuantityString(R.plurals.graph_links, node.links, node.links)
    val state = when {
        node.kind == GraphNodeKind.Missing -> uiResources.getString(R.string.graph_missing) + ", " + links
        node.locked -> uiResources.getString(R.string.graph_locked) + ", " + links
        else -> links
    }
    val description = if (lumen) stringResource(node.kind.label()) + ", " + state else state
    val point = IntOffset((x - LABEL_WIDTH * density / 2).roundToInt(), (y - hit * density / 2).roundToInt())
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = (if (lumen) Modifier.absoluteOffset { point } else Modifier.offset { point })
            .width(LABEL_WIDTH.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(hit.dp)
                .clip(CircleShape)
                .combinedClickable(role = Role.Button, onLongClick = { details = true }, onClick = onTap)
                .semantics {
                    contentDescription = node.title
                    stateDescription = description
                }
                .testTag(if (node.depth == 0) "graphCenter" else "graphNode-${node.title}"),
        ) {
            if (lumen) GraphMark(node.kind, node.depth == 0) else Canvas(Modifier.size((2 * r).dp)) { drawNode(node, ink.accent, ink.outlineStrong, ink.onSurfaceMuted, ink.surface, ink.surfaceRaised) }
            val icon = when {
                node.kind == GraphNodeKind.Notebook -> R.drawable.ic_notebook
                node.kind == GraphNodeKind.File -> R.drawable.ic_file
                node.encrypted -> R.drawable.ic_lock
                else -> null
            }
            if (icon != null && (!lumen || node.encrypted)) {
                Icon(
                    painterResource(icon),
                    contentDescription = null,
                    tint = if (node.kind == GraphNodeKind.Note) (if (node.depth == 0) ink.onAccent else ink.surface) else ink.onSurfaceMuted,
                    modifier = Modifier.size((r * 1.1f).coerceAtLeast(8f).dp),
                )
            }
            InkDropdownMenu(expanded = details, onDismissRequest = { details = false }) {
                Text(node.title, style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s1))
                Text(links, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(horizontal = Spacing.s4))
                DropdownMenuItem(
                    text = { Text(stringResource(if (node.kind == GraphNodeKind.Missing) R.string.graph_create_note else R.string.graph_open)) },
                    onClick = {
                        details = false
                        onOpen()
                    },
                )
            }
        }
        if (showLabel) {
            Text(
                node.title,
                style = if (node.depth == 0) MaterialTheme.typography.labelMedium else MaterialTheme.typography.labelSmall,
                color = if (node.kind == GraphNodeKind.Missing) ink.onSurfaceMuted else ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 140.dp),
            )
        }
    }
}

private fun DrawScope.drawNode(node: GraphNode, accent: Color, strong: Color, muted: Color, surface: Color, raised: Color) {
    val r = size.minDimension / 2
    when (node.kind) {
        GraphNodeKind.Missing -> {
            drawCircle(surface, r)
            drawCircle(muted, r - density, style = Stroke(1.5f * density, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3 * density, 2 * density))))
        }
        GraphNodeKind.Notebook, GraphNodeKind.File -> {
            drawCircle(raised, r)
            drawCircle(strong, r - density, style = Stroke(1.5f * density))
        }
        GraphNodeKind.Note -> drawCircle(if (node.depth == 0) accent else strong, r)
    }
}

/** Set when a note is opened from the graph, so the next note shows its graph too. */
object GraphFollow {
    @Volatile
    var pending = false
}

/** The graph full screen, with the note's title and a close button. */
@Composable
fun GraphDialog(repository: InkRepository, path: String, title: String, onOpen: (GraphNode) -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    var centreTitle by remember(path, title) { mutableStateOf(title) }
    InkDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(color = ink.surface, modifier = Modifier.fillMaxSize().testTag("graphDialog")) {
            Column {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3, vertical = Spacing.s1),
                ) {
                    Text(
                        centreTitle,
                        style = MaterialTheme.typography.titleMedium,
                        color = ink.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier.testTag("graphClose"), tint = ink.onSurface)
                }
                GraphPanel(repository, path, onOpen = onOpen, modifier = Modifier.weight(1f), onCentre = { centreTitle = it })
            }
        }
    }
}


@Composable
internal fun GraphChoices(options: GraphOptions, graph: NoteGraph?, onOptions: (GraphOptions, Boolean) -> Unit) {
    val filtering = options.hasActiveFilters
    MenuLabel(stringResource(R.string.graph_show))
    CheckItem(stringResource(R.string.graph_show_daily_notes), options.showDailyNotes, "graphDailyNotes") {
        onOptions(options.copy(showDailyNotes = it), true)
    }
    CheckItem(stringResource(R.string.graph_show_handwriting_pages), options.showHandwritingPages, "graphHandwritingPages") {
        onOptions(options.copy(showHandwritingPages = it), true)
    }
    CheckItem(stringResource(R.string.graph_show_pdfs_and_files), options.showPdfsAndFiles, "graphPdfsAndFiles") {
        onOptions(options.copy(showPdfsAndFiles = it), true)
    }
    CheckItem(stringResource(R.string.graph_show_missing), options.showMissing, "graphMissing") {
        onOptions(options.copy(showMissing = it), true)
    }
    val tags = graph?.tags.orEmpty()
    if (tags.isNotEmpty()) {
        MenuLabel(stringResource(R.string.tags))
        tags.forEach { tag ->
            CheckItem("#$tag", tag in options.tags, "graphTag-$tag") { on ->
                onOptions(options.copy(tags = if (on) options.tags + tag else options.tags - tag), false)
            }
        }
    }
    val folders = graph?.folders.orEmpty()
    if (folders.isNotEmpty()) {
        MenuLabel(stringResource(R.string.graph_folders))
        folders.forEach { folder ->
            val label = if (folder.isEmpty()) stringResource(R.string.graph_top_level) else folder.replace("/", " › ")
            CheckItem(label, folder in options.folders, "graphFolder-$folder") { on ->
                onOptions(options.copy(folders = if (on) options.folders + folder else options.folders - folder), false)
            }
        }
    }
    if (filtering) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.graph_clear_filters)) },
            onClick = { onOptions(options.clearFilters(), true) },
            modifier = Modifier.testTag("graphClearFilters"),
        )
    }
}
