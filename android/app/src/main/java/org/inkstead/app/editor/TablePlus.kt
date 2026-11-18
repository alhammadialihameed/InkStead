// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.canvas.TableLayout
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.ViewTransform
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonVariant

/** Where the table's plus buttons go (Table T5). */
object TablePlus {
    /**
     * The centres (view px) of the column and the row button of table [t] under [v], [out] px
     * past its edges: the column one after the last column (on the left of a right-to-left
     * table), the row one under the last row.
     */
    fun centres(t: TableLayout, v: ViewTransform, out: Float): Pair<Pair<Float, Float>, Pair<Float, Float>> {
        val left = v.toScreenX(t.x)
        val right = v.toScreenX(t.x + t.width)
        val top = v.toScreenY(t.y)
        val bottom = v.toScreenY(t.y + t.height)
        val column = (if (t.rtl) left - out else right + out) to (top + bottom) / 2
        val row = (left + right) / 2 to bottom + out
        return column to row
    }
}

/**
 * The plus buttons at the edges of a table while one of its cells is open (PAG-16, Table T5):
 * one adds a column, the other a row, at the end; typing goes on in the new cell. They keep their
 * size (48 dp) at every zoom. Provisional InkDesign buttons, pending #308.
 */
@Composable
fun TablePlusButtons(screen: CanvasScreenState) {
    val editing = screen.state.editing ?: return
    if (editing.cell == null || screen.state.readMode) return
    val o = screen.canvas.editor.scene.objectOf(editing.objectId)?.takeIf { it.kind == ObjectKind.Table } ?: return
    val t = TableLayout.of(o)
    val side = with(LocalDensity.current) { 48.dp.toPx() }
    val gap = with(LocalDensity.current) { 4.dp.toPx() }
    val (column, row) = TablePlus.centres(t, screen.transform, gap + side / 2)
    @Composable
    fun plus(at: Pair<Float, Float>, label: Int, tag: String, onClick: () -> Unit) {
        Box(
            Modifier
                .absoluteOffset { IntOffset((at.first - side / 2).toInt(), (at.second - side / 2).toInt()) }
                .size(48.dp),
            contentAlignment = Alignment.Center,
        ) {
            InkButton(
                text = stringResource(label),
                onClick = onClick,
                variant = InkButtonVariant.Quiet,
                icon = painterResource(R.drawable.ic_plus),
                iconOnly = true,
                modifier = Modifier.testTag(tag),
            )
        }
    }
    plus(column, R.string.cv_add_column, "table.plusColumn") { screen.canvas.tableAddAtEnd(editing, row = false) }
    plus(row, R.string.cv_add_row, "table.plusRow") { screen.canvas.tableAddAtEnd(editing, row = true) }
}
