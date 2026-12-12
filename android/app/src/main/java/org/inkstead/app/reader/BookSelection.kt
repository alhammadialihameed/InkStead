// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.view.ActionMode
import android.view.Menu
import android.view.MenuItem
import org.inkstead.app.R

/** Keep Android's floating selection toolbar anchored to the Readium text handles. */
internal class BookSelection(
    private val canAsk: () -> Boolean,
    private val select: (Int, ActionMode) -> Unit,
) : ActionMode.Callback {
    override fun onCreateActionMode(mode: ActionMode, menu: Menu): Boolean {
        menu.clear()
        val actions = listOfNotNull(
            R.string.reader_mark_highlight, R.string.doc_note, R.string.doc_copy,
            R.string.ai_ask.takeIf { canAsk() }, R.string.reader_look_up,
        )
        actions.forEachIndexed { order, label ->
            menu.add(Menu.NONE, label, order, label).setShowAsAction(MenuItem.SHOW_AS_ACTION_IF_ROOM)
        }
        return true
    }

    override fun onPrepareActionMode(mode: ActionMode, menu: Menu) = false
    override fun onActionItemClicked(mode: ActionMode, item: MenuItem): Boolean {
        select(item.itemId, mode)
        return true
    }
    override fun onDestroyActionMode(mode: ActionMode) = Unit
}
