// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.design.LocalInkColors

/** A result: the note's [name] and where it lives ([place]). */
class InkSwitcherResult(val name: String, val place: String)

/**
 * Quick switcher (group 2, `design/elements/quick-switcher.json`): goes to any notebook, note or PDF by typing part of
 * its name. The field ([placeholder], "Go to"), the [count] of results announced as it changes, and the [results];
 * [highlighted] is the one Enter opens. Android ladder step: none, so our own Dialog with a Material 3 TextField and a
 * list of ListItems. Back closes it ([onDismiss]).
 */
@Composable
fun InkQuickSwitcher(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    count: String,
    results: List<InkSwitcherResult>,
    highlighted: Int,
    onOpen: (Int) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    if (!mayOpenWindow()) return
    val ink = LocalInkColors.current
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = QuickSwitcherTokens.panel(ink),
            border = BorderStroke(1.dp, QuickSwitcherTokens.edge(ink)),
            modifier = modifier.widthIn(max = 560.dp).fillMaxWidth().padding(24.dp).semantics { paneTitle = placeholder },
        ) {
            Column(Modifier.padding(12.dp)) {
                TextField(
                    value = query,
                    onValueChange = onQueryChange,
                    placeholder = { Text(placeholder) },
                    singleLine = true,
                    leadingIcon = { Icon(painterResource(InkIcon.Search.res), contentDescription = null) },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions(onGo = { if (results.isNotEmpty()) onOpen(highlighted) }),
                    shape = RoundedCornerShape(12.dp),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = QuickSwitcherTokens.field(ink),
                        unfocusedContainerColor = QuickSwitcherTokens.field(ink),
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                        focusedTextColor = QuickSwitcherTokens.query(ink),
                        unfocusedTextColor = QuickSwitcherTokens.query(ink),
                        focusedPlaceholderColor = QuickSwitcherTokens.placeholder(ink),
                        unfocusedPlaceholderColor = QuickSwitcherTokens.placeholder(ink),
                        focusedLeadingIconColor = QuickSwitcherTokens.icon(ink),
                        unfocusedLeadingIconColor = QuickSwitcherTokens.icon(ink),
                        cursorColor = QuickSwitcherTokens.action(ink),
                    ),
                    modifier = Modifier.fillMaxWidth(),
                )
                Text(
                    count,
                    style = MaterialTheme.typography.labelMedium,
                    color = QuickSwitcherTokens.place(ink),
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp).semantics { liveRegion = LiveRegionMode.Polite },
                )
                LazyColumn(Modifier.heightIn(max = 400.dp)) {
                    itemsIndexed(results) { i, result ->
                        val top = i == highlighted
                        ListItem(
                            headlineContent = { Text(result.name) },
                            supportingContent = { Text(result.place) },
                            colors = ListItemDefaults.colors(
                                containerColor = if (top) QuickSwitcherTokens.top(ink) else Color.Transparent,
                                headlineColor = if (top) QuickSwitcherTokens.topText(ink) else QuickSwitcherTokens.name(ink),
                                supportingColor = QuickSwitcherTokens.place(ink),
                            ),
                            modifier = Modifier
                                .heightIn(min = 48.dp)
                                .selectable(selected = top, role = Role.Button, interactionSource = null, indication = ripple(), onClick = { onOpen(i) }),
                        )
                    }
                }
            }
        }
    }
}
