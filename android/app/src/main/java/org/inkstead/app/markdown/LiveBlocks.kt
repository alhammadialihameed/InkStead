// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.lumen.markdown.liveHeadingGutter
import org.inkstead.app.lumen.markdown.liveTaskBoxes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.BlockSegments
import org.inkstead.app.knowledge.CalloutType
import org.inkstead.app.knowledge.Callouts
import org.inkstead.app.knowledge.InkBlockRef
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.MdBlock
import org.inkstead.app.knowledge.MdBlockKind
import org.inkstead.app.knowledge.MdTable
import org.inkstead.app.knowledge.StubSlides
import org.inkstead.app.knowledge.know
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.lumen.markdown.LiveTables
import org.inkstead.app.lumen.markdown.LumenTable
import org.inkstead.app.lumen.markdown.NoteTables
import org.inkstead.app.lumen.markdown.TableFollower

/** The rich blocks of a note's text, and the text they were found in. */
class NoteBlocks(val text: String, val blocks: List<MdBlock>) {
    /** The blocks moved along with the edits since they were found, until the next parse. */
    fun forText(now: String): List<MdBlock> {
        if (now == text) return blocks
        val change = MarkdownEditing.diff(text, now) ?: return blocks
        return BlockSegments.shift(blocks, change.start, change.len, change.inserted.length)
            .filter { it.end <= now.length }
    }

    companion object {
        val Empty = NoteBlocks("", emptyList())
    }
}

/** Finds the blocks of [text] off the main thread; the last result stays until then. */
@Composable
fun rememberNoteBlocks(text: String): NoteBlocks {
    var found by remember { mutableStateOf(NoteBlocks.Empty) }
    LaunchedEffect(text) {
        if (found.text.isNotEmpty()) delay(40)
        val blocks = withContext(Dispatchers.Default) { runCatching { KnowledgeBridge.core.markdownBlocks(text) }.getOrDefault(emptyList()) }
        found = NoteBlocks(text, blocks)
    }
    return found
}

/** Finds the tables of [text] off the main thread while the live view draws them; none until the first parse. */
@Composable
internal fun rememberNoteTables(text: String, enabled: Boolean): NoteTables {
    var found by remember { mutableStateOf(NoteTables.Empty) }
    LaunchedEffect(text, enabled) {
        if (!enabled) {
            found = NoteTables.Empty
            return@LaunchedEffect
        }
        if (found.text.isNotEmpty()) delay(40)
        val tables = withContext(Dispatchers.Default) { runCatching { KnowledgeBridge.core.markdownTables(text) }.getOrDefault(emptyList()) }
        found = NoteTables(text, tables)
    }
    if (!enabled) return NoteTables.Empty
    return remember(found) { TableFollower(found) }.at(text)
}

/** Whether the note had the focus when its live view changed form: the new field then goes on with it. */
internal class NoteFocus {
    var held = false
}

/** The [BlockEnv] for an open note: callout types, macros and handwriting blocks from the library. */
@Composable
fun rememberBlockEnv(repository: InkRepository, path: String, dark: Boolean, text: String, onOpenPath: (String) -> Unit): BlockEnv {
    val context = LocalContext.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    var types by remember(repository) { mutableStateOf(Callouts.defaults) }
    var macros by remember(repository) { mutableStateOf("{}") }
    var inkBlocks by remember(path) { mutableStateOf<Map<Int, InkBlockRef>>(emptyMap()) }
    LaunchedEffect(repository) {
        runCatching { repository.know { calloutTypes() to katexMacros() } }.getOrNull()?.let { (t, m) ->
            if (t.isNotEmpty()) types = t
            macros = m.ifBlank { "{}" }
        }
    }
    val hasInk = remember(text) { text.contains(".svg]]") || text.contains(".svg)") }
    LaunchedEffect(path, if (hasInk) text else "") {
        if (!hasInk) {
            inkBlocks = emptyMap()
            return@LaunchedEffect
        }
        delay(300)
        inkBlocks = runCatching { repository.know { inkBlockRefs(path, text) } }.getOrDefault(emptyList()).associateBy { it.start }
    }
    val rtl = remember(text.length / 200) { StubSlides.isRtl(text.take(2000)) }
    return remember(repository, path, dark, settings, types, macros, inkBlocks, rtl) {
        BlockEnv(repository, path, dark, settings, types, macros, inkBlocks, rtl, onOpenPath)
    }
}

/** Whether a block is drawn in the live view (settings can turn math and diagrams off). */
internal fun drawsBlock(block: MdBlock, settings: KnowledgeSettings): Boolean = when (block.kind) {
    MdBlockKind.Math -> settings.bool(KnowledgeSettings.RENDER_MATH)
    MdBlockKind.Mermaid -> settings.bool(KnowledgeSettings.RENDER_DIAGRAMS)
    else -> true
}

/** The callout types the formatting bar offers. */
internal fun calloutChoices(env: BlockEnv?): List<CalloutType> = env?.calloutTypes ?: Callouts.defaults

/**
 * The live view with rich blocks (MD-13 to MD-18): the note as editable text fields with the
 * blocks drawn between them. The block that holds the cursor shows its source in the field
 * around it, so a tap on a block edits it. [value] is the whole note, as with one text field.
 */
@Composable
internal fun LiveBlocksField(
    value: TextFieldValue,
    onValueChange: (TextFieldValue) -> Unit,
    styled: AnnotatedString,
    blocks: List<MdBlock>,
    env: BlockEnv,
    textStyle: TextStyle,
    cursorBrush: Brush,
    focus: FocusRequester,
    modifier: Modifier = Modifier,
    formulas: InlineFormulas = InlineFormulas.Empty,
    liveCursor: Int? = null,
    lumenLive: Boolean = false,
    tables: LiveTables? = null,
    onTableSource: (MdTable) -> Unit = {},
    noteFocus: NoteFocus? = null,
    taskBoxes: List<org.inkstead.app.lumen.markdown.LiveTaskBox> = emptyList(),
    taskColors: org.inkstead.app.lumen.markdown.LiveTaskColors? = null,
    taskAction: (org.inkstead.app.lumen.markdown.LiveTaskBox) -> String = { it.label },
    onToggleTask: (Int) -> Unit = {},
    headings: List<org.inkstead.app.lumen.markdown.LiveHeading> = emptyList(),
    gutterColor: androidx.compose.ui.graphics.Color = androidx.compose.ui.graphics.Color.Unspecified,
    gutterMeasurer: androidx.compose.ui.text.TextMeasurer? = null,
    placeholder: @Composable () -> Unit = {},
    properties: (@Composable (onEdit: () -> Unit) -> Unit)? = null,
) {
    val text = value.text
    val selMin = minOf(value.selection.start, value.selection.end)
    val selMax = maxOf(value.selection.start, value.selection.end)
    val math = env.settings[KnowledgeSettings.RENDER_MATH]
    val diagrams = env.settings[KnowledgeSettings.RENDER_DIAGRAMS]
    val chips = properties != null
    val drawn = remember(text, blocks, tables?.tables, selMin, selMax, math, diagrams, chips) {
        // Flow 3: the front matter as the note's chip line, until the cursor goes into it.
        val front = if (chips) BlockSegments.frontMatterBlock(text)?.takeIf { selMin !in 1..it.end } else null
        val all = if (tables == null) blocks else blocks + tables.tables.map { MdBlock(it.start, it.end, it.start, it.end, MdBlockKind.Table) }
        listOfNotNull(front?.let { it to -1 }) + BlockSegments.topLevel(all).filter { (b, _) ->
            // The caret at a table's start is where a note that begins with one opens: it stays drawn.
            val inside = if (b.kind == MdBlockKind.Table) selMax > b.start && selMin <= b.end else selMax >= b.start && selMin <= b.end
            b.end <= text.length && (front == null || b.start > front.end) && drawsBlock(b, env.settings) && !inside
        }
    }
    // The property chips stay where the front matter is, above the title (Ali 2026-11-26, M1).
    val segments = remember(text, drawn) { BlockSegments.segments(text, drawn) }
    var focused by remember { mutableIntStateOf(-1) }
    val carries = remember { noteFocus?.held == true }
    val texts = segments.filterIsInstance<BlockSegments.Text>()
    // The text segment that holds the cursor gets the editor's focus requester.
    val active = texts.indexOfFirst { selMin >= it.start && selMax <= it.end }.let { if (it < 0) texts.lastIndex else it }
    val requesters = remember(texts.size) { List(texts.size) { FocusRequester() } }
    LaunchedEffect(active, texts.size) {
        // Keep typing where the cursor went when a block opened or closed around it.
        if (focused >= 0 && focused != active) runCatching { requesters.getOrNull(active)?.requestFocus() }
    }
    LaunchedEffect(Unit) { if (carries) runCatching { requesters.getOrNull(active)?.requestFocus() } }

    fun edit(seg: BlockSegments.Text, local: TextFieldValue, mine: Boolean) {
        val old = text.substring(seg.start, seg.end)
        var inserted = local.text
        var shift = 0
        // The empty field after a last block starts a new line, so the text does not join the block.
        if (seg.trailing && inserted.isNotEmpty() && text.isNotEmpty() && !text.endsWith('\n')) {
            inserted = "\n" + inserted
            shift = 1
        }
        // A field without focus only reports its own selection; that must not move the cursor.
        if (inserted == old && !mine) return
        val next = text.substring(0, seg.start) + inserted + text.substring(seg.end)
        val sel = TextRange(local.selection.start + seg.start + shift, local.selection.end + seg.start + shift)
        // The IME's composing range is local to this field, just like its selection.
        val composing = if (lumenLive) local.composition?.let {
            TextRange(it.start + seg.start + shift, it.end + seg.start + shift)
        } else null
        onValueChange(TextFieldValue(next, sel, composing))
    }

    Column(modifier, verticalArrangement = Arrangement.spacedBy(0.dp)) {
        var t = 0
        for (seg in segments) {
            when (seg) {
                is BlockSegments.Text -> {
                    val n = t++
                    val length = seg.end - seg.start
                    val local = if (n == active) {
                        TextFieldValue(
                            text.substring(seg.start, seg.end),
                            TextRange((value.selection.start - seg.start).coerceIn(0, length), (value.selection.end - seg.start).coerceIn(0, length)),
                            value.composition?.let { c -> if (c.min >= seg.start && c.max <= seg.end) TextRange(c.start - seg.start, c.end - seg.start) else null },
                        )
                    } else {
                        TextFieldValue(text.substring(seg.start, seg.end), TextRange(0))
                    }
                    val part = remember(styled, seg.start, seg.end) {
                        if (styled.length >= seg.end) styled.subSequence(seg.start, seg.end) else AnnotatedString(text.substring(seg.start, seg.end))
                    }
                    val inline = remember(formulas, seg.start, seg.end) { formulas.within(seg.start, seg.end) }
                    val gutter = remember(headings, seg.start, seg.end) {
                        headings.filter { it.start >= seg.start && it.start < seg.end }.map { it.copy(start = it.start - seg.start) }
                    }
                    val boxes = remember(taskBoxes, seg.start, seg.end) {
                        taskBoxes.filter { it.start >= seg.start && it.start + 3 <= seg.end }.map { it.copy(start = it.start - seg.start) }
                    }
                    key(n) {
                        var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
                        BasicTextField(
                            value = local,
                            onValueChange = { edit(seg, it, mine = focused == n) },
                            textStyle = textStyle,
                            cursorBrush = cursorBrush,
                            visualTransformation = MarkdownTransformation(part, inline),
                            onTextLayout = { layout = it },
                            decorationBox = { inner ->
                                val cursor = liveCursor?.takeIf { it in seg.start..seg.end }?.minus(seg.start)
                                Box(Modifier.liveCursorBlock(local.text, cursor, inline, org.inkstead.app.design.LocalInkColors.current.outlineStrong, env.dark) { layout }
                                    .inlineFormulas(inline) { layout }
                                    .then(if (taskColors == null) Modifier else Modifier.liveTaskBoxes(
                                        boxes, local.text.length, inline, taskColors, taskAction, { layout },
                                    ) { onToggleTask(it + seg.start) })
                                    .then(if (gutterMeasurer == null) Modifier else Modifier.liveHeadingGutter(
                                        gutter, local.text.length, inline, gutterColor, gutterMeasurer,
                                    ) { layout })) {
                                    if (text.isEmpty()) placeholder()
                                    inner()
                                }
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .then(if (n == active) Modifier.focusRequester(focus) else Modifier)
                                .focusRequester(requesters[n])
                                .onFocusChanged { state ->
                                    if (state.isFocused) focused = n else if (focused == n) focused = -1
                                    noteFocus?.held = focused >= 0
                                }
                                .testTag(if (n == active) "noteText" else "noteText$n"),
                        )
                    }
                }
                is BlockSegments.Block -> {
                    val b = seg.block
                    if (b.kind == MdBlockKind.Properties && properties != null) {
                        Box(Modifier.fillMaxWidth().padding(top = if (lumenLive) 6.dp else Spacing.s1, bottom = if (lumenLive) 18.dp else Spacing.s3).testTag("propertyChips")) {
                            // A tap on a chip that does not act on its own opens the YAML at the first key.
                            properties { onValueChange(TextFieldValue(text, TextRange(minOf(4, b.end)))) }
                        }
                        continue
                    }
                    val table = if (b.kind == MdBlockKind.Table) tables?.tables?.firstOrNull { it.start == b.start } else null
                    if (table != null && tables != null) {
                        key("table", tables.tables.indexOf(table)) {
                            LumenTable(
                                table, text, tables, textStyle,
                                onSource = { onTableSource(table) },
                                modifier = Modifier.padding(vertical = 2.dp),
                            )
                        }
                        continue
                    }
                    BlockView(
                        block = b,
                        text = text,
                        onEdit = { onValueChange(TextFieldValue(text, TextRange(b.contentStart.coerceIn(0, text.length)))) },
                        modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s2).testTag("block-${b.kind.name.lowercase()}"),
                    )
                }
            }
        }
    }
}
