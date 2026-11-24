// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * "Continue in Biology (from iPad, 3 min ago)" (SYN-11), floating over the bottom of the library when another
 * device was active more recently than this one.
 */
@Composable
fun HandoffBanner(handoff: Handoff, now: Long, onOpen: () -> Unit, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.accentContainer,
        contentColor = ink.onAccentContainer,
        shape = MaterialTheme.shapes.large,
        // A floating card over the library (it never pushes the list down).
        shadowElevation = 6.dp,
        modifier = modifier.fillMaxWidth().testTag("handoffBanner"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_device), contentDescription = null, modifier = Modifier.size(22.dp))
            Column(Modifier.weight(1f).padding(horizontal = Spacing.s3)) {
                Text(
                    stringResource(R.string.handoff_continue, isolate(LibraryPaths.stem(handoff.path))),
                    style = MaterialTheme.typography.bodyLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    stringResource(R.string.handoff_from, isolate(handoff.deviceName), relativeTime(handoff.atMs, now)),
                    style = MaterialTheme.typography.bodySmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            InkButton(stringResource(R.string.handoff_dismiss), onDismiss, style = InkButtonStyle.Quiet)
            InkButton(stringResource(R.string.handoff_open), onOpen, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("handoffOpen"))
        }
    }
}
