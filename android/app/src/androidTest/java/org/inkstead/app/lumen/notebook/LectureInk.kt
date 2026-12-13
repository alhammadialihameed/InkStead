// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import kotlin.math.cos
import kotlin.math.sin

// Small pen paths, each pair of digits a point on a 10 by 10 grid. Spaces lift the pen.
// The letter baselines vary a little. Everything goes through the ordinary stroke commit.
private val letters = mapOf(
    'L' to "1006086877", 'T' to "0060 3038", 'U' to "000628475760", 'W' to "0018345870",
    'Q' to "403010030618385768635040 4569", 'P' to "08004061534404", 'V' to "002860",
    'A' to "083068 1555", 'B' to "080040515334045466574808", 'C' to "61100306184867",
    'D' to "080030516366473808", 'E' to "60000868 0454", 'I' to "0060 3038 0868",
    'Δ' to "08306808", '1' to "023038 1858", '4' to "4058 400666", '0' to "30100306184857524030",
    'a' to "535743231416283847535856", 'b' to "00081733335456381807",
    'c' to "53230406183857", 'd' to "53230406183847505867", 'e' to "06255443230406183857",
    'f' to "5020121929 0444", 'g' to "5323040618384753583919", 'h' to "0008062333545867",
    'i' to "13172837 1011", 'k' to "0008 530558", 'l' to "171011081827",
    'm' to "030804233438342353646877", 'n' to "0308052333545867", 'o' to "432304061838575443",
    'p' to "030905233354563807", 'r' to "030805233344", 's' to "5313041546573808",
    't' to "20263847 0343", 'u' to "0306183856535767", 'v' to "032853",
    'w' to "0318345873", 'y' to "03173853583919", '=' to "0363 0666", '-' to "0464",
    ':' to "2324 2728", ',' to "2719", '.' to "1718", '/' to "6009",
)

internal fun writeLecture(editor: EditorController) {
    val navy = "#1B2547FF"
    val red = "#C8372DFF"
    fun stroke(points: List<Pair<Float, Float>>) {
        editor.commitStroke(points.mapIndexed { i, (x, y) -> InkPoint(x, y, .58f + .07f * sin(i.toFloat()), 1.2f, 0f, i * 8) })
    }
    fun line(vararg xy: Int) = stroke(xy.toList().chunked(2).map { it[0].toFloat() to it[1].toFloat() })
    fun write(text: String, x: Int, y: Int, height: Float) {
        var left = x.toFloat()
        val unit = height / 8
        text.forEachIndexed { index, c ->
            if (c == ' ') {
                left += height * .48f
            } else {
                val paths = letters.getValue(c).split(' ')
                val baseline = y + sin(index * 2f) * unit * .55f
                for (path in paths) stroke(path.chunked(2).map { xy ->
                    val down = xy[1].digitToInt()
                    left + (xy[0].digitToInt() * .82f + (8 - down) * .19f) * unit to baseline + down * unit
                })
                left += (paths.maxOf { path -> path.chunked(2).maxOf { it[0].digitToInt() } } * .82f + 2.2f) * unit
            }
        }
    }
    editor.selectTool(EditorTool.Highlighter)
    editor.setColor("#FFE14DFF")
    editor.setWidth(PenDefaults.mm(7f))
    line(32,278, 158,277, 300,278, 429,276)
    editor.selectTool(EditorTool.Fountain)
    editor.setColor(navy)
    val width = editor.state.penStyle.width
    editor.setWidth(PenDefaults.mm(.9f))
    write("Lecture 14 - Thermodynamics", 32, 28, 22f)
    editor.setWidth(width)
    line(29,60, 168,61, 321,59, 533,60)
    write("1st law: energy is conserved", 38, 72, 15f)
    write("dU = Q - W", 67, 123, 32f)
    line(39,107, 181,105, 360,107, 373,114, 371,163, 363,172, 44,171, 33,164, 34,115, 39,107)
    write("U = internal energy", 43, 189, 16f)
    write("Q = heat in, W = work by gas", 43, 228, 16f)
    write("Isothermal: T const, ΔU = 0", 40, 269, 16f)
    write("Adiabatic: Q = 0", 40, 311, 16f)
    write("Cycle: ΔU = 0", 40, 352, 16f)
    write("W = area inside the loop", 40, 393, 16f)
    line(73,440, 72,695, 479,697)
    line(65,450, 73,439, 80,449)
    line(468,689, 480,697, 468,705)
    write("P", 48, 429, 17f)
    write("V", 475, 711, 17f)
    write("A", 93, 466, 15f)
    write("B", 264, 585, 15f)
    write("C", 435, 650, 15f)
    write("D", 142, 663, 15f)
    for (power in listOf(1f, 1.65f)) {
        stroke((0..150).map { i ->
            val x = i * 2f
            119f + x to 692f - 217f / Math.pow(1.0 + x / 47.0, power.toDouble()).toFloat()
        })
    }
    line(119,475, 131,546, 151,603, 175,642, 208,666, 284,679, 419,684)
    editor.setColor(red)
    stroke((0..64).map { i -> 109f + 84f * cos(i * .1f) to 319f + 16f * sin(i * .1f) })
    line(345,411, 382,442, 400,478, 397,508, 371,547, 323,568, 260,576)
    line(272,566, 258,576, 275,582)
    write("T1", 191, 536, 15f)
    line(396,665, 370,664, 381,659)
    editor.setColor(navy)
    write("Carnot: 1 - Tc / Th", 37, 741, 17f)
    write("read Ch. 4 before Thu", 37, 789, 16f)
}
