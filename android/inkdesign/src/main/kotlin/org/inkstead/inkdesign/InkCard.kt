// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Card (group 2, `design/elements/card.json`): a raised block that groups one thing to know or do: a [title], an
 * optional [icon] (in the accent) and [text], [content] for its rows or numbers, and at most one main action
 * ([action]: an [InkButton]). Android ladder step: native, the Material 3 OutlinedCard in the element's colors with
 * the 1 dp edge. Buttons wrap under the text when they no longer fit; the card grows, never cuts text.
 * TalkBack reads it as one: "Synced. 4 devices, last change 2 minutes ago", then the button.
 */
@Composable
fun InkCard(
    title: String,
    modifier: Modifier = Modifier,
    text: String? = null,
    icon: Painter? = null,
    action: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit = {},
) {
    val ink = LocalInkColors.current
    OutlinedCard(
        colors = CardDefaults.outlinedCardColors(containerColor = CardTokens.fill(ink), contentColor = CardTokens.title(ink)),
        border = BorderStroke(1.dp, CardTokens.edge(ink)),
        modifier = modifier.fillMaxWidth(),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (icon != null) Icon(icon, contentDescription = null, tint = CardTokens.icon(ink), modifier = Modifier.size(20.dp))
                    Text(title, style = MaterialTheme.typography.titleMedium, color = CardTokens.title(ink))
                }
                if (text != null) Text(text, style = MaterialTheme.typography.bodyMedium, color = CardTokens.text(ink))
            }
            content()
            if (action != null) action()
        }
    }
}

/**
 * A quick action card (the variant "Quick action"): the whole card is one button ("Import PDF, From Files or another
 * app, button"), with the stronger edge of a clickable card. Material 3's clickable OutlinedCard.
 */
@Composable
fun InkActionCard(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    text: String? = null,
    icon: Painter? = null,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    OutlinedCard(
        onClick = onClick,
        enabled = enabled,
        colors = CardDefaults.outlinedCardColors(
            containerColor = CardTokens.fill(ink),
            contentColor = CardTokens.title(ink),
            disabledContainerColor = CardTokens.fill(ink),
            disabledContentColor = CardTokens.disabled(ink),
        ),
        border = BorderStroke(1.dp, if (enabled) CardTokens.actionEdge(ink) else CardTokens.disabled(ink)),
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp),
    ) {
        Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) Icon(icon, contentDescription = null, tint = if (enabled) CardTokens.icon(ink) else CardTokens.disabled(ink))
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = if (enabled) CardTokens.title(ink) else CardTokens.disabled(ink))
                if (text != null) Text(text, style = MaterialTheme.typography.bodyMedium, color = if (enabled) CardTokens.text(ink) else CardTokens.disabled(ink))
            }
        }
    }
}

/** A fact on an info card (the variant "Info card"): the [label] and its [value], the value under it when it doesn't fit. */
@Composable
fun InkInfoRow(label: String, value: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    SideOrUnder(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = CardTokens.text(ink))
        Text(value, style = MaterialTheme.typography.bodyMedium, color = CardTokens.title(ink))
    }
}
