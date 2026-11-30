// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.app.reader.WebClipper
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckboxRow
import org.inkstead.inkdesign.InkChoice
import org.inkstead.inkdesign.InkChoiceCards
import org.inkstead.inkdesign.InkTextField

// DOC-16 (design f4-m12 "Save a web page", "Web page as a note", "Refresh from the web"), as Apple #866 and HarmonyOS
// #885: a web page kept as a Markdown note. The core fetches the page once, as an anonymous visitor (no cookies, no
// logins), keeps its readable part with its pictures and writes `source:`, `site:` and `saved:` at the top. "Save as
// PDF" stays DOC-12's (WebClipper).
//
// The page is fetched only on the person's own Save or Refresh (or, for a link kept while offline, once the app is
// back); never on the app's own initiative.

/** How a web page is kept: as a note or as a PDF. "Remember my choice" is a device setting. */
enum class WebSaveChoice {
    Note,
    Pdf,
    ;

    companion object {
        private const val PREFS = "inkstead.web"
        private const val KEY = "web.saveAs"

        /** The choice kept with "Remember my choice"; null when the sheet asks each time. */
        fun remembered(context: Context): WebSaveChoice? =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)?.let { v -> entries.firstOrNull { it.name == v } }

        fun remember(context: Context, choice: WebSaveChoice?) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().apply {
                if (choice == null) remove(KEY) else putString(KEY, choice.name)
            }.apply()
        }
    }
}

/** The words and checks of a web note. Pure, for the tests. */
object WebNoteText {
    /** A note saved from the web: its properties name the page it came from. */
    fun isWebNote(text: String): Boolean =
        source(text)?.let { it.startsWith("http://") || it.startsWith("https://") || it.contains('.') } ?: false

    /** The `source:` property. */
    fun source(text: String): String? = property("source", text)

    /** The `saved:` property, as the core wrote it (`2026-11-16`). */
    fun saved(text: String): String? = property("saved", text)

    private fun property(name: String, text: String): String? {
        val lines = text.replace("\r\n", "\n").split('\n')
        if (lines.firstOrNull()?.trim() != "---") return null
        for (line in lines.drop(1)) {
            val t = line.trim()
            if (t == "---" || t == "...") return null
            if (!t.startsWith("$name:")) continue
            return t.removePrefix("$name:").trim().trim('"', '\'')
        }
        return null
    }

    /** The paragraphs that differ but aren't listed: the core lists at most 100 ("And 20 more paragraphs."). */
    fun unlisted(differ: Int, listed: Int): Int = maxOf(0, differ - listed)

    /** Why saving as a note failed: the core's errors start with `no-readable-part` or `network:`. */
    sealed interface Failure {
        /** Mostly script or pictures: offer Save as PDF. */
        data object NoReadablePart : Failure

        /** No connection: the link is kept and saved once online. */
        data object Offline : Failure

        data class Other(val message: String) : Failure
    }

    fun failure(message: String): Failure = when {
        "no-readable-part" in message -> Failure.NoReadablePart
        "network" in message -> Failure.Offline
        else -> Failure.Other(message)
    }

    /** The address as the design shows it: no scheme, no `www.`. */
    fun shown(address: String): String {
        var text = address.trim()
        for (prefix in listOf("https://", "http://")) if (text.lowercase().startsWith(prefix)) text = text.substring(prefix.length)
        if (text.lowercase().startsWith("www.")) text = text.substring(4)
        return text
    }

    /** A web address to fetch, `https://` added when typed without; null when it isn't one. */
    fun normalized(address: String): String? {
        val t = address.trim()
        if (t.isEmpty() || t.any { it.isWhitespace() }) return null
        val withScheme = if (t.startsWith("http://", true) || t.startsWith("https://", true)) t else "https://$t"
        val host = runCatching { java.net.URI(withScheme).host }.getOrNull() ?: return null
        return withScheme.takeIf { host.contains('.') && !host.startsWith('.') && !host.endsWith('.') }
    }

    /** The first web address in shared text (a link, or a sentence with one). */
    fun linkIn(text: String): String? =
        Regex("""https?://\S+""").find(text)?.value?.trimEnd('.', ',', ')', '"', '\'')
}

/** Saving and refreshing through the core, off the main thread. */
object WebNoteSaver {
    private fun webFolder(repository: InkRepository): String {
        val lib = repository.library
        val exists = runCatching { lib.item(DocFiles.WEB_FOLDER).kind == ItemKind.Folder }.getOrDefault(false)
        if (!exists) runCatching { lib.createFolder("", DocFiles.WEB_FOLDER) }
        return DocFiles.WEB_FOLDER
    }

    /** Save as note: the readable part as a Markdown note in the Web folder. */
    suspend fun saveAsNote(repository: InkRepository, url: String): LibraryItem = withContext(Dispatchers.IO) {
        val saved = DocumentBridge.documents.saveWebNote(repository.library, url, webFolder(repository))
        repository.library.item(saved.path)
    }

    /** No connection: keeps the link to save once the device is online again. */
    suspend fun keepForLater(repository: InkRepository, url: String) = withContext(Dispatchers.IO) {
        runCatching { DocumentBridge.documents.queueWebPage(repository.library, url, webFolder(repository)) }
    }

    /** Back online: saves the links kept while offline (the person asked for each). Returns how many were saved. */
    suspend fun savePending(repository: InkRepository): Int = withContext(Dispatchers.IO) {
        runCatching { DocumentBridge.documents.savePendingWebPages(repository.library).size }.getOrDefault(0)
    }

    /** "Refresh from the web": the note's text with the page's changes merged in, to show before applying. */
    suspend fun merged(repository: InkRepository, path: String): WebRefreshResult = withContext(Dispatchers.IO) {
        DocumentBridge.documents.mergeWebNote(repository.library, path)
    }
}

/**
 * "Save this web page" asked from New › Web page (no address) or by a link shared from another app (its address).
 * The app frame shows the sheet ([WebPageSheetHost]).
 */
object WebPageAsk {
    /** The sheet's address: "" for a typed one, null while no sheet is asked for. */
    var address by mutableStateOf<String?>(null)
        private set

    fun open(address: String = "") {
        this.address = address
    }

    fun close() {
        address = null
    }
}

/**
 * "Save this web page" (f4-m12 "Save a web page"): the address (typed, or shown when it came from another app), then
 * Save as note or Save as PDF, and Remember my choice. The page is fetched only on Save. A page with no readable part
 * switches to Save as PDF and says so; with no connection the link is kept for later.
 */
@Composable
fun WebPageSheet(
    repository: InkRepository,
    address: String,
    onDismiss: () -> Unit,
    onSaved: (LibraryItem) -> Unit,
    onMessage: (String) -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val given = address.isNotEmpty()
    var typed by remember { mutableStateOf("") }
    var choice by remember { mutableStateOf(WebSaveChoice.remembered(context) ?: WebSaveChoice.Note) }
    var remember by remember { mutableStateOf(WebSaveChoice.remembered(context) != null) }
    var saving by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    // Also save as a Markdown note (owner-kept rows, flow 4): with Save as PDF, the readable text as a note too.
    var alsoNote by remember { mutableStateOf(false) }
    val target = if (given) address else typed
    val url = WebNoteText.normalized(target)
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { if (!given) runCatching { focus.requestFocus() } }
    val noReadable = stringResource(R.string.web_no_readable_part)
    val offline = stringResource(R.string.web_offline_kept)
    val failed = stringResource(R.string.web_failed)

    fun save() {
        val page = url ?: return
        if (saving) return
        WebSaveChoice.remember(context, if (remember) choice else null)
        saving = true
        failure = null
        scope.launch {
            val result = runCatching {
                when (choice) {
                    WebSaveChoice.Note -> WebNoteSaver.saveAsNote(repository, page)
                    // "Keeps how the page looks": the full page, DOC-12's route.
                    WebSaveChoice.Pdf -> {
                        val note: (suspend () -> Unit)? = if (alsoNote) ({ WebNoteSaver.saveAsNote(repository, page) }) else null
                        savePdfAndNote({ WebClipper.save(context, repository, page) }, note)
                    }
                }
            }
            saving = false
            result.onSuccess { onSaved(it) }.onFailure { e ->
                when (WebNoteText.failure(e.message.orEmpty())) {
                    WebNoteText.Failure.NoReadablePart -> if (choice == WebSaveChoice.Note) {
                        // Mostly script or pictures: the PDF keeps it.
                        choice = WebSaveChoice.Pdf
                        failure = noReadable
                    } else {
                        failure = failed
                    }
                    WebNoteText.Failure.Offline -> if (choice == WebSaveChoice.Note) {
                        WebNoteSaver.keepForLater(repository, page)
                        onMessage(offline)
                        onDismiss()
                    } else {
                        failure = failed
                    }
                    is WebNoteText.Failure.Other -> failure = failed
                }
            }
        }
    }

    ReaderSheetOrDialog(onDismiss = { if (!saving) onDismiss() }, tag = "webPageSheet") {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6).verticalScroll(rememberScrollState()),
        ) {
            Text(stringResource(R.string.web_sheet_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.semantics { heading() })
            if (given) {
                // An address reads left to right in any app language.
                androidx.compose.runtime.CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    Text(WebNoteText.shown(address), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.testTag("webAddress"))
                }
            } else {
                InkTextField(
                    value = typed,
                    onValueChange = {
                        typed = it
                        failure = null
                    },
                    label = stringResource(R.string.web_address),
                    placeholder = "https://",
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go, autoCorrectEnabled = false),
                    keyboardActions = KeyboardActions(onGo = { save() }),
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("webAddress"),
                )
            }
            InkChoiceCards(
                choices = listOf(
                    InkChoice(stringResource(R.string.web_as_note), stringResource(R.string.web_as_note_line)),
                    InkChoice(stringResource(R.string.web_as_pdf), stringResource(R.string.web_as_pdf_line)),
                ),
                selected = choice.ordinal,
                onSelect = { choice = WebSaveChoice.entries[it] },
                modifier = Modifier.testTag("webChoice"),
            )
            if (choice == WebSaveChoice.Pdf) {
                InkCheckboxRow(stringResource(R.string.web_also_note), alsoNote, { alsoNote = it }, modifier = Modifier.testTag("webAlsoNote"))
            }
            InkCheckboxRow(stringResource(R.string.web_remember), remember, { remember = it }, modifier = Modifier.testTag("webRemember"))
            Text(stringResource(R.string.web_no_cookies), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            failure?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger, modifier = Modifier.testTag("webFailure")) }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                if (saving) CircularProgressIndicator(modifier = Modifier.padding(end = Spacing.s2).heightIn(max = 24.dp), strokeWidth = 2.dp, color = ink.accent)
                InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, enabled = !saving, modifier = Modifier.testTag("webCancel"))
                InkButton(stringResource(R.string.web_save), { save() }, enabled = url != null && !saving, modifier = Modifier.testTag("webSave"))
            }
        }
    }
}

/** The PDF from [pdf], then [note] as a second copy: the PDF is kept even when the page has no readable part. */
internal suspend fun <T> savePdfAndNote(pdf: suspend () -> T, note: (suspend () -> Unit)?): T {
    val saved = pdf()
    if (note != null) runCatching { note() }
    return saved
}

/** Under a web note (f4-m12 "Web page as a note"): "Refresh from the web" and how the page was kept. */
@Composable
fun WebNoteRefreshBar(refreshing: Boolean, onRefresh: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            InkButton(stringResource(R.string.web_refresh), onRefresh, style = InkButtonStyle.Secondary, enabled = !refreshing, modifier = Modifier.testTag("webRefresh"))
            if (refreshing) CircularProgressIndicator(modifier = Modifier.heightIn(max = 24.dp), strokeWidth = 2.dp, color = ink.accent)
        }
        Text(stringResource(R.string.web_saved_as_text), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** "The page changed" (f4-m12 "Refresh from the web"): what differs, Keep mine or Update the note. */
@Composable
fun WebNoteChangesSheet(savedOn: String?, refresh: WebRefreshResult, onKeep: () -> Unit, onUpdate: () -> Unit) {
    val ink = LocalInkColors.current
    val savedLabel = stringResource(R.string.web_saved_a11y)
    val nowLabel = stringResource(R.string.web_now_a11y)
    ReaderSheetOrDialog(onDismiss = onKeep, tag = "webChanges") {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6),
        ) {
            Text(stringResource(R.string.web_changed_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.semantics { heading() })
            val count = refresh.paragraphsDiffer
            Text(
                if (savedOn != null) {
                    pluralStringResource(R.plurals.web_differ_on, count, count, savedOn)
                } else {
                    pluralStringResource(R.plurals.web_differ, count, count)
                },
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurface,
            )
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
                refresh.changes.forEach { change ->
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                        if (change.removed.isNotEmpty()) {
                            Text("− " + change.removed, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.semantics { contentDescription = "$savedLabel ${change.removed}" })
                        }
                        if (change.added.isNotEmpty()) {
                            Text("+ " + change.added, style = MaterialTheme.typography.bodySmall, color = ink.success, modifier = Modifier.semantics { contentDescription = "$nowLabel ${change.added}" })
                        }
                    }
                }
                // The core lists at most 100; the rest are counted.
                val more = WebNoteText.unlisted(count, refresh.changes.size)
                if (more > 0) {
                    Text(pluralStringResource(R.plurals.web_more, more, more), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.testTag("webChangesMore"))
                }
            }
            Text(stringResource(R.string.web_stays), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), modifier = Modifier.fillMaxWidth()) {
                InkButton(stringResource(R.string.web_keep_mine), onKeep, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("webKeepMine"))
                InkButton(stringResource(R.string.web_update_note), onUpdate, modifier = Modifier.testTag("webUpdateNote"))
            }
        }
    }
}
