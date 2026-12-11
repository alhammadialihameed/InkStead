// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.library.GetStarted
import org.inkstead.app.library.ImportApp
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.lumenCard

/** One quick action of the empty library. */
private data class QuickAction(@DrawableRes val icon: Int, val label: String, val meta: String, val tone: Tone, val tag: String, val onClick: () -> Unit)

private enum class Tone { Accent, Warning, Danger, Info, Neutral }

/**
 * Empty library A1 (flow 1): the quick actions (New notebook, Quick note, Record, Scan, Import;
 * Record shows only where voice notes exist, Scan only where the device has a camera), "Get
 * started" with its four steps, and the empty shelf on dotted paper.
 */
@Composable
fun EmptyLibrary(
    checklist: GetStarted,
    /** Where the library lives, for the first step. */
    place: String,
    /** The import sheet's apps, for "Goodnotes, Notability, OneNote and six more". */
    apps: List<ImportApp>,
    onNewNotebook: () -> Unit,
    onQuickNote: (() -> Unit)?,
    onRecord: (() -> Unit)?,
    /** Flow 10: scanning paper into a page; null where the device cannot scan. */
    onScan: (() -> Unit)?,
    onImport: () -> Unit,
    onSetUpSync: () -> Unit,
    modifier: Modifier = Modifier,
    top: (@Composable () -> Unit)? = null,
    /** Lumen (LumenFlags library): the same parts as cards on the grouped canvas, no outlines. */
    lumen: Boolean = false,
) {
    val actions = buildList {
        add(QuickAction(R.drawable.ic_notebook, stringResource(R.string.new_notebook), stringResource(R.string.lib_quick_notebook_meta), Tone.Accent, "quickNotebook", onNewNotebook))
        onQuickNote?.let { add(QuickAction(R.drawable.ic_kb_pen, stringResource(R.string.lib_quick_note), stringResource(R.string.lib_quick_note_meta), Tone.Warning, "quickNote", it)) }
        onRecord?.let { add(QuickAction(R.drawable.ic_mic, stringResource(R.string.lib_quick_record), stringResource(R.string.lib_quick_record_meta), Tone.Danger, "quickRecord", it)) }
        // Four quick actions as drawn (`f1_empty`); Scan is in the New menu (Ali, 2026-11-26).
        add(QuickAction(R.drawable.ic_import, stringResource(R.string.import_action), stringResource(R.string.lib_quick_import_meta), Tone.Neutral, "quickImport", onImport))
    }
    BoxWithConstraints(modifier.fillMaxSize().testTag("emptyState")) {
        val wide = maxWidth >= 720.dp && LocalDensity.current.fontScale < 1.5f
        val columns = when {
            maxWidth >= 640.dp && LocalDensity.current.fontScale < 1.5f -> actions.size
            maxWidth >= 360.dp -> 2
            else -> 1
        }
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = if (lumen) org.inkstead.app.lumen.library.LumenLibraryLook.margin() else 28.dp, vertical = Spacing.s6),
            verticalArrangement = Arrangement.spacedBy(28.dp),
        ) {
            top?.invoke()
            // Flow 1 (`f1_empty`): "Start your library" and its line over the quick actions.
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(
                    stringResource(R.string.empty_library_title),
                    style = MaterialTheme.typography.headlineSmall,
                    color = LocalInkColors.current.onSurface,
                    modifier = Modifier.semantics { heading() }.testTag("emptyLibraryTitle"),
                )
                Text(
                    stringResource(R.string.empty_library_line),
                    style = MaterialTheme.typography.bodyLarge,
                    color = LocalInkColors.current.onSurfaceMuted,
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                actions.chunked(columns).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.height(IntrinsicSize.Max)) {
                        row.forEach { QuickCard(it, Modifier.weight(1f).fillMaxHeight(), lumen) }
                        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
            val start: @Composable (Modifier) -> Unit = { m -> StartCard(checklist, place, apps, onImport, onNewNotebook, onSetUpSync, m, lumen) }
            if (wide) {
                Row(horizontalArrangement = Arrangement.spacedBy(20.dp), modifier = Modifier.height(IntrinsicSize.Max)) {
                    start(Modifier.weight(1.15f).fillMaxHeight())
                    EmptyShelf(Modifier.weight(1f).fillMaxHeight(), lumen)
                }
            } else {
                start(Modifier.fillMaxWidth())
                EmptyShelf(Modifier.fillMaxWidth().heightIn(min = 260.dp), lumen)
            }
        }
    }
}

@Composable
private fun QuickCard(action: QuickAction, modifier: Modifier, lumen: Boolean = false) {
    val ink = LocalInkColors.current
    val (bg, fg) = when (action.tone) {
        Tone.Accent -> ink.accentContainer to ink.onAccentContainer
        Tone.Warning -> ink.warningContainer to ink.warning
        Tone.Danger -> ink.dangerContainer to ink.danger
        // The prototype's blue tile is the success pair of the tokens.
        Tone.Info -> ink.successContainer to ink.success
        Tone.Neutral -> ink.surfaceSunken to ink.onSurface
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(18.dp),
        modifier = modifier
            .heightIn(min = 112.dp)
            .card(lumen, 16.dp)
            .clickable(role = Role.Button, onClick = action.onClick)
            .padding(14.dp)
            .testTag(action.tag),
    ) {
        Box(Modifier.size(40.dp).background(bg, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(action.icon), contentDescription = null, tint = fg, modifier = Modifier.size(22.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(action.label, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = ink.onSurface)
            Text(action.meta, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** "Get started": the checklist with its progress bar. */
@Composable
private fun StartCard(
    checklist: GetStarted,
    place: String,
    apps: List<ImportApp>,
    onImport: () -> Unit,
    onWrite: () -> Unit,
    onSync: () -> Unit,
    modifier: Modifier,
    lumen: Boolean = false,
) {
    val ink = LocalInkColors.current
    val others = apps.filter { it != ImportApp.Inkstead }
    val named = others.take(3).joinToString(", ") { it.title }
    val more = (others.size - 3).coerceAtLeast(0)
    val importMeta = if (more > 0) pluralStringResource(R.plurals.lib_start_import_meta, more, named, more) else named
    Column(
        modifier
            .card(lumen, 20.dp)
            .padding(start = 22.dp, end = 22.dp, top = 22.dp, bottom = 14.dp)
            .testTag("getStarted"),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.lib_start_title),
                fontFamily = ReadingFont,
                fontSize = 26.sp,
                lineHeight = 32.sp,
                fontWeight = FontWeight.SemiBold,
                color = ink.onSurface,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            Text(stringResource(R.string.lib_start_done, checklist.doneCount, checklist.total), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        Box(
            Modifier
                .padding(top = 6.dp, bottom = Spacing.s2)
                .fillMaxWidth()
                .height(6.dp)
                .clip(RoundedCornerShape(InkTokens.Radius.full))
                .background(ink.surfaceSunken),
        ) {
            Box(Modifier.fillMaxWidth(checklist.fraction).fillMaxHeight().clip(RoundedCornerShape(InkTokens.Radius.full)).background(ink.accent))
        }
        val done = checklist.done
        StepRow(stringResource(R.string.lib_start_place), place, done[0], null, null, primary = false)
        HorizontalDivider(color = ink.surfaceSunken)
        StepRow(stringResource(R.string.lib_start_import), importMeta, done[1], stringResource(R.string.import_action), onImport, primary = true, tag = "startImport")
        HorizontalDivider(color = ink.surfaceSunken)
        StepRow(stringResource(R.string.lib_start_write), stringResource(R.string.lib_start_write_meta), done[2], stringResource(R.string.lib_start_write_button), onWrite, primary = false, tag = "startWrite")
        HorizontalDivider(color = ink.surfaceSunken)
        StepRow(
            stringResource(R.string.lib_start_sync),
            stringResource(R.string.lib_start_sync_meta),
            done[3],
            if (done[3]) null else stringResource(R.string.lib_start_sync_button),
            onSync,
            primary = false,
            tag = "startSync",
        )
    }
}

@Composable
private fun StepRow(title: String, meta: String, done: Boolean, button: String?, onClick: (() -> Unit)?, primary: Boolean, tag: String? = null) {
    val ink = LocalInkColors.current
    val state = stringResource(if (done) R.string.lib_step_done else R.string.lib_step_open)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(vertical = Spacing.s1),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.weight(1f).semantics(mergeDescendants = true) { stateDescription = state },
        ) {
            if (done) {
                Box(Modifier.size(28.dp).background(ink.accent, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(16.dp))
                }
            } else {
                Box(Modifier.size(28.dp).border(2.dp, ink.outlineStrong, CircleShape))
            }
            Column(Modifier.weight(1f)) {
                Text(
                    title,
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (done) ink.onSurfaceMuted else ink.onSurface,
                    textDecoration = if (done) TextDecoration.LineThrough else null,
                )
                Text(meta, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
        if (button != null && onClick != null) {
            val shape = RoundedCornerShape(10.dp)
            if (primary && !done) {
                InkButton(button, onClick, modifier = Modifier.heightIn(min = 40.dp).let { if (tag != null) it.testTag(tag) else it })
            } else {
                InkButton(button, onClick, style = InkButtonStyle.Secondary, modifier = Modifier.heightIn(min = 40.dp).let { if (tag != null) it.testTag(tag) else it })
            }
        }
    }
}

/** "Your shelf is empty" on dotted paper, with the ink squiggle and its yellow dot. */
@Composable
private fun EmptyShelf(modifier: Modifier, lumen: Boolean = false) {
    val ink = LocalInkColors.current
    val dot = ink.templateLineTinted
    val line = ink.accent
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s4, Alignment.CenterVertically),
        modifier = modifier
            .card(lumen, 20.dp)
            .drawBehind {
                val step = 18.dp.toPx()
                val r = 1.3.dp.toPx()
                var y = step / 2
                while (y < size.height) {
                    var x = step / 2
                    while (x < size.width) {
                        drawCircle(dot, r, Offset(x, y))
                        x += step
                    }
                    y += step
                }
            }
            .padding(Spacing.s6)
            .testTag("emptyShelf"),
    ) {
        Canvas(Modifier.size(width = 180.dp, height = 84.dp)) {
            val k = size.width / 150f
            val path = Path().apply {
                // The prototype's squiggle (M12 48c10-22 …), in a 150 by 70 box.
                moveTo(12 * k, 48 * k)
                relativeCubicTo(10 * k, -22 * k, 18 * k, -30 * k, 24 * k, -26 * k)
                relativeCubicTo(6 * k, 4 * k, -6 * k, 26 * k, 2 * k, 26 * k)
                relativeCubicTo(8 * k, 0f, 12 * k, -30 * k, 22 * k, -30 * k)
                relativeCubicTo(10 * k, 0f, 2 * k, 30 * k, 12 * k, 30 * k)
                relativeCubicTo(10 * k, 0f, 10 * k, -22 * k, 18 * k, -22 * k)
                relativeCubicTo(8 * k, 0f, 4 * k, 22 * k, 12 * k, 22 * k)
                relativeCubicTo(8 * k, 0f, 10 * k, -14 * k, 16 * k, -18 * k)
            }
            drawPath(path, line, style = Stroke(width = 3 * k, cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawCircle(InkTokens.Ink.hlYellow, 4.5f * k, Offset(134 * k, 22 * k))
        }
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier
                .widthIn(max = 300.dp)
                .background(ink.surfaceRaised, RoundedCornerShape(14.dp))
                .padding(horizontal = 14.dp, vertical = 10.dp),
        ) {
            Text(stringResource(R.string.lib_shelf_title), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
            Text(stringResource(R.string.lib_shelf_text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
        }
    }
}

/** A card of the empty library: outlined on the surface, or the Lumen card on the grouped canvas. */
@Composable
private fun Modifier.card(lumen: Boolean, corner: androidx.compose.ui.unit.Dp): Modifier {
    if (lumen) return lumenCard()
    val ink = LocalInkColors.current
    return clip(RoundedCornerShape(corner)).border(1.dp, ink.outline, RoundedCornerShape(corner)).background(ink.surfaceRaised)
}

/** Where the library lives, for the first step: this tablet or phone, or the folder it was put in. */
@Composable
fun libraryPlace(inFolder: Boolean): String = when {
    inFolder -> stringResource(R.string.onb_place_folder)
    LocalConfiguration.current.smallestScreenWidthDp >= 600 -> stringResource(R.string.lib_start_place_tablet)
    else -> stringResource(R.string.lib_start_place_phone)
}
