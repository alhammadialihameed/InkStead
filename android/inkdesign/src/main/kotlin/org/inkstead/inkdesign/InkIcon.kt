// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.annotation.DrawableRes

/** The icons of design/icons the elements use (tools/elements/android_icons.py copies them in). */
enum class InkIcon(@DrawableRes val res: Int) {
    Alert(R.drawable.ink_alert),
    Check(R.drawable.ink_check),
    ChevronDown(R.drawable.ink_chevron_down),
    Close(R.drawable.ink_close),
    Lock(R.drawable.ink_lock),
    Mic(R.drawable.ink_mic),
    More(R.drawable.ink_more),
    Plus(R.drawable.ink_plus),
    Search(R.drawable.ink_search),
}
