// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.scan.OcrBridge
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.zip.ZipFile

/**
 * Flow 8's owner-kept rows in Settings, each opened and used once on the stub library: PDF and ePub's four rows,
 * Accessibility's contrast, color-blind pens and handwriting aloud, Markdown's Plain date, the toolbar's rows in place,
 * What leaves this device opening its parts, and Eye comfort's sunset to sunrise.
 */
@RunWith(AndroidJUnit4::class)
class OwnerKeptSettingsUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val settings = AppSettings.inMemory()
    private val knowledge by lazy { KnowledgeSettings.forApp(InstrumentationRegistry.getInstrumentation().targetContext) }
    private var syntaxBefore: String? = null

    /** The files the share sheet would get. */
    @Volatile
    private var shared: List<File>? = null

    @After
    fun tearDown() {
        syntaxBefore?.let { knowledge.set(KnowledgeSettings.TASKS_SYNTAX, it) }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Settings › [group]: from the sidebar beside the library, from Today's bar on a phone. */
    private fun open(
        group: SettingsGroup,
        repository: InkRepository? = null,
        ports: ExchangePorts = ExchangePorts(null) { _, _ -> },
    ) {
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalInkRepository provides repository,
                LocalExchangePorts provides ports,
            ) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.today)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("todaySettings")
            compose.onNodeWithTag("todaySettings").performClick()
        } else {
            compose.openSidebar()
            compose.onNodeWithTag("sidebarSettings").performClick()
        }
        compose.waitForTag("settingsGroup-${group.name}")
        compose.onNodeWithTag("settingsGroup-${group.name}").performScrollTo().performClick()
        compose.waitForTag("settingsPage-${group.name}")
    }

    private fun pick(menuTag: String, index: Int) {
        compose.onNodeWithTag(menuTag).performScrollTo().performClick()
        compose.waitForTag("$menuTag-$index")
        compose.onNodeWithTag("$menuTag-$index").performClick()
        compose.waitForIdle()
    }

    @Test
    fun pdfAndEpubRows() {
        open(SettingsGroup.Documents)
        pick("settingsNewBookText", 2)
        assertEquals(115, settings.newBookTextPercent)
        compose.onNodeWithTag("settingsPdfPageStrip").performScrollTo().performClick()
        assertFalse(settings.pdfPageStrip)
        compose.onNodeWithTag("settingsOfferScanText").performScrollTo().performClick()
        assertFalse(settings.offerScanText)
        pick("settingsPdfTwoFingerTap", 2)
        assertEquals(PdfTwoFingerTap.PageStrip, settings.pdfTwoFingerTap)
    }

    @Test
    fun accessibilityRows() {
        open(SettingsGroup.Accessibility)
        pick("settingsContrast", 1)
        assertEquals(1, settings.contrastChoice)
        pick("settingsReduceMotion", 2)
        assertEquals(2, settings.motionChoice)
        compose.onNodeWithTag("settingsColorBlind").performScrollTo().performClick()
        assertTrue(settings.colorBlindPalette)
        compose.onNodeWithTag("settingsReadHandwriting").performScrollTo().performClick()
        assertFalse(settings.readHandwritingAloud)
    }

    @Test
    fun plainDateInMarkdown() {
        syntaxBefore = knowledge[KnowledgeSettings.TASKS_SYNTAX]
        open(SettingsGroup.Markdown)
        compose.onNodeWithTag("setting-${KnowledgeSettings.TASKS_SYNTAX}").performScrollTo().performClick()
        compose.waitForText(text(R.string.kb_syntax_plain))
        compose.onNodeWithText(text(R.string.kb_syntax_plain)).performClick()
        compose.waitForIdle()
        assertEquals("plain", knowledge[KnowledgeSettings.TASKS_SYNTAX])
    }

    @Test
    fun toolbarRowsInPlace() {
        open(SettingsGroup.Toolbar)
        compose.waitForTag("settingsToolbar")
        val before = settings.display.toolbar.tools
        val down = hasContentDescription(text(R.string.cv_move_down)) and hasAnyAncestor(hasTestTag("toolbarTool-${before.first()}"))
        compose.onNode(down).performScrollTo().performClick()
        compose.waitForIdle()
        assertNotEquals(before, settings.display.toolbar.tools)
        assertEquals(before[0], settings.display.toolbar.tools[1])
    }

    @Test
    fun whatLeavesThisDeviceOpensItsParts() {
        open(SettingsGroup.Privacy)
        compose.onNodeWithTag("settingsWhatLeaves").performScrollTo().performClick()
        compose.waitOrSay("the parts") { exists("whatLeaves-Ai") }
        compose.onNodeWithTag("whatLeaves-Ai").performScrollTo().performClick()
        // AI opens Audio and AI.
        compose.waitForTag("settingsPage-Audio")
    }

    @Test
    fun eyeComfortFromSunsetToSunrise() {
        open(SettingsGroup.Appearance)
        compose.onNodeWithTag("eyeComfortOn").performScrollTo().performClick()
        compose.waitForTag("eyeComfortScheduled")
        compose.onNodeWithTag("eyeComfortScheduled").performScrollTo().performClick()
        compose.waitForTag("eyeComfortSunset")
        compose.onNodeWithTag("eyeComfortSunset").performScrollTo().performClick()
        compose.waitForIdle()
        assertTrue(settings.display.eyeComfortSunset)
        // The set times give way to today's estimate.
        assertFalse(exists("eyeComfortFrom"))
    }

    @Test
    fun recognitionLanguagesAreTicked() {
        val first = OcrBridge.known().firstOrNull()
        assumeTrue("needs text recognition", OcrBridge.available && first != null)
        open(SettingsGroup.Documents)
        compose.onNodeWithTag("settingsOcrLanguages").performScrollTo().performClick()
        compose.waitForTag("ocrLanguages")
        compose.onNodeWithTag("ocrLanguage-$first").performScrollTo().performClick()
        compose.onNodeWithTag("ocrLanguagesDone").performClick()
        compose.waitForNoTag("ocrLanguages")
        assertEquals(listOf(first), settings.ocrLanguages)
    }

    /** The real row, up to the share sheet: the .zip has the note and the files with its history. */
    @Test
    fun exportTheWholeLibraryTakesItsHistory() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        assumeTrue("needs the core's export", ExchangeBridge.support != null)
        val lib = FlowLibrary("settings-okr")
        try {
            val note = lib.repository.library.createNote("", "Waves")
            lib.repository.library.openNote(note.path).apply {
                setText("# Waves\n\nSaved once.\n")
                save()
            }
            val ports = ExchangePorts(ExchangeBridge.support) { _, files -> shared = files }
            open(SettingsGroup.Backup, lib.repository, ports)
            compose.onNodeWithText(text(R.string.backup_export_library_detail)).performScrollTo().assertExists()
            compose.onNodeWithTag("settingsExportLibrary").performScrollTo().performClick()
            compose.waitOrSay("the exported .zip", 30_000) { shared != null }
            val files = shared.orEmpty()
            assertEquals(1, files.size)
            ZipFile(files[0]).use { zip ->
                val entries = zip.entries().asSequence().toList()
                val names = entries.map { it.name }
                assertTrue("no Waves.md in $names", names.any { it.endsWith("/Waves.md") })
                // Files, not just the folder.
                assertTrue("no history in $names", entries.any { "/.inkstead/crdt/" in it.name && !it.isDirectory && it.size > 0 })
            }
        } finally {
            lib.delete()
        }
    }

    @Test
    fun everyPartOfWhatLeavesOpens() {
        val opened = mutableListOf<WhatLeavesPart>()
        compose.setContent {
            InksteadTheme { Column(Modifier.verticalScroll(rememberScrollState())) { WhatLeavesBody { opened += it } } }
        }
        WhatLeavesPart.entries.forEach { compose.onNodeWithTag("whatLeaves-${it.name}").performScrollTo().performClick() }
        compose.runOnIdle { assertEquals(WhatLeavesPart.entries.toList(), opened) }
    }
}
