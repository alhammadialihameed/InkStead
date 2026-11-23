// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The surface's size changes when a bar or the keyboard comes and goes (a phone), or the device
 * turns. Only a new width fits the page again; a new height keeps the zoom and the scroll, so a
 * zoomed page stays zoomed and the spot being written on stays where it is.
 */
class SurfaceFitTest {
    @Test
    fun aNewHeightKeepsTheZoomAndTheScroll() {
        // The keyboard or the table's bar takes room at the bottom of a phone.
        assertTrue(SurfaceFit.keepsView(oldWidth = 1080, newWidth = 1080, rowFlow = false, zoomedIn = true))
        assertTrue(SurfaceFit.keepsView(oldWidth = 1080, newWidth = 1080, rowFlow = false, zoomedIn = false))
    }

    @Test
    fun aNewWidthFitsThePageAgain() {
        assertFalse(SurfaceFit.keepsView(oldWidth = 1080, newWidth = 2340, rowFlow = false, zoomedIn = true))
        // The first layout.
        assertFalse(SurfaceFit.keepsView(oldWidth = 0, newWidth = 1080, rowFlow = false, zoomedIn = false))
    }

    @Test
    fun pagesSideBySideFitTheirHeightUnlessZoomedIn() {
        // Side by side the whole page fits the height, so a new height fits it again, unless the
        // person zoomed in.
        assertFalse(SurfaceFit.keepsView(oldWidth = 1080, newWidth = 1080, rowFlow = true, zoomedIn = false))
        assertTrue(SurfaceFit.keepsView(oldWidth = 1080, newWidth = 1080, rowFlow = true, zoomedIn = true))
    }
}
