// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import java.io.File
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.library.AddDeviceWay
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncOffer
import org.inkstead.app.library.SyncText
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.inkdesign.LumenTileHue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Lumen look of Sync and devices: behind its own flag, off by default, and presentation only. Pairing, the keys and
 * end-to-end encryption run as before (ADR 0002): the Lumen files call nothing but what the classic page passes in.
 */
class LumenSyncTest {
    @Test
    fun theFlagIsItsOwnAndOffByDefault() {
        val store: MutableMap<String, String> = LumenArea.entries.associateTo(HashMap()) { it.key to "false" }
        val flags = LumenFlags(store::get, { k, v -> if (v == null) store.remove(k) else store[k] = v }, debugBuild = true)
        assertFalse(flags.sync)
        flags.set(LumenArea.Settings, true)
        assertFalse(flags.sync)
        flags.set(LumenArea.Sync, true)
        assertTrue(flags.sync)
        assertEquals(null, store["lumen.sync"])
        assertTrue(LumenArea.Sync in LumenFlags.ALL_FOR_THIS_RUN)
    }

    /** A word of this list in a Lumen file would mean the Lumen page does something the classic page doesn't. */
    @Test
    fun theLumenFilesReachNoKeyPairingOrSyncEngine() {
        val files = File("src/main/java/org/inkstead/app/lumen/sync").listFiles { f -> f.extension == "kt" }.orEmpty()
        assertTrue(files.isNotEmpty())
        val forbidden = listOf(
            "SecretStore", "DeviceSecrets", "KeyStore", "Keystore", "javax.crypto", "InkRepository", "repository", "AppSync", "LibrarySync",
            "InkCore", "CoreBridge", "org.inkstead.core", "enableSync", "disableSync", "syncNow(", "revokeDevice", "answerPairing", "pairingOffer",
            "startJoin", "recoveryCode", "recover(", "DeviceAuth", "cloudAuth", "connectWebDav", "SharedPreferences", "java.io",
        )
        val comment = Regex("""/\*.*?\*/|//[^\n]*""", RegexOption.DOT_MATCHES_ALL)
        for (file in files) {
            val code = file.readText().replace(comment, "")
            for (word in forbidden) assertFalse("${file.name} uses $word", word in code)
        }
    }

    @Test
    fun onlyTheWaysThisBuildHasAreOfferedWithTheSameWifiFirst() {
        assertEquals(listOf(SyncMethod.Wifi, SyncMethod.Server), LumenSync.ways(SyncOffer(inkstead = false, providers = emptyList())))
        assertEquals(
            listOf(SyncMethod.Wifi, SyncMethod.Cloud, SyncMethod.Server),
            LumenSync.ways(SyncOffer(inkstead = false, providers = listOf(CloudProvider.Dropbox))),
        )
        assertEquals(
            listOf(SyncMethod.Wifi, SyncMethod.Cloud, SyncMethod.Server, SyncMethod.Inkstead),
            LumenSync.ways(SyncOffer(inkstead = true, providers = listOf(CloudProvider.Dropbox))),
        )
    }

    @Test
    fun devicesTakeTheirPlatformsTileAndThisOneItsOwnShape() {
        assertEquals(LumenTileHue.Blue, LumenSync.deviceHue("ipados"))
        assertEquals(LumenTileHue.Green, LumenSync.deviceHue("android"))
        assertEquals(LumenTileHue.Slate, LumenSync.deviceHue("harmonyos"))
        fun device(platform: String, here: Boolean) = DeviceInfo("1", "x", platform, 0, here)
        assertEquals(R.drawable.ic_phone, LumenSync.deviceIcon(device("android", true), AddDeviceWay.Form.Phone))
        assertEquals(R.drawable.ic_tablet, LumenSync.deviceIcon(device("android", true), AddDeviceWay.Form.Tablet))
        assertEquals(R.drawable.ic_ereader, LumenSync.deviceIcon(device("BOOX", false), AddDeviceWay.Form.Phone))
        assertEquals(R.drawable.ic_laptop, LumenSync.deviceIcon(device("macOS", false), AddDeviceWay.Form.Tablet))
        assertEquals(R.drawable.ic_device, LumenSync.deviceIcon(device("android", false), AddDeviceWay.Form.Phone))
        assertEquals(R.drawable.ic_tablet, LumenSync.deviceIcon(device("ipados", false), AddDeviceWay.Form.Phone))
    }

    /** The light stays away from a warning: only in step and on the way there glow. */
    @Test
    fun offlineAndProblemsAreNotTheGlowingHero() {
        assertEquals(
            setOf(SyncText.Line.UpToDate, SyncText.Line.Syncing, SyncText.Line.Connecting),
            SyncText.Line.entries.filter(LumenSync::isHero).toSet(),
        )
    }

    /** Offline and Key missing are small words in the warning color, Needs attention in the danger color. */
    @Test
    fun theStateWordsMeetAaOnTheCardInEveryTheme() {
        for (theme in InkTokens.Theme.entries) {
            val ink = theme.colors
            for ((name, color) in mapOf("warning" to ink.warning, "danger" to ink.danger)) {
                val ratio = contrast(color, ink.surfaceRaised)
                assertTrue("${theme.id} $name is ${"%.2f".format(ratio)}:1", ratio >= 4.5)
            }
            assertTrue("${theme.id} warning tile", contrast(ink.warning, ink.warningContainer) >= 3.0)
            assertTrue("${theme.id} danger tile", contrast(ink.danger, ink.dangerContainer) >= 3.0)
        }
    }

    @Test
    fun theWordsSayDeviceInLumenAndStayTheClassicOnesWithTheFlagOff() {
        for (form in AddDeviceWay.Form.entries) {
            for (word in LumenSyncWords.classic) {
                assertEquals(word, LumenSyncWords.of(word, lumen = false, form))
                assertFalse(word == LumenSyncWords.of(word, lumen = true, form))
            }
            // A word that names no device is the same in both.
            assertEquals(R.string.pair_step2, LumenSyncWords.of(R.string.pair_step2, lumen = true, form))
        }
        assertEquals(R.string.lumen_join_eyebrow_phone, LumenSyncWords.of(R.string.join_eyebrow, lumen = true, AddDeviceWay.Form.Phone))
        assertEquals(R.string.lumen_join_eyebrow_tablet, LumenSyncWords.of(R.string.join_eyebrow, lumen = true, AddDeviceWay.Form.Tablet))
        assertEquals(R.string.lumen_sync_keys_title_phone, LumenSync.keysMissingTitle(AddDeviceWay.Form.Phone))
        assertEquals(R.string.lumen_sync_this_computer, LumenSync.thisDevice(AddDeviceWay.Form.Computer))
    }

    /** Every word is there in English, Dutch and Arabic, and the other device is never a "tablet". */
    @Test
    fun theStringsAreInThreeLanguages() {
        fun strings(folder: String): Map<String, String> =
            Regex("""<string name="([^"]+)">(.*?)</string>""").findAll(File("src/main/res/$folder/strings_lumen_sync.xml").readText())
                .associate { it.groupValues[1] to it.groupValues[2] }
        val en = strings("values")
        assertTrue(en.isNotEmpty())
        assertEquals(en.keys, strings("values-nl").keys)
        assertEquals(en.keys, strings("values-ar").keys)
        for ((key, text) in en) if (!key.endsWith("_tablet")) assertFalse(key, "tablet" in text.lowercase())
        // The middle dot opened the second line in Arabic.
        for (text in strings("values-ar").values) assertFalse(text, "·" in text)
    }

    private fun contrast(a: Color, b: Color): Double {
        val (hi, lo) = listOf(a.luminance().toDouble(), b.luminance().toDouble()).sortedDescending()
        return (hi + 0.05) / (lo + 0.05)
    }
}
