// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Edit bar (group 2, `design/elements/edit-bar.json`): the labeled actions for what is selected on the page (the lasso
 * bar, the text selection bar, an object's bar). Android ladder step: own control in the shape of Material 3
 * Expressive's floating toolbar: a capsule with the 1 dp edge and a 3 dp shadow, its [InkEditBarItem]s side by side
 * (it scrolls sideways when they don't fit). TalkBack reads its [name] ("Selection actions") as the pane's.
 */
@Composable
fun InkEditBar(name: String, modifier: Modifier = Modifier, items: @Composable RowScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        shape = RoundedCornerShape(24.dp),
        color = EditBarTokens.bar(ink),
        border = BorderStroke(1.dp, EditBarTokens.edge(ink)),
        shadowElevation = 3.dp,
        modifier = modifier.semantics { paneTitle = name },
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.horizontalScroll(rememberScrollState()).padding(4.dp),
            content = items,
        )
    }
}

/**
 * One action in an [InkEditBar]: an [icon] over its [label] (Cut, Copy, Color). [open] marks the one whose menu or
 * palette is open, with its edge; [expandedLabel] and [collapsedLabel] then say so ("Color, collapsed").
 */
@Composable
fun InkEditBarItem(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: Painter? = null,
    enabled: Boolean = true,
    open: Boolean? = null,
    expandedLabel: String = "",
    collapsedLabel: String = "",
) {
    val ink = LocalInkColors.current
    val isOpen = open == true
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(20.dp),
        color = if (isOpen) EditBarTokens.open(ink) else androidx.compose.ui.graphics.Color.Transparent,
        border = if (isOpen) BorderStroke(1.dp, EditBarTokens.openEdge(ink)) else null,
        modifier = modifier
            .heightIn(min = 48.dp)
            .widthIn(min = 56.dp)
            .semantics {
                role = Role.Button
                if (open != null) stateDescription = if (open) expandedLabel else collapsedLabel
            },
    ) {
        val color = when {
            !enabled -> EditBarTokens.disabled(ink)
            isOpen -> EditBarTokens.openLabel(ink)
            else -> EditBarTokens.label(ink)
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)) {
            if (icon != null) Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
            Text(label, style = MaterialTheme.typography.labelMedium, color = color, maxLines = 1)
        }
    }
}
