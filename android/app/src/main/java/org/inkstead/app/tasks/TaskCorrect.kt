// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.RecognizedWordInfo
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField

/*
 * "Correct" under "Read as" (flow 9, Main): the words a handwritten task was read as, each to type
 * again. The core keeps a correction by the word's strokes in the page's text file, so search,
 * Tasks and every device read it, and a new recognition keeps it while that ink is unchanged. The
 * ink on the page stays as it was written. An empty word takes its correction off: the core then
 * keeps the corrected text until the page is read again, so the word's strokes are read on their
 * own first and that reading is put back before the correction goes.
 */

/**
 * Which recognized words make up a checkbox's task, as the core reads them (`tasks/notebook.rs`,
 * `label_of`): the strokes the box names as its label, or the words on its line beside it, up to
 * the next box, each within reach of the one before, on the right (or on the left for
 * right-to-left words). Pure, for tests.
 */
object TaskWords {
    const val MAX_GAP = 120f

    fun sameLine(box: InkRect, r: InkRect): Boolean {
        val pad = maxOf(box.height * 0.5f, 4f)
        val mid = box.y + box.height / 2f
        return r.y - pad <= mid && mid <= r.bottom + pad
    }

    fun isRightToLeft(text: String): Boolean {
        val first = text.firstOrNull { it.isLetter() } ?: return false
        val c = first.code
        return c in 0x0590..0x08FF || c in 0xFB1D..0xFDFF || c in 0xFE70..0xFEFF
    }

    /** The words of the task, in reading order; empty when none are known. */
    fun of(box: InkRect, label: List<String>, otherBoxes: List<InkRect>, words: List<RecognizedWordInfo>): List<RecognizedWordInfo> {
        if (label.isNotEmpty()) {
            val named = words.filter { w -> w.strokes.any { it in label } }.sortedBy { it.rect.x }
            if (named.isNotEmpty()) return if (named.any { isRightToLeft(it.text) }) named.reversed() else named
        }
        val peers = otherBoxes.filter { sameLine(box, it) }
        for (rtl in listOf(false, true)) {
            val stop = peers.map { if (rtl) box.x - it.right else it.x - box.right }.filter { it > 0f }.minOrNull() ?: Float.POSITIVE_INFINITY
            val row = words.filter { sameLine(box, it.rect) }.mapNotNull { w ->
                val d = if (rtl) box.x - w.rect.right else w.rect.x - box.right
                if (d > -2f && d < stop) d to w else null
            }.sortedBy { it.first }
            val first = row.firstOrNull() ?: continue
            if (first.first > MAX_GAP || (rtl && row.none { isRightToLeft(it.second.text) })) continue
            val kept = mutableListOf(first.second)
            for ((a, b) in row.zipWithNext()) {
                val space = if (rtl) a.second.rect.x - b.second.rect.right else b.second.rect.x - a.second.rect.right
                if (space > MAX_GAP) break
                kept += b.second
            }
            return kept
        }
        return emptyList()
    }

    /** The changes to store: each word whose text was changed, with the typed text trimmed (empty takes the correction off). */
    fun changes(words: List<RecognizedWordInfo>, typed: List<String>): List<Pair<List<String>, String>> =
        words.zip(typed).mapNotNull { (word, text) ->
            val clean = text.trim()
            if (clean == word.text) null else word.strokes to clean
        }
}

/** Opens the page of a handwritten task for its words and their corrections. Off the main thread. */
object TaskCorrection {
    private fun page(library: InkLibraryHandle, task: TaskItem): InkPageHandle? {
        if (task.source != "notebook") return null
        val pageId = task.pageId ?: return null
        val item = runCatching { library.item(task.path) }.getOrNull() ?: return null
        if (item.encrypted) return null
        val id = item.notebookId ?: return null
        return runCatching { library.openNotebook(id).openPage(pageId) }.getOrNull()
    }

    /** The words the task was read as. */
    fun words(library: InkLibraryHandle, task: TaskItem): List<RecognizedWordInfo> {
        val objectId = task.objectId ?: return emptyList()
        val handle = page(library, task) ?: return emptyList()
        val objects = CanvasBridge.support.page(handle)?.objects() ?: return emptyList()
        val box = objects.firstOrNull { it.id == objectId } ?: return emptyList()
        val label = (Json.obj(box.json)["label"] as? List<*>)?.filterIsInstance<String>().orEmpty()
        val others = objects.filter { it.kind == ObjectKind.Checkbox && it.id != objectId }.map { it.bounds }
        return TaskWords.of(box.bounds, label, others, handle.recognizedWords())
    }

    /** Stores the corrections; a word left empty loses its correction and reads as recognized again. */
    fun save(library: InkLibraryHandle, task: TaskItem, changes: List<Pair<List<String>, String>>) {
        if (changes.isEmpty()) return
        val handle = checkNotNull(page(library, task)) { "The page could not be opened" }
        for ((strokes, text) in changes) {
            if (text.isEmpty()) {
                val read = runCatching { handle.readStrokes(strokes) }.getOrNull()
                if (!read.isNullOrEmpty()) handle.correctRecognizedWord(strokes, read)
            }
            check(handle.correctRecognizedWord(strokes, text)) { "The word could not be corrected" }
        }
    }
}

/** The dialog of "Correct": a field per word of the task as read. [onDone] gets true when something was stored. */
@Composable
fun TaskCorrectDialog(repository: InkRepository, task: TaskItem, onDone: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var words by remember(task.id) { mutableStateOf<List<RecognizedWordInfo>?>(null) }
    val typed = remember(task.id) { mutableStateListOf<String>() }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf<String?>(null) }
    val failure = stringResource(R.string.kb_action_failed)
    // T3 (Ali 2026-11-27): the ink on top, as written, so the reading can be checked against it.
    val heightPx = with(androidx.compose.ui.platform.LocalDensity.current) { 40.dp.roundToPx() }
    val darkInk = if (ink.surface.luminance() < 0.5f) ink.onSurface.toArgb() else null
    var crop by remember(task.id) { mutableStateOf<TaskInk.Crop?>(null) }
    if (task.source == "notebook") {
        LaunchedEffect(task.id, darkInk) {
            crop = withContext(Dispatchers.IO) { runCatching { TaskInk.crop(repository, task, repository.revision, heightPx, false, darkInk) }.getOrNull() }
        }
    }
    LaunchedEffect(task.id) {
        val found = withContext(Dispatchers.IO) { runCatching { TaskCorrection.words(repository.library, task) }.getOrDefault(emptyList()) }
        typed.clear()
        typed.addAll(found.map { it.text })
        words = found
    }
    InkAlertDialog(
        onDismissRequest = { if (!saving) onDone(false) },
        title = { Text(stringResource(R.string.kb_correct_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                crop?.bitmap?.let { bitmap ->
                    androidx.compose.foundation.Image(
                        bitmap.asImageBitmap(),
                        contentDescription = stringResource(R.string.kb_correct_ink),
                        modifier = Modifier.heightIn(max = 48.dp).testTag("taskCorrectInk"),
                    )
                }
                val list = words
                when {
                    list == null -> CircularProgressIndicator(color = ink.accent)
                    list.isEmpty() -> Text(
                        stringResource(R.string.kb_correct_unknown),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                        modifier = Modifier.testTag("taskCorrectNone"),
                    )
                    else -> {
                        list.indices.forEach { i ->
                            InkTextField(typed.getOrElse(i) { "" }, { if (i < typed.size) typed[i] = it }, if (list.size == 1) stringResource(R.string.kb_correct_read_as) else stringResource(R.string.kb_correct_word, i + 1), modifier = Modifier.fillMaxWidth().testTag("taskCorrectField$i"), keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = if (i == list.size - 1) ImeAction.Done else ImeAction.Next))
                        }
                        // "Was read as “…”." and the design's hint under the fields.
                        Text(
                            stringResource(R.string.kb_correct_was, list.joinToString(" ") { it.text }),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.testTag("taskCorrectWas"),
                        )
                        Text(stringResource(R.string.kb_correct_empty), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
                Text(stringResource(R.string.kb_correct_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                failed?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger) }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.kb_correct_save), {
                    val list = words ?: return@InkButton
                    val changes = TaskWords.changes(list, typed.toList())
                    if (changes.isEmpty()) {
                        onDone(false)
                        return@InkButton
                    }
                    saving = true
                    scope.launch {
                        val ok = withContext(Dispatchers.IO) { runCatching { TaskCorrection.save(repository.library, task, changes) }.isSuccess }
                        saving = false
                        if (ok) onDone(true) else failed = failure
                    }
                }, style = InkButtonStyle.Quiet, enabled = !saving && !words.isNullOrEmpty(), modifier = Modifier.testTag("taskCorrectSave"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), { onDone(false) }, style = InkButtonStyle.Quiet, enabled = !saving) },
    )
}
