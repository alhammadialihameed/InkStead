// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Find bar (group 2, `design/elements/find-bar.json`): finds words in the open notebook, note or PDF, under the title
 * bar: the field ([placeholder], "Find in notebook"), the [count] ("2 of 6", announced as it changes), Previous and
 * Next, and Close. Android ladder step: own control (Material 3 has no find bar): a Material 3 TextField and
 * IconButtons in the element's colors. The keyboard's Search goes to the next match. The app passes the names of the
 * buttons in its language ([previousLabel], [nextLabel], [closeLabel]).
 */
@Composable
fun InkFindBar(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    count: String?,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onClose: () -> Unit,
    previousLabel: String,
    nextLabel: String,
    closeLabel: String,
    modifier: Modifier = Modifier,
    hasMatches: Boolean = true,
) {
    val ink = LocalInkColors.current
    Surface(color = FindBarTokens.fill(ink), modifier = modifier.fillMaxWidth()) {
        Column {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 8.dp),
            ) {
                TextField(
                    value = query,
                    onValueChange = onQueryChange,
                    placeholder = { Text(placeholder) },
                    singleLine = true,
                    leadingIcon = { Icon(painterResource(InkIcon.Search.res), contentDescription = null) },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { onNext() }),
                    shape = RoundedCornerShape(12.dp),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = FindBarTokens.field(ink),
                        unfocusedContainerColor = FindBarTokens.field(ink),
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                        focusedTextColor = FindBarTokens.query(ink),
                        unfocusedTextColor = FindBarTokens.query(ink),
                        focusedPlaceholderColor = FindBarTokens.placeholder(ink),
                        unfocusedPlaceholderColor = FindBarTokens.placeholder(ink),
                        focusedLeadingIconColor = FindBarTokens.icon(ink),
                        unfocusedLeadingIconColor = FindBarTokens.icon(ink),
                        cursorColor = FindBarTokens.done(ink),
                    ),
                    modifier = Modifier.weight(1f),
                )
                if (count != null) {
                    Text(
                        count,
                        style = MaterialTheme.typography.labelLarge,
                        color = FindBarTokens.count(ink),
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    )
                }
                val step = IconButtonDefaults.iconButtonColors(contentColor = FindBarTokens.step(ink), disabledContentColor = FindBarTokens.disabled(ink))
                IconButton(onClick = onPrevious, enabled = hasMatches, colors = step, modifier = Modifier.size(48.dp).semantics { contentDescription = previousLabel }) {
                    Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, modifier = Modifier.rotate(180f))
                }
                IconButton(onClick = onNext, enabled = hasMatches, colors = step, modifier = Modifier.size(48.dp).semantics { contentDescription = nextLabel }) {
                    Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null)
                }
                IconButton(
                    onClick = onClose,
                    colors = IconButtonDefaults.iconButtonColors(contentColor = FindBarTokens.done(ink)),
                    modifier = Modifier.size(48.dp).semantics { contentDescription = closeLabel },
                ) { Icon(painterResource(InkIcon.Close.res), contentDescription = null) }
            }
            HorizontalDivider(color = FindBarTokens.edge(ink))
        }
    }
}
