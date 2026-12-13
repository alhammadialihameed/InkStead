// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.extras

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.material3.DropdownMenuItem
import org.inkstead.app.design.InkDropdownMenu
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.TrashEntry
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.formatDate
import org.inkstead.app.ui.iconFor
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.lumenCard

internal val extrasOn: Boolean
    @Composable get() = LocalAppSettings.current?.lumen?.extrasEnabled == true

internal fun trashDetail(folder: String, date: String, remaining: String): String =
    listOf(folder, date, remaining).joinToString(" · ") { "\u2068$it\u2069" }

@Composable
internal fun LumenTrash(
    entries: List<TrashEntry>,
    modifier: Modifier,
    onRestore: (TrashEntry) -> Unit,
    onRequestDelete: (TrashEntry) -> Unit,
    onRequestEmpty: () -> Unit,
    onRestoreAll: () -> Unit,
) {
    if (org.inkstead.app.design.LocalAppLocked.current) return
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val tablet = LocalConfiguration.current.screenWidthDp >= 600
    var menu by remember { mutableStateOf(false) }
    LumenPage(
        stringResource(R.string.trash), null, "", modifier.testTag("trash"),
        actions = {
            if (entries.any { !it.locked }) Box {
                InkIconButton(
                    painterResource(R.drawable.ic_more), stringResource(R.string.more),
                    { menu = true }, Modifier.testTag("trashMenu"),
                )
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.trash_restore_all)) },
                        onClick = { menu = false; onRestoreAll() }, modifier = Modifier.testTag("restoreAll"),
                    )
                }
            }
        },
    ) {
        LazyColumn(
            Modifier.fillMaxWidth().testTag("lumenTrash"),
            contentPadding = PaddingValues(horizontal = if (tablet) 32.dp else 16.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            item {
                Column(Modifier.padding(bottom = 14.dp).testTag("trashRetention")) {
                    Text(stringResource(R.string.lumen_trash_retention), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                }
            }
            itemsIndexed(entries, key = { _, entry -> entry.id }) { index, entry ->
                val title = if (entry.locked) stringResource(R.string.enc_value_locked) else entry.name
                Row(
                    Modifier.fillMaxWidth().lumenSegment(index, entries.size).heightIn(min = 64.dp)
                        .padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp)
                        .testTag(if (entry.locked) "trash-private" else "trash-$title"),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val icon = if (entry.locked) R.drawable.ic_lock else iconFor(entry.kind, title)
                    Icon(painterResource(icon), contentDescription = null, modifier = Modifier.padding(horizontal = 8.dp).size(24.dp), tint = ink.onSurface)
                    Column(Modifier.weight(1f).padding(start = 16.dp, end = 4.dp)) {
                        Text(
                            title, if (entry.locked) Modifier.testTag("trashLocked") else Modifier,
                            style = MaterialTheme.typography.bodyLarge, color = ink.onSurface,
                            maxLines = 2, overflow = TextOverflow.Ellipsis,
                        )
                        if (!entry.locked) Text(
                            trashDetail(
                                entry.originalParent.ifBlank { folderLabel(context, entry.originalParent) },
                                stringResource(R.string.trashed_on, formatDate(context, entry.trashedMs)),
                                pluralStringResource(R.plurals.days_left, entry.daysLeft, entry.daysLeft),
                            ),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                        )
                    }
                    val name = "\u2068${title}\u2069"
                    if (!entry.locked) InkIconButton(
                        painterResource(R.drawable.ic_lumen_restore), stringResource(R.string.restore) + ", " + name,
                        { onRestore(entry) }, modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp).testTag("restore"), tint = ink.onSurface,
                    )
                    InkIconButton(
                        painterResource(R.drawable.ic_lumen_delete), stringResource(R.string.delete_permanently) + ", " + name,
                        { onRequestDelete(entry) }, modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp).testTag("deletePermanently"), tint = ink.onSurface,
                    )
                }
            }
            item {
                TonalAction(
                    stringResource(R.string.lumen_trash_empty), onRequestEmpty,
                    Modifier.padding(top = 18.dp).testTag("emptyTrash"), R.drawable.ic_trash,
                )
            }
        }
    }
}

@Composable
internal fun ExtrasNotice(message: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        modifier.fillMaxWidth().lumenCard().padding(16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(R.drawable.ic_alert), contentDescription = null, tint = ink.danger)
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
    }
}

@Composable
internal fun CrashMark() {
    Icon(painterResource(R.drawable.ic_callout_bug), contentDescription = null, tint = LocalInkColors.current.danger)
}

@Composable
internal fun RecoveryTitle() {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.accent)
        Text(stringResource(R.string.enc_forgot), style = MaterialTheme.typography.titleLarge, color = ink.onSurface,
            modifier = Modifier.semantics { heading() })
    }
}

@Composable
internal fun OfflineGuide(news: Boolean) {
    val ink = LocalInkColors.current
    val knowledge = org.inkstead.app.lumen.knowledge.knowledgeOn
    val sections = if (news) buildList {
        add(R.string.lk_help to R.string.lk_new_help)
        add(R.string.trash to R.string.lk_new_trash)
        if (knowledge) {
            add(R.string.lumen_area_knowledge to R.string.lk_new_home)
            add(R.string.graph to R.string.lk_new_graph)
            add(R.string.lk_csv to R.string.lk_new_csv)
        }
    } else listOf(
        R.string.backlinks to R.string.lk_tip_link,
        R.string.tags to R.string.lk_tip_tag,
        R.string.search to R.string.lk_tip_search,
        R.string.trash to R.string.lk_tip_trash,
    )
    LumenCanvas(Modifier.fillMaxSize().testTag(if (news) "knowledgeNews" else "knowledgeHelp")) {
        LazyColumn(
            Modifier.align(Alignment.TopCenter).widthIn(max = 720.dp).fillMaxWidth(),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (news) item {
                Text("Inkstead \u2068${org.inkstead.app.BuildConfig.VERSION_NAME}\u2069",
                    style = MaterialTheme.typography.titleLarge, color = ink.accent, modifier = Modifier.semantics { heading() })
            }
            itemsIndexed(sections) { _, (title, body) ->
                Column(Modifier.fillMaxWidth().lumenCard().padding(18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(title), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface,
                        modifier = Modifier.semantics { heading() })
                    Text(stringResource(body), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}
