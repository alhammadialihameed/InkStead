// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.text.style.TextOverflow
import org.inkstead.app.speech.VoiceRead
import org.inkstead.app.speech.VoiceReadStatus
import org.inkstead.app.ui.formatDate
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.library.LumenLargeTitle
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.speech.RecordingList
import org.inkstead.app.speech.RecordingSummary
import org.inkstead.app.speech.VoiceConversation
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSearchField

@Composable
internal fun voiceEnabled() = LocalAppSettings.current?.lumen?.voice == true

internal fun isolateTime(value: String, rtl: Boolean) = if (rtl) "\u2066$value\u2069" else value

@Composable
internal fun voiceTime(value: String) = isolateTime(value, voiceEnabled() && LocalLayoutDirection.current == LayoutDirection.Rtl)

/** Keep the conversation mounted when the available width changes, including during a hold. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun LumenVoice(
    conversations: List<VoiceConversation>,
    current: String,
    title: String,
    query: String,
    onQuery: (String) -> Unit,
    onNew: () -> Unit,
    onPick: (String, String) -> Unit,
    recordings: RecordingList,
    more: () -> Unit,
    open: (RecordingSummary) -> Unit,
    read: VoiceRead,
    retry: () -> Unit,
    thread: Boolean,
    recording: Boolean,
    back: () -> Unit,
    preview: suspend (String) -> String?,
    search: suspend (List<VoiceConversation>, String) -> Set<String>,
    conversation: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val listState = rememberLazyListState()
    var filter by rememberSaveable { mutableStateOf("") }
    val inbox = stringResource(R.string.voice_inbox)
    val terms = filter.trim()
    fun titleMatches(c: VoiceConversation) = (if (c.isInbox) inbox else c.title).contains(terms, ignoreCase = true)
    var found by remember(terms, conversations) { mutableStateOf<Set<String>?>(null) }
    LaunchedEffect(terms, conversations, preview) {
        if (terms.isNotEmpty()) {
            kotlinx.coroutines.delay(220)
            found = search(conversations.filterNot(::titleMatches), terms)
        }
    }
    val shown = conversations.filter { titleMatches(it) || found?.contains(it.path) == true }
    val matches = recordings.rows.filter {
        it.title.contains(terms, true) || it.owner.substringAfterLast('/').contains(terms, true)
    }
    var previousTerms by rememberSaveable { mutableStateOf(terms) }
    LaunchedEffect(terms) {
        if (previousTerms != terms) listState.scrollToItem(0)
        previousTerms = terms
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(ink.surfaceGrouped).testTag("lumenVoice")) {
        val split = maxWidth >= 700.dp
        val listWidth = if (maxWidth >= 900.dp) 360.dp else 336.dp
        var find by remember { mutableStateOf(false) }
        BackHandler(enabled = !split && thread && !recording) { back() }
        Row {
            if (split || !thread) {
                val width = if (split) Modifier.width(listWidth) else Modifier.fillMaxWidth()
                LazyColumn(
                    width.fillMaxHeight().testTag("voiceBrowser"), state = listState,
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = if (split) 12.dp else 0.dp, bottom = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    item {
                        LumenLargeTitle(stringResource(R.string.voice_notes), subtitle = null)
                        InkSearchField(filter, { filter = it }, stringResource(R.string.voice_search_placeholder),
                            stringResource(R.string.clear_search), lumen = true, fieldModifier = Modifier.testTag("voiceSearchField"))
                        Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(stringResource(R.string.lumen_voice_conversations), Modifier.weight(1f),
                                style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                            org.inkstead.inkdesign.InkButton(stringResource(R.string.lumen_voice_new), onNew,
                                Modifier.testTag("voiceNewConversation"), org.inkstead.inkdesign.InkButtonStyle.Quiet,
                                enabled = !recording, icon = painterResource(R.drawable.ic_plus))
                        }
                        if (!split && read != VoiceRead.Loaded) VoiceReadStatus(read, retry)
                        if (read == VoiceRead.Loaded && found != null && terms.isNotEmpty() && shown.isEmpty() && matches.isEmpty()) {
                            Text(stringResource(R.string.voice_search_empty_title), color = ink.onSurfaceMuted)
                        }
                    }
                    itemsIndexed(shown, key = { _, c -> c.path }) { i, c ->
                        val snippet by produceState<String?>(null, c, preview) {
                            if (c.messages > 0) value = preview(c.path)
                        }
                        Conversation(c, split && current == c.path, snippet, !recording,
                            { onPick(it, if (titleMatches(c)) "" else terms) },
                            Modifier.fillMaxWidth().lumenSegment(i, shown.size))
                    }
                    recordingSection(recordings.copy(rows = matches), more, open, enabled = !recording)
                }
            }
            if (split || thread) {
                Column(Modifier.weight(1f).fillMaxHeight().background(ink.surface).testTag("voiceThread")) {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        if (!split && !recording) InkIconButton(painterResource(R.drawable.ic_back),
                            stringResource(R.string.back), back, modifier = Modifier.testTag("voiceBack"))
                        Column(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                            Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                            Text(stringResource(R.string.voice_on_device), style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted)
                        }
                        InkIconButton(painterResource(R.drawable.ic_search), stringResource(R.string.voice_search_placeholder),
                            { find = !(find || query.isNotEmpty()); if (!find) onQuery("") }, modifier = Modifier.testTag("voiceFind"))
                    }
                    if (find || query.isNotEmpty()) {
                        InkSearchField(query, onQuery, stringResource(R.string.voice_search_placeholder),
                            stringResource(R.string.clear_search), modifier = Modifier.padding(horizontal = 16.dp),
                            lumen = true, fieldModifier = Modifier.testTag("voiceThreadSearch"))
                    }
                    conversation()
                }
            }
        }
    }
}

@Composable
private fun Conversation(
    c: VoiceConversation, active: Boolean, snippet: String?, enabled: Boolean,
    onPick: (String) -> Unit, modifier: Modifier,
) {
    val ink = LocalInkColors.current
    val monochrome = active && LocalEink.current
    val foreground = if (monochrome) ink.surface else ink.onSurface
    val secondary = if (monochrome) foreground else ink.onSurfaceMuted
    val mark = if (c.isInbox) ink.accent else when (Math.floorMod(c.path.hashCode(), 3)) {
        0 -> ink.warning
        1 -> ink.ai
        else -> ink.success
    }
    Row(
        modifier.then(when {
            monochrome -> Modifier.background(ink.onSurface)
            active -> Modifier.background(ink.accentContainer)
            else -> Modifier
        }).heightIn(min = 60.dp).semantics { selected = active }.testTag("voiceConversation")
            .clickable(enabled = enabled, role = Role.Button) { onPick(c.path) }
            .padding(horizontal = 14.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(R.drawable.ic_waveform), null,
            Modifier.size(40.dp).clip(CircleShape).background(mark).padding(9.dp), tint = ink.surfaceRaised)
        Column(Modifier.weight(1f)) {
            Text(if (c.isInbox) stringResource(R.string.voice_inbox) else c.title,
                style = MaterialTheme.typography.titleSmall, fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                color = foreground)
            Text(snippet ?: pluralStringResource(R.plurals.voice_message_count, c.messages, c.messages),
                style = MaterialTheme.typography.bodySmall, color = secondary,
                maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (c.lastMs > 0) Text(voiceTime(formatDate(LocalContext.current, c.lastMs)),
            style = MaterialTheme.typography.labelSmall, color = secondary)
    }
}
