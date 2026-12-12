// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** The board's 24-unit symbols. Drawing B and I keeps their shape independent of the note font. */
internal enum class MarkdownGlyph(val outline: String) {
    Bold("M7 5H13.4C18 5 19 10 16 11.6C20 13.5 18.3 19 13.8 19H7Z " +
        "M10 7.6V10.6H13.2C15.3 10.6 15.3 7.6 13.2 7.6Z M10 13.2V16.4H13.7C16 16.4 16 13.2 13.7 13.2Z"),
    Italic("M10 5H20V7.5H16.3L10.8 16.5H14V19H4V16.5H7.7L13.2 7.5H10Z"),
    Reader("M4 4H20Q22 4 22 6V18Q22 20 20 20H4Q2 20 2 18V6Q2 4 4 4Z " +
        "M4 6V18H11V6Z M13 6V18H20V6Z M14 8H19V9.5H14Z M14 11H19V12.5H14Z M14 14H18V15.5H14Z"),
    AddLink("M11 7H7A5 5 0 0 0 7 17H11V15H7A3 3 0 0 1 7 9H11Z " +
        "M13 7H17A5 5 0 0 1 22 12H20A3 3 0 0 0 17 9H13Z M8 11H16V13H8Z M17 14H19V17H22V19H19V22H17V19H14V17H17Z"),
    Insert("M5 3H19Q21 3 21 5V19Q21 21 19 21H5Q3 21 3 19V5Q3 3 5 3Z M5 5V19H19V5Z M11 7H13V11H17V13H13V17H11V13H7V11H11Z"),
}

@Composable
internal fun MarkdownGlyph.painter(): Painter {
    val tint = LocalInkColors.current.onSurface
    // Painter reports pixels. The board and toolbar specify the icon in dp.
    val side = with(LocalDensity.current) { 24.dp.toPx() }
    return remember(this, tint, side) {
        val path = PathParser().parsePathString(outline).toPath().apply { fillType = PathFillType.EvenOdd }
        object : Painter() {
            override val intrinsicSize = Size(side, side)
            override fun DrawScope.onDraw() {
                scale(size.width / 24f, size.height / 24f, pivot = Offset.Zero) { drawPath(path, tint) }
            }
        }
    }
}
