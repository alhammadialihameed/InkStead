// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.reader

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.LocalInkColors

/** The publication keeps its own direction even when the controls run the other way. */
@Composable
internal fun LumenReaderTitle(title: String, subtitle: String, modifier: Modifier, subtitleTag: String) {
    val ink = LocalInkColors.current
    Column(modifier) {
        Text(
            title, Modifier.semantics { heading() }, color = ink.onSurface,
            style = MaterialTheme.typography.titleMedium.copy(
                fontWeight = FontWeight.Medium, fontSize = 20.sp, lineHeight = 26.sp,
                textDirection = TextDirection.Content,
            ),
            maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        if (subtitle.isNotBlank()) Text(
            subtitle, Modifier.testTag(subtitleTag), color = ink.onSurfaceMuted,
            style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, lineHeight = 17.sp),
            maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}
