// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.share

import java.io.File
import org.inkstead.app.R
import org.inkstead.app.collab.MemberRole
import org.inkstead.app.collab.Membership
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenShareTest {
    @Test fun onlyOwnersSeeOutgoingMembership() {
        assertEquals(R.string.lumen_share_by_me, Membership(MemberRole.Owner, emptyList()).heading)
        for (role in listOf(MemberRole.Admin, MemberRole.Editor, MemberRole.Reader)) {
            assertEquals(R.string.lumen_share_with_me, Membership(role, emptyList()).heading)
        }
    }

    @Test
    fun shareIsIndependentAndIncludedInAll() {
        val flags = AppSettings.inMemory().lumen.apply { LumenArea.entries.forEach { set(it, false) } }
        assertFalse(flags.share)
        flags.set(LumenArea.Share, true)
        assertTrue(flags.share)
        assertFalse(flags.library)
        assertFalse(flags.notebook)
        assertFalse(flags.pdf)
        assertEquals(setOf(LumenArea.Share), LumenFlags.areasIn("lumen.share"))
        assertTrue(LumenArea.Share in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun sizesStayTogetherInArabicWithoutAddingAnEstimateToTheResult() {
        assertEquals("\u2066~2.5 MB\u2069", isolatedSize("~2.5 MB"))
        assertEquals("\u206642 KB\u2069", isolatedSize("42 KB"))
    }

    @Test
    fun presentationDoesNotWriteFilesOpenTheChooserOrDecideWhetherToUnlock() {
        val source = File("src/main/java/org/inkstead/app/lumen/share/LumenShare.kt").readText()
        for (api in listOf("java.io", "InkRepository", "InkLibrary", "ExchangeSupport", "NotebookExporter", "PdfExporter",
            "AppLockController", "KeyStore", "SecretStore", "FileProvider", "Intent.", "startActivity", "java.net", "uniffi")) {
            assertFalse(api, api in source)
        }
    }

    @Test
    fun theExportSheetIsOneSurface() {
        val sheet = File("src/main/java/org/inkstead/app/lumen/share/LumenShare.kt").readText()
            .substringAfter("internal fun LumenExportSheet(").substringBefore("private fun FormatCards(")
        // The boards draw the title, the options and Export on one sheet colour; the cards are raised on it.
        assertFalse(sheet.contains("surfaceGrouped") || sheet.contains("background(ink.surfaceRaised)"))
        assertTrue(sheet.contains("background(ink.sheetSurface)") && sheet.contains("containerColor = LocalInkColors.current.sheetSurface"))
    }

    @Test
    fun pageStacksBarAboveBodySoTopBannerCannotBeClipped() {
        val page = File("src/main/java/org/inkstead/app/lumen/extras/LumenPage.kt").readText()
        assertFalse(page.contains("topBar = {"))
        assertTrue(page.contains("LargeTopAppBar(") && page.contains("Box(Modifier.weight(1f).fillMaxWidth()) { content() }"))
    }
}
