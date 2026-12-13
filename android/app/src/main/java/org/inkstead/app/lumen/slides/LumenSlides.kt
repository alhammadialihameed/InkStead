// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.slides

import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Icon
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.mutableStateOf
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.inkdesign.InkIconButton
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
import androidx.compose.ui.res.painterResource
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
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import org.inkstead.app.knowledge.SlideDeck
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
import org.inkstead.app.design.sheetSurface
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

private val PresentationSplit.label: Int get() = when (this) {
    PresentationSplit.Manual -> R.string.lumen_slides_manual
    PresentationSplit.H1 -> R.string.lumen_slides_h1
    PresentationSplit.H2 -> R.string.lumen_slides_h2
    PresentationSplit.Scrolling -> R.string.md_present_scrolling
}

@Composable
private fun slideCount(count: Int) = if (count == 1) stringResource(R.string.lumen_slides_single)
    else stringResource(R.string.lumen_slides_count, count)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LumenSplitSheet(
    selected: PresentationSplit,
    counts: Map<PresentationSplit, Int>?,
    onSelect: (PresentationSplit) -> Unit,
    onClose: () -> Unit,
) {
    val ink = LocalInkColors.current
    InkBottomSheet(
        onClose, Modifier.testTag("lumen.slideSplit"), rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = ink.sheetSurface,
    ) {
        Column(Modifier.fillMaxWidth().background(ink.sheetSurface).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.lumen_slides_split), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
            Column(Modifier.selectableGroup().clip(RoundedCornerShape(20.dp)).background(ink.surfaceRaised)) {
                PresentationSplit.entries.forEach { mode ->
                    val active = mode == selected
                    val color = if (active) ink.onAccentContainer else ink.onSurface
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 60.dp).testTag("presentSplit${mode.name}")
                            .background(if (active) ink.accentContainer else ink.surfaceRaised)
                            .selectable(active, role = Role.RadioButton) { onSelect(mode) }
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.width(32.dp), contentAlignment = Alignment.Center) {
                            val symbol = when (mode) {
                                PresentationSplit.Manual -> "—"
                                PresentationSplit.H1 -> "H₁"
                                PresentationSplit.H2 -> "H₂"
                                PresentationSplit.Scrolling -> "↕"
                            }
                            Text(symbol, color = color, style = MaterialTheme.typography.titleMedium,
                                modifier = Modifier.clearAndSetSemantics {})
                        }
                        Column {
                            Text(stringResource(mode.label), color = color, style = MaterialTheme.typography.titleMedium)
                            val count = counts?.get(mode)
                            if (count != null) Text(slideCount(count), Modifier.testTag("splitCount${mode.name}"),
                                color = color, style = MaterialTheme.typography.bodySmall)
                            else Text(if (counts == null) "…" else "—", color = color, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
            Text(stringResource(R.string.lumen_slides_scope), color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall)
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

private val heading = Regex("""<h([1-6])\b[^>]*>(.*?)</h\1>""", setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL))
private val paragraph = Regex("""<p\b[^>]*>(.*?)</p>""", setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL))

// Only the audience HTML is a source for captions. Notes may be private.
internal fun slideCaptionHtml(html: String): String? =
    (heading.find(html)?.groupValues?.get(2) ?: paragraph.find(html)?.groupValues?.get(1))?.trim()?.takeIf { it.isNotBlank() }

@Composable
internal fun DeckOverview(
    deck: SlideDeck,
    title: String,
    split: PresentationSplit,
    current: Int,
    onBack: () -> Unit,
    onSplit: () -> Unit,
    showTip: Boolean,
    onDismissTip: () -> Unit,
    onExport: (() -> Unit)?,
    onPresent: (Int) -> Unit,
    preview: @Composable (Int) -> Unit,
) {
    val ink = LocalInkColors.current
    val count = deck.slides.size
    var picked by remember(deck, current) { mutableIntStateOf(current) }
    var menu by remember { mutableStateOf(false) }
    val guidance = when (split) {
        PresentationSplit.Manual -> R.string.lumen_slides_by_manual
        PresentationSplit.H1 -> R.string.lumen_slides_by_h1
        PresentationSplit.H2 -> R.string.lumen_slides_by_h2
        PresentationSplit.Scrolling -> R.string.md_present_scrolling
    }
    Column(Modifier.fillMaxSize().background(ink.surface).safeDrawingPadding().testTag("slidesOverview")) {
        Row(Modifier.fillMaxWidth().heightIn(min = 68.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            InkIconButton(painterResource(R.drawable.ic_lumen_nb_back), stringResource(R.string.lumen_slides_back), onBack,
                Modifier.testTag("slidesSource"), tint = ink.onSurface)
            Column(Modifier.weight(1f).padding(horizontal = 6.dp)) {
                Text(title, style = MaterialTheme.typography.titleMedium.copy(fontSize = 20.sp), color = ink.onSurface,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(slideCount(count) + " · " + stringResource(guidance), color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall)
            }
            InkIconButton(painterResource(R.drawable.ic_lumen_split), stringResource(R.string.lumen_slides_split), onSplit,
                Modifier.testTag("slidesChangeSplit"), tint = ink.onSurface)
            Box {
                InkIconButton(painterResource(R.drawable.ic_lumen_more_vert), stringResource(R.string.more), { menu = true },
                    Modifier.testTag("slidesMore"), tint = ink.onSurface)
                InkDropdownMenu(menu, { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.kb_export_slides)) }, enabled = onExport != null,
                        onClick = { menu = false; onExport?.invoke() })
                }
            }
        }
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.TopCenter) {
            LazyVerticalGrid(
                modifier = Modifier.widthIn(max = 1120.dp).fillMaxSize(),
                columns = GridCells.Adaptive(if (androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp < 600) 148.dp else 200.dp),
                state = rememberLazyGridState(initialFirstVisibleItemIndex = if (current == 0 || !showTip) current else current + 1),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
                horizontalArrangement = Arrangement.spacedBy(18.dp),
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                if (showTip) item(span = { GridItemSpan(maxLineSpan) }) {
                    Box(contentAlignment = Alignment.Center) {
                        Row(
                            Modifier.widthIn(max = 760.dp).fillMaxWidth().background(ink.accentContainer, RoundedCornerShape(20.dp))
                                .padding(start = 12.dp, end = 4.dp, top = 10.dp, bottom = 10.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(painterResource(R.drawable.ic_sym_lightbulb), null, Modifier.size(20.dp), tint = ink.onAccentContainer)
                            Text(stringResource(R.string.lumen_slides_source_tip), Modifier.weight(1f), color = ink.onAccentContainer,
                                style = MaterialTheme.typography.bodyMedium)
                            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onDismissTip,
                                Modifier.testTag("slidesTipClose"), tint = ink.onAccentContainer)
                        }
                    }
                }
                items(count) { index ->
                    val active = picked == index
                    val caption = remember(deck, index) {
                        slideCaptionHtml(deck.slides[index].html)?.let {
                            android.text.Html.fromHtml(it, android.text.Html.FROM_HTML_MODE_COMPACT).toString().trim()
                        }.orEmpty()
                    }
                    val shape = RoundedCornerShape(14.dp)
                    val label = stringResource(R.string.kb_slide_of, index + 1, count)
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(
                            Modifier.fillMaxWidth().clip(shape).border(if (active) 3.dp else 1.dp, if (active) ink.accent else CardTokens.edge(ink), shape)
                                .testTag("slideCard$index"),
                        ) {
                            preview(index)
                            Box(
                                Modifier.matchParentSize().clickable(role = Role.Button) { picked = index }
                                    .semantics { contentDescription = "$label $caption"; selected = active }.testTag("slidePick$index"),
                            )
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text((index + 1).toString(), color = if (active) ink.accent else ink.onSurfaceMuted, style = MaterialTheme.typography.labelLarge)
                            Text(caption, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                }
            }
            Row(
                Modifier.align(Alignment.BottomEnd).padding(16.dp).clip(RoundedCornerShape(16.dp)).background(ink.accent)
                    .clickable(role = Role.Button) { onPresent(picked) }.testTag("slidesPresent")
                    .heightIn(min = 56.dp).padding(horizontal = 20.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(painterResource(R.drawable.ic_kb_present), null, tint = ink.onAccent)
                Text(stringResource(R.string.kb_present), color = ink.onAccent, style = MaterialTheme.typography.titleMedium)
            }
        }
    }
}
