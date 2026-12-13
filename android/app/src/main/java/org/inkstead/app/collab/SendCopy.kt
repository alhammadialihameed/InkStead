// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.library.AllNotes
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.ui.Exchange
import org.inkstead.app.ui.ExchangeDialogs
import org.inkstead.app.ui.ExportMenuItems
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenCard

internal fun canSendCopy(item: LibraryItem): Boolean =
    !item.encrypted && ExportFormat.formats(item.kind).isNotEmpty()

@Composable
internal fun SendCopy(repository: InkRepository, exchange: Exchange) {
    var choosing by remember(repository.librarySwitches, repository.encryptionRevision) { mutableStateOf(false) }
    org.inkstead.app.lumen.sync.LumenSyncRow(
        R.drawable.ic_copy, org.inkstead.inkdesign.LumenTileHue.Blue, { choosing = !choosing },
        Modifier.testTag("sendCopy"),
    ) {
        Text(stringResource(if (choosing) R.string.cancel else R.string.lumen_share_copy_pick))
    }
    ExchangeDialogs(exchange)
    if (!choosing) return
    var retry by remember { mutableStateOf(0) }
    val read = repository.overview(retry) {
        AllNotes.collect(SortOrder.Default) { path ->
            listFolder(path, SortOrder.Default).filterNot { it.encrypted }
        }.items.filter(::canSendCopy)
    }
    when {
        read == null -> org.inkstead.inkdesign.InkProgress(stringResource(R.string.library_loading), null)
        read.isFailure -> {
            Text(stringResource(R.string.library_error))
            InkButton(stringResource(R.string.library_retry), { retry++ })
        }
        read.getOrThrow().isEmpty() -> Text(stringResource(R.string.round7_no_copies))
        else -> LumenCard(Modifier.fillMaxWidth()) {
            LazyColumn(Modifier.fillMaxWidth().heightIn(max = 320.dp)) {
                items(read.getOrThrow(), key = { it.path }) { item ->
                    var expanded by remember { mutableStateOf(false) }
                    Box {
                        InkButton(isolate(item.path), { expanded = true }, style = InkButtonStyle.Quiet,
                            modifier = Modifier.testTag("sendCopy-${item.path}"))
                        InkDropdownMenu(expanded, { expanded = false }) {
                            ExportMenuItems(item.kind) { format ->
                                expanded = false
                                exchange.export(item.path, format)
                            }
                        }
                    }
                }
            }
        }
    }
}
