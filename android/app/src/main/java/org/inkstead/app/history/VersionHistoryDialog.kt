// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.inkdesign.InkFilterChip
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LibraryItem
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField

/** Version history of a note. */
@Composable
fun VersionHistoryDialog(
    history: HistoryApi,
    path: String,
    onRestored: (NoteVersion) -> Unit,
    onClose: () -> Unit,
    onCopied: ((LibraryItem) -> Unit)? = null,
    initialVersion: String? = null,
) = VersionHistoryDialog(NoteVersionSource(history, path), onRestored, onClose, onCopied, initialVersion)

/**
 * Version history of a note, a notebook or a PDF (ORG-12): a timeline grouped by day, a read-only
 * preview with "Show changes", and "Restore this version". A notebook's timeline holds the
 * versions of all its pages, a document's those of its annotations and ink. At 840dp and wider
 * the timeline and the preview sit side by side; narrower, the preview replaces the timeline
 * until Back.
 */
@Composable
fun VersionHistoryDialog(
    source: VersionSource,
    onRestored: (NoteVersion) -> Unit,
    onClose: () -> Unit,
    onCopied: ((LibraryItem) -> Unit)? = null,
    initialVersion: String? = null,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var versions by remember { mutableStateOf<List<NoteVersion>?>(null) }
    var selected by remember { mutableStateOf(initialVersion) }
    var failure by remember { mutableStateOf<String?>(null) }
    var reload by remember { mutableIntStateOf(0) }

    LaunchedEffect(reload) {
        val loaded = withContext(Dispatchers.IO) { runCatching { source.versions() } }
        loaded.onSuccess { versions = it }.onFailure { failure = it.message.orEmpty() }
    }

    InkDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surface,
            shape = RoundedCornerShape(24.dp),
            shadowElevation = 8.dp,
            modifier = Modifier
                .widthIn(max = 1120.dp)
                .fillMaxWidth(0.94f)
                .fillMaxHeight(0.9f)
                .testTag("versionHistory"),
        ) {
            BoxWithConstraints {
                val wide = maxWidth >= 720.dp
                val list = versions
                if (wide && selected == null && !list.isNullOrEmpty()) selected = list.first().id
                val current = list?.firstOrNull { it.id == selected }
                val newest = current != null && list.first { it.part == current.part }.id == current.id
                Column(Modifier.fillMaxSize()) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s2, end = Spacing.s2, top = Spacing.s2),
                    ) {
                        if (!wide && current != null) {
                            InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), { selected = null }, modifier = Modifier.testTag("historyBack"), tint = ink.onSurface)
                        }
                        Text(
                            stringResource(R.string.history_title),
                            style = MaterialTheme.typography.titleLarge,
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s3),
                        )
                        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier.testTag("historyClose"), tint = ink.onSurface)
                    }
                    HorizontalDivider(color = ink.outline)
                    when {
                        list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                        list.isEmpty() -> EmptyHistory(source.kind)
                        wide -> Row(Modifier.fillMaxSize()) {
                            Timeline(list, selected, { selected = it }, Modifier.width(320.dp).fillMaxHeight())
                            Spacer(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                            if (current != null) {
                                Preview(source, current, newest, Modifier.weight(1f), onRestore = {
                                    scope.launch {
                                        val done = withContext(Dispatchers.IO) { runCatching { source.restore(current) } }
                                        done.onSuccess { onRestored(current) }.onFailure { failure = it.message.orEmpty() }
                                    }
                                }, onCopy = if (source.canCopy && onCopied != null) {
                                    {
                                        scope.launch {
                                            val done = withContext(Dispatchers.IO) { runCatching { source.copy(current) } }
                                            done.onSuccess { onCopied(it) }.onFailure { failure = it.message.orEmpty() }
                                        }
                                    }
                                } else {
                                    null
                                }, onName = { name ->
                                    scope.launch {
                                        withContext(Dispatchers.IO) { runCatching { source.name(current, name) } }
                                        reload++
                                    }
                                })
                            } else {
                                Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                                    Text(stringResource(R.string.history_choose), color = ink.onSurfaceMuted)
                                }
                            }
                        }
                        current != null -> Preview(source, current, newest, Modifier.fillMaxSize(), onRestore = {
                            scope.launch {
                                val done = withContext(Dispatchers.IO) { runCatching { source.restore(current) } }
                                done.onSuccess { onRestored(current) }.onFailure { failure = it.message.orEmpty() }
                            }
                        }, onCopy = if (source.canCopy && onCopied != null) {
                            {
                                scope.launch {
                                    val done = withContext(Dispatchers.IO) { runCatching { source.copy(current) } }
                                    done.onSuccess { onCopied(it) }.onFailure { failure = it.message.orEmpty() }
                                }
                            }
                        } else {
                            null
                        }, onName = { name ->
                            scope.launch {
                                withContext(Dispatchers.IO) { runCatching { source.name(current, name) } }
                                reload++
                            }
                        })
                        else -> Timeline(list, null, { selected = it }, Modifier.fillMaxSize())
                    }
                }
            }
        }
    }
    failure?.let { message ->
        InkAlertDialog(
            onDismissRequest = { failure = null },
            title = { Text(stringResource(R.string.history_failed)) },
            text = { Text(message) },
            confirmButton = { InkButton(stringResource(android.R.string.ok), { failure = null }, style = InkButtonStyle.Quiet) },
        )
    }
}

@Composable
private fun EmptyHistory(kind: VersionSourceKind) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterVertically),
        modifier = Modifier.fillMaxSize().padding(Spacing.s8).testTag("historyEmpty"),
    ) {
        Text(stringResource(R.string.history_empty), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
        val hint = when (kind) {
            VersionSourceKind.NOTE -> R.string.history_empty_hint
            VersionSourceKind.NOTEBOOK -> R.string.history_empty_hint_notebook
            VersionSourceKind.DOCUMENT -> R.string.history_empty_hint_document
        }
        Text(stringResource(hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    }
}

private fun locale(config: android.content.res.Configuration): Locale = config.locales[0] ?: Locale.getDefault()

@Composable
private fun dayLabel(day: LocalDate): String {
    val today = LocalDate.now()
    val locale = locale(LocalConfiguration.current)
    return when {
        day == today -> stringResource(R.string.history_today)
        day == today.minusDays(1) -> stringResource(R.string.history_yesterday)
        day.year == today.year -> DateTimeFormatter.ofPattern("EEEE d MMMM", locale).format(day)
        else -> DateTimeFormatter.ofPattern("d MMMM yyyy", locale).format(day)
    }
}

@Composable
fun versionTime(ms: Long, style: FormatStyle = FormatStyle.SHORT): String =
    DateTimeFormatter.ofLocalizedTime(style).withLocale(locale(LocalConfiguration.current))
        .format(Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()))

/** Day, month and time, for "Restored from" and the restore message. */
fun versionMoment(ms: Long, locale: Locale): String =
    DateTimeFormatter.ofPattern("d MMM, HH:mm", locale).format(Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()))

@Composable
private fun reasonText(version: NoteVersion): String = when (version.reason) {
    VersionReason.FIRST -> stringResource(R.string.history_first)
    VersionReason.EDITED -> stringResource(R.string.history_edited)
    VersionReason.BEFORE_CHANGE -> stringResource(R.string.history_before_change)
    VersionReason.EXTERNAL -> stringResource(R.string.history_external)
    VersionReason.RESTORED -> version.restoredFromMs?.let {
        stringResource(R.string.history_restored_from, versionMoment(it, locale(LocalConfiguration.current)))
    } ?: stringResource(R.string.history_restored)
}

/** "Page 3 · " or "Annotations · " before the reason, for versions of a notebook or document. */
@Composable
private fun partText(version: NoteVersion): String = when (val part = version.part) {
    VersionPart.Note -> ""
    is VersionPart.Page -> part.number?.let { stringResource(R.string.history_page, it + 1) + " · " } ?: (stringResource(R.string.history_page_plain) + " · ")
    VersionPart.Annotations -> stringResource(R.string.history_annotations) + " · "
}

@Composable
private fun deviceText(version: NoteVersion): String = when {
    version.thisDevice -> stringResource(R.string.history_this_device)
    version.deviceName.isEmpty() -> stringResource(R.string.history_other_device)
    else -> version.deviceName
}

@Composable
internal fun Timeline(versions: List<NoteVersion>, selected: String?, onSelect: (String) -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    val days = remember(versions) { groupByDay(versions) }
    LazyColumn(modifier.testTag("historyTimeline")) {
        days.forEach { day ->
            item(key = "day-${day.day}") {
                Text(
                    dayLabel(day.day),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s1),
                )
            }
            items(day.versions, key = { it.id }) { version ->
                val on = version.id == selected
                Column(
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Spacing.s2)
                        .background(if (on) ink.accentContainer else ink.surface, RoundedCornerShape(10.dp))
                        .clickable { onSelect(version.id) }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
                        .testTag("historyVersion"),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text(
                            versionTime(version.timeMs),
                            style = MaterialTheme.typography.bodyLarge,
                            fontWeight = FontWeight.SemiBold,
                            color = if (on) ink.onAccentContainer else ink.onSurface,
                        )
                        version.name?.let { name ->
                            Text(
                                name,
                                style = MaterialTheme.typography.labelMedium,
                                color = ink.onAccentContainer,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier
                                    .background(ink.accentContainer, RoundedCornerShape(50))
                                    .padding(horizontal = Spacing.s2, vertical = 2.dp),
                            )
                        }
                    }
                    Text(
                        "${partText(version)}${reasonText(version)} · ${deviceText(version)}",
                        style = MaterialTheme.typography.bodySmall,
                        color = if (on) ink.onAccentContainer else ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun Preview(
    source: VersionSource,
    version: NoteVersion,
    isNewest: Boolean,
    modifier: Modifier,
    onRestore: () -> Unit,
    onCopy: (() -> Unit)?,
    onName: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val locale = locale(LocalConfiguration.current)
    var showsChanges by remember { mutableStateOf(true) }
    var changes by remember(version.id) { mutableStateOf<VersionContent?>(null) }
    var text by remember(version.id) { mutableStateOf<VersionContent?>(null) }
    var confirm by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var naming by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(version.id, showsChanges) {
        if (showsChanges && changes == null) {
            changes = withContext(Dispatchers.IO) {
                runCatching { source.content(version, true) }.getOrDefault(VersionContent.Changes(emptyList()))
            }
        } else if (!showsChanges && text == null) {
            text = withContext(Dispatchers.IO) { runCatching { source.content(version, false) }.getOrDefault(VersionContent.Text("")) }
        }
    }

    Column(modifier) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s6, vertical = Spacing.s3),
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    DateTimeFormatter.ofPattern("EEEE d MMMM, HH:mm", locale)
                        .format(Instant.ofEpochMilli(version.timeMs).atZone(ZoneId.systemDefault())),
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                )
                Text(
                    "${partText(version)}${reasonText(version)} · ${deviceText(version)}",
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                )
            }
            InkFilterChip(stringResource(R.string.history_show_changes), showsChanges, { showsChanges = it }, modifier = Modifier.testTag("historyShowChanges"))
            Box {
                InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.more), { menu = true }, modifier = Modifier.testTag("historyMore"), tint = ink.onSurface)
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    if (onCopy != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.history_make_copy)) },
                            leadingIcon = { Icon(painterResource(R.drawable.ic_duplicate), contentDescription = null) },
                            onClick = {
                                menu = false
                                onCopy()
                            },
                            modifier = Modifier.testTag("historyMakeCopy"),
                        )
                    }
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.history_name_version)) },
                        onClick = {
                            menu = false
                            naming = version.name.orEmpty()
                        },
                        modifier = Modifier.testTag("historyName"),
                    )
                }
            }
            InkButton(stringResource(R.string.history_restore_version), { confirm = true }, enabled = !isNewest || version.reason == VersionReason.BEFORE_CHANGE, modifier = Modifier.testTag("historyRestore"))
        }
        HorizontalDivider(color = ink.outline)
        Box(Modifier.weight(1f).fillMaxWidth()) {
            val content = if (showsChanges) changes else text
            val shown: AnnotatedString? = when (content) {
                is VersionContent.Changes -> annotate(content.spans, ink.successContainer, ink.dangerContainer, ink.onSurfaceMuted)
                is VersionContent.Text -> AnnotatedString(content.text)
                else -> null
            }
            if (content is VersionContent.Image) {
                val bitmap = remember(content) { BitmapFactory.decodeByteArray(content.png, 0, content.png.size)?.asImageBitmap() }
                if (bitmap != null) {
                    Image(
                        bitmap,
                        contentDescription = stringResource(R.string.history_page_image),
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(Spacing.s6)
                            .border(1.dp, ink.outline)
                            .testTag("historyPage"),
                    )
                }
            } else if (shown == null) {
                CircularProgressIndicator(Modifier.align(Alignment.Center))
            } else {
                SelectionContainer {
                    Text(
                        shown,
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        modifier = Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState())
                            .padding(Spacing.s6)
                            .testTag("historyPreview"),
                    )
                }
            }
        }
    }
    if (confirm) {
        InkAlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text(stringResource(R.string.history_restore_title)) },
            text = {
                val message = when (version.part) {
                    VersionPart.Note -> R.string.history_restore_text
                    is VersionPart.Page -> R.string.history_restore_text_page
                    VersionPart.Annotations -> R.string.history_restore_text_annotations
                }
                Text(stringResource(message))
            },
            confirmButton = {
                InkButton(stringResource(R.string.history_restore), {
                    confirm = false
                    onRestore()
                }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("confirm"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { confirm = false }, style = InkButtonStyle.Quiet) },
        )
    }
    naming?.let { current ->
        InkAlertDialog(
            onDismissRequest = { naming = null },
            title = { Text(stringResource(R.string.history_name_version)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    val hint = if (version.part == VersionPart.Note) R.string.history_name_hint else R.string.history_name_hint_item
                    Text(stringResource(hint), style = MaterialTheme.typography.bodyMedium)
                    InkTextField(current, { naming = it }, stringResource(R.string.history_name), modifier = Modifier.testTag("historyNameField"))
                }
            },
            confirmButton = {
                InkButton(stringResource(R.string.history_save), {
                    naming = null
                    onName(current)
                }, style = InkButtonStyle.Quiet)
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { naming = null }, style = InkButtonStyle.Quiet) },
        )
    }
}

private fun annotate(
    spans: List<DiffSpan>,
    added: androidx.compose.ui.graphics.Color,
    removed: androidx.compose.ui.graphics.Color,
    removedText: androidx.compose.ui.graphics.Color,
): AnnotatedString = buildAnnotatedString {
    for (span in spans) {
        when (span.kind) {
            DiffKind.SAME -> append(span.text)
            DiffKind.ADDED -> withStyle(SpanStyle(background = added)) { append(span.text) }
            DiffKind.REMOVED -> withStyle(SpanStyle(background = removed, textDecoration = TextDecoration.LineThrough, color = removedText)) {
                append(span.text)
            }
        }
    }
}
