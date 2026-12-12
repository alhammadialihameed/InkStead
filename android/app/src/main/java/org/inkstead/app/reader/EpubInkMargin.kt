// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import org.inkstead.app.ink.Affine
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.lumen.epub.bookTray
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkHighlightColorRow
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSwatchColor
import org.json.JSONObject

/** Tools in the ePub ink margin (Flow 4, `epub-more`). */
enum class EpubInkMarginTool { Pen, Highlighter, Eraser, Lasso }

/**
 * Persistence for the per-book mapping from ePub chapter href to companion notebook page id.
 * Abstracted so JVM unit tests can verify chapter persistence without Android SharedPreferences.
 */
interface EpubMarginPageStore {
    fun load(bookPath: String): Map<String, String>
    fun save(bookPath: String, mapping: Map<String, String>)
}

/** SharedPreferences-backed [EpubMarginPageStore] stored on this device. */
class PrefsEpubMarginPageStore(context: Context) : EpubMarginPageStore {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    override fun load(bookPath: String): Map<String, String> {
        val raw = prefs.getString(keyFor(bookPath), null) ?: return emptyMap()
        return runCatching {
            val obj = JSONObject(raw)
            buildMap {
                val it = obj.keys()
                while (it.hasNext()) {
                    val k = it.next()
                    val v = obj.optString(k, "")
                    if (v.isNotEmpty()) put(k, v)
                }
            }
        }.getOrDefault(emptyMap())
    }

    override fun save(bookPath: String, mapping: Map<String, String>) {
        val obj = JSONObject()
        mapping.forEach { (k, v) -> obj.put(k, v) }
        prefs.edit().putString(keyFor(bookPath), obj.toString()).apply()
    }

    private fun keyFor(bookPath: String): String = "epub.inkMargin.pages.$bookPath"

    companion object {
        private const val PREFS_NAME = "inkstead-epub-ink-margin"
    }
}

/** In-memory [EpubMarginPageStore] for unit tests. */
class MemoryEpubMarginPageStore : EpubMarginPageStore {
    private val map = mutableMapOf<String, Map<String, String>>()
    override fun load(bookPath: String): Map<String, String> = map[bookPath].orEmpty()
    override fun save(bookPath: String, mapping: Map<String, String>) {
        map[bookPath] = mapping.toMap()
    }
}

/** Named pen colors offered in the ePub ink margin toolbar. */
data class EpubMarginSwatch(val hex: String, val nameRes: Int)

/**
 * Persistent per-chapter ink notes stored in a real Inkstead companion notebook beside an ePub
 * (Flow 4, `4:epub-more`: "Ink notes beside the text").
 */
class EpubInkMarginController(
    private val library: InkLibraryHandle,
    val bookPath: String,
    private val store: EpubMarginPageStore,
) {
    private var notebook: InkNotebookHandle? = null
    private var currentPage: InkPageHandle? = null

    var currentChapterKey by mutableStateOf("")
        private set
    var currentChapterTitle by mutableStateOf("")
        private set
    var strokes by mutableStateOf<List<StrokeView>>(emptyList())
        private set
    var canUndo by mutableStateOf(false)
        private set
    var canRedo by mutableStateOf(false)
        private set
    var errorMessage by mutableStateOf<String?>(null)
        private set

    private var selected by mutableStateOf<List<String>>(emptyList())
    val selectionCount get() = selected.size

    fun clearSelection() { selected = emptyList() }

    var activeTool by mutableStateOf(EpubInkMarginTool.Pen)
    var activeColorHex by mutableStateOf(PEN_SWATCHES.first().hex)

    /** Opens or creates the companion notebook and loads the page for [href]. */
    fun selectChapter(href: String?, title: String) {
        val key = chapterKey(href)
        currentChapterTitle = title
        if (key == currentChapterKey && currentPage != null) return
        clearSelection()
        saveNow()
        runCatching {
            val nb = ensureNotebook()
            val pages = nb.pages()
            val map = store.load(bookPath).toMutableMap()
            val existingId = map[key]?.takeIf { id -> pages.any { it.id == id } }
            val targetId = when {
                existingId != null -> existingId
                map.isEmpty() && pages.isNotEmpty() -> {
                    pages.first().id.also {
                        map[key] = it
                        store.save(bookPath, map)
                    }
                }
                else -> {
                    nb.addPage(pages.size, "lined").id.also {
                        map[key] = it
                        store.save(bookPath, map)
                    }
                }
            }
            val page = nb.openPage(targetId)
            currentChapterKey = key
            currentPage = page
            strokes = page.strokes()
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            errorMessage = null
        }.onFailure { err ->
            errorMessage = err.message ?: err.javaClass.simpleName
        }
    }

    private fun ensureNotebook(): InkNotebookHandle {
        notebook?.let { return it }
        val title = notebookTitle(bookPath)
        val parent = LibraryPaths.parentOf(bookPath)
        val existing = runCatching { library.listNotebooks() }.getOrDefault(emptyList())
            .firstOrNull { it.title == title }
        val opened = if (existing != null) {
            library.openNotebook(existing.id)
        } else {
            val createdId = if (parent.isNotEmpty()) {
                runCatching { library.createNotebookIn(parent, title).notebookId }
                    .getOrNull()
                    ?: library.createNotebook(title).id
            } else {
                library.createNotebook(title).id
            }
            library.openNotebook(createdId)
        }
        notebook = opened
        return opened
    }

    fun currentStyle(): StrokeStyle = when (activeTool) {
        EpubInkMarginTool.Pen -> StrokeStyle(PenTool.Ballpoint, activeColorHex, width = 2.0f)
        EpubInkMarginTool.Highlighter -> StrokeStyle(PenTool.Highlighter, HIGHLIGHTER_HEX, width = 14.0f)
        EpubInkMarginTool.Lasso, EpubInkMarginTool.Eraser -> StrokeStyle(PenTool.Ballpoint, activeColorHex, width = 2.0f)
    }

    /** Commits a drawn stroke or eraser swipe to the current chapter page and saves. */
    fun commitStroke(points: List<InkPoint>) {
        val page = currentPage ?: return
        if (points.size < 2) return
        runCatching {
            if (activeTool == EpubInkMarginTool.Lasso) {
                if (selected.isEmpty()) {
                    if (points.size >= 3) selected = page.selectLasso(FloatArray(points.size * 2) { i ->
                        if (i % 2 == 0) points[i / 2].x else points[i / 2].y
                    })
                    return
                }
                applyChange(page.transform(selected, Affine(
                    tx = points.last().x - points.first().x,
                    ty = points.last().y - points.first().y,
                )))
            } else if (activeTool == EpubInkMarginTool.Eraser) {
                val change = page.eraseStrokesAt(points, radius = 14f)
                applyChange(change)
            } else {
                val stroke = page.addStroke(currentStyle(), points)
                strokes = strokes + stroke
            }
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            page.save()
            errorMessage = null
        }.onFailure { err ->
            errorMessage = err.message ?: err.javaClass.simpleName
        }
    }

    fun undo() {
        val page = currentPage ?: return
        if (!page.canUndo()) return
        runCatching {
            applyChange(page.undo())
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            page.save()
        }.onFailure { err ->
            errorMessage = err.message ?: err.javaClass.simpleName
        }
    }

    fun redo() {
        val page = currentPage ?: return
        if (!page.canRedo()) return
        runCatching {
            applyChange(page.redo())
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            page.save()
        }.onFailure { err ->
            errorMessage = err.message ?: err.javaClass.simpleName
        }
    }

    /** Clears all ink strokes on the current chapter page (undoable via [undo]). */
    fun clearChapter() {
        val page = currentPage ?: return
        val ids = strokes.map { it.id }
        if (ids.isEmpty()) return
        runCatching {
            applyChange(page.delete(ids))
            canUndo = page.canUndo()
            canRedo = page.canRedo()
            page.save()
        }.onFailure { err ->
            errorMessage = err.message ?: err.javaClass.simpleName
        }
    }

    fun saveNow() {
        runCatching { currentPage?.save() }
    }

    private fun applyChange(change: PageChange) {
        clearSelection()
        var next = strokes
        if (change.removed.isNotEmpty()) {
            val removed = change.removed.toSet()
            next = next.filterNot { it.id in removed }
        }
        if (change.added.isNotEmpty()) {
            next = next + change.added
        }
        strokes = next
    }

    companion object {
        const val HIGHLIGHTER_HEX = "#F9E26466"

        val PEN_SWATCHES = listOf(
            EpubMarginSwatch("#1C1B1FFF", R.string.color_black),
            EpubMarginSwatch("#1D4ED8FF", R.string.color_blue),
            EpubMarginSwatch("#B91C1CFF", R.string.color_red),
            EpubMarginSwatch("#15803DFF", R.string.color_green),
        )

        /** Deterministic companion notebook title in the same folder as the ePub. */
        fun notebookTitle(bookPath: String): String = "${LibraryPaths.stem(bookPath)} — Ink notes"

        /** Normalised key for an ePub chapter href (strips fragment, falls back to `__start__`). */
        fun chapterKey(href: String?): String {
            val trimmed = href?.trim().orEmpty()
            if (trimmed.isEmpty()) return "__start__"
            return hrefKey(trimmed).ifEmpty { "__start__" }
        }
    }
}

/**
 * Side-by-side (tablet) or stacked (phone) ink margin panel beside an ePub (`4:epub-more`).
 * Built exclusively with `Ink*` design-system controls and semantic tokens.
 */
@Composable
internal fun EpubInkMarginPanel(
    controller: EpubInkMarginController,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.epub == true
    val livePoints = remember { mutableStateListOf<Offset>() }
    val swatches = EpubInkMarginController.PEN_SWATCHES
    val selectedSwatch = swatches.indexOfFirst { it.hex.equals(controller.activeColorHex, ignoreCase = true) }.coerceAtLeast(0)

    Column(
        modifier
            .background(ink.surface)
            .testTag("epubInkMarginPanel"),
    ) {
        // Header
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Spacing.s3, vertical = Spacing.s2),
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    stringResource(R.string.epub_ink_margin_title),
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                )
                if (controller.currentChapterTitle.isNotEmpty()) {
                    Text(
                        controller.currentChapterTitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            InkIconButton(
                painter = painterResource(R.drawable.ic_close),
                label = stringResource(R.string.close),
                onClick = {
                    controller.saveNow()
                    onClose()
                },
                modifier = Modifier.testTag("epubInkMarginClose"),
            )
        }
        if (!lumen) HorizontalDivider(color = ink.outline)
        // Toolbar: Pen, Highlighter, Eraser, Undo, Redo, Clear
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = if (lumen) {
                Modifier.align(Alignment.CenterHorizontally).padding(horizontal = Spacing.s2)
                    .bookTray().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s1, vertical = Spacing.s1)
            } else Modifier.fillMaxWidth().padding(horizontal = Spacing.s2, vertical = Spacing.s1),
        ) {
            ReaderButton(
                icon = R.drawable.ic_kb_pen,
                label = R.string.epub_ink_margin_pen,
                pressed = controller.activeTool == EpubInkMarginTool.Pen,
                tag = "epubInkMarginPen",
            ) { controller.activeTool = EpubInkMarginTool.Pen }
            ReaderButton(
                icon = R.drawable.ic_highlighter,
                label = R.string.epub_ink_margin_highlighter,
                pressed = controller.activeTool == EpubInkMarginTool.Highlighter,
                tag = "epubInkMarginHighlighter",
            ) { controller.activeTool = EpubInkMarginTool.Highlighter }
            ReaderButton(
                icon = R.drawable.ic_eraser,
                label = R.string.epub_ink_margin_eraser,
                pressed = controller.activeTool == EpubInkMarginTool.Eraser,
                tag = "epubInkMarginEraser",
            ) { controller.activeTool = EpubInkMarginTool.Eraser }
            if (lumen) ReaderButton(
                R.drawable.ic_lasso, R.string.tool_lasso,
                pressed = controller.activeTool == EpubInkMarginTool.Lasso,
                tag = "epubInkMarginLasso",
            ) {
                controller.clearSelection()
                controller.activeTool = EpubInkMarginTool.Lasso
            }
            if (!lumen) Spacer(Modifier.weight(1f))
            InkIconButton(
                painter = painterResource(R.drawable.ic_undo),
                label = stringResource(R.string.undo),
                onClick = { controller.undo() },
                enabled = controller.canUndo,
                modifier = Modifier.testTag("epubInkMarginUndo"),
            )
            InkIconButton(
                painter = painterResource(R.drawable.ic_redo),
                label = stringResource(R.string.redo),
                onClick = { controller.redo() },
                enabled = controller.canRedo,
                modifier = Modifier.testTag("epubInkMarginRedo"),
            )
            InkButton(
                text = stringResource(R.string.epub_ink_margin_clear),
                onClick = { controller.clearChapter() },
                style = InkButtonStyle.Quiet,
                enabled = controller.strokes.isNotEmpty(),
                modifier = Modifier.testTag("epubInkMarginClear"),
            )
        }
        if (lumen && controller.activeTool == EpubInkMarginTool.Lasso) {
            val count = controller.selectionCount
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s3)) {
                Text(
                    if (count == 0) stringResource(R.string.book_circle) else stringResource(R.string.book_drag, count),
                    Modifier.weight(1f), color = ink.onSurface, style = MaterialTheme.typography.bodySmall,
                )
                if (count > 0) InkButton(stringResource(R.string.cancel), controller::clearSelection, style = InkButtonStyle.Quiet)
            }
        }
        // Pen color swatches when Pen is selected
        if (controller.activeTool == EpubInkMarginTool.Pen) {
            InkHighlightColorRow(
                colors = swatches.map { sw ->
                    InkSwatchColor(
                        name = stringResource(sw.nameRes),
                        color = Color(InkColor.toArgb(sw.hex)),
                    )
                },
                selected = selectedSwatch,
                onSelect = { idx -> controller.activeColorHex = swatches[idx].hex },
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s3, vertical = Spacing.s1)
                    .testTag("epubInkMarginColors"),
            )
        }
        HorizontalDivider(color = ink.outline)
        val err = controller.errorMessage
        if (err != null) {
            Box(Modifier.fillMaxSize().padding(Spacing.s4), contentAlignment = Alignment.Center) {
                Text(err, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        } else {
            val canvasDesc = stringResource(R.string.epub_ink_margin_canvas_desc)
            val ruleColor = ink.outline
            Canvas(
                modifier = Modifier
                    .fillMaxSize()
                    .background(ink.surfaceRaised)
                    .semantics { contentDescription = canvasDesc }
                    .testTag("epubInkMarginCanvas")
                    .pointerInput(controller.currentChapterKey, controller.activeTool, controller.activeColorHex) {
                        detectDragGestures(
                            onDragStart = { start ->
                                livePoints.clear()
                                livePoints.add(start)
                            },
                            onDrag = { change, _ ->
                                change.consume()
                                livePoints.add(change.position)
                            },
                            onDragEnd = {
                                if (livePoints.size >= 2) {
                                    val pts = livePoints.mapIndexed { idx, off ->
                                        InkPoint(
                                            x = off.x,
                                            y = off.y,
                                            pressure = 0.5f,
                                            altitude = (Math.PI / 2.0).toFloat(),
                                            azimuth = 0f,
                                            tMs = idx * 8,
                                        )
                                    }
                                    controller.commitStroke(pts)
                                }
                                livePoints.clear()
                            },
                            onDragCancel = { livePoints.clear() },
                        )
                    },
            ) {
                // Subtle ruled lines for the writing margin.
                val lineSpacing = 32.dp.toPx()
                var y = lineSpacing
                while (y < size.height) {
                    drawLine(
                        color = ruleColor,
                        start = Offset(0f, y),
                        end = Offset(size.width, y),
                        strokeWidth = 1f,
                    )
                    y += lineSpacing
                }
                // Committed strokes from the companion notebook page.
                for (stroke in controller.strokes) {
                    val outline = stroke.outline
                    if (outline.size < 4) continue
                    val path = Path().apply {
                        moveTo(outline[0], outline[1])
                        var i = 2
                        while (i + 1 < outline.size) {
                            lineTo(outline[i], outline[i + 1])
                            i += 2
                        }
                        close()
                    }
                    val color = Color(InkColor.toArgb(stroke.style.color))
                    drawPath(path = path, color = color, alpha = stroke.opacity)
                }
                // Live stroke preview while dragging.
                if (livePoints.size >= 2 && controller.activeTool != EpubInkMarginTool.Eraser) {
                    val style = controller.currentStyle()
                    val previewPath = Path().apply {
                        moveTo(livePoints.first().x, livePoints.first().y)
                        for (i in 1 until livePoints.size) {
                            lineTo(livePoints[i].x, livePoints[i].y)
                        }
                    }
                    drawPath(
                        path = previewPath,
                        color = Color(InkColor.toArgb(style.color)),
                        style = Stroke(
                            width = style.width.coerceAtLeast(2f),
                            cap = StrokeCap.Round,
                            join = StrokeJoin.Round,
                        ),
                    )
                }
            }
        }
    }
}
