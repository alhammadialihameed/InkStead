// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

/** What the ink surface does with its zoom and scroll when its size changes. */
object SurfaceFit {
    /**
     * Whether the view keeps its zoom and scroll after the surface went from [oldWidth] to
     * [newWidth] px wide (and changed height); otherwise the page is fitted again.
     *
     * The page is fitted to the width, so only a new width (the device turned, a split view)
     * fits it again. A new height alone (the keyboard or a bar came or went, mostly on a phone)
     * keeps the zoom and the scroll; the view is only clamped to the new size. Side by side the
     * whole page fits the height too, so there a new height fits it again unless the person
     * zoomed in. The first layout always fits.
     */
    fun keepsView(oldWidth: Int, newWidth: Int, rowFlow: Boolean, zoomedIn: Boolean): Boolean =
        oldWidth > 0 && oldWidth == newWidth && (!rowFlow || zoomedIn)
}
