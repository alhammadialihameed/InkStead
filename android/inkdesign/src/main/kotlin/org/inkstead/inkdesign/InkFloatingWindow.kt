// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors
import kotlin.math.roundToInt

/**
 * Floating window (group 2, `design/elements/floating-window.json`): a tab lifted over the others in the workspace.
 * Its grab bar carries the [title], Dock beside ([dockLabel]) and Close window ([closeLabel]); dragging the bar moves
 * it ([position], [onMove]). Android ladder step: none, so our own window: a Surface with the 1 dp edge over the
 * workspace (put it in a Box with the workspace). TalkBack reads "[title], floating window" as the pane.
 */
@Composable
fun InkFloatingWindow(
    title: String,
    position: Offset,
    onMove: (Offset) -> Unit,
    dockLabel: String,
    onDock: () -> Unit,
    closeLabel: String,
    onClose: () -> Unit,
    size: DpSize,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    // The drag runs once; it moves from where the window is now.
    val current by rememberUpdatedState(position)
    val move by rememberUpdatedState(onMove)
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = FloatingWindowTokens.fill(ink),
        border = BorderStroke(1.dp, FloatingWindowTokens.edge(ink)),
        shadowElevation = 6.dp,
        modifier = modifier
            .offset { IntOffset(position.x.roundToInt(), position.y.roundToInt()) }
            .size(size)
            .semantics { paneTitle = title },
    ) {
        Column {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .pointerInput(Unit) { detectDragGestures { change, drag -> change.consume(); move(current + drag) } }
                    .padding(start = 12.dp),
            ) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = FloatingWindowTokens.title(ink), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                val buttons = IconButtonDefaults.iconButtonColors(contentColor = FloatingWindowTokens.button(ink))
                IconButton(onClick = onDock, colors = buttons, modifier = Modifier.size(48.dp).semantics { contentDescription = dockLabel }) {
                    Icon(painterResource(InkIcon.Sidebar.res), contentDescription = null)
                }
                IconButton(onClick = onClose, colors = buttons, modifier = Modifier.size(48.dp).semantics { contentDescription = closeLabel }) {
                    Icon(painterResource(InkIcon.Close.res), contentDescription = null)
                }
            }
            HorizontalDivider(color = FloatingWindowTokens.edge(ink))
            Box(Modifier.weight(1f)) { content() }
        }
    }
}
