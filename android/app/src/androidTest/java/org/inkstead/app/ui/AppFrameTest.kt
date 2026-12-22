// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.StubSync
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The app frame on the stub core: every test starts with an empty in-memory library. */
@RunWith(AndroidJUnit4::class)
class AppFrameTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    @After
    fun restorePairingDelay() {
        StubSync.pairingDelayMs = StubSync.PAIRING_DELAY_MS
    }


    /**
     * The sidebar layout, which the app uses from 840 dp: on a phone, or an unfolded foldable (which has the
     * bottom bar), these tests have nothing to check.
     */
    private fun tablet() {
        org.junit.Assume.assumeTrue("the sidebar layout needs an expanded window ($TestWindow)", TestWindow.layout == AppLayout.Sidebar)
        compose.setContent { LumenTestTheme { AppFrame(AppLayout.Sidebar) { version } } }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    /** Framed tablet notes omit noteBack and leave through the system Back key. */
    private fun leaveNote() {
        if (compose.onAllNodesWithTag("noteBack").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("noteBack").performClick()
        } else {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            repeat(2) {
                if (compose.onAllNodesWithTag("markdownEditor").fetchSemanticsNodes().isNotEmpty()) {
                    instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
                    compose.waitForIdle()
                }
            }
        }
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("markdownEditor").fetchSemanticsNodes().isEmpty() }
    }

    private fun create(kind: String, name: String? = null) {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-$kind").performClick()
        // Flow 11: the first notebook on a device opens at once as "Untitled notebook".
        if (kind == "Notebook") {
            compose.waitForIdle()
            if (compose.onAllNodesWithTag("nameField").fetchSemanticsNodes().isEmpty()) return
        }
        if (name != null) {
            compose.onNodeWithTag("nameField").performTextReplacement(name)
        }
        compose.onNodeWithTag("nameConfirm").performClick()
    }

    @Test
    fun tabletShowsSidebarEmptyLibraryAndCoreVersionInSettings() {
        tablet()

        // Flow 1 (decision 6): the 96 dp rail with Today, All notes, Study, Tasks and Voice notes; the sidebar is a drawer.
        compose.onNodeWithTag("rail").assertIsDisplayed()
        compose.onNodeWithTag("library").assertIsDisplayed()
        waitForTag("emptyState")
        compose.onNodeWithText("Voice notes").assertIsDisplayed()
        compose.onNodeWithTag("rail-Today").assertIsDisplayed()

        // Settings opens on General; the core version is in the last of the fourteen groups.
        compose.openSidebar()
        compose.onNodeWithTag("sidebarSettings").performClick()
        compose.onNodeWithTag("settingsGroup-About").performScrollTo().performClick()
        waitForTag("coreVersion")
        compose.onNodeWithTag("coreVersion").assertTextContains("9.9.9")
    }

    @Test
    fun emptyLibraryOpensTheImportSheetAndItsSearchFilters() {
        tablet()
        waitForTag("getStarted")
        compose.onNodeWithText("1 of 4 done").assertIsDisplayed()
        compose.onNodeWithTag("quickImport").performClick()
        waitForTag("lumenImport")
        compose.onNodeWithTag("importAll").performScrollTo().performClick()
        waitForTag("importSheet")
        compose.onNodeWithText("Import notes").assertIsDisplayed()
        compose.onNodeWithTag("importSearch").performTextInput("nothing like this")
        waitForTag("importNoMatch")
        compose.onNodeWithTag("importSearch").performTextReplacement("pdf")
        waitForTag("importApp-Noteful")
        compose.onNodeWithTag("importApp-Noteful").performClick()
        waitForTag("importChoose")
        compose.onNodeWithText("One or more PDF files").assertIsDisplayed()
        compose.onNodeWithTag("importStart").assertIsNotEnabled()
        compose.onNodeWithTag("importBack").performClick()
        waitForTag("importApp-StarNote")
    }

    @Test
    fun turnOnSyncShowsRecoveryCodeThenStatusAndAddDevice() {
        tablet()

        // With sync off the status card opens Sync and devices.
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").assertTextContains("On this device")
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").performClick()
        compose.onNodeWithTag("syncServer").performTextInput("sync.example.org")
        // Below the ways to sync, so further down than a tablet screen.
        compose.onNodeWithTag("syncTurnOn").performScrollTo().performClick()

        waitForTag("recoveryCode")
        compose.onNodeWithTag("recoverySaved").performClick()
        waitForTag("syncTurnOff")
        // The address shows on the status card and again as the server transport. The page
        // stays scrolled to where Turn on sync was, so bring each into view first.
        compose.onAllNodesWithText("sync.example.org", substring = true).onFirst().performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("transport-Server").performScrollTo().assertIsDisplayed()

        // The stub's made-up device answers an offer after a few seconds and the dialog then
        // asks about it instead; keep it waiting so the QR code and the six words stay.
        StubSync.pairingDelayMs = 10 * 60_000L
        compose.onNodeWithTag("lumenSyncAddDevice").performScrollTo().performClick()
        waitForTag("pairingQr")
        // Flow 7, Pair A1: the steps beside the code and the countdown under it.
        compose.onNodeWithText("Scan this code with your other device").assertIsDisplayed()
        compose.onNodeWithTag("pairCountdown", useUnmergedTree = true).assertTextContains("Works once, for the next 5 minutes", substring = true)
        // Pair A3: six numbered words instead of the QR code, with the server to type.
        compose.onNodeWithTag("pairToggle").performClick()
        waitForTag("pairWords")
        compose.onNodeWithTag("pairWordsServer").assertTextContains("sync.example.org", substring = true)
        compose.onNodeWithText("Type these six words on it").assertIsDisplayed()

        compose.onNodeWithTag("pairDone").performClick()
        // The status card and the options of the status board.
        compose.onNodeWithTag("syncHero").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("syncDiagnostics").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("syncBack").performClick()
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").assertTextContains("Up to date")

        // Flow 7, Status A1: the popover from the sidebar card.
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").performClick()
        waitForTag("syncStatusDialog")
        compose.onNodeWithText("Own server").assertIsDisplayed()
        compose.onNodeWithText("Connection").assertIsDisplayed()
        compose.onNodeWithText("Waiting to send").assertIsDisplayed()
        compose.onNodeWithTag("syncOpenSettings").performClick()
        waitForTag("syncHero")
    }

    @Test
    fun joiningWithoutTheCameraTakesSixWords() {
        // No camera prompt over the page: the words are what is checked here.
        // The sidebar first: on a phone-width window the test stops here, before it asks for the camera.
        tablet()
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.uiAutomation.grantRuntimePermission(instrumentation.targetContext.packageName, android.Manifest.permission.CAMERA)
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").performClick()
        compose.onNodeWithTag("syncJoin").performScrollTo().performClick()
        compose.waitUntil(5_000) {
            compose.onAllNodesWithTag("joinType").fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodesWithTag("joinWord1").fetchSemanticsNodes().isNotEmpty()
        }
        if (compose.onAllNodesWithTag("joinWord1").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("joinType").performClick()
        }
        // Flow 7, Pair A3: six numbered fields; a pasted list fills them in order.
        waitForTag("joinWord1")
        compose.onNodeWithText("Type the six words from your other device").assertIsDisplayed()
        compose.onNodeWithTag("joinPair").assertIsNotEnabled()
        compose.onNodeWithTag("joinWord1").performTextInput("1. acid 2. bacon 3. cider 4. quiet 5. lunar 6. seven")
        listOf("acid", "bacon", "cider", "quiet", "lunar", "seven").forEachIndexed { i, word ->
            compose.onNodeWithTag("joinWord${i + 1}").assertTextContains(word)
        }
        // Pair waits for the server address, and for six words on the list.
        compose.onNodeWithTag("joinPair").assertIsNotEnabled()
        compose.onNodeWithTag("joinServer").performTextInput("sync.example.org")
        compose.onNodeWithTag("joinPair").assertIsEnabled()
        compose.onNodeWithTag("joinWord6").performTextReplacement("sevenx")
        compose.onNodeWithTag("joinPair").assertIsNotEnabled()
        compose.onNodeWithTag("joinWord6").performTextReplacement("seven")
        compose.onNodeWithTag("joinPair").assertIsEnabled()
    }

    @Test
    fun aDeviceThatScannedTheCodeAsksBesideIt() {
        tablet()
        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").performClick()
        compose.onNodeWithTag("syncServer").performTextInput("sync.example.org")
        compose.onNodeWithTag("syncTurnOn").performScrollTo().performClick()
        waitForTag("recoveryCode")
        compose.onNodeWithTag("recoverySaved").performClick()

        // Pair A2: the stub's new device answers soon; the request shows beside the code.
        StubSync.pairingDelayMs = 500L
        compose.onNodeWithTag("lumenSyncAddDevice").performScrollTo().performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("pairRequest").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("Does the other device show this code?").assertIsDisplayed()
        compose.onNodeWithText("Waiting for you to confirm").assertIsDisplayed()
        compose.onNodeWithTag("pairingQr").assertIsDisplayed()
        compose.onNodeWithTag("pairDecline").assertTextContains("Not mine")
        compose.onNodeWithTag("pairAdd").assertTextContains("Add", substring = true)
        compose.onNodeWithTag("pairDecline").performClick()
        waitForTag("pairNewCode")
    }

    @Test
    fun sameWifiOnlyFindsTheStubPeerAndCanBeTurnedOff() {
        tablet()

        compose.openSidebar()
        compose.onNodeWithTag("syncStatus").performClick()
        compose.onNodeWithTag("syncMethod-Wifi").performClick()
        compose.onNodeWithTag("syncMethodTurnOn").performClick()

        waitForTag("recoveryCode")
        compose.onNodeWithTag("recoverySaved").performClick()
        waitForTag("transport-Lan")
        // The stub always sees one device nearby, and there is no server.
        waitForTag("lanPeer-d-stub-nearby")
        assertTrue(compose.onAllNodesWithTag("transport-Server").fetchSemanticsNodes().isEmpty())
        // Y4: ways not in use wait behind "Add another way".
        assertTrue(compose.onAllNodesWithText("Not configured in this build").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("transportsMore").performScrollTo().performClick()
        // Without client ids in this build the clouds cannot be connected.
        assertTrue(compose.onAllNodesWithText("Not configured in this build").fetchSemanticsNodes().isNotEmpty())

        compose.onNodeWithTag("lanSwitch").performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("lanPeer-d-stub-nearby").fetchSemanticsNodes().isEmpty() }
        compose.onNodeWithTag("lanSwitch").performClick()
        waitForTag("lanPeer-d-stub-nearby")
    }

    @Test
    fun phoneShowsBottomBarWithFiveTabs() {
        compose.setContent { LumenTestTheme { AppFrame(AppLayout.BottomBar) { version } } }

        compose.onNodeWithTag("bottomBar").assertIsDisplayed()
        // Today is also the title of the Today screen, so look inside the bar.
        listOf("Notes", "Today", "Study", "Tasks", "Voice").forEach {
            compose.onNode(hasText(it) and hasAnyAncestor(hasTestTag("bottomBar")), useUnmergedTree = true).assertIsDisplayed()
        }
        // The Notes tab opens on its home (#255), with no drawer (decision P8 A).
        compose.onNodeWithTag("notesHome").assertIsDisplayed()
        assertTrue(compose.onAllNodesWithTag("openDrawer").fetchSemanticsNodes().isEmpty())
    }

    /** Phone layouts (M9): the editors' title bars leave the title room at phone width. */
    private fun phone() = compose.setContent { LumenTestTheme { AppFrame(AppLayout.BottomBar) { version } } }

    /** The editors pick their layout from the window, so these run on a phone emulator only. */
    private fun assumePhoneWidth() {
        val widthDp = InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration.screenWidthDp
        assumeTrue("needs a phone-width window", widthDp < 600)
    }

    private fun widthDp(tag: String): Float {
        val node = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
        return node.boundsInRoot.width / compose.density.density
    }

    @Test
    fun phoneNotebookTitleBarKeepsRoomForTheTitle() {
        assumePhoneWidth()
        phone()

        create("Notebook", "Lecture notes on waves")
        waitForTag("notebookEditor")
        assertTrue("the title is squeezed", widthDp("notebookTitle") >= 100f)
        // The bookmark and the microphone are in More on a phone.
        assertTrue(compose.onAllNodesWithTag("bookmark").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("more").performClick()
        compose.onNodeWithText("Bookmark this page").assertIsDisplayed()
    }

    @Test
    fun phoneNoteTitleBarKeepsRoomForTheTitle() {
        assumePhoneWidth()
        phone()

        create("Note", "Lecture notes on waves")
        waitForTag("markdownEditor")
        assertTrue("the title is squeezed", widthDp("noteTitle") >= 100f)
        // Nothing to redo yet, and the outline is in More (M2).
        assertTrue(compose.onAllNodesWithTag("noteRedo").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("noteMore").performClick()
        compose.onNodeWithTag("toggleOutline").assertIsDisplayed()
    }

    @Test
    fun tabletRailHasTheLibraryAndNew() {
        tablet()
        waitForTag("library")

        // Decision 6: New is the rail's 56 dp FAB, and the folder toolbar has no second New.
        compose.onNode(hasTestTag("newButton") and hasAnyAncestor(hasTestTag("rail"))).assertIsDisplayed()
        assertTrue(compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().size == 1)
        // #253: the drawer opens over the screen with "My library · On this tablet" and the extended FAB New (P3),
        // which takes the rail's place: still one New.
        compose.openSidebar()
        compose.onNode(hasTestTag("railLibrary") and hasAnyAncestor(hasTestTag("sidebar"))).assertIsDisplayed()
        compose.onNode(hasText("On this tablet") and hasAnyAncestor(hasTestTag("railLibrary")), useUnmergedTree = true).assertIsDisplayed()
        compose.onNode(hasTestTag("newButton") and hasAnyAncestor(hasTestTag("sidebar"))).assertIsDisplayed()
        assertTrue(compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().size == 1)

        create("Note")
        waitForTag("markdownEditor")
        leaveNote()
        // Recent sits above All notes, with Show all.
        waitForTag("recentShowAll")
        compose.onNodeWithTag("recentShowAll").performClick()
        // Recent replaces the library.
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("library").fetchSemanticsNodes().isEmpty() }
    }

    /**
     * The open notebook covers the library, and the library is gone from the tree: TalkBack can't
     * reach a hidden screen, and nothing of the library is laid out under the editor (on the iPad
     * the library stayed in the accessibility tree under the editor's cover).
     */
    @Test
    fun anOpenNotebookLeavesNoLibraryForTheScreenReader() {
        compose.setContent { LumenTestTheme { AppFrame(TestWindow.layout) { version } } }
        waitForTag("newButton")
        create("Notebook")
        waitForTag("notebookEditor")
        for (tag in listOf("library", "sidebar", "newButton", "railLibrary", "importButton", "sortButton")) {
            assertTrue(
                "$tag is still in the tree under the editor",
                compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isEmpty(),
            )
        }
    }

    @Test
    fun newNotebookOpensTheInkEditor() {
        tablet()

        create("Notebook")
        waitForTag("notebookEditor")
        compose.onNodeWithTag("pageContext").assertTextContains("Page 1 of 1")
    }

    @Test
    fun newNoteOpensTheMarkdownEditor() {
        tablet()

        create("Note")
        waitForTag("markdownEditor")
        compose.onNodeWithTag("noteText").assertTextContains("# Untitled", substring = true)
        leaveNote()
        // A note's tile is named by its file stem.
        waitForTag("item-Untitled")
    }

    @Test
    fun newFolderGoesToTheTrashAndComesBack() {
        tablet()

        // All notes lists notes only (flow 1), so the folder is made inside another one, which then shows it.
        create("Folder", "Box")
        compose.waitForFolder("Box")
        create("Folder")
        compose.leaveNewFolder("New folder", backTo = "Box")
        compose.onNodeWithTag("item-New folder").performTouchInput { longClick() }
        compose.onNodeWithTag("menuTrash").performClick()
        waitForTag("emptyState")

        // Trash is the last place in the sidebar, under Tasks and the knowledge entries.
        compose.openSidebar()
        compose.onNodeWithText("Trash").performScrollTo().performClick()
        waitForTag("trash-New folder")
        compose.onNodeWithTag("restore").performClick()

        compose.openSidebar()
        compose.onNode(hasText("Box") and hasAnyAncestor(hasTestTag("sidebar"))).performScrollTo().performClick()
        waitForTag("item-New folder")
    }

    @Test
    fun searchFindsTheTextOfANote() {
        tablet()

        create("Note", "Plants")
        waitForTag("noteText")
        compose.onNodeWithTag("noteText").performTextInput("Photosynthesis needs light. ")
        leaveNote()

        // Search is in the top bar while the sidebar is a drawer.
        compose.onNodeWithTag("topSearch").performClick()
        waitForTag("searchField")
        compose.onNodeWithTag("searchField").performTextInput("photosynthesis")
        waitForTag("hit-Plants")
    }

    @Test
    fun sidebarSitsOnTheRightInRightToLeft() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                LumenTestTheme { AppFrame(AppLayout.Sidebar) { version } }
            }
        }

        val root = compose.onRoot().fetchSemanticsNode().boundsInRoot
        val rail = compose.onNodeWithTag("rail").fetchSemanticsNode().boundsInRoot
        assertTrue("the rail should touch the right edge", rail.right >= root.right - 1f)
    }

    /**
     * Flow 11: the first run says which step it is on, and between the library choice and sync
     * asks for the writing hand. Continue waits for a hand; Skip goes on without one.
     */
    @Test
    fun firstRunAsksForTheHandBetweenLibraryAndSync() {
        val settings = AppSettings.inMemory()
        var ended: FirstRunEnd? = null
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                LumenTestTheme { FirstRun(folderOffered = false) { ended = it } }
            }
        }
        compose.onNodeWithTag("lumenFirstRunMark").assertIsDisplayed()
        compose.onNodeWithTag("onboardingStep").assertDoesNotExist()
        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 1 of 3")
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()

        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 2 of 3")
        compose.onNodeWithText("Which hand do you write with?").assertIsDisplayed()
        compose.onNodeWithTag("practiceStrip").assertIsDisplayed()
        compose.onNodeWithTag("handContinue").assertIsNotEnabled()
        compose.onNodeWithTag("hand-Left").performClick()
        assertTrue(settings.writingHand == WritingHand.Left)
        compose.onNodeWithText("Menus open on the right").assertIsDisplayed()
        if (compose.onAllNodesWithTag("handNoPen").fetchSemanticsNodes().isNotEmpty()) {
            // A tablet (#254): two columns, the hint, and "No pen?" beside the pen.
            compose.onNodeWithTag("handHint").assertTextContains("Left hand: menus and pop-ups open on the right", substring = true)
            compose.onNodeWithTag("handNoPen").performScrollTo().performClick()
            assertTrue(settings.fingerDrawing == FingerDrawing.Always)
            compose.onNodeWithText("Writing with your finger", substring = true).assertIsDisplayed()
        } else {
            // A phone (#254): one column with the "Write with your finger" switch, on at first.
            compose.onNodeWithTag("handFingerSwitch").performScrollTo().assertIsOn().performClick()
            assertTrue(settings.fingerDrawing == FingerDrawing.Never)
        }
        compose.onNodeWithTag("handContinue").performScrollTo().performClick()

        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 3 of 3")
        // Flow 7 (Choose A4): the four ways inline, and "Not now" at the top.
        compose.onNodeWithText("Choose how to sync").assertIsDisplayed()
        compose.onNodeWithTag("onboardingSkip").assertTextContains("Not now")
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.waitForIdle()
        assertTrue(ended == FirstRunEnd.Library)
    }

    /**
     * Flow 7: the first run's last step picks a way and its button names it. Without cloud
     * client ids in this build the own cloud is dimmed with its reason, and so is Inkstead Sync.
     */
    @Test
    fun firstRunChoosesHowToSyncAndTheButtonNamesIt() {
        val settings = AppSettings.inMemory()
        var picked: org.inkstead.app.library.SyncPick? = null
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                LumenTestTheme { FirstRun(folderOffered = false, onSync = { picked = it }) { } }
            }
        }
        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.onNodeWithText("Under a second · Not available yet").assertIsDisplayed()
        compose.onNodeWithText("A few seconds · Not configured in this build").assertIsDisplayed()
        compose.onNodeWithText("Every option is end-to-end encrypted. Nobody, including us, can read your notes.").performScrollTo().assertIsDisplayed()
        compose.onNodeWithTag("onboardingSync").performScrollTo().assertTextContains("Connect a server")
        compose.onNodeWithText("Same Wi-Fi only").performClick()
        compose.onNodeWithTag("onboardingSync").performScrollTo().assertTextContains("Use same Wi-Fi only")
        compose.onNodeWithTag("onboardingSync").performClick()
        compose.waitForIdle()
        assertTrue(picked == org.inkstead.app.library.SyncPick(org.inkstead.app.library.SyncMethod.Wifi))
    }

    @Test
    fun skippingTheHandLeavesItNotSet() {
        val settings = AppSettings.inMemory()
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                LumenTestTheme { FirstRun(folderOffered = false) { } }
            }
        }
        compose.onNodeWithTag("onboardingStart").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingNext").performScrollTo().performClick()
        compose.onNodeWithTag("onboardingSkip").performClick()
        compose.onNodeWithTag("onboardingStep").assertContentDescriptionEquals("Step 3 of 3")
        assertTrue(settings.writingHand == null)
    }
}
