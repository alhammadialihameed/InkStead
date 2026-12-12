// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.PathParser
import org.inkstead.app.design.LocalEink

/** Shapes of the Lumen toolbar illustrations, independent of editor state. */
enum class LumenFigure {
    Fountain, Ballpoint, Pencil, Brush, Highlighter, Eraser, Lasso, Shapes, Text, Space,
    SoftPaint, Laser, Calligraphy, Watercolor, Tape, Measure,
}

// The 36 × 84 viewport of toolArt. Barrels extend to y=90 so the tray can crop them at its edge.
// Keep the paths and object-relative gradients out of the animation's draw loop.
private class Figure(private val ink: Color, eink: Boolean) {
    private val layers = mutableListOf<DrawScope.() -> Unit>()
    private val edge = if (eink) Color.Black else Color(0x290A0E1E)
    private val graphite = Color(0xFF5B6170)
    private val dark = Color(0xFF3B404C)

    private enum class Material(val start: Long, val stop: Float, val mid: Long, val end: Long) {
        Body(0xFFFFFFFF, .55f, 0xFFF7F8FA, 0xFFDADDE4),
        Metal(0xFFF4F5F8, .45f, 0xFFC9CED8, 0xFF8E95A3),
        Grip(0xFF4A4F5C, .5f, 0xFF22252D, 0xFF121318),
        Wood(0xFFF3D9B1, .6f, 0xFFE2BE8A, 0xFFC79D63),
    }

    private val flat = eink

    private fun part(data: String, material: Material = Material.Body, outline: Boolean = true) {
        val path = PathParser().parsePathString(data).toPath()
        val bounds = path.getBounds()
        val brush = with(material) {
            Brush.horizontalGradient(0f to Color(start), stop to Color(mid), 1f to Color(end), startX = bounds.left, endX = bounds.right)
        }
        layers += {
            if (flat) drawPath(path, Color(material.mid)) else drawPath(path, brush)
            if (outline) drawPath(path, edge, style = Stroke(.6f))
        }
    }

    private fun fill(data: String, color: Color = ink, outline: Color? = null) {
        val path = PathParser().parsePathString(data).toPath()
        layers += {
            drawPath(path, color)
            if (outline != null) drawPath(path, outline, style = Stroke(.6f))
        }
    }

    private fun line(data: String, color: Color, width: Float) {
        val path = PathParser().parsePathString(data).toPath()
        layers += { drawPath(path, color, style = Stroke(width, cap = StrokeCap.Round)) }
    }

    private fun band(x: Float, y: Float, height: Float, color: Color = ink) {
        layers += { drawRect(color, Offset(x, y), Size(36 - 2 * x, height)) }
    }

    fun build(tool: LumenFigure, excerpt: Boolean) = apply {
        when (tool) {
            LumenFigure.Fountain -> {
                part("M8 90V41q0-7 5.5-10h9Q28 34 28 41v49z")
                band(8f, 47f, 4.5f)
                part("M12.5 31L14.2 19.5h7.6L23.5 31z", Material.Grip, false)
                part("M14.2 19.5L18 3.5l3.8 16z", Material.Metal)
                layers += {
                    drawLine(dark, Offset(18f, 5.5f), Offset(18f, 15f), .8f)
                    drawCircle(dark, 1.1f, Offset(18f, 15.4f))
                    drawCircle(ink, 1.3f, Offset(18f, 4.2f))
                }
            }
            LumenFigure.Ballpoint, LumenFigure.Pencil -> {
                part("M9 90V34h18v56z")
                band(9f, 44f, 4f)
                if (tool == LumenFigure.Pencil) {
                    part("M9 34l9-24 9 24z", Material.Wood)
                    fill("M15.2 17.5L18 10l2.8 7.5z")
                } else {
                    part("M9 34l7.3-19h3.4L27 34z")
                    fill("M16.3 15L18 9.5l1.7 5.5z")
                }
            }
            LumenFigure.Highlighter -> {
                part("M7 90V37h22v53z")
                band(7f, 47f, 4.5f)
                part("M10.5 37V25h15v12z")
                fill("M12.5 25V13l11 6.5V25z", ink, Color(0x40785A00))
                if (excerpt) layers += {
                    drawRect(ink, Offset(7f, 6f), Size(22f, 22f), style = Stroke(1.6f, pathEffect = dash))
                }
            }
            LumenFigure.Eraser -> {
                part("M8 90V24q0-8 8-8h4q8 0 8 8v66z")
                fill("M8 32V24q0-8 8-8h4q8 0 8 8v8z", Color(0xFFEDE6E1), edge)
                band(8f, 32f, 3f, Color(0xFFC9CED8))
            }
            LumenFigure.Lasso -> {
                part("M9 90V31l9-17 9 17v59z")
                fill("M14.5 21L18 14l3.5 7z", graphite)
                layers += { drawOval(graphite, Offset(12f, 42.6f), Size(12f, 8.8f), style = Stroke(1.3f, pathEffect = dash)) }
                line("M21.5 50.5q1.5 3-.5 5.5", graphite, 1.3f)
            }
            LumenFigure.Shapes, LumenFigure.Text, LumenFigure.Space -> {
                part("M8 90V30h20v60z")
                when (tool) {
                    LumenFigure.Text -> line("M12 14h12M18 14v14", dark, 2.2f)
                    LumenFigure.Space -> line("M18 9v18M13 14l5-5 5 5M13 22l5 5 5-5", dark, 1.6f)
                    else -> layers += {
                        drawCircle(graphite, 7f, Offset(15f, 20f), style = Stroke(1.6f))
                        drawRoundRect(graphite, Offset(17f, 18f), Size(10f, 10f), androidx.compose.ui.geometry.CornerRadius(1f), style = Stroke(1.6f))
                    }
                }
            }
            LumenFigure.Brush -> {
                part("M10 90V40h16v50z")
                band(10f, 48f, 4f)
                part("M11 40V33h14v7z", Material.Metal)
                fill("M12 33q0-10 6-24 6 14 6 24z")
            }
            LumenFigure.SoftPaint, LumenFigure.Laser -> {
                part("M8 90V36h20v54z")
                band(8f, 46f, 5f)
                part("M11 36V27h14v9z")
                fill("M13 27q0-9 5-12 5 3 5 12z")
                if (tool == LumenFigure.Laser) line("M18 4v7", ink, 2f)
            }
            LumenFigure.Calligraphy -> {
                part("M9 90V38h18v52z", Material.Grip, false)
                band(9f, 46f, 3.5f)
                part("M11 38l3-12h8l3 12z", Material.Metal)
                part("M14 26l1-14h6l1 14z", Material.Metal)
                fill("M15 12h6v-2h-6z")
            }
            LumenFigure.Watercolor -> {
                part("M10 90V42h16v48z", Material.Wood)
                band(10f, 50f, 4f)
                part("M11 42v-6h14v6z", Material.Metal)
                fill("M12 36q-1-12 6-27 7 15 6 27z", ink.copy(alpha = .75f))
            }
            LumenFigure.Tape -> {
                part("M4 90V35q0-5 5-5h18q5 0 5 5v55z")
                layers += { drawCircle(Color(0xFFB7BCC7), 9f, Offset(18f, 52f), style = Stroke(2f)) }
                fill("M8 30V14h20v16z", ink.copy(alpha = .85f))
                line("M8 18h20M8 23h20", Color.White.copy(alpha = .6f), 1.6f)
            }
            LumenFigure.Measure -> {
                part("M9 92V14.5q0-2.5 2.5-2.5h13q2.5 0 2.5 2.5V92z")
                repeat(10) { line("M9 ${18 + it * 6}h${if (it % 2 == 0) 7 else 4}", Color(0xFF7A8090), .9f) }
            }
        }
    }

    fun paint(scope: DrawScope) = layers.forEach { it(scope) }

    private val dash by lazy { PathEffect.dashPathEffect(floatArrayOf(2.2f, 2f)) }
}

@Composable
fun LumenToolArt(tool: LumenFigure, color: Color, modifier: Modifier, excerpt: Boolean = false) {
    val eink = LocalEink.current
    val figure = remember(tool, color, eink, excerpt) { Figure(color, eink).build(tool, excerpt) }
    Canvas(modifier) {
        val factor = minOf(size.width / 36, size.height / 84)
        translate((size.width - factor * 36) / 2, (size.height - factor * 84) / 2) {
            scale(factor, factor, Offset.Zero) {
                if (tool == LumenFigure.Measure) rotate(-14f, Offset(18f, 50f)) { figure.paint(this) }
                else figure.paint(this)
            }
        }
    }
}
