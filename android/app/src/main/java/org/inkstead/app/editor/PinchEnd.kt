// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import kotlin.math.abs

/** What the page does when the fingers of a scroll or pinch lift (#192, #181). */
object PinchEnd {
    /**
     * Whether the page glides on after the last finger lifts. A scroll that [scrolled] the page
     * glides (#192); a gesture that zoomed from [startScale] to [endScale] does not: the last
     * finger of a pinch is still moving outward or inward, and the page would slide away from
     * where the fingers left it.
     */
    fun glides(scrolled: Boolean, startScale: Float, endScale: Float): Boolean =
        scrolled && abs(endScale / startScale - 1f) < ZOOMED
}

/** A change of zoom of more than half a percent is a pinch, not a two-finger scroll. */
private const val ZOOMED = 0.005f

