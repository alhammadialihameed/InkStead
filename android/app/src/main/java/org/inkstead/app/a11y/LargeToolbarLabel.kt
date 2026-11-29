// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.Text
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics

/**
 * UI-21 item 3: toolbar buttons stop growing at 1.5 times the text size, so past it a long press
 * shows the button's name large in a tooltip. At smaller sizes [content] is left as it is.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LargeToolbarLabel(label: String, content: @Composable () -> Unit) {
    if (!AnnouncementPolicy.showsLargeToolbarLabel(LocalDensity.current.fontScale)) {
        content()
        return
    }
    TooltipBox(
        positionProvider = TooltipDefaults.rememberPlainTooltipPositionProvider(),
        tooltip = { PlainTooltip { Text(label, style = MaterialTheme.typography.headlineSmall) } },
        state = rememberTooltipState(),
        // The anchor answers a long press, so it carries the button's name too.
        modifier = Modifier.semantics { contentDescription = label },
    ) {
        content()
    }
}
