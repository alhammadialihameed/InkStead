// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.inkstead.app.design.LocalInkColors

/**
 * Popover (group 2, `design/elements/popover.json`): a small floating panel anchored to what opened it, for settings
 * you change and see at once (pen settings, quick menus, a card mark's details). Android ladder step: own control in a
 * Compose Popup (Material 3 has no popover): a Surface with the 1 dp edge and a 3 dp shadow. It closes on a tap outside
 * and on Back ([onDismiss]); the app also closes it when the pen touches the page. [alignment] and [offset] place it
 * beside its anchor, away from the writing hand. TalkBack reads the [title] as the pane's name.
 */
@Composable
fun InkPopover(
    title: String,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    alignment: Alignment = Alignment.TopStart,
    offset: IntOffset = IntOffset(0, 0),
    content: @Composable ColumnScope.() -> Unit,
) {
    if (!mayOpenWindow()) return
    val ink = LocalInkColors.current
    Popup(
        alignment = alignment,
        offset = offset,
        onDismissRequest = onDismiss,
        properties = PopupProperties(focusable = true, dismissOnBackPress = true, dismissOnClickOutside = true),
    ) {
        Surface(
            shape = RoundedCornerShape(16.dp),
            color = PopoverTokens.panel(ink),
            border = BorderStroke(1.dp, PopoverTokens.edge(ink)),
            shadowElevation = 3.dp,
            modifier = modifier.widthIn(max = 360.dp).semantics { paneTitle = title },
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = PopoverTokens.title(ink))
                content()
            }
        }
    }
}
