// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.slides

import androidx.compose.foundation.clickable
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.reader.BarRule
import org.inkstead.app.reader.ReaderButton
import org.inkstead.app.slides.PresentationSplit
import org.inkstead.inkdesign.CardTokens
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

internal fun slideTime(ms: Long): String {
    val seconds = ms.coerceAtLeast(0) / 1000
    return "\u2066${seconds / 60}:${(seconds % 60).toString().padStart(2, '0')}\u2069"
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LumenSplitSheet(onSelect: (PresentationSplit) -> Unit, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    InkBottomSheet(onClose, Modifier.testTag("lumen.slideSplit"), rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(stringResource(R.string.lumen_slides_split), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
            Column(Modifier.clip(RoundedCornerShape(20.dp)).background(ink.surfaceRaised).padding(4.dp)) {
                PresentationSplit.entries.forEach { mode ->
                    val label = when (mode) {
                        PresentationSplit.Manual -> R.string.md_present_manual
                        PresentationSplit.H1 -> R.string.md_present_h1
                        PresentationSplit.H2 -> R.string.md_present_h2
                        PresentationSplit.Scrolling -> R.string.md_present_scrolling
                    }
                    InkButton(
                        onClick = { onSelect(mode) },
                        modifier = Modifier.fillMaxWidth().testTag("presentSplit${mode.name}"),
                        style = InkButtonStyle.Quiet,
                    ) {
                        Text(stringResource(label), Modifier.weight(1f), color = ink.onSurface, style = MaterialTheme.typography.titleMedium)
                    }
                }
            }
            InkButton(stringResource(R.string.cancel), onClose, Modifier.align(Alignment.End), style = InkButtonStyle.Quiet)
        }
    }
}

@Composable
internal fun LumenSlideBar(
    index: Int,
    count: Int,
    rtl: Boolean,
    onStep: (Int) -> Unit,
    onClose: () -> Unit,
    tools: @Composable RowScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(28.dp)
    Row(
        Modifier.safeDrawingPadding().padding(8.dp).background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape).testTag("lumen.slideBar")
            .padding(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f, fill = false).clipToBounds().testTag("slideTools")
                .horizontalScroll(rememberScrollState()),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // The arrows follow the deck even when the interface reads the other way.
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ReaderButton(R.drawable.ic_chevron_left, R.string.kb_previous, enabled = index > 0) { onStep(-1) }
                    Text("\u2066${index + 1} / $count\u2069", Modifier.testTag("slideCounter"), color = ink.onSurface, style = MaterialTheme.typography.labelLarge)
                    ReaderButton(R.drawable.ic_chevron_right, R.string.kb_next, enabled = index + 1 < count) { onStep(1) }
                }
            }
            BarRule()
            tools()
        }
        BarRule()
        InkButton(stringResource(R.string.lumen_slides_end), onClose, Modifier.testTag("slidesClose"), style = InkButtonStyle.Danger)
    }
}

/** Only the local presenter receives these slots. The audience display still hosts a single slide. */
@Composable
internal fun LumenPresenter(
    index: Int,
    count: Int,
    rtl: Boolean,
    elapsedMs: Long,
    notes: String,
    onStep: (Int) -> Unit,
    onClose: () -> Unit,
    controls: @Composable RowScope.() -> Unit = {},
    slide: @Composable (Int, Modifier) -> Unit,
) {
    val ink = LocalInkColors.current
    var size by remember { mutableIntStateOf(18) }
    Column(Modifier.fillMaxSize().background(ink.surfaceSunken).safeDrawingPadding().testTag("presenterView"), horizontalAlignment = Alignment.CenterHorizontally) {
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().padding(16.dp)) {
            val previewHeight = maxHeight * 0.55f
            val wide = maxWidth > maxHeight && maxWidth >= 600.dp
            val side: @Composable (Modifier) -> Unit = { modifier ->
                Column(modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (index + 1 < count) {
                        Text(stringResource(R.string.kb_next_slide), color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
                        slide(index + 1, Modifier.widthIn(max = 340.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)))
                    }
                    val shape = RoundedCornerShape(20.dp)
                    Column(
                        Modifier.fillMaxWidth().background(ink.surfaceRaised, shape)
                            .then(if (LocalEink.current) Modifier.border(2.dp, ink.onSurface, shape) else Modifier).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Text(stringResource(R.string.kb_speaker_notes), color = ink.onSurfaceMuted, style = MaterialTheme.typography.labelMedium)
                        Row(Modifier.horizontalScroll(rememberScrollState())) {
                            InkButton(stringResource(R.string.deck_smaller), { size -= 2 }, enabled = size > 12, style = InkButtonStyle.Quiet)
                            InkButton(stringResource(R.string.deck_larger), { size += 2 }, enabled = size < 36, style = InkButtonStyle.Quiet)
                        }
                        Text(notes, Modifier.testTag("speakerNotes"), color = ink.onSurface, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontSize = size.sp, lineHeight = (size * 1.4).sp))
                    }
                }
            }
            if (wide) {
                Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                    slide(index, Modifier.weight(2.3f).clip(RoundedCornerShape(14.dp)))
                    side(Modifier.weight(1f))
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    slide(index, Modifier.fillMaxWidth().heightIn(max = previewHeight).clip(RoundedCornerShape(14.dp)))
                    side(Modifier.weight(1f).fillMaxWidth())
                }
            }
        }
        LumenSlideBar(index, count, rtl, onStep, onClose) {
            Text(slideTime(elapsedMs), Modifier.padding(horizontal = 8.dp).testTag("presenterTimer"), color = ink.onSurface, style = MaterialTheme.typography.titleMedium)
            controls()
        }
    }
}

@Composable
internal fun DeckOverview(count: Int, onPick: (Int) -> Unit, preview: @Composable (Int) -> Unit) {
    val ink = LocalInkColors.current
    LazyVerticalGrid(
        columns = GridCells.Adaptive(156.dp),
        modifier = Modifier.fillMaxSize().background(ink.surface).safeDrawingPadding().testTag("slidesOverview"),
        contentPadding = PaddingValues(16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        items(count) { index ->
            Column(
                Modifier.lumenCard().border(1.dp, CardTokens.edge(ink), RoundedCornerShape(LumenSurfaces.cardRadius))
                    .testTag("slideCard$index"),
            ) {
                Box {
                    preview(index)
                    val label = stringResource(R.string.kb_slide_of, index + 1, count)
                    Box(
                        Modifier.matchParentSize().clickable(role = Role.Button) { onPick(index) }
                            .semantics { contentDescription = label }.testTag("slidePick$index"),
                    )
                }
                InkButton(stringResource(R.string.kb_slide_of, index + 1, count), { onPick(index) },
                    Modifier.fillMaxWidth(), style = InkButtonStyle.Quiet)
            }
        }
    }
}
