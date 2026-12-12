// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import java.io.Writer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R

/** Keep exactly the rows the person saw when opening the picker, even if the library changes. */
internal class BaseCsv(
    private val titles: List<String>,
    private val visible: List<Int>,
    private val rows: List<BaseRow>,
) {
    fun writeTo(out: Writer) {
        fun record(cells: List<String>, header: Boolean = false) {
            visible.forEachIndexed { index, column ->
                if (index > 0) out.write(",")
                val raw = cells.getOrNull(column).orEmpty()
                val value = if (header) raw else cellText(raw)
                out.write("\"")
                // Quoting alone does not stop spreadsheets evaluating an imported formula.
                val start = value.firstOrNull { !it.isWhitespace() && it != '\uFEFF' }
                if (start != null && start in "=+-@") out.write("'")
                out.write(value.replace("\"", "\"\""))
                out.write("\"")
            }
            out.write("\r\n")
        }
        record(titles, header = true)
        rows.forEach { record(it.cells) }
    }
}

@Composable
internal fun CsvAction(enabled: Boolean, snapshot: () -> BaseCsv) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pending by remember { mutableStateOf<BaseCsv?>(null) }
    var writing by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        val csv = pending
        pending = null
        if (uri != null) {
            writing = true
            scope.launch {
                failure = runCatching {
                    withContext(Dispatchers.IO) {
                        val data = checkNotNull(csv)
                        checkNotNull(context.contentResolver.openOutputStream(uri, "wt"))
                            .bufferedWriter(Charsets.UTF_8).use(data::writeTo)
                    }
                }.isFailure
                writing = false
            }
        }
    }
    KbIconButton(R.drawable.ic_kb_export, stringResource(R.string.lk_csv), enabled = enabled && !writing && pending == null, tag = "baseCsv") {
        pending = snapshot()
        runCatching { picker.launch("Inkstead.csv") }.onFailure { pending = null; failure = true }
    }
    if (failure) org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = { failure = false },
        title = { androidx.compose.material3.Text(stringResource(R.string.lk_csv_error)) },
        confirmButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.close), { failure = false }) },
    )
}
