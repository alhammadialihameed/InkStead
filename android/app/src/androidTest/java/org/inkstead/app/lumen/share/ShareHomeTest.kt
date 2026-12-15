// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import org.inkstead.app.lumen.lumenTestSettings
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import kotlinx.coroutines.runBlocking
import android.os.Handler
import android.os.Looper
import java.io.File
import org.inkstead.app.collab.CollabService
import org.inkstead.app.collab.CollabSupport
import org.inkstead.app.collab.Member
import org.inkstead.app.collab.MemberRole
import org.inkstead.app.collab.SharedLibrary
import org.inkstead.app.collab.JoinRequest
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.collab.CollabActions
import org.inkstead.app.collab.CollabBridge
import org.inkstead.app.collab.LibrariesScreen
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

    private fun show(cleanInstall: Boolean) {
        val repo = library.repository
        runBlocking {
            repo.start()
            repo.io {
                createNote("", "Lab")
                createNote("", "Reading list")
            }
        }
        val actions = CollabActions(checkNotNull(CollabBridge.support))
        val settings = lumenTestSettings(cleanInstall)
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
        compose.onNodeWithTag("shareSetupSync").assertExists()
        compose.reviewShot("ShareLocal")
        compose.onNodeWithTag("sendCopy").performScrollTo().performClick()
        compose.waitForTag("sendCopy-Lab.md")
    }

    @Test fun ownerCanReviewRequestsAndPickAFolder() {
        val actions = showShared(MemberRole.Owner)
        compose.waitForTag("shareRequests")
        compose.waitForTag("shareFolder")
        compose.reviewShot("Share")
        compose.onNodeWithTag("shareFolder").performScrollTo().performClick()
        compose.onNodeWithTag("shareFolderItem").performScrollTo().performClick()
        compose.runOnIdle { check(actions.sharing?.name == "Physics 201") }
    }

    @Test fun editorSeesParticipantsWithoutManagerActions() {
        showShared(MemberRole.Editor)
        compose.onNodeWithTag("shareRequests").assertDoesNotExist()
        compose.onNodeWithTag("shareParticipants").performScrollTo()
        compose.reviewShot("ShareIncoming")
    }

    private fun showShared(role: MemberRole): CollabActions {
        val handler = Handler(Looper.getMainLooper())
        val shared = File(library.dir, "Shared").apply { mkdirs() }
        val project = File(shared, "Thesis").apply { mkdirs() }
        val root = if (role == MemberRole.Owner) library.root else project
        val repo = InkRepository(
            StubCore(), root.path, null, { null }, { handler.post(it) },
            sharedLibrariesDir = shared, deviceLibraryDir = { library.root },
        )
        runBlocking {
            repo.start()
            repo.io {
                createFolder("", "Physics 201")
                enableSync("https://sync.example.org", "Pixel", "android")
            }
        }
        compose.runOnIdle { repo.refreshSync() }
        val support = checkNotNull(CollabBridge.support)
        val base = checkNotNull(support.service(library.repository.library))
        val service = object : CollabService by base {
            override fun myRole() = role
            override fun isShared() = true
            override fun members() = listOf(
                Member("peer1", "Sam", 0xff366acf.toInt(), MemberRole.Editor, false, false),
                Member("peer2", "Noor", 0xff7856ae.toInt(), MemberRole.Reader, false, false),
            )
            override fun checkJoinRequests() = Unit
            override fun joinRequests() = listOf(JoinRequest("pending", "Ada", "android", MemberRole.Reader, ""))
        }
        val actions = CollabActions(object : CollabSupport by support {
            override fun service(library: InkLibraryHandle) = service
            override fun librariesIn(dir: String) = listOf(SharedLibrary(project.path, "thesis", "Thesis"))
        })
        val settings = AppSettings.inMemory()
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                ReviewTheme { LibrariesScreen(repo, actions, {}, {}) }
            }
        }
        compose.waitForTag("library-Thesis")
        compose.waitForTag("shareParticipants")
        compose.waitForTag("joinWithLink")
        return actions
    }

    @Test fun upgradedShareHomeUsesLumen() {
        show(false)
        compose.onNodeWithTag("shareHome").assertExists()
        compose.onNodeWithTag("shareLibrary").assertDoesNotExist()
        compose.onNodeWithTag("sendCopy").assertExists()
        compose.onNodeWithTag("shareSetupSync").assertExists()
        compose.onNodeWithTag("joinWithLink").assertExists()
    }
}
