// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ChecklistDetectTest {
    @Test
    fun bothFrontMatterFormsAreChecklists() {
        assertTrue(isChecklist("---\ntype: checklist\n---\n- [ ] a"))
        assertTrue(isChecklist("---\nchecklist: true\n---\n# Shopping\n\n- [ ] "))
        assertFalse(isChecklist("---\nchecklist: false\n---\n- [ ] a"))
        assertFalse(isChecklist("- [ ] a"))
    }
}
