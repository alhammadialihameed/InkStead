// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inkblock

import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.PageSummary

/**
 * A handwriting block's single page seen as a notebook of one page, so the normal editor (pen
 * tray, undo, saving) works on it unchanged (MD-18). Page management does nothing: a block never
 * gets more pages.
 */
class InkBlockNotebook(private val page: InkPageHandle, override val id: String, override val title: String = "") : InkNotebookHandle {
    override fun pages(): List<PageSummary> = listOf(page.summary())
    override fun addPage(at: Int, template: String): PageSummary = page.summary()
    override fun movePage(from: Int, to: Int) = Unit
    override fun duplicatePage(pageId: String): PageSummary = page.summary()
    override fun deletePage(pageId: String) = Unit
    override fun setTemplate(pageId: String, template: String) = Unit
    override fun setBookmark(pageId: String, bookmarked: Boolean) = Unit
    override fun openPage(pageId: String): InkPageHandle = page
    override fun pageSvg(pageId: String): String = ""
}
