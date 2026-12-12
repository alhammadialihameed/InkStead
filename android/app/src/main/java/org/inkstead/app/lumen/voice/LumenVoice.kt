// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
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
    onPick: (String) -> Unit,
    conversation: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val open = LocalOpenRecording.current
    val recordings = if (open != null) rememberRecordings() else emptyList()
    var showRecordings by rememberSaveable { mutableStateOf(false) }
    BoxWithConstraints(Modifier.fillMaxSize().background(ink.surfaceGrouped).testTag("lumenVoice")) {
        val split = maxWidth >= 700.dp
        val listWidth = if (maxWidth >= 900.dp) 360.dp else 344.dp
        Row {
            if (split) {
                Column(Modifier.width(listWidth).fillMaxHeight().padding(16.dp)) {
                    LumenLargeTitle(stringResource(R.string.voice_notes), subtitle = null)
                    Heading(stringResource(R.string.lumen_voice_conversations), onNew)
                    LazyColumn(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        itemsIndexed(conversations, key = { _, c -> c.path }) { i, c ->
                            Conversation(c, current, onPick, Modifier.fillMaxWidth().lumenSegment(i, conversations.size))
                        }
                        if (open != null && recordings.isNotEmpty()) {
                            item {
                                Text(stringResource(R.string.info_recordings), style = MaterialTheme.typography.titleMedium,
                                    color = ink.onSurface, modifier = Modifier.padding(vertical = 12.dp))
                            }
                            itemsIndexed(recordings) { i, row ->
                                RecordingRow(row, open, Modifier.fillMaxWidth().lumenSegment(i, recordings.size))
                            }
                        }
                    }
                }
            }
            Column(Modifier.weight(1f).fillMaxHeight()) {
                Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                    if (split) {
                        Text(title, style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                    } else {
                        Heading(stringResource(R.string.voice_notes), onNew)
                        if (open != null && recordings.isNotEmpty()) {
                            org.inkstead.inkdesign.InkButton(stringResource(R.string.info_recordings), { showRecordings = true },
                                style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("showRecordings"))
                            if (showRecordings) {
                                org.inkstead.app.design.InkBottomSheet(onDismissRequest = { showRecordings = false }) {
                                    LazyColumn {
                                        itemsIndexed(recordings) { i, row ->
                                            RecordingRow(row, { showRecordings = false; open(it) }, Modifier.fillMaxWidth().lumenSegment(i, recordings.size))
                                        }
                                    }
                                }
                            }
                        }
                        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            conversations.forEach { c ->
                                Conversation(c, current, onPick, Modifier.widthIn(max = 280.dp).clip(CircleShape).background(ink.surfaceRaised))
                            }
                        }
                    }
                    Text(stringResource(R.string.voice_on_device), style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted, modifier = Modifier.padding(vertical = 6.dp))
                    InkSearchField(query, onQuery, stringResource(R.string.voice_search_placeholder),
                        stringResource(R.string.clear_search), modifier = Modifier.fillMaxWidth(),
                        fieldModifier = Modifier.testTag("voiceSearchField"))
                }
                conversation()
            }
        }
    }
}

@Composable
private fun Heading(label: String, onNew: () -> Unit) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.voice_new_conversation),
            onNew, modifier = Modifier.testTag("voiceNewConversation"), tint = ink.accent)
    }
}

@Composable
private fun Conversation(c: VoiceConversation, current: String, onPick: (String) -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    val active = current == c.path
    val monochrome = active && LocalEink.current
    val foreground = if (monochrome) ink.surface else ink.onSurface
    Row(
        modifier.then(when {
            monochrome -> Modifier.background(ink.onSurface)
            active -> Modifier.background(ink.accentContainer)
            else -> Modifier
        }).heightIn(min = 48.dp).semantics { selected = active }.testTag("voiceConversation")
            .clickable(role = Role.Button) { if (!active) onPick(c.path) }.padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(if (active) R.drawable.ic_check else R.drawable.ic_waveform), null,
            Modifier.size(28.dp).clip(RoundedCornerShape(10.dp)).background(ink.accent).padding(5.dp), tint = ink.onAccent)
        Text(if (c.isInbox) stringResource(R.string.voice_inbox) else c.title, Modifier.weight(1f, fill = false),
            style = MaterialTheme.typography.titleSmall, fontWeight = if (active) FontWeight.Bold else FontWeight.Normal, color = foreground)
        Text(c.messages.toString(), style = MaterialTheme.typography.labelMedium, color = foreground)
    }
}
