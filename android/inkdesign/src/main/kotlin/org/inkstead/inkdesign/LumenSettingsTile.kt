// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * The hue of a Settings group's tile (Lumen board settings.js `PAGES`), the same fills as Apple Lumen's tiles, so a
 * group has one colour on every device. The same in light and dark, as the board draws them.
 */
enum class LumenTileHue(val fill: Color) {
    Gray(Color(0xFF8B8D98)),
    Blue(Color(0xFF1F5EFF)),
    Orange(Color(0xFFE8772E)),
    Slate(Color(0xFF5B6B8C)),
    Teal(Color(0xFF12A594)),
    Green(Color(0xFF46A758)),
    Red(Color(0xFFE5484D)),
    Pink(Color(0xFFE07A98)),
    Purple(Color(0xFF8E4EC6)),
    Yellow(Color(0xFFE3AE2A)),
    Cobalt(Color(0xFF2F6FDB)),
    Brown(Color(0xFFA07553)),
    Navy(Color(0xFF1B2547)),
}

object LumenSettingsTileLook {
    /**
     * Whether a tile drops its hue for the Settings rows' own tile (accent fill, on-accent-fill symbol, checked at 3:1
     * in every theme): in e-ink mode and wherever the theme has no glow, which is high contrast and Increase contrast.
     */
    fun isPlain(colors: InkTokens.Colors, eink: Boolean): Boolean = eink || !LumenGlowLight.shows(colors)

    /** The tile's side and corner (kit css.js `row-icon`): 30 dp with 8 dp corners. */
    val side: Dp = 30.dp
    val corner: Dp = 8.dp
}

/**
 * The coloured tile in front of a Settings group on the Lumen list: a rounded square with a white symbol. Decoration:
 * the group's name beside it says what it is, so TalkBack skips it.
 */
@Composable
fun LumenSettingsTile(icon: Painter, hue: LumenTileHue, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    val shape = RoundedCornerShape(LumenSettingsTileLook.corner)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(LumenSettingsTileLook.side)
            .background(if (plain) SettingsRowsTokens.tile(ink) else hue.fill, shape)
            .clearAndSetSemantics {},
    ) {
        Icon(icon, contentDescription = null, tint = if (plain) SettingsRowsTokens.tileSymbol(ink) else Color.White, modifier = Modifier.size(18.dp))
    }
}

/**
 * The app icon's art (design/logo/app-icon), drawn the same in every theme as the icon on the home screen: the blue
 * Lumen tile with its soft light from the top, the white arch with the dot of the i cut out, and the yellow door.
 */
object LumenBrandArt {
    val headlineLight = listOf(Color(0xFF1F5EFF), Color(0xFF5B3FD6))
    val headlineDark = listOf(Color(0xFF7DA3FF), Color(0xFFB9A8FF))
    val tile = listOf(Color(0xFF4F86FF), Color(0xFF1F5EFF), Color(0xFF1236B8))
    val highlight = listOf(Color(0x38FFFFFF), Color(0x00FFFFFF))
    val arch = Color(0xFFFFFFFF)
    val door = Color(0xFFFFE24D)
    val edge = Color(0x1A000000)
}

/**
 * The Lumen Arch tile (the main logo): the app lock's mark in the Lumen design. In e-ink mode the flat black mark on
 * white, with an edge, as the flat icon is meant for e-paper. Decoration; the lock's title names the app.
 */
@Composable
fun LumenBrandTile(side: Dp, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val shape = RoundedCornerShape(side * 21f / 76f)
    Canvas(
        modifier
            .size(side)
            .clip(shape)
            .then(if (eink) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier.border(0.5.dp, LumenBrandArt.edge, shape))
            .clearAndSetSemantics {},
    ) {
        if (eink) {
            drawRect(ink.surface)
        } else {
            drawRect(Brush.linearGradient(LumenBrandArt.tile, Offset.Zero, Offset(size.width, size.height)))
            drawRect(Brush.verticalGradient(LumenBrandArt.highlight, 0f, size.height / 2f), size = size.copy(height = size.height / 2f))
        }
        // The arch is 66 of the icon's 120 high, a little below the centre.
        val k = size.height * 66f / 120f / 66f
        val left = (size.width - 56f * k) / 2f
        val top = (size.height - 66f * k) / 2f + size.height * 3f / 120f
        fun arch(x0: Float, x1: Float, y0: Float, y1: Float) = Path().apply {
            val r = (x1 - x0) / 2f
            moveTo(left + x0 * k, top + y1 * k)
            lineTo(left + x0 * k, top + (y0 + r) * k)
            arcTo(Rect(left + x0 * k, top + y0 * k, left + x1 * k, top + (y0 + 2 * r) * k), 180f, 180f, false)
            lineTo(left + x1 * k, top + y1 * k)
            close()
        }
        val body = arch(0f, 56f, 0f, 66f).apply {
            addOval(Rect(left + 22.5f * k, top + 10.5f * k, left + 33.5f * k, top + 21.5f * k))
            fillType = PathFillType.EvenOdd
        }
        drawPath(body, if (eink) ink.onSurface else LumenBrandArt.arch)
        drawPath(arch(18.5f, 37.5f, 33.5f, 66f), if (eink) ink.surface else LumenBrandArt.door)
    }
}
