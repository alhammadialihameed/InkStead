// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import java.text.NumberFormat
import kotlin.math.roundToInt
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenSurfaces

// A whiteboard has no fixed page width. The view uses display density as its unit scale.
internal fun boardZoom(scale: Float, density: Float): Int? =
    (100f * scale / density).takeIf { it.isFinite() && it > 0f }?.roundToInt()

@Composable
internal fun EmptyBoard(modifier: Modifier) {
    // Paper can stay light in dark mode. Keep the text on its own surface without intercepting pen input.
    InkEmptyState(
        stringResource(R.string.lumen_board_empty),
        text = stringResource(R.string.lumen_board_hint),
        modifier = modifier.widthIn(max = 360.dp).background(LocalInkColors.current.surfaceRaised, RoundedCornerShape(28.dp))
            .testTag("whiteboard.empty"),
    )
}

@Composable
internal fun BoardControls(
    scale: Float,
    compact: Boolean,
    onFit: () -> Unit,
    modifier: Modifier,
    minimap: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    Column(modifier, horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        if (!compact) minimap()
        Surface(
            shape = RoundedCornerShape(50),
            color = ink.surfaceRaised,
            shadowElevation = LumenSurfaces.cardShadow(ink, LocalEink.current),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                boardZoom(scale, LocalDensity.current.density)?.let { percent ->
                    val value = NumberFormat.getPercentInstance(LocalConfiguration.current.locales[0]).format(percent / 100.0)
                    val spoken = stringResource(R.string.lumen_board_zoom, value)
                    Text(
                        "\u2066$value\u2069",
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurface,
                        modifier = Modifier.padding(start = Spacing.s4).testTag("whiteboard.zoom")
                            .clearAndSetSemantics { contentDescription = spoken },
                    )
                }
                InkIconButton(
                    painterResource(R.drawable.ic_cv_fit), stringResource(R.string.cv_fit_content), onFit,
                    modifier = Modifier.testTag("whiteboard.fit"), tint = ink.onSurface,
                )
            }
        }
        if (compact) minimap()
    }
}
