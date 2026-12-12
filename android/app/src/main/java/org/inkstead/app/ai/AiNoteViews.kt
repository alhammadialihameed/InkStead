// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.lumen.ai.AiOutput
import org.inkstead.inkdesign.InkAssistAction
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCornellRow
import org.inkstead.inkdesign.InkKeyPoint
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.InkNoteViewsPanel
import org.inkstead.inkdesign.InkSource
import org.inkstead.inkdesign.InkSourceNumber
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.InkViewActionItem

/**
 * Note views (AUD-23, flow 14 `f14_note_views_*`; Ali 2026-11-27 S5, S6): the views of one note, made on request and kept
 * as Markdown next to it. The core keeps them current in the background (ViewsKeeper); here they are listed, read, made,
 * updated and named.
 */
@Stable
class NoteViewsState(val service: AiService, internal val library: InkLibraryHandle, val notePath: String) {
    var views by mutableStateOf<List<SavedView>>(emptyList())
        private set
    var selected by mutableIntStateOf(0)
    var text by mutableStateOf<String?>(null)
        private set

    /** The view being made, by name, while it runs. */
    var making by mutableStateOf<String?>(null)
        private set
    var consent by mutableStateOf<AiPlan?>(null)
        private set
    var error by mutableStateOf<String?>(null)
    var adding by mutableStateOf(false)
    var naming by mutableStateOf(false)

    /** The open view's source numbers and legend (flow 14), and which pages changed since it was made. */
    var sources by mutableStateOf(ViewSources())
        private set
    var changes by mutableStateOf<List<ViewChange>>(emptyList())
        private set
    var copying by mutableStateOf(false)
        private set
    var sourcesOpen by mutableStateOf(false)

    /** Action items ticked in this view only (`f14_note_views_action_items`). */
    val done = mutableStateMapOf<String, Boolean>()

    val specs: List<ViewSpec> get() = runCatching { service.viewSpecs() }.getOrDefault(emptyList())
    val current: SavedView? get() = views.getOrNull(selected)

    suspend fun load(select: String? = null) {
        views = withContext(Dispatchers.IO) { runCatching { service.viewsOf(notePath) }.getOrDefault(emptyList()) }
        select?.let { name -> views.indexOfFirst { it.name == name }.takeIf { it >= 0 }?.let { selected = it } }
        if (selected !in views.indices) selected = 0
        loadText()
    }

    suspend fun open(index: Int) {
        selected = index
        loadText()
    }

    private suspend fun loadText() {
        val v = current
        if (v == null) {
            text = null
            sources = ViewSources()
            changes = emptyList()
            return
        }
        val (t, s, c) = withContext(Dispatchers.IO) {
            Triple(
                runCatching { library.openNote(v.path).text() }.getOrNull(),
                runCatching { service.viewSources(v.path) }.getOrDefault(ViewSources()),
                if (v.outOfDate) runCatching { service.viewChanges(v.path) }.getOrDefault(emptyList()) else emptyList(),
            )
        }
        text = t
        sources = s
        changes = c
    }

    /**
     * "Copy to notes" (flow 14): the open view as a callout on [pageId] (the page in view), or on a new page when it has no
     * room. Null when it failed ([error] says why).
     */
    suspend fun copyToNotes(pageId: String?): CopiedView? {
        val v = current ?: return null
        if (copying) return null
        copying = true
        error = null
        return try {
            val copy = withContext(Dispatchers.IO) { service.copyViewToNote(v.path, notePath, pageId, null) }
            CopiedView(v.name, copy)
        } catch (e: RuntimeException) {
            error = e.message ?: e.javaClass.simpleName
            null
        } finally {
            copying = false
        }
    }

    /** Makes [spec], or makes it again ("Update"); an external engine asks first. */
    suspend fun make(spec: ViewSpec) {
        if (making != null) return
        making = spec.name
        error = null
        try {
            val plan = withContext(Dispatchers.IO) { service.prepareView(notePath, spec) }
            if (plan.needsConsent) consent = plan else run(plan)
        } catch (e: RuntimeException) {
            error = e.message ?: e.javaClass.simpleName
            making = null
        }
    }

    suspend fun update(view: SavedView) {
        make(specs.firstOrNull { it.name == view.name } ?: ViewSpec(view.view, view.name))
    }

    suspend fun approve() {
        val plan = consent ?: return
        consent = null
        run(plan)
    }

    suspend fun decline() {
        val plan = consent
        consent = null
        if (plan != null) withContext(Dispatchers.IO) { runCatching { service.run(plan, false, service.newCancel(), {}, { _, _ -> }) } }
        making = null
    }

    private suspend fun run(plan: AiPlan) {
        val name = making
        try {
            withContext(Dispatchers.IO) {
                service.run(plan, true, service.newCancel(), {}, { _, _ -> })
                service.saveView(plan)
            }
            making = null
            load(select = name)
        } catch (e: RuntimeException) {
            error = e.message ?: e.javaClass.simpleName
            making = null
        }
    }

    /** "New view…" (`f14_note_views_new_view`): a name and what it should show, kept as a small template. */
    suspend fun saveCustom(name: String, instruction: String) {
        val spec = withContext(Dispatchers.IO) { runCatching { service.saveCustomView(name, instruction) }.getOrNull() } ?: return
        make(spec)
    }
}

/** What "Copy to notes" did: [copy] is null for a Markdown note (appended at its end). */
data class CopiedView(val viewName: String, val copy: ViewCopy?)

/**
 * The Views panel: beside the page on tablets ([sheet] false), a bottom sheet on phones. [pageInView] is the page Copy to
 * notes puts the view on; [onCopied] shows the toast with Undo; [onOpenSource] opens a numbered source; [show] is the
 * editor's toast, for the Sources sheet.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun NoteViewsPanel(
    state: NoteViewsState,
    sheet: Boolean,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    pageInView: () -> String? = { null },
    onCopied: (CopiedView) -> Unit = {},
    onOpenSource: (ViewSourceRef) -> Unit = {},
    show: (String, Pair<String, () -> Unit>?) -> Unit = { _, _ -> },
    /** AUD-26: the view shown, read aloud ("Key points · Pendulum lab"): its Markdown and its name. */
    onListen: ((String, String) -> Unit)? = null,
    /**
     * LRN-16 from a note view (HarmonyOS #930): the editor opens Make cards on the view shown (its file and name), so the
     * view's text is the source and the cards come as drafts first. Null where the editor can't make cards.
     */
    onMakeCards: ((SavedView) -> Unit)? = null,
) {
    val scope = rememberCoroutineScope()
    LaunchedEffect(state) { state.load() }
    val view = state.current
    val body = @Composable { m: Modifier ->
        InkNoteViewsPanel(
            title = stringResource(R.string.ai_views),
            tabs = state.views.map { it.name },
            selected = state.selected,
            onSelect = { i -> scope.launch { state.open(i) } },
            meta = when {
                state.making != null -> stringResource(R.string.ai_views_making, state.making.orEmpty())
                view != null -> stringResource(R.string.ai_views_meta, view.engine.ifBlank { thisDevice() }, view.made)
                else -> ""
            },
            // Copy to notes (flow 14): none while the view is out of date; off while it updates or copies.
            copy = view?.takeIf { !it.outOfDate && state.text != null }?.let {
                InkAssistAction(stringResource(R.string.ai_views_copy), enabled = state.making == null && !state.copying) {
                    scope.launch { state.copyToNotes(pageInView())?.let(onCopied) }
                }
            },
            close = InkAssistAction(stringResource(R.string.close)) { onClose() },
            stale = view?.takeIf { it.outOfDate }?.let { staleLine(state.changes, short = sheet) },
            update = view?.takeIf { it.outOfDate }?.let { v ->
                InkAssistAction(stringResource(R.string.ai_views_update), enabled = state.making == null) { scope.launch { state.update(v) } }
            },
            add = InkAssistAction(stringResource(R.string.ai_views_add)) { state.adding = true },
            moreLabel = stringResource(R.string.more),
            more = listOfNotNull(
                InkMenuItem.Action(stringResource(R.string.ai_sources), { state.sourcesOpen = true }),
                // AUD-26: Listen reads the view shown, through the core's script of a Markdown text.
                onListen?.let { listen ->
                    val shown = view?.takeIf { state.making == null }
                    val text = state.text
                    if (shown != null && text != null) InkMenuItem.Action(stringResource(R.string.listen_title), { listen(text, shown.name) }) else null
                },
                // LRN-16: Make cards from this view, while a view is shown and not being made.
                onMakeCards?.let { make ->
                    val shown = view?.takeIf { state.making == null }
                    if (shown != null) InkMenuItem.Action(stringResource(R.string.cfn_from_this_view), { make(shown) }) else null
                },
            ),
            modifier = m.testTag("noteViews"),
        ) {
            state.error?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.danger) }
            val text = state.text
            when {
                view == null && state.making == null -> ViewsEmpty { state.adding = true }
                text != null -> {
                    AiOutput {
                        ViewBody(text, state, onOpenSource)
                        ViewLegend(state.sources, onOpenSource)
                    }
                }
            }
        }
    }
    if (sheet) {
        InkBottomSheet(onDismissRequest = onClose) { body(Modifier.padding(bottom = Spacing.s4)) }
    } else {
        body(modifier)
    }
    if (state.sourcesOpen) NoteSourcesSheet(state.service, state.library, state.notePath, onDismiss = { state.sourcesOpen = false }, show = show, undoScope = scope)
    if (state.adding) AddViewDialog(state, onDismiss = { state.adding = false }) { spec ->
        state.adding = false
        scope.launch { state.make(spec) }
    }
    if (state.naming) NewViewDialog(onDismiss = { state.naming = false }) { name, instruction ->
        state.naming = false
        scope.launch { state.saveCustom(name, instruction) }
    }
    state.consent?.let { plan ->
        AiConsentSheet(
            plan,
            localAvailable = false,
            onSend = { scope.launch { state.approve() } },
            onLocal = {},
            onCancel = { scope.launch { state.decline() } },
        )
    }
}

@Composable
private fun ViewsEmpty(onAdd: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(stringResource(R.string.ai_views_empty), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
        InkButton(stringResource(R.string.ai_views_add_a_view), onAdd, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("viewsAddFirst"))
    }
}

/**
 * A view's Markdown read as the panel shows it: bullets as key points, tasks as action items with their tick, a table as
 * Cornell rows, a Mermaid mind map as its lines, other lines as text. The front matter is left out.
 */
@Composable
private fun ViewBody(markdown: String, state: NoteViewsState, onOpenSource: (ViewSourceRef) -> Unit) {
    val ink = LocalInkColors.current
    val lines = remember(markdown) { viewLines(markdown) }
    val sources = state.sources
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    lines.forEach { line ->
        // The numbers this line cites (flow 14), at its end; a tap opens the page or the moment.
        val refs = sources.lines[line.at].orEmpty().mapNotNull { n ->
            sources.ref(n)?.let { r -> InkSource(n.toString(), uiResources.getString(R.string.ai_source_n, n) + ", " + r.title) { onOpenSource(r) } }
        }
        val drawn = @Composable { m: Modifier ->
            when (line) {
                is ViewLine.Heading -> Text(line.text, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = m.padding(top = Spacing.s2))
                is ViewLine.Point -> InkKeyPoint(line.text, m, source = refs.singleOrNull())
                is ViewLine.Task -> InkViewActionItem(
                    line.text,
                    done = state.done[line.text] ?: line.done,
                    onDone = { state.done[line.text] = it },
                    modifier = m,
                )
                is ViewLine.Row -> InkCornellRow(line.cue, line.answer, m)
                is ViewLine.Para -> Text(line.text, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = m)
                is ViewLine.Note -> Text(line.text, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = m)
            }
        }
        val inLine = line is ViewLine.Point && refs.size == 1
        if (refs.isEmpty() || inLine) {
            drawn(Modifier)
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                drawn(Modifier.weight(1f))
                refs.forEach { InkSourceNumber(it, views = true) }
            }
        }
    }
}

/** The legend under a view (flow 14): "1 · Pendulum lab, p. 2", each a link to its page or moment. */
@Composable
private fun ViewLegend(sources: ViewSources, onOpen: (ViewSourceRef) -> Unit) {
    if (sources.legend.isEmpty()) return
    val ink = LocalInkColors.current
    Column(Modifier.padding(top = Spacing.s2).testTag("viewLegend")) {
        sources.legend.forEach { r ->
            Text(
                "${r.n} · ${r.title}",
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clickable(role = Role.Button) { onOpen(r) }
                    .wrapContentHeight(Alignment.CenterVertically)
                    .testTag("viewLegend-${r.n}"),
            )
        }
    }
}

/** "Page 2 changed since this view was made." (phone: "Page 2 changed."); the general line for older views and notes. */
@Composable
private fun staleLine(changes: List<ViewChange>, short: Boolean): String {
    val one = changes.singleOrNull()
    return when {
        one != null -> stringResource(
            when (one.kind) {
                "added" -> if (short) R.string.ai_views_page_added_short else R.string.ai_views_page_added
                "removed" -> if (short) R.string.ai_views_page_removed_short else R.string.ai_views_page_removed
                else -> if (short) R.string.ai_views_page_changed_short else R.string.ai_views_page_changed
            },
            one.pageNumber,
        )
        changes.size > 1 -> pluralStringResource(
            if (short) R.plurals.ai_views_pages_changed_short else R.plurals.ai_views_pages_changed,
            changes.size,
            changes.size,
        )
        else -> stringResource(R.string.ai_views_stale)
    }
}

internal sealed interface ViewLine {
    /** The line in the view's text after its properties, from 0 (the core's `ViewSources.lines` count the same way). */
    val at: Int

    data class Heading(val text: String, override val at: Int = -1) : ViewLine
    data class Point(val text: String, override val at: Int = -1) : ViewLine
    data class Task(val text: String, val done: Boolean, override val at: Int = -1) : ViewLine
    data class Row(val cue: String, val answer: String, override val at: Int = -1) : ViewLine
    data class Para(val text: String, override val at: Int = -1) : ViewLine
    data class Note(val text: String, override val at: Int = -1) : ViewLine
}

/** A view's text without its properties: what the core's `body_of` gives, so line numbers match. */
internal fun viewBody(markdown: String): String {
    val text = markdown.replace("\r\n", "\n")
    if (!text.startsWith("---\n")) return text
    val rest = text.substring(4)
    var pos = 0
    while (pos < rest.length) {
        val nl = rest.indexOf('\n', pos)
        val line = rest.substring(pos, if (nl < 0) rest.length else nl).trimEnd()
        val next = if (nl < 0) rest.length else nl + 1
        if (line == "---" || line == "...") return rest.substring(next)
        pos = next
    }
    return text
}

/** `[[Page 2|1]]`: a source link of a view, drawn as its number instead of as text. */
private val sourceLink = Regex("""\s*\[\[[^\]\n]*\|\s*\d+\s*]]""")

/** Splits a view's Markdown into what the panel draws (plain parsing; a view is short and regular). */
internal fun viewLines(markdown: String): List<ViewLine> {
    val out = mutableListOf<ViewLine>()
    var inMermaid = false
    for ((at, raw) in viewBody(markdown).lines().withIndex()) {
        val fence = raw.trim().startsWith("```")
        val t = if (fence || inMermaid) raw.trim() else sourceLink.replace(raw, "").trim()
        when {
            fence -> {
                inMermaid = !inMermaid && t.removePrefix("```").trim().startsWith("mermaid")
                if (inMermaid) out += ViewLine.Note("Mermaid mind map", at)
            }
            inMermaid -> if (t.isNotEmpty() && t != "mindmap") out += ViewLine.Point(t.replace(Regex("""^[\w-]*[(\[]+|[)\]]+$"""), ""), at)
            t.isEmpty() -> Unit
            t.startsWith("#") -> out += ViewLine.Heading(t.trimStart('#').trim(), at)
            t.startsWith("- [ ]") || t.startsWith("* [ ]") -> out += ViewLine.Task(t.substring(5).trim(), false, at)
            t.startsWith("- [x]", ignoreCase = true) || t.startsWith("* [x]", ignoreCase = true) -> out += ViewLine.Task(t.substring(5).trim(), true, at)
            t.startsWith("- ") || t.startsWith("* ") -> out += ViewLine.Point(t.substring(2).trim(), at)
            Regex("""^\d+[.)]\s""").containsMatchIn(t) -> out += ViewLine.Point(t.replaceFirst(Regex("""^\d+[.)]\s+"""), ""), at)
            t.startsWith("|") -> {
                val cells = t.trim('|').split('|').map { it.trim() }
                if (cells.all { c -> c.isEmpty() || c.all { it == '-' || it == ':' } }) continue
                out += ViewLine.Row(cells.getOrElse(0) { "" }, cells.drop(1).joinToString(" "), at)
            }
            else -> out += ViewLine.Para(t, at)
        }
    }
    // A Cornell table's header row ("Cue | Notes") is the first row: keep it as headings would be.
    return out
}

/** "Add a view" (`f14_note_views_add_a_view`): the built-in views and your own, a check on those the note has. */
@Composable
private fun AddViewDialog(state: NoteViewsState, onDismiss: () -> Unit, onPick: (ViewSpec) -> Unit) {
    val ink = LocalInkColors.current
    val have = state.views.map { it.name }.toSet()
    val specs = remember { state.specs }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("addView"),
        title = { Text(stringResource(R.string.ai_views_add_a_view)) },
        text = {
            Column {
                val builtIn = specs.filterNot { it.isCustom }
                val own = specs.filter { it.isCustom }
                builtIn.forEach { spec -> SpecRow(spec, spec.name in have) { onPick(spec) } }
                if (own.isNotEmpty()) {
                    Text(stringResource(R.string.ai_views_yours), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = Spacing.s3, bottom = Spacing.s1))
                    own.forEach { spec -> SpecRow(spec, spec.name in have) { onPick(spec) } }
                }
                InkButton(
                    stringResource(R.string.ai_views_new),
                    { onDismiss(); state.naming = true },
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.padding(top = Spacing.s3).testTag("viewsNew"),
                )
            }
        },
        confirmButton = { InkButton(stringResource(R.string.close), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
private fun SpecRow(spec: ViewSpec, has: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick).testTag("viewSpec-${spec.name}"),
    ) {
        Text(spec.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        if (has) Icon(painterResource(R.drawable.ic_check), contentDescription = stringResource(R.string.ai_views_has), tint = ink.accent, modifier = Modifier.size(20.dp))
    }
}

/** "New view" (`f14_note_views_new_view`): Name and "What should this view show?", saved as a template. */
@Composable
private fun NewViewDialog(onDismiss: () -> Unit, onSave: (String, String) -> Unit) {
    var name by remember { mutableStateOf("") }
    var instruction by remember { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("newView"),
        title = { Text(stringResource(R.string.ai_views_new_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                InkTextField(name, { name = it }, stringResource(R.string.ai_views_name), modifier = Modifier.fillMaxWidth().testTag("newViewName"))
                InkTextField(instruction, { instruction = it }, stringResource(R.string.ai_views_what), modifier = Modifier.fillMaxWidth().testTag("newViewWhat"), lines = 3, minLines = 3)
                Text(stringResource(R.string.ai_views_template_note), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.ai_views_save),
                { onSave(name.trim(), instruction.trim()) },
                style = InkButtonStyle.Quiet,
                enabled = name.isNotBlank() && instruction.isNotBlank(),
                modifier = Modifier.testTag("newViewSave"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** "Views" in the notebook's title bar (`f14_note_views_key_points`): labelled on a tablet, an icon on a phone; on while open. */
@Composable
fun ViewsBarButton(open: Boolean, compact: Boolean, onClick: () -> Unit) {
    val label = stringResource(R.string.ai_views)
    if (compact) {
        org.inkstead.inkdesign.InkIconButton(
            painterResource(R.drawable.ic_ai),
            label,
            onClick,
            modifier = Modifier.testTag("viewsButton").semantics { selected = open },
        )
    } else {
        InkButton(
            label,
            onClick,
            style = InkButtonStyle.Quiet,
            icon = painterResource(R.drawable.ic_ai),
            modifier = Modifier.testTag("viewsButton").semantics { selected = open },
        )
    }
}
