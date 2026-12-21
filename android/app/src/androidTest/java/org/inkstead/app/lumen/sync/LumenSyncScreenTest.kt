// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import org.inkstead.app.lumen.lumenTestSettings
import org.inkstead.app.lumen.share.reviewShot
import org.inkstead.app.lumen.share.ReviewTheme
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.ink.StubSync
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.sync.SyncSettingsScreen
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Settings › Sync and devices on its Lumen flag: on, the Lumen cards over the same page, whose actions and pages are the
 * same after an upgrade. Runs on the stub core at any window width, so on the phone and the tablet.
 */
@RunWith(AndroidJUnit4::class)
class LumenSyncScreenTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule
    val compose = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(InstrumentationRegistry.getInstrumentation().targetContext.filesDir, "lumen-sync-${System.nanoTime()}").apply { mkdirs() }
    private val pairingDelay = StubSync.pairingDelayMs

    /** Calls of Sync now that reached the library. */
    @Volatile
    private var synced = 0
    private var fourDevices = false

    @After
    fun tearDown() {
        StubSync.pairingDelayMs = pairingDelay
        dir.deleteRecursively()
    }

    /** The stub core, whose library says [status] when given and counts Sync now. */
    private fun core(status: SyncStatus?): InkCore {
        val stub = StubCore()
        return object : InkCore by stub {
            override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle {
                val library = stub.openLibrary(path, deviceId)
                return object : InkLibraryHandle by library {
                    override fun syncStatus(): SyncStatus = status ?: library.syncStatus()

                    override fun devices(): List<DeviceInfo> {
                        if (!fourDevices) return library.devices()
                        val tablet = context.resources.configuration.smallestScreenWidthDp >= 600
                        return listOf(
                            DeviceInfo("local", if (tablet) "Pixel Tablet" else "Pixel 9", "android", now, true),
                            DeviceInfo("mobile", if (tablet) "iPhone" else "iPad", if (tablet) "ios" else "ipados", now - 120_000L, false),
                            DeviceInfo("reader", "BOOX Go", "E-Ink", now - 3_600_000L, false),
                            DeviceInfo("computer", "MacBook Air", "macOS", now - 86_400_000L, false),
                        )
                    }

                    override fun syncNow() {
                        synced++
                        library.syncNow()
                    }
                }
            }

            override fun openLibraryWith(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle = openLibrary(path, deviceId)
        }
    }

    /** The repository's clock. */
    @Volatile
    private var now = System.currentTimeMillis()

    private fun show(cleanInstall: Boolean, on: Boolean = true, status: SyncStatus? = null, language: String = "en", connecting: Boolean = false, openAddDevice: Boolean = false) {
        // The made-up device would ask to join while a test reads the words of the code.
        StubSync.pairingDelayMs = 10 * 60_000L
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(core(status), File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) }, clock = { now })
        // The app reads Offline as Connecting for its first 15 seconds (SyncText.shown); the tests start after them.
        if (!connecting) now += SyncText.CONNECT_WINDOW_MS
        if (on && status == null) repository.library.enableSync("https://sync.example.org", "Test device", "android")
        InstrumentationRegistry.getInstrumentation().runOnMainSync { repository.refreshSync() }
        val settings = lumenTestSettings(cleanInstall)
        compose.setContent {
            val configuration = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
            val localized = context.createConfigurationContext(configuration)
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalConfiguration provides configuration,
                LocalResources provides localized.resources,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                ReviewTheme { SyncSettingsScreen(repository, "9.9.9", onBack = {}, onLibraryChanged = {}, openAddDevice = openAddDevice) }
            }
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTag(tag: String) = compose.waitUntil(10_000) { exists(tag) }

    @Test
    fun theStatusCardSyncsAndAddsADeviceThroughTheClassicPage() {
        show(cleanInstall = true)
        waitForTag("lumenSyncNow")
        compose.onNodeWithTag("lumenSyncNow").performScrollTo().performClick()
        compose.waitUntil(5_000) { synced == 1 }
        compose.onNodeWithTag("lumenSyncAddDevice").performScrollTo().performClick()
        waitForTag("addDevice")
        // The other device may be a phone or a computer, so the words don't say tablet.
        compose.onNodeWithText("Scan this code with your other device").assertIsDisplayed()
        // Only in the sheet: on a tablet the page behind it says This tablet.
        val tablet = compose.onAllNodes(hasText("tablet", substring = true) and hasAnyAncestor(hasTestTag("addDevice")))
        assertTrue(tablet.fetchSemanticsNodes().isEmpty())
        // Beside the long way to the six words, Done keeps its width on a phone.
        val done = compose.onNodeWithTag("pairDone").fetchSemanticsNode().boundsInRoot
        assertTrue("$done", done.width > done.height)
    }

    /** Revoke is in the device's details, with the same question as before. */
    @Test
    fun aDeviceOpensItsDetails() {
        show(cleanInstall = true)
        compose.waitUntil(10_000) { compose.onAllNodesWithText("last seen", substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("last seen", substring = true).performScrollTo().performClick()
        waitForTag("deviceDetailsRevoke")
    }

    @Test
    fun withSyncOffOnlyTheWaysOfThisBuildAreThere() {
        show(cleanInstall = true, on = false)
        waitForTag("lumenSyncOff")
        for (method in LumenSync.ways(org.inkstead.app.ui.sync.syncOffer())) assertTrue(method.name, exists("syncMethod-${method.name}"))
        assertFalse("Inkstead Sync does not run yet", exists("syncMethod-Inkstead"))
        assertTrue(exists("syncJoin"))
        assertTrue(exists("syncRecover"))
    }

    /** ADR 0002: the one way on is the recovery page the classic banner opens; nothing turns sync on again by itself. */
    @Test
    fun missingKeysLeadToTheRecoveryPage() {
        show(cleanInstall = true, status = SyncStatus(SyncState.Error, "https://sync.example.org", 0, 0, 1, null, secretsMissing = true))
        waitForTag("syncKeysMissing")
        assertFalse(exists("syncTurnOn"))
        assertFalse(exists("lumenSyncNow"))
        compose.onNodeWithTag("lumenSyncRecover").performClick()
        waitForTag("recoverCode")
    }

    /** SYN-08: without a server there is no recovery bundle, so the way back is turning sync off, not a code. */
    @Test
    fun missingKeysWithoutAServerOfferTurningOff() {
        show(cleanInstall = true, status = SyncStatus(SyncState.Error, null, 0, 0, 1, null, secretsMissing = true))
        waitForTag("syncKeysMissing")
        assertFalse(exists("lumenSyncRecover"))
        compose.onNodeWithTag("lumenSyncTurnOff").performClick()
        compose.onNodeWithText("Turn off").assertIsDisplayed()
    }

    /** The library's ready card opens Add device through Settings; without readable keys it has nothing to pair with. */
    @Test
    fun theAddDeviceShortcutWaitsForReadableKeys() {
        show(cleanInstall = true, status = SyncStatus(SyncState.Error, "https://sync.example.org", 0, 0, 1, null, secretsMissing = true), openAddDevice = true)
        waitForTag("syncKeysMissing")
        assertFalse(exists("addDevice"))
    }

    @Test
    fun offlineSaysWhatWaitsOnAPlainCard() {
        show(cleanInstall = true, status = SyncStatus(SyncState.Offline, "https://sync.example.org", 4, 1, 2, null))
        waitForTag("lumenSyncState")
        compose.onNodeWithText("4 changes waiting").assertIsDisplayed()
        assertTrue(exists("lumenSyncStateTile"))
        assertFalse(exists("lumenSyncOrb"))
    }

    /** While the first connection is being made the card is the glowing hero, not the offline one. */
    @Test
    fun theFirstSecondsSayConnecting() {
        show(cleanInstall = true, status = SyncStatus(SyncState.Offline, "https://sync.example.org", 4, 1, 2, null), connecting = true)
        waitForTag("lumenSyncState")
        compose.onNodeWithText("Reaching sync.example.org").assertIsDisplayed()
        assertFalse(exists("lumenSyncStateTile"))
    }

    @Test
    fun inArabicTheStateTileStandsOnTheRight() {
        show(cleanInstall = true, on = false, language = "ar")
        waitForTag("lumenSyncOff")
        val card = compose.onNodeWithTag("lumenSyncOff").fetchSemanticsNode().boundsInRoot
        val tile = compose.onNodeWithTag("lumenSyncStateTile", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(tile.center.x > card.center.x)
    }

    @Test
    fun upgradedSyncScreenUsesLumen() {
        show(cleanInstall = false)
        waitForTag("syncHero")
        assertTrue(exists("lumenSyncNow"))
        assertTrue(exists("lumenSyncAddDevice"))
        // The device list is the Lumen one: a row opens the device, and Revoke is in its details, not on the row.
        compose.waitUntil(10_000) { compose.onAllNodesWithText("last seen", substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        assertTrue(compose.onAllNodesWithText("Revoke").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("lumenSyncAddDevice").performScrollTo().performClick()
        waitForTag("addDevice")
        compose.onNodeWithText("Scan this code with your other device").assertIsDisplayed()
        assertEquals(0, synced)
    }

    @Test fun bothDeviceActionsAreInsideTheStatusCard() {
        fourDevices = true
        show(cleanInstall = true)
        for (id in listOf("local", "mobile", "reader", "computer")) waitForTag("device-$id")
        waitForTag("lumenSyncNow")
        for (action in listOf("lumenSyncNow", "lumenSyncAddDevice")) {
            compose.onNode(hasTestTag(action) and hasAnyAncestor(hasTestTag("syncHero"))).assertExists()
        }
        assertFalse(exists("syncAddDeviceRow"))
        compose.reviewShot("Sync")
    }
}
