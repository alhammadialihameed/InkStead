// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Page position pill (group 2, `design/elements/page-position-pill.json`), the variants "Page number pill" and "Zoom
 * pill": where you are while you scroll or zoom ([text]: "47 / 48", "150 %"). Android ladder step: none, so our own
 * pill. With [onClick] it is a button that opens Go to page; [spoken] is what TalkBack says ("Page 47 of 48"). The
 * screen fades it out 2 s after scrolling stops. The scrubber with a thumbnail is a separate piece still to come.
 */
@Composable
fun InkPagePill(text: String, spoken: String, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(50)
    val inner: @Composable () -> Unit = {
        Text(text, style = MaterialTheme.typography.labelLarge, color = PagePositionPillTokens.label(ink), modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
    }
    val semantics = Modifier.heightIn(min = 48.dp).semantics { contentDescription = spoken }
    if (onClick != null) {
        Surface(onClick = onClick, shape = shape, color = PagePositionPillTokens.fill(ink), border = BorderStroke(1.dp, PagePositionPillTokens.edge(ink)), modifier = modifier.then(semantics)) {
            androidx.compose.foundation.layout.Box(contentAlignment = androidx.compose.ui.Alignment.Center) { inner() }
        }
    } else {
        Surface(shape = shape, color = PagePositionPillTokens.fill(ink), border = BorderStroke(1.dp, PagePositionPillTokens.edge(ink)), modifier = modifier.then(semantics)) {
            androidx.compose.foundation.layout.Box(contentAlignment = androidx.compose.ui.Alignment.Center) { inner() }
        }
    }
}
