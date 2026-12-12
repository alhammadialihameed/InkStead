// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.semantics.semantics
import org.inkstead.app.canvas.WhiteboardMath
import org.inkstead.app.ink.ViewTransform
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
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

internal fun stepZoom(view: ViewTransform, width: Float, height: Float, density: Float, zoomIn: Boolean): ViewTransform {
    val limits = WhiteboardMath.scaleLimits(density)
    return view.zoom(if (zoomIn) 1.25f else 0.8f, width / 2, height / 2, limits.start, limits.endInclusive)
}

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
    onZoom: (Boolean) -> Unit,
    frames: @Composable () -> Unit,
    modifier: Modifier,
    minimap: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    Column(modifier, horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        if (!compact) minimap()
        Surface(shape = RoundedCornerShape(50), color = ink.surfaceRaised) {
            Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) { frames() }
        }
        Surface(
            shape = RoundedCornerShape(50),
            color = ink.surfaceRaised,
            shadowElevation = LumenSurfaces.cardShadow(ink, LocalEink.current),
        ) {
            Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
                val out = stringResource(R.string.canvas_zoom_out)
                InkButton("−", { onZoom(false) }, style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("whiteboard.zoomOut").semantics { contentDescription = out })
                boardZoom(scale, LocalDensity.current.density)?.let { percent ->
                    val value = NumberFormat.getPercentInstance(LocalConfiguration.current.locales[0]).format(percent / 100.0)
                    val spoken = stringResource(R.string.lumen_board_zoom, value)
                    Text(
                        "\u2066$value\u2069",
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurface,
                        modifier = Modifier.testTag("whiteboard.zoom")
                            .clearAndSetSemantics { contentDescription = spoken },
                    )
                }
                InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.canvas_zoom_in), { onZoom(true) },
                    modifier = Modifier.testTag("whiteboard.zoomIn"), tint = ink.onSurface)
                InkIconButton(
                    painterResource(R.drawable.ic_cv_fit), stringResource(R.string.cv_fit_content), onFit,
                    modifier = Modifier.testTag("whiteboard.fit"), tint = ink.onSurface,
                )
            }
        }
        if (compact) minimap()
    }
}
