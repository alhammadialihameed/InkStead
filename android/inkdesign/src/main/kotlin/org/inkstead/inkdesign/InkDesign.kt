// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

/**
 * The design system's code library (#240). Every element of `design/elements` gets exactly one
 * `Ink…` composable here; screens outside this module use those instead of raw Material controls
 * (`tools/design/check_raw_controls.py`). Elements move in during Phase 3, in the build order of
 * the element list: Controls first, Switch and Button first of all.
 */
object InkDesign {
    /** The element pages this library follows (`design/elements`). */
    const val ELEMENTS_DIR: String = "design/elements"
}
