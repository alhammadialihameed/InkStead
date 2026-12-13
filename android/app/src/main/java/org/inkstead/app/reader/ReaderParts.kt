// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.InkToolbarToggle
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.ink.InkColor

/** Consistent Lumen document header icons (arrow back, vertical more) across PDF and ePub, keeping classic icons when off. */
internal fun readerHeaderIcon(icon: Int, tag: String?, pdfLumen: Boolean, epubLumen: Boolean): Int = when {
    (tag == "pdfBack" && pdfLumen) || (tag == "epubBack" && epubLumen) -> R.drawable.ic_lumen_nb_back
    (tag == "pdfMoreButton" && pdfLumen) || (tag == "epubMore" && epubLumen) -> R.drawable.ic_lumen_more_vert
    else -> icon
}

/** An icon button in a reader title bar; [pressed] shows a mode that is on. */
@Composable
internal fun ReaderButton(icon: Int, label: Int, enabled: Boolean = true, pressed: Boolean? = null, tag: String? = null, onClick: () -> Unit) {
    val lumen = org.inkstead.app.ui.LocalAppSettings.current?.lumen
    val resolved = readerHeaderIcon(icon, tag, pdfLumen = lumen?.pdf == true, epubLumen = lumen?.epub == true)
    val name = stringResource(label)
    // The flow 4 bar: a mode that is on is a toggle on the accent container; the rest are plain toolbar buttons.
    val modifier = if (tag != null) Modifier.testTag(tag) else Modifier
    if (pressed != null) InkToolbarToggle(painterResource(resolved), name, pressed, { onClick() }, modifier = modifier, enabled = enabled)
    else InkToolbarButton(painterResource(resolved), name, onClick, modifier = modifier, enabled = enabled)
}

/** A thin upright rule between groups of title bar buttons. */
@Composable
internal fun BarRule() {
    Box(Modifier.padding(horizontal = 6.dp).width(1.dp).height(24.dp).background(LocalInkColors.current.outline))
}

/**
 * The two lines at the start of a reader bar (flow 4, M3 small top app bar): where the reader is ("Chapter 4 · Page 112
 * of 486", or "7 · The pendulum clock") as the title, the book's name under it. Phones show only the place.
 */
@Composable
internal fun ReaderTitleBlock(context: String?, title: String, modifier: Modifier = Modifier, onContextClick: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    val place = context?.takeIf { it.isNotEmpty() }
    Column(modifier) {
        Text(
            place ?: title,
            // A book's own words ("1 · Shadows and water") keep their direction in an Arabic app.
            style = MaterialTheme.typography.titleLarge.copy(textDirection = androidx.compose.ui.text.style.TextDirection.Content),
            color = ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = (if (place != null && onContextClick != null) Modifier.clickable(onClick = onContextClick) else Modifier)
                .then(if (place != null) Modifier.testTag("pageIndicator") else Modifier),
        )
        if (place != null && !compact) {
            Text(
                title,
                style = MaterialTheme.typography.labelMedium.copy(textDirection = androidx.compose.ui.text.style.TextDirection.Content),
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** The page field of the PDF bar: "112 / 486" on the sunken surface; a tap goes to a page. */
@Composable
internal fun PageField(page: Int, count: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.reader_page_field_label, page, count)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .heightIn(min = 44.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(ink.surfaceSunken)
            .clickable(onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = label; role = Role.Button }
            .padding(horizontal = 14.dp)
            .testTag("pageField"),
    ) {
        // One text, so "112 / 486" keeps its order in right-to-left layouts too.
        Text(
            androidx.compose.ui.text.buildAnnotatedString {
                pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.SemiBold, color = ink.onSurface))
                append(page.toString())
                pop()
                pushStyle(androidx.compose.ui.text.SpanStyle(color = ink.onSurfaceMuted))
                append(" / $count")
                pop()
            },
            style = MaterialTheme.typography.titleSmall.copy(textDirection = androidx.compose.ui.text.style.TextDirection.Ltr),
        )
    }
}

/** An action in a reader's overflow menu; [checked] shows a check for a tool that is on. */
internal class OverflowItem(
    val icon: Int,
    val label: Int,
    val enabled: Boolean = true,
    val checked: Boolean = false,
    val tag: String? = null,
    val onClick: () -> Unit,
)

/** The "More" menu of a reader toolbar on compact width: the actions that do not fit. */
@Composable
internal fun ReaderOverflowMenu(expanded: Boolean, onDismiss: () -> Unit, items: List<OverflowItem>) {
    val ink = LocalInkColors.current
    InkDropdownMenu(expanded = expanded, onDismissRequest = onDismiss, modifier = Modifier.testTag("readerOverflowMenu")) {
        org.inkstead.app.workspace.SingleDocumentMenuItems(onDismiss)
        for (item in items) {
            DropdownMenuItem(
                text = { Text(stringResource(item.label)) },
                leadingIcon = { Icon(painterResource(item.icon), contentDescription = null) },
                trailingIcon = if (item.checked) {
                    { Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent) }
                } else {
                    null
                },
                enabled = item.enabled,
                onClick = {
                    onDismiss()
                    item.onClick()
                },
                modifier = if (item.tag != null) Modifier.testTag(item.tag) else Modifier,
            )
        }
    }
}

/** A short notice floating over the page. */
@Composable
internal fun ReaderToast(text: String) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.onSurface,
        contentColor = ink.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.widthIn(max = 480.dp).testTag("readerToast"),
    ) {
        Text(text, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(horizontal = Spacing.s4, vertical = 10.dp))
    }
}

/**
 * Segmented tabs, as in the notebook pages panel. Each tab is as wide as its label plus an equal
 * share of the space left, so a long label ("Aantekeningen") is not cut off beside short ones.
 * Only when the labels together do not fit at the normal size do all of them get one smaller
 * size, down to 11 sp, so the row stays even.
 */
@Composable
internal fun <T> ReaderTabs(tabs: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val base = MaterialTheme.typography.labelLarge
    val labels = tabs.map { label(it) }
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    BoxWithConstraints(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp),
    ) {
        val available = constraints.maxWidth
        val pad = with(density) { (TAB_PADDING * 2).roundToPx() }
        // Measured in semibold, as a selected tab draws, so selecting one never makes it overflow.
        val bold = base.copy(fontWeight = FontWeight.SemiBold)
        val natural = labels.map { measurer.measure(it, bold, maxLines = 1, softWrap = false).size.width + pad + 2 }
        val sum = natural.sum()
        val scale = if (available == Constraints.Infinity || sum <= available) 1f
        else ((available - pad * labels.size).toFloat() / (sum - pad * labels.size)).coerceIn(MIN_TAB_FONT / base.fontSize.value, 1f)
        val size = base.fontSize * scale
        val widths = TabWidths.distribute(
            IntArray(labels.size) { i -> ((natural[i] - pad) * scale).toInt() + pad },
            available,
        )
        Row {
            tabs.forEachIndexed { i, t ->
                val on = t == selected
                Text(
                    text = labels[i],
                    style = base.copy(fontSize = size, lineHeight = base.lineHeight * scale),
                    fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (on) ink.accent else ink.onSurface,
                    maxLines = 1,
                    softWrap = false,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .width(with(density) { widths[i].toDp() })
                        .clip(RoundedCornerShape(10.dp))
                        .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                        .clickable { onSelect(t) }
                        .semantics { role = Role.Tab; this.selected = on }
                        .padding(horizontal = TAB_PADDING, vertical = 8.dp),
                )
            }
        }
    }
}

private val TAB_PADDING = 6.dp
private const val MIN_TAB_FONT = 11f

/** How [ReaderTabs] shares its width between tabs. */
internal object TabWidths {
    /**
     * Each tab gets its [wanted] width and an equal share of what is left of [available]. When
     * the wanted widths do not fit, each gets a share in proportion to what it wanted.
     */
    fun distribute(wanted: IntArray, available: Int): IntArray {
        val n = wanted.size
        if (n == 0) return IntArray(0)
        if (available == Constraints.Infinity) return wanted.copyOf()
        val sum = wanted.sum()
        val out = if (sum <= available) {
            val extra = (available - sum) / n
            IntArray(n) { wanted[it] + extra }
        } else {
            IntArray(n) { (wanted[it].toLong() * available / sum.coerceAtLeast(1)).toInt() }
        }
        // Rounding leftovers go to the last tab, so the row fills its width exactly.
        out[n - 1] += available - out.sum()
        return out
    }
}

/** The five highlight colors as round swatches (DOC-03). */
@Composable
internal fun HighlightSwatches(selected: String?, onPick: (HighlightColor) -> Unit) {
    val ink = LocalInkColors.current
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
        HighlightColor.entries.forEach { c ->
            val on = selected != null && c.hex.equals(selected, ignoreCase = true)
            val name = stringResource(colorName(c))
            Box(
                Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(Color(InkColor.toArgb(c.hex)))
                    .border(BorderStroke(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline), CircleShape)
                    .clickable { onPick(c) }
                    .semantics { contentDescription = name; role = Role.Button }
                    .testTag("highlight-${c.name}"),
            )
        }
    }
}

internal fun colorName(c: HighlightColor): Int = when (c) {
    HighlightColor.Yellow -> R.string.doc_color_yellow
    HighlightColor.Green -> R.string.doc_color_green
    HighlightColor.Blue -> R.string.doc_color_blue
    HighlightColor.Pink -> R.string.doc_color_pink
    HighlightColor.Orange -> R.string.doc_color_orange
}

/** "p. 12", counting from 1. */
@Composable
internal fun pageLabel(page: Int): String = stringResource(R.string.doc_page_short, page + 1)
