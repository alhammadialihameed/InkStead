// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import org.inkstead.app.R
import org.inkstead.app.lumen.today.StudySummary
import org.inkstead.app.lumen.today.Workload
import org.junit.Assert.*
import org.junit.Test

class DashboardNavigationTest {
    @Test fun tabsAndDrawerUseTheSameSymbols() {
        assertEquals(R.drawable.ic_lumen_nav_style, navigationIcon(LumenTab.Study.icon, false))
        assertEquals(R.drawable.ic_lumen_nav_checklist, navigationIcon(LumenTab.Tasks.icon, false))
        assertEquals(R.drawable.ic_lumen_nav_graphic_eq, navigationIcon(LumenTab.Voice.icon, false))
        assertEquals(R.drawable.ic_folder, navigationIcon(R.drawable.ic_folder, true))
        for (tab in listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Study)) {
            assertNotEquals(navigationIcon(tab.icon, false), navigationIcon(tab.icon, true))
        }
    }

    @Test fun unavailableAndEmptyStudyReadsHaveNoBadge() {
        assertNull(StudySummary(null) {}.due)
        assertNull(StudySummary(Result.failure(IllegalStateException())) {}.due)
        assertNull(StudySummary(Result.success(null)) {}.due)
        assertNull(StudySummary(Result.success(Workload(0, 3, 5))) {}.due)
        assertEquals(23, StudySummary(Result.success(Workload(23, 3, 5))) {}.due)
    }
}
