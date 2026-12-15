// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.lumen.LumenTestTheme
import org.junit.Rule
import org.inkstead.app.lumen.search.*

class RoundSevenCoverageTest {
    @get:Rule val compose = createComposeRule()

    @Test fun bothNoticesWithoutLibraryNames() {
        compose.setContent { LumenTestTheme { CoverageNotices(SearchCoverage(34, 2)) } }
        compose.onNodeWithTag("searchIndexing").assertExists()
        compose.onNodeWithTag("searchLockedLibrariesNotice").assertExists()
        holdRoundSevenShot("partial")
    }
}
