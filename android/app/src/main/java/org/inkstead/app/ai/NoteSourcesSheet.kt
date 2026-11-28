// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIcon
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkListRow
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.InkTextField

/** One row of the Sources sheet: pages and pictures are grouped, a web page has [web] for its Remove. */
internal data class SourceRow(val key: String, val title: String, val sub: String?, val web: NoteSource? = null)

/**
 * "Note views: sources" (flow 14, board f14-ask): what the note's views read, grouped as the design shows them, then
 * "Add a web page". A web page is fetched once, only after the person typed or pasted its address and tapped Add (that
 * Add is the consent), on Dispatchers.IO; it is kept as text only. A saved web page can be removed (to the trash), with
 * Undo in the editor's toast ([show]).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NoteSourcesSheet(
    service: AiService,
    library: InkLibraryHandle,
    notePath: String,
    onDismiss: () -> Unit,
    show: (String, Pair<String, () -> Unit>?) -> Unit,
    undoScope: CoroutineScope = rememberCoroutineScope(),
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var sources by remember { mutableStateOf<List<NoteSource>?>(null) }
    var url by rememberSaveable { mutableStateOf("") }
    var adding by remember { mutableStateOf(false) }
    var addError by remember { mutableStateOf<String?>(null) }

    suspend fun reload() {
        sources = withContext(Dispatchers.IO) { runCatching { service.noteSources(notePath) }.getOrDefault(emptyList()) }
    }
    LaunchedEffect(notePath) { reload() }

    fun add() {
        val typed = url.trim()
        if (typed.isEmpty() || adding) return
        val address = if ("://" in typed) typed else "https://$typed"
        adding = true
        addError = null
        scope.launch {
            try {
                // Blocking up to 30 s in the core: never on the main thread.
                withContext(Dispatchers.IO) { service.addWebSource(notePath, address) }
                url = ""
                reload()
            } catch (e: RuntimeException) {
                addError = uiResources.getString(
                    if (e.message.orEmpty().contains("no-readable-part")) R.string.ai_sources_unreadable else R.string.ai_sources_unreachable,
                )
            } finally {
                adding = false
            }
        }
    }

    fun remove(source: NoteSource) {
        scope.launch {
            val removed = withContext(Dispatchers.IO) { runCatching { service.removeSource(notePath, source.id) }.isSuccess }
            if (!removed) {
                show(uiResources.getString(R.string.toast_edit_failed), null)
                return@launch
            }
            reload()
            show(
                uiResources.getString(R.string.ai_sources_removed),
                uiResources.getString(R.string.undo) to {
                    undoScope.launch {
                        withContext(Dispatchers.IO) { runCatching { restoreFromTrash(library, source.path) } }
                        reload()
                    }
                    Unit
                },
            )
        }
    }

    InkBottomSheet(onDismissRequest = onDismiss) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4).verticalScroll(rememberScrollState()).testTag("noteSources"),
        ) {
            Text(stringResource(R.string.ai_sources), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
            sourceRows(sources.orEmpty()).forEach { row ->
                InkListRow(
                    row.title,
                    meta = row.sub,
                    modifier = Modifier.testTag("source-${row.key}"),
                    trailing = if (row.web != null) {
                        { WebSourceMenu { remove(row.web) } }
                    } else {
                        null
                    },
                )
            }
            Text(
                stringResource(R.string.ai_sources_add_web),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(top = Spacing.s3),
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(
                    url,
                    { url = it; addError = null },
                    stringResource(R.string.ai_sources_add_web),
                    modifier = Modifier.weight(1f).testTag("sourceUrl"),
                    placeholder = stringResource(R.string.ai_sources_web_hint),
                    error = addError,
                    enabled = !adding,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions(onGo = { add() }),
                )
                InkButton(
                    stringResource(R.string.ai_sources_add),
                    { add() },
                    style = InkButtonStyle.Secondary,
                    enabled = url.isNotBlank() && !adding,
                    modifier = Modifier.testTag("sourceAdd"),
                )
            }
            Text(stringResource(R.string.ai_sources_footnote), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** A saved web page's More: "Remove source". */
@Composable
private fun WebSourceMenu(onRemove: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        InkIconButton(InkIcon.More, stringResource(R.string.more), { open = true })
        InkListMenu(
            open,
            { open = false },
            listOf(InkMenuItem.Action(stringResource(R.string.ai_sources_remove), { open = false; onRemove() }, danger = true)),
        )
    }
}

/**
 * The design's rows: "Pages 1–3" for the notebook's pages, the note or PDF, one row per recording, "2 pictures" for all
 * pictures, then one row per saved web page ("Pendulum · en.wikipedia.org").
 */
@Composable
private fun sourceRows(all: List<NoteSource>): List<SourceRow> {
    val rows = mutableListOf<SourceRow>()
    val pages = all.count { it.kind == "page" }
    if (pages == 1) rows += SourceRow("pages", stringResource(R.string.ai_sources_page, 1), stringResource(R.string.ai_sources_pages_sub))
    if (pages > 1) rows += SourceRow("pages", stringResource(R.string.ai_sources_pages, 1, pages), stringResource(R.string.ai_sources_pages_sub))
    all.filter { it.kind == "note" || it.kind == "pdf" }.forEach { rows += SourceRow(it.id, it.title, null) }
    val recordingSub = stringResource(R.string.ai_sources_recording_sub)
    all.filter { it.kind == "recording" }.forEach { rows += SourceRow(it.id, it.title, recordingSub) }
    val pictures = all.count { it.kind == "picture" }
    if (pictures > 0) {
        rows += SourceRow("pictures", pluralStringResource(R.plurals.ai_sources_pictures, pictures, pictures), stringResource(R.string.ai_sources_pictures_sub))
    }
    val webSub = stringResource(R.string.ai_sources_web_sub)
    all.filter { it.isWeb }.forEach { w ->
        val host = hostOf(w.url)
        rows += SourceRow(w.id, if (host != null) "${w.title} · $host" else w.title, webSub, web = w)
    }
    return rows
}

internal fun hostOf(url: String?): String? =
    url?.let { runCatching { java.net.URI(it).host }.getOrNull() }?.removePrefix("www.")?.takeIf { it.isNotBlank() }

/** Undo of Remove source: the newest trashed item with the web page's file name goes back. */
private fun restoreFromTrash(library: InkLibraryHandle, path: String) {
    val file = path.substringAfterLast('/')
    val stem = file.removeSuffix(".age").removeSuffix(".md")
    val entry = library.listTrash().filter { it.name == file || it.name == stem }.maxByOrNull { it.trashedMs } ?: return
    library.restoreTrash(entry.id)
}
