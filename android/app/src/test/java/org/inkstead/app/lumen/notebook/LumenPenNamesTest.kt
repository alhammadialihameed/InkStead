// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import org.inkstead.app.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.File

/** The default pens read in the app's language by their id; a pen the user renamed keeps its own name. */
class LumenPenNamesTest {
    @Test
    fun aDefaultPenWithItsDefaultNameIsTranslatedByItsId() {
        assertEquals(R.string.lumen_pen_ballpoint_black, LumenPenNames.label("pen-ballpoint-black", "Black ballpoint"))
        assertEquals(R.string.lumen_pen_pencil_gray, LumenPenNames.label("pen-pencil-gray", "Gray pencil"))
        assertEquals(R.string.lumen_pen_highlighter_yellow, LumenPenNames.label("pen-highlighter-yellow", "Yellow highlighter"))
    }

    @Test
    fun aRenamedPenKeepsItsName() {
        assertNull(LumenPenNames.label("pen-ballpoint-black", "Exam pen"))
        assertNull(LumenPenNames.label("pen-ballpoint-black", "قلمي"))
        // Case and spacing count: only the exact default is the default.
        assertNull(LumenPenNames.label("pen-ballpoint-black", "black ballpoint"))
        assertNull(LumenPenNames.label("pen-ballpoint-black", "Black ballpoint "))
    }

    @Test
    fun theNameGoesWithTheIdNotWithTheText() {
        // A pen of the user's own that is called like a default pen is not translated, and a default pen renamed to
        // another default's name is not given that pen's translation.
        assertNull(LumenPenNames.label("pen-1234", "Black ballpoint"))
        assertNull(LumenPenNames.label("pen-ballpoint-blue", "Black ballpoint"))
    }

    @Test
    fun theIdsAndNamesMatchTheCoresDefaults() {
        val source = File("../../core/crates/inkstead-core/src/penbox.rs").takeIf { it.exists() } ?: return
        val pairs = Regex("""preset\(\s*"([^"]+)",\s*"([^"]+)"""").findAll(source.readText()).map { it.groupValues[1] to it.groupValues[2] }.toList()
        assertEquals(pairs.map { it.first }.toSet(), LumenPenNames.ids)
        pairs.forEach { (id, name) -> assertEquals(id, true, LumenPenNames.label(id, name) != null) }
    }
}
