// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.library.LibraryItem

/**
 * "Your library is ready" (flow 11): under the library's notebooks after the first run made a new
 * library on this device. It says where the library lives and offers the sample notebook or a new
 * one; the line under it removes the sample. It stays until its close button hides it.
 */
@Composable
fun LibraryReadyCard(
    sample: LibraryItem?,
    onOpenSample: (LibraryItem) -> Unit,
    onNewNotebook: () -> Unit,
    onDeleteSample: (LibraryItem) -> Unit,
    onHide: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val phone = LocalConfiguration.current.smallestScreenWidthDp < 600
    val place = stringResource(if (phone) R.string.ready_place_phone else R.string.ready_place_tablet)
    val line = stringResource(if (sample != null) R.string.ready_with_sample else R.string.ready_without_sample)
    Column(modifier.fillMaxWidth().testTag("libraryReady"), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(18.dp),
            border = BorderStroke(1.dp, ink.outline.copy(alpha = 0.7f)),
            modifier = Modifier.fillMaxWidth(),
        ) {
            BoxWithConstraints {
                // The buttons sit beside the words when there is room, as in the design.
                val wide = maxWidth >= 640.dp && LocalDensity.current.fontScale < 1.5f
                Row(verticalAlignment = Alignment.Top, modifier = Modifier.padding(start = 22.dp, top = 20.dp, bottom = 20.dp, end = 8.dp)) {
                    if (wide) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp), modifier = Modifier.weight(1f)) {
                            BrandMark(Modifier.height(40.dp).width(34.dp))
                            Words(place, line, Modifier.weight(1f))
                            Buttons(sample, onOpenSample, onNewNotebook)
                        }
                    } else {
                        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                                BrandMark(Modifier.height(40.dp).width(34.dp))
                                Words(place, line, Modifier.weight(1f))
                            }
                            // A button that does not fit beside the other goes under it, so a
                            // label never breaks inside a word ("New / note / book", #255).
                            androidx.compose.foundation.layout.FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                            ) { Buttons(sample, onOpenSample, onNewNotebook) }
                        }
                    }
                    IconButton(onClick = onHide, modifier = Modifier.padding(start = Spacing.s2).testTag("libraryReadyHide")) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.ready_hide), tint = ink.onSurfaceMuted)
                    }
                }
            }
        }
        if (sample != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Icon(painterResource(R.drawable.ic_info), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.ready_no_sample), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                TextButton(onClick = { onDeleteSample(sample) }, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("libraryReadyDelete")) {
                    Text(stringResource(R.string.ready_delete_sample), style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = ink.accent)
                }
            }
        }
    }
}

@Composable
private fun Words(place: String, line: String, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(modifier) {
        Text(
            stringResource(R.string.ready_title),
            style = MaterialTheme.typography.titleMedium.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold, fontSize = 18.sp, lineHeight = 24.sp),
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() },
        )
        Text("$place $line", style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp))
    }
}

@Composable
private fun Buttons(sample: LibraryItem?, onOpenSample: (LibraryItem) -> Unit, onNewNotebook: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(12.dp)
    if (sample != null) {
        OutlinedButton(
            onClick = { onOpenSample(sample) },
            shape = shape,
            border = BorderStroke(1.dp, ink.outline),
            colors = ButtonDefaults.outlinedButtonColors(containerColor = ink.surfaceRaised, contentColor = ink.onSurface),
            modifier = Modifier.heightIn(min = Size.hitTarget).testTag("libraryReadyOpen"),
        ) { Text(stringResource(R.string.ready_open_sample), fontWeight = FontWeight.SemiBold, maxLines = 1) }
    }
    Button(
        onClick = onNewNotebook,
        shape = shape,
        colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
        modifier = Modifier.heightIn(min = Size.hitTarget).testTag("libraryReadyNew"),
    ) {
        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.new_notebook), fontWeight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.padding(start = Spacing.s2))
    }
}
