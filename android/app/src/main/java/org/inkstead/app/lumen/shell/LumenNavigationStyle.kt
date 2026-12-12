// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.annotation.DrawableRes
import org.inkstead.app.R

/** The drawer passes the original place icons. Resolve them here so the legacy drawer keeps its artwork. */
@DrawableRes
internal fun navigationIcon(@DrawableRes icon: Int, selected: Boolean): Int = when (icon) {
    R.drawable.ic_today -> if (selected) R.drawable.ic_lumen_nav_today_filled else R.drawable.ic_lumen_nav_today
    R.drawable.ic_note -> if (selected) R.drawable.ic_lumen_nav_description_filled else R.drawable.ic_lumen_nav_description
    R.drawable.ic_study -> if (selected) R.drawable.ic_lumen_nav_style_filled else R.drawable.ic_lumen_nav_style
    // These glyphs have the same outline at both FILL values.
    R.drawable.ic_tasks -> R.drawable.ic_lumen_nav_checklist
    R.drawable.ic_mic -> R.drawable.ic_lumen_nav_graphic_eq
    R.drawable.ic_search -> R.drawable.ic_lumen_nav_search
    else -> icon
}
