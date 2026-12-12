// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

internal fun labelSize(maximum: Float, fits: (Float) -> Boolean): Float {
    // At the minimum size leave the title intact below the tile, and ellipsize only the label.
    val minimum = minOf(9f, maximum)
    var size = maximum
    while (size > minimum && !fits(size)) size -= .5f
    return size.coerceAtLeast(minimum)
}

/** Phone-Library uses a 108 by 136 cover. The same proportions apply to the recent shelf. */
@Composable
fun LumenNotebookCover(title: String, color: Color) {
    val ink = LocalInkColors.current
    val mono = LocalEink.current
    val cover = if (mono) ink.surface else color
    BoxWithConstraints(Modifier.fillMaxSize().graphicsLayer().jacket(cover, mono)) {
        val unit = maxWidth / 108f
        val shape = RoundedCornerShape(unit * 2.2f)
        val density = LocalDensity.current
        val measurer = rememberTextMeasurer()
        val style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.sp)
        val available = with(density) { (unit * (108f - 18.4f - 28.1f - 13f)).toPx() }
        val font = remember(title, available, style, measurer, density) {
            labelSize(14f * unit.value) { size ->
                measurer.measure(title, style.copy(fontSize = size.sp), softWrap = false, maxLines = 1).size.width <= available
            }
        }
        val paper = if (mono) Modifier.border(1.dp, ink.onSurface, shape)
            else Modifier.dropShadow(shape, Shadow(radius = 1.dp, color = Color.Black.copy(alpha = .2f),
                offset = DpOffset(0.dp, .5.dp)))
        Text(
            title, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
            style = style.copy(fontSize = font.sp, lineHeight = (font * 1.15f).sp),
            color = if (mono) ink.onSurface else Color(0xFF1B2547),
            modifier = Modifier.padding(start = unit * 18.4f, end = unit * 28.1f, top = maxHeight * .2f)
                .fillMaxWidth().then(paper).background(if (mono) ink.surface else Color(0xFFFBF8F1), shape)
                .padding(horizontal = unit * 6.5f, vertical = unit * 4.9f),
        )
    }
}

/** Cache the brushes and retain the drawing in a layer while the lazy shelf scrolls. */
private fun Modifier.jacket(cover: Color, mono: Boolean) = drawWithCache {
    val unit = size.width / 108f
    val rtl = layoutDirection == LayoutDirection.Rtl
    val spine = Color(cover.red * 180f / 232f, cover.green * 83f / 119f, cover.blue * 26f / 46f)
    val binding = Brush.horizontalGradient(listOf(spine, spine.copy(alpha = 0f)), endX = unit * 8.1f)
    val sheen = Brush.radialGradient(listOf(Color.White.copy(alpha = .22f), Color.Transparent),
        center = Offset(size.width * .2f, 0f), radius = size.width * 1.2f * .6f)
    val grain = Brush.horizontalGradient(0f to Color.Black.copy(alpha = .018f),
        .333f to Color.Black.copy(alpha = .018f), .334f to Color.White.copy(alpha = .018f),
        1f to Color.White.copy(alpha = .018f), endX = 3.dp.toPx(), tileMode = TileMode.Repeated)
    val strap = Offset(size.width - unit * 17.8f, 0f)
    val strapSize = Size(unit * 3.8f, size.height)
    onDrawBehind {
        drawRect(cover)
        scale(if (rtl) -1f else 1f, 1f) {
            if (mono) {
                drawLine(Color.Black, Offset(unit * 8.1f, 0f), Offset(unit * 8.1f, size.height), 1.dp.toPx())
            } else {
                drawRect(sheen)
                drawRect(grain)
                drawRect(binding)
            }
            drawRect(if (mono) Color.Black else spine.copy(alpha = .55f), strap, strapSize)
        }
    }
}

/** The near and far layers of the board's --sh-tile. */
fun Modifier.lumenTileShadow(shape: androidx.compose.ui.graphics.Shape, dark: Boolean): Modifier {
    val color = if (dark) Color.Black else Color(0xFF0A0E1E)
    val depth = if (dark) 12.dp else 10.dp
    return dropShadow(shape, Shadow(radius = if (dark) 28.dp else 24.dp, spread = -depth,
        color = color.copy(alpha = if (dark) .70f else .22f), offset = DpOffset(0.dp, depth)))
        .dropShadow(shape, Shadow(radius = 2.dp, offset = DpOffset(0.dp, 1.dp),
            color = color.copy(alpha = if (dark) .40f else .05f)))
}

fun lumenTileEdge(dark: Boolean): Color =
    if (dark) Color.White.copy(alpha = .08f) else Color(0xFF0A0E1E).copy(alpha = .10f)
