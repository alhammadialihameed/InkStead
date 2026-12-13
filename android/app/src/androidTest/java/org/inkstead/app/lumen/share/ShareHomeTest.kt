// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import kotlinx.coroutines.runBlocking
import org.inkstead.app.collab.CollabActions
import org.inkstead.app.collab.CollabBridge
import org.inkstead.app.collab.LibrariesScreen
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Rule
import org.junit.Test

class ShareHomeTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("share-home")

    @After fun cleanUp() = library.delete()

    private fun show(enabled: Boolean) {
        val repo = library.repository
        runBlocking {
            repo.start()
            repo.io {
                createNote("", "Lab")
                createNote("", "Reading list")
            }
        }
        val actions = CollabActions(checkNotNull(CollabBridge.support))
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Share, enabled) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                ReviewTheme { LibrariesScreen(repo, actions, {}, {}) }
            }
        }
    }

    @Test fun localLibraryOffersCopyWithoutInventingMembers() {
        show(true)
        compose.waitForTag("sendCopy")
        compose.onNodeWithTag("libraryMine").assertIsDisplayed().assertIsNotEnabled()
        compose.onNodeWithTag("shareParticipants").assertDoesNotExist()
        compose.onNodeWithTag("shareLibrary").assertDoesNotExist()
        compose.reviewShot("Share")
        compose.onNodeWithTag("sendCopy").performScrollTo().performClick()
        compose.waitForTag("sendCopy-Lab.md")
    }

    @Test fun classicKeepsLibraryActions() {
        show(false)
        compose.onNodeWithTag("shareHome").assertDoesNotExist()
        compose.onNodeWithTag("shareLibrary").assertExists()
        compose.onNodeWithTag("joinWithLink").assertExists()
    }
}
