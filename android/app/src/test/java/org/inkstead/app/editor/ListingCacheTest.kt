// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.LibraryChange
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** The cached folder lists never outlive a lock or an encryption change, whatever key they were kept under. */
class ListingCacheTest {
    @get:Rule val folder = TemporaryFolder()

    @Test
    fun anEncryptionChangeDropsEveryCachedList() {
        val repository = InkRepository(StubCore(), folder.newFolder("library").path, null, { null }, { it.run() })
        repository.cacheListing("old-key", emptyList())
        repository.onChange(LibraryChange(ChangeKind.Settings, "pens"))
        assertNotNull(repository.cachedListing("old-key"))
        repository.onChange(LibraryChange(ChangeKind.Settings, InkRepository.ENCRYPTION_SETTING))
        assertNull(repository.cachedListing("old-key"))
    }
}
