// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** An open note in the strip: its [title], and the words for closing it ("Close Lecture 4.pdf"). */
class InkDocumentTab(val title: String, val closeLabel: String)

/** A tab's menu entry, also offered to TalkBack as a custom action (Open beside, Float, Close tab). */
class InkTabAction(val label: String, val onClick: (Int) -> Unit)

/**
 * Document tabs (group 2, `design/elements/document-tabs.json`): the strip of open notes on tablets and a foldable's
 * inner screen. The open tab is in front with its × ([InkDocumentTab.closeLabel]); then + ([newLabel]). The strip
 * scrolls when the tabs don't fit. Android ladder step: none, so our own strip, each tab selectable as a tab ("Selected,
 * Lecture 4.pdf, tab, 2 of 3"), its [actions] as TalkBack's custom actions.
 */
@Composable
fun InkDocumentTabs(
    tabs: List<InkDocumentTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    onClose: (Int) -> Unit,
    newLabel: String,
    onNew: () -> Unit,
    modifier: Modifier = Modifier,
    actions: List<InkTabAction> = emptyList(),
) {
    val ink = LocalInkColors.current
    Surface(color = DocumentTabsTokens.strip(ink), modifier = modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier
                    .weight(1f, fill = false)
                    .padding(4.dp)
                    .semantics { collectionInfo = CollectionInfo(rowCount = 1, columnCount = tabs.size) },
            ) {
                itemsIndexed(tabs) { i, tab ->
                    val open = i == selected
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = if (open) DocumentTabsTokens.open(ink) else androidx.compose.ui.graphics.Color.Transparent,
                        border = if (open) BorderStroke(1.dp, DocumentTabsTokens.openEdge(ink)) else null,
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .widthIn(max = 240.dp)
                            .selectable(selected = open, role = Role.Tab, interactionSource = null, indication = ripple(), onClick = { onSelect(i) })
                            .semantics {
                                collectionItemInfo = CollectionItemInfo(0, 1, i, 1)
                                if (actions.isNotEmpty()) customActions = actions.map { a -> CustomAccessibilityAction(a.label) { a.onClick(i); true } }
                            },
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 12.dp)) {
                            Text(
                                tab.title,
                                style = MaterialTheme.typography.labelLarge,
                                color = if (open) DocumentTabsTokens.openLabel(ink) else DocumentTabsTokens.label(ink),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false),
                            )
                            if (open) {
                                IconButton(
                                    onClick = { onClose(i) },
                                    colors = IconButtonDefaults.iconButtonColors(contentColor = DocumentTabsTokens.close(ink)),
                                    modifier = Modifier.size(48.dp).semantics { contentDescription = tab.closeLabel },
                                ) { Icon(painterResource(InkIcon.Close.res), contentDescription = null, modifier = Modifier.size(18.dp)) }
                            } else {
                                androidx.compose.foundation.layout.Spacer(Modifier.size(12.dp))
                            }
                        }
                    }
                }
            }
            IconButton(
                onClick = onNew,
                colors = IconButtonDefaults.iconButtonColors(contentColor = DocumentTabsTokens.button(ink)),
                modifier = Modifier.size(48.dp).semantics { contentDescription = newLabel },
            ) { Icon(painterResource(InkIcon.Plus.res), contentDescription = null) }
        }
    }
}
