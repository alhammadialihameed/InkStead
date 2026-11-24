// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.annotation.DrawableRes

/**
 * The icons of design/icons the elements use (tools/elements/android_icons.py copies them in), and Back, the app's
 * own arrow until design/icons has one. Back, Undo and Redo mirror in right to left.
 */
enum class InkIcon(@DrawableRes val res: Int) {
    Alert(R.drawable.ink_alert),
    Back(R.drawable.ink_back),
    Check(R.drawable.ink_check),
    ChevronDown(R.drawable.ink_chevron_down),
    Close(R.drawable.ink_close),
    Folder(R.drawable.ink_folder),
    Image(R.drawable.ink_image),
    Lock(R.drawable.ink_lock),
    Mic(R.drawable.ink_mic),
    More(R.drawable.ink_more),
    Note(R.drawable.ink_note),
    Notebook(R.drawable.ink_notebook),
    Pdf(R.drawable.ink_pdf),
    Pencil(R.drawable.ink_pencil),
    Plus(R.drawable.ink_plus),
    Redo(R.drawable.ink_redo),
    Search(R.drawable.ink_search),
    Shapes(R.drawable.ink_shapes),
    Sidebar(R.drawable.ink_sidebar),
    Synced(R.drawable.ink_synced),
    Text(R.drawable.ink_text),
    Undo(R.drawable.ink_undo),
}
