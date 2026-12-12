// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import org.inkstead.app.ink.EditorTool
import org.inkstead.inkdesign.LumenFigure

@Composable
internal fun LumenToolArt(tool: EditorTool, color: Color, modifier: Modifier, excerpt: Boolean = false) {
    val figure = when (tool) {
        EditorTool.Fountain -> LumenFigure.Fountain
        EditorTool.Ballpoint -> LumenFigure.Ballpoint
        EditorTool.Pencil -> LumenFigure.Pencil
        EditorTool.Brush -> LumenFigure.Brush
        EditorTool.Highlighter -> LumenFigure.Highlighter
        EditorTool.Eraser -> LumenFigure.Eraser
        EditorTool.Lasso -> LumenFigure.Lasso
        EditorTool.Shapes -> LumenFigure.Shapes
        EditorTool.Text -> LumenFigure.Text
        EditorTool.Space -> LumenFigure.Space
        EditorTool.SoftPaint -> LumenFigure.SoftPaint
        EditorTool.Laser -> LumenFigure.Laser
        EditorTool.Calligraphy -> LumenFigure.Calligraphy
        EditorTool.Watercolor -> LumenFigure.Watercolor
        EditorTool.Tape -> LumenFigure.Tape
        EditorTool.Measure -> LumenFigure.Measure
    }
    org.inkstead.inkdesign.LumenToolArt(figure, color, modifier, excerpt)
}
