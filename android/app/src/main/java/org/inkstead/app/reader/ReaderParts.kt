// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.ink.InkColor

/** An icon button in a reader title bar; [pressed] shows a mode that is on. */
@Composable
internal fun ReaderButton(icon: Int, label: Int, enabled: Boolean = true, pressed: Boolean = false, tag: String? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    IconButton(
        onClick = onClick,
        enabled = enabled,
        colors = IconButtonDefaults.iconButtonColors(
            containerColor = if (pressed) ink.accentContainer else Color.Transparent,
            contentColor = if (pressed) ink.onAccentContainer else ink.onSurface,
            disabledContentColor = ink.onSurfaceMuted.copy(alpha = 0.5f),
        ),
        modifier = if (tag != null) Modifier.testTag(tag) else Modifier,
    ) {
        Icon(painterResource(icon), contentDescription = stringResource(label))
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

/** Segmented tabs, as in the notebook pages panel. */
@Composable
internal fun <T> ReaderTabs(tabs: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp),
    ) {
        tabs.forEach { t ->
            val on = t == selected
            Text(
                text = label(t),
                style = MaterialTheme.typography.labelLarge,
                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                color = if (on) ink.accent else ink.onSurface,
                maxLines = 1,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                    .clickable { onSelect(t) }
                    .semantics { role = Role.Tab; this.selected = on }
                    .padding(vertical = 8.dp),
            )
        }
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
