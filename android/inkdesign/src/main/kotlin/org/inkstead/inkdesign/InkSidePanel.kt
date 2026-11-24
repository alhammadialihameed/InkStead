// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Side panel (group 2, `design/elements/side-panel.json`): a panel beside the open note that stays open while you work
 * (Pages, Note info, the transcript, the PDF sidebar). Android ladder step: own control in the shape of Material's
 * standard side sheet: a pane [width] wide at the trailing side with the edge line between it and the page, its
 * [title], header [actions] and Close ([closeLabel]). Put it in a Row after the page, so it pushes the page over; on a
 * phone show the same content in an [InkSheet] instead. Back closes it. TalkBack: "Pages, pane".
 */
@Composable
fun InkSidePanel(
    title: String,
    onClose: () -> Unit,
    closeLabel: String,
    modifier: Modifier = Modifier,
    width: Dp = 320.dp,
    actions: @Composable RowScope.() -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    BackHandler(onBack = onClose)
    Row(modifier.fillMaxHeight()) {
        VerticalDivider(color = SidePanelTokens.edge(ink))
        Surface(color = SidePanelTokens.pane(ink), modifier = Modifier.width(width).fillMaxHeight().semantics { paneTitle = title }) {
            Column {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 16.dp, end = 4.dp),
                ) {
                    Text(title, style = MaterialTheme.typography.titleMedium, color = SidePanelTokens.title(ink), modifier = Modifier.weight(1f))
                    actions()
                    IconButton(
                        onClick = onClose,
                        colors = IconButtonDefaults.iconButtonColors(contentColor = SidePanelTokens.icon(ink)),
                        modifier = Modifier.size(48.dp).semantics { contentDescription = closeLabel },
                    ) { Icon(painterResource(InkIcon.Close.res), contentDescription = null) }
                }
                Column(content = content)
            }
        }
    }
}
