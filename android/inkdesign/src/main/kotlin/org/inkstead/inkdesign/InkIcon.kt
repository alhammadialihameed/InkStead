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
    Eraser(R.drawable.ink_eraser),
    Folder(R.drawable.ink_folder),
    Highlighter(R.drawable.ink_highlighter),
    Image(R.drawable.ink_image),
    Laptop(R.drawable.ink_laptop),
    Lasso(R.drawable.ink_lasso),
    Lock(R.drawable.ink_lock),
    LockShield(R.drawable.ink_lock_shield),
    Mic(R.drawable.ink_mic),
    More(R.drawable.ink_more),
    Note(R.drawable.ink_note),
    Notebook(R.drawable.ink_notebook),
    Offline(R.drawable.ink_offline),
    Pause(R.drawable.ink_pause),
    Pdf(R.drawable.ink_pdf),
    Pen(R.drawable.ink_pen),
    Pencil(R.drawable.ink_pencil),
    Phone(R.drawable.ink_phone),
    Play(R.drawable.ink_play),
    Plus(R.drawable.ink_plus),
    Redo(R.drawable.ink_redo),
    Ruler(R.drawable.ink_ruler),
    Search(R.drawable.ink_search),
    Send(R.drawable.ink_send),
    Shapes(R.drawable.ink_shapes),
    Sidebar(R.drawable.ink_sidebar),
    SkipBack(R.drawable.ink_skip_back),
    SkipBackPlain(R.drawable.ink_skip_back_plain),
    SkipForward(R.drawable.ink_skip_forward),
    SkipForwardPlain(R.drawable.ink_skip_forward_plain),
    Stop(R.drawable.ink_stop),
    Synced(R.drawable.ink_synced),
    Syncing(R.drawable.ink_syncing),
    Tablet(R.drawable.ink_tablet),
    Text(R.drawable.ink_text),
    Undo(R.drawable.ink_undo),
}
