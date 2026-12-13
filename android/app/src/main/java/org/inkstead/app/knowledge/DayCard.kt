// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.library.overview
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.lumenCard

@Composable
internal fun DayCard(repository: InkRepository, date: LocalDate, open: (String) -> Unit, step: ((LocalDate) -> Unit)? = null) {
    val library = repository.librarySwitches
    val root = repository.libraryRoot
    val lock = repository.encryptionRevision
    key(repository, repository.librarySwitches, root, lock, date) {
        val scope = rememberCoroutineScope()
        var creating by remember { mutableStateOf(false) }
        var failed by remember { mutableStateOf(false) }
        val read = repository.overview(date) { dayPreview(date.toString()) }
        val day = read?.getOrNull()
        val ink = LocalInkColors.current
        val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(LocalConfiguration.current.locales[0])
        val scroll = if (step == null) Modifier.heightIn(max = 220.dp).verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().lumenCard().then(scroll).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (step != null) Row(verticalAlignment = Alignment.CenterVertically) {
                KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_day)) { step(date.minusDays(1)) }
                Text(date.format(format), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_day)) { step(date.plusDays(1)) }
            }
            when {
                read == null -> KbNotice(stringResource(R.string.lk_working))
                day == null -> KbNotice(stringResource(R.string.kb_action_failed), warning = true)
                else -> {
                    Text(stringResource(R.string.lk_day_counts, day.tasks, day.events), Modifier.testTag("dayCounts"),
                        style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                    if (day.locked) KbNotice(stringResource(R.string.lk_day_locked))
                    else if (day.excerpt.isNotBlank()) {
                        if (org.inkstead.app.lumen.knowledge.knowledgeOn) {
                            val eink = org.inkstead.app.design.LocalEink.current
                            Text(
                                org.inkstead.app.lumen.knowledge.formatDailyPreview(
                                    text = isolate(day.excerpt),
                                    linkColor = if (eink) ink.onSurface else ink.accent,
                                ),
                                color = ink.onSurface,
                                modifier = Modifier.testTag("dayExcerpt"),
                            )
                        } else {
                            Text(isolate(day.excerpt), color = ink.onSurface)
                        }
                    }
                    day.agenda.forEach { Text(isolate(it), color = ink.onSurface) }
                    if (failed) KbNotice(stringResource(R.string.kb_action_failed), warning = true)
                    if (day.canCreate) {
                        InkButton(stringResource(R.string.md_daily_create), {
                            if (!creating) {
                                creating = true
                                scope.launch {
                                    try {
                                        val made = repository.know {
                                            check(repository.librarySwitches == library && repository.libraryRoot == root && repository.encryptionRevision == lock)
                                            dailyNote(date.toString())
                                        }
                                        if (repository.librarySwitches == library && repository.libraryRoot == root && repository.encryptionRevision == lock) {
                                            repository.changed()
                                            open(made.path)
                                        }
                                    } catch (cancelled: CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) {
                                        failed = true
                                    } finally {
                                        creating = false
                                    }
                                }
                            }
                        }, enabled = !creating, modifier = Modifier.testTag("dailyCreate"))
                    } else if (!day.locked && day.path != null) {
                        if (step != null && org.inkstead.app.lumen.knowledge.knowledgeOn) {
                            org.inkstead.inkdesign.LumenTonalAction(stringResource(R.string.kb_open_note), { open(day.path) }, Modifier.testTag("dailyOpen"))
                        } else InkButton(stringResource(R.string.handoff_open), { open(day.path) }, modifier = Modifier.testTag("dailyOpen"))
                    }
                }
            }
        }
    }
}
