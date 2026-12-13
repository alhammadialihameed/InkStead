// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import java.io.File
import kotlinx.coroutines.*
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkRect
import org.inkstead.app.lumen.whiteboard.BoardExport
import org.inkstead.app.lumen.whiteboard.BoardExportSheet

@Composable
internal fun BoardExportDialog(
    notebook: InkNotebookHandle,
    page: String,
    title: String,
    areas: List<InkRect?>,
    frameNames: List<String?>,
    onNotebook: () -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val lock = AppLockController.of(context)
    if (lock.locked) {
        LaunchedEffect(Unit) { onClose() }
        return
    }
    val scope = rememberCoroutineScope()
    var pending by remember { mutableStateOf<BoardExport?>(null) }
    var failed by remember { mutableStateOf(false) }
    val name = title.ifBlank { "Board" }.replace(Regex("[\\\\/:*?\"<>|]"), "_").take(60)

    fun export(choice: BoardExport, destination: Uri?) {
        scope.launch {
            try {
                val file = withContext(Dispatchers.IO) {
                    val bytes = notebook.exportWhiteboard(page, choice.area, choice.paper, choice.format)
                    ensureActive()
                    check(!lock.locked)
                    if (destination == null) {
                        val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
                        File(dir, "$name.${choice.format}").apply { writeBytes(bytes) }
                    } else {
                        checkNotNull(context.contentResolver.openOutputStream(destination, "wt")).use { it.write(bytes) }
                        null
                    }
                }
                if (!lock.locked && (file == null || shareFile(context, file, choice.mime))) onClose()
                else failed = true
            } catch (cancel: CancellationException) {
                throw cancel
            } catch (_: Exception) {
                failed = true
            } finally {
                pending = null
            }
        }
    }

    val picked: (Uri?) -> Unit = { uri ->
        val choice = pending
        if (uri != null && choice != null && !lock.locked) export(choice, uri) else pending = null
    }
    val pdf = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/pdf"), picked)
    val png = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("image/png"), picked)
    BoardExportSheet(areas, pending != null, failed, onExport = { choice, save ->
        failed = false
        pending = choice
        if (save) {
            try {
                (if (choice.png) png else pdf).launch("$name.${choice.format}")
            } catch (_: Exception) {
                pending = null
                failed = true
            }
        } else export(choice, null)
    }, onNotebook, onClose, frameNames)
}
