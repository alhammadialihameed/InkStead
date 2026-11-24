// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** One large choice: its [title], the [text] that explains it, a [badge] (Recommended) and a [pill] (why not yet). */
class InkChoice(
    val title: String,
    val text: String? = null,
    val badge: String? = null,
    /** A choice that exists but can't be taken yet: its words stay readable; the pill says why. */
    val pill: String? = null,
)

/**
 * Choice card (group 1, `design/elements/choice-card.json`): two to four large choices, each with a title and a line
 * that explains it, exactly one chosen (where notes live, how to sync, the export format). Android ladder step: none,
 * so our own Card, selectable as a radio button in a selectable group, with a Material 3 RadioButton as the mark at the
 * leading edge. The chosen card has the accent edge, the accent container and the filled mark. TalkBack: "Selected,
 * On this device, Recommended, Your notes stay here. You can sync later. Radio button, 1 of 3".
 */
@Composable
fun InkChoiceCards(
    choices: List<InkChoice>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    require(choices.size in 2..4) { "two to four choices; for more, a list with a check" }
    Column(
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier
            .fillMaxWidth()
            .selectableGroup()
            .semantics { collectionInfo = CollectionInfo(rowCount = choices.size, columnCount = 1) },
    ) {
        choices.forEachIndexed { i, choice -> ChoiceCard(choice, i == selected, i, onSelect) }
    }
}

@Composable
private fun ChoiceCard(choice: InkChoice, chosen: Boolean, index: Int, onSelect: (Int) -> Unit) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    val available = choice.pill == null
    val shape = RoundedCornerShape(16.dp)
    val titleStyle = MaterialTheme.typography.titleMedium
    val firstLine = with(LocalDensity.current) { titleStyle.lineHeight.toDp() }
    Surface(
        shape = shape,
        color = if (chosen) ChoiceCardTokens.selectedFill(ink) else ChoiceCardTokens.fill(ink),
        border = BorderStroke(
            if (chosen) 2.dp else 1.dp,
            when {
                !available -> ChoiceCardTokens.disabled(ink)
                chosen -> ChoiceCardTokens.selectedEdge(ink)
                else -> ChoiceCardTokens.edge(ink)
            },
        ),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .inkFocusRing(interactions, ChoiceCardTokens.focus(ink), corner = 16.dp)
            .selectable(
                selected = chosen,
                enabled = available,
                role = Role.RadioButton,
                interactionSource = interactions,
                indication = ripple(),
                onClick = { onSelect(index) },
            )
            .semantics { collectionItemInfo = CollectionItemInfo(index, 1, 0, 1) },
    ) {
        Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
            // The mark at the leading edge, on the title's first line.
            Box(Modifier.padding(top = ((firstLine - 24.dp) / 2).coerceAtLeast(0.dp))) {
                RadioButton(
                    selected = chosen,
                    onClick = null,
                    enabled = available,
                    colors = RadioButtonDefaults.colors(
                        selectedColor = ChoiceCardTokens.selectedMark(ink),
                        unselectedColor = ChoiceCardTokens.mark(ink),
                        disabledSelectedColor = ChoiceCardTokens.disabled(ink),
                        disabledUnselectedColor = ChoiceCardTokens.disabled(ink),
                    ),
                    modifier = Modifier.heightIn(max = 24.dp),
                )
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        choice.title,
                        style = titleStyle,
                        color = if (chosen) ChoiceCardTokens.selectedTitle(ink) else ChoiceCardTokens.title(ink),
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    choice.badge?.let { Tag(it, ChoiceCardTokens.badgeFill(ink), ChoiceCardTokens.badgeLabel(ink)) }
                }
                choice.text?.let {
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = if (chosen) ChoiceCardTokens.selectedTitle(ink) else ChoiceCardTokens.text(ink))
                }
                choice.pill?.let { Tag(it, ChoiceCardTokens.pillFill(ink), ChoiceCardTokens.pillLabel(ink)) }
            }
        }
    }
}

@Composable
private fun Tag(text: String, fill: androidx.compose.ui.graphics.Color, label: androidx.compose.ui.graphics.Color) {
    Surface(shape = RoundedCornerShape(50), color = fill) {
        Text(text, style = MaterialTheme.typography.labelSmall, color = label, modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp))
    }
}
