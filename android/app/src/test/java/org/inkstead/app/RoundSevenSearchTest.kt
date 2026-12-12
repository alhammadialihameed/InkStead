// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.library.SearchLibraryScope.*
import org.inkstead.app.lumen.search.SearchRequestKey

class RoundSevenSearchTest {
    @Test fun changingQueryScopeOrLockInvalidatesResults() {
        val old = SearchRequestKey("a", ThisLibrary, false)
        assertNotEquals(old, old.copy(query = "ab"))
        assertNotEquals(old, old.copy(scope = AllLibraries))
        assertNotEquals(old, old.copy(locked = true))
    }
}
