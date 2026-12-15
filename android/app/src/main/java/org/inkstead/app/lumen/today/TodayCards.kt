// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.capture.LocalActivityPhotoCapture
import org.inkstead.app.capture.PendingPhotos
import org.inkstead.app.capture.PhotoCapture
import org.inkstead.app.capture.QuickCaptureActivity
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.library.DailyPreview
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.lumen.library.shelfAccess
import org.inkstead.inkdesign.navigationFill
import org.inkstead.inkdesign.navigationInk
import org.inkstead.inkdesign.newFill
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import org.inkstead.app.study.StudyBridge
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.sync.hasCamera
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenCard

internal data class Workload(val waiting: Int, val decks: Int, val streak: Int)

internal fun InkLibraryHandle.workload(now: Long): Workload {
    val access = shelfAccess()
    val study = StudyBridge.library(this)
    if (access.restricted) {
        // An aggregate cannot tell us whether it includes a protected source. Use the core's scheduled queue.
        val visible = study.queue("", 0, now).cards.filter { card ->
            access.allows(card.path) && card.source?.substringBefore("#page=")?.let(access::allows) != false
        }
        return Workload(visible.size, visible.map { it.deck }.distinct().size, 0)
    }
    val overview = study.overview(now)
    return Workload(overview.waiting, overview.shelf.count { it.waiting > 0 }, overview.streak)
}

@Composable
internal fun StudyCard(overview: Workload, onOpen: (() -> Unit)?) {
    val ink = LocalInkColors.current
    val decks = overview.decks
    val start: @Composable () -> Unit = {
        if (onOpen != null) InkButton(
            onClick = onOpen, style = InkButtonStyle.Quiet,
            modifier = Modifier.testTag("todayStudyStart").background(ink.navigationFill, CircleShape),
        ) {
            Text(stringResource(R.string.cfn_study_now), style = MaterialTheme.typography.labelLarge,
                color = ink.navigationInk, textAlign = TextAlign.Center)
        }
    }
    LumenCard(Modifier.fillMaxWidth().testTag("todayStudy")) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
            val measurer = rememberTextMeasurer()
            val label = stringResource(R.string.cfn_study_now)
            val buttonText = measurer.measure(label, MaterialTheme.typography.labelLarge, softWrap = false)
            val density = LocalDensity.current
            val buttonWidth = with(density) { buttonText.size.width.toDp() } + 24.dp
            // On phones with a FAB, Start sits under the text at the start edge so the trailing-edge FAB never covers it (LTR or RTL).
            val fab = LocalNewAsFab.current
            val stacked = onOpen != null && (fab || maxWidth < 44.dp + 28.dp + buttonWidth + 112.dp * density.fontScale)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(44.dp).background(ink.newFill, RoundedCornerShape(14.dp)), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_lumen_nav_style), null, tint = ink.onAccentContainer)
                }
                Column(Modifier.weight(1f)) {
                    Text(pluralStringResource(R.plurals.study_cards_waiting, overview.waiting, overview.waiting),
                        style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                    val details = listOfNotNull(
                        if (decks > 0) pluralStringResource(R.plurals.lumen_study_decks, decks, decks) else null,
                        if (overview.streak > 0) pluralStringResource(R.plurals.study_streak_of, overview.streak, overview.streak) else null,
                    )
                    if (details.isNotEmpty()) Text(details.joinToString(" · "), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                    if (stacked) Box(Modifier.padding(top = 10.dp)) { start() }
                }
                if (!stacked) start()
            }
        }
    }
}

/** Reuse Quick Capture's camera settlement. Pending photos remain recoverable after a failed import. */
@Composable
internal fun todayPhoto(repository: InkRepository, onOpen: (String) -> Unit, onError: () -> Unit): (() -> Unit)? {
    val camera = LocalActivityPhotoCapture.current ?: return null
    val context = LocalContext.current
    val result = camera.result.value?.takeIf { it.target == PendingPhotos.CAPTURE && it.library == repository.libraryRoot }
    LaunchedEffect(result) {
        val kept = result ?: return@LaunchedEffect
        val lock = repository.encryptionRevision
        PendingPhotos.addOnce(kept) {
            val item = withContext(Dispatchers.IO) {
                val photo = PendingPhotos.find(context, kept.id)?.takeIf { it.taken } ?: return@withContext null
                runCatching {
                    PhotoCapture.addWaitingPhoto(context, repository, photo) { repository.knowledge.quickCapture("notebook", "app") }
                }.getOrNull()
            }
            if (item != null && repository.libraryRoot == kept.library && lock == repository.encryptionRevision) {
                repository.changed()
                onOpen(item.path)
            } else if (item == null) onError()
        }
        camera.consume(kept)
    }
    return if (hasCamera(context)) ({ camera.take(repository.libraryRoot, PendingPhotos.CAPTURE, null, onError) }) else null
}

@Composable
internal fun DailyNoteCard(
    preview: DailyPreview, onOpen: () -> Unit, onType: () -> Unit, onPhoto: (() -> Unit)?,
    composer: (@Composable () -> Unit)?,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    LumenCard(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().clickable(enabled = !preview.locked, role = Role.Button, onClick = onOpen)
            .padding(horizontal = 18.dp, vertical = 12.dp).testTag("openDaily")) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(10.dp).background(ink.accent, CircleShape))
                Text(stringResource(R.string.kb_daily_note), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                if (!preview.locked) preview.path?.let {
                    Text(LibraryPaths.stem(it), Modifier.weight(1f), style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            when {
                preview.locked -> Text(stringResource(R.string.lk_day_locked), color = ink.onSurfaceMuted)
                preview.excerpt.isBlank() -> Text(stringResource(if (preview.canCreate) R.string.md_daily_create else R.string.kb_daily_continue),
                    Modifier.padding(top = 8.dp), color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
                else -> Text(preview.excerpt, Modifier.padding(top = 8.dp).fillMaxWidth().heightIn(min = 90.dp)
                    .drawBehind {
                        val step = 30.sp.toPx()
                        var y = step
                        while (y <= size.height) {
                            drawLine(ink.outline, Offset(0f, y), Offset(size.width, y), 1f)
                            y += step
                        }
                    }.testTag("todayExcerpt"), style = MaterialTheme.typography.bodyLarge.copy(lineHeight = 30.sp, textDirection = androidx.compose.ui.text.style.TextDirection.Content),
                    maxLines = 4, overflow = TextOverflow.Ellipsis, color = ink.onSurface)
            }
        }
        if (!preview.locked) {
            FlowRow(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(2.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                CaptureAction(R.drawable.ic_kb_pen, R.string.kb_capture_write, "todayWrite", first = true) {
                    context.startActivity(QuickCaptureActivity.intent(context, "notebook", "app"))
                }
                CaptureAction(R.drawable.ic_kb_keyboard, R.string.kb_capture_type, "todayType", last = onPhoto == null, click = onType)
                if (onPhoto != null) CaptureAction(R.drawable.ic_camera, R.string.kb_capture_photo, "todayPhoto", last = true, click = onPhoto)
            }
            composer?.invoke()
        }
    }
}

@Composable
private fun CaptureAction(icon: Int, label: Int, tag: String, first: Boolean = false, last: Boolean = false, click: () -> Unit) {
    val ink = LocalInkColors.current
    val start = if (first) 24.dp else 6.dp
    val end = if (last) 24.dp else 6.dp
    Row(Modifier.clip(RoundedCornerShape(start, end, end, start)).background(ink.accentContainer)
        .clickable(role = Role.Button, onClick = click).heightIn(min = 48.dp).padding(horizontal = 12.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(painterResource(icon), null, Modifier.size(18.dp), tint = ink.onAccentContainer)
        Text(stringResource(label), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, color = ink.onAccentContainer)
    }
}
