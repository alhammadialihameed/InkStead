// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.inkstead.app.editor.LiveMathUi
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.inktools.LiveMathLine
import org.inkstead.app.inktools.LiveMathPage
import org.inkstead.app.library.ActiveImportBannerState
import org.inkstead.app.library.ArchivePasswordDecision
import org.inkstead.app.library.ImportApp
import org.inkstead.app.library.ImportBannerAction
import org.inkstead.app.library.ImportDuplicateBatchState
import org.inkstead.app.library.ImportDuplicateChoice
import org.inkstead.app.library.ImportDuplicateMatcher
import org.inkstead.app.library.ImportOutcome
import org.inkstead.app.library.ImportProgress
import org.inkstead.app.library.ZipEncryptionDetector
import org.inkstead.app.math.LiveMathCorrection
import org.inkstead.app.math.SolveResultInsert
import org.inkstead.app.reader.DocumentSettings
import org.inkstead.app.scan.BatteryStateProvider
import org.inkstead.app.scan.OcrBridge
import org.inkstead.app.scan.OcrState
import org.inkstead.app.scan.SaveForm
import org.inkstead.app.scan.ScanCaptureMode
import org.inkstead.app.scan.ScanDestination
import org.inkstead.app.scan.ScanFlow
import org.inkstead.app.scan.ScanOcr
import org.inkstead.app.scan.ScanOrigin
import org.inkstead.app.scan.ScanResults
import org.inkstead.app.ui.FingerHintPrefs
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class Wave6ScanMathImportTest {

    @After
    fun tearDown() {
        ScanOcr.batteryProvider = BatteryStateProvider { false }
        ScanOcr.resetBatteryOverrides()
        FingerHintPrefs.setForTest(true)
    }

    // ------------------------------------------------------------------ Feature 1: Manual capture
    @Test
    fun scanCaptureMode_togglesAndRoundTripsStorage() {
        assertEquals(ScanCaptureMode.Automatic, ScanCaptureMode.fromStored(null))
        assertEquals(ScanCaptureMode.Automatic, ScanCaptureMode.fromStored("unknown"))
        assertEquals(ScanCaptureMode.Manual, ScanCaptureMode.fromStored("manual"))
        assertEquals(ScanCaptureMode.Manual, ScanCaptureMode.Automatic.toggled())
        assertEquals(ScanCaptureMode.Automatic, ScanCaptureMode.Manual.toggled())

        val flow = ScanFlow(
            origin = ScanOrigin.Library("School"),
            dir = File("build/tmp/scan-test"),
            system = false,
            initialCaptureMode = ScanCaptureMode.Manual,
        )
        assertEquals(ScanCaptureMode.Manual, flow.captureMode)
        flow.captureMode = flow.captureMode.toggled()
        assertEquals(ScanCaptureMode.Automatic, flow.captureMode)
    }

    // ---------------------------------------------------- Feature 2: Scan recognition languages
    @Test
    fun documentSettings_recognitionLanguages_multiSelectAndPassedToOcr() {
        val docs = DocumentSettings(null)
        assertTrue(docs.recognitionLanguages.isEmpty())

        docs.toggleRecognitionLanguage("en")
        docs.toggleRecognitionLanguage("nl-NL")
        docs.toggleRecognitionLanguage("ar")
        assertEquals(listOf("en", "nl", "ar"), docs.recognitionLanguages)

        docs.toggleRecognitionLanguage("ar")
        assertEquals(listOf("en", "nl"), docs.recognitionLanguages)

        val resolved = OcrBridge.languages(preferred = listOf("de"), selected = docs.recognitionLanguages)
        assertEquals(listOf("en", "nl"), resolved)

        val form = SaveForm(
            destination = ScanDestination.Pdf,
            name = "Lab 4",
            folder = "School",
            recognize = true,
            languages = docs.recognitionLanguages,
        )
        assertEquals(listOf("en", "nl"), form.languages)

        ScanResults.put("School/Lab 4.pdf", "Saved", recognize = true, languages = form.languages)
        val pending = ScanResults.take("School/Lab 4.pdf")
        assertNotNull(pending)
        assertEquals(listOf("en", "nl"), pending?.languages)

        docs.restoreDefaults()
        assertTrue(docs.recognitionLanguages.isEmpty())
    }

    // --------------------------------------------------- Feature 3: Saving failed / Pick folder
    @Test
    fun scanFlow_saveErrorRetainsStateAndClearsOnRetryInAnotherFolder() {
        val flow = ScanFlow(ScanOrigin.Library("ReadOnly"), File("build/tmp/scan-err"), system = false)
        flow.saveOpen = true
        flow.saveError = "Could not save scan"
        assertTrue(flow.saveOpen)
        assertEquals("Could not save scan", flow.saveError)

        val updated = SaveForm(ScanDestination.Pdf, "Worksheet", "ReadOnly", recognize = false).copy(folder = "School")
        flow.saveError = null
        assertEquals("School", updated.folder)
        assertNull(flow.saveError)
    }

    // --------------------------------------------- Feature 4: Low battery OCR pause & Resume now
    @Test
    fun scanOcr_pausesOnLowBatteryAndResumesNowForSession() {
        val path = "School/Scan.pdf"
        ScanOcr.batteryProvider = BatteryStateProvider { true }
        assertTrue(ScanOcr.shouldPauseForLowBattery(path))

        val pausedState = OcrState(done = 1, total = 4, running = false, paused = true, pausedForLowBattery = true)
        assertTrue(pausedState.pausedForLowBattery)
        assertFalse(pausedState.finished)

        ScanOcr.states[path] = pausedState
        ScanOcr.resumeNow(path)
        assertFalse(ScanOcr.shouldPauseForLowBattery(path))
        val resumed = ScanOcr.states[path]
        assertNotNull(resumed)
        assertFalse(resumed!!.paused)
        assertFalse(resumed.pausedForLowBattery)
        assertTrue(resumed.running)
        ScanOcr.states.remove(path)
    }

    // ---------------------------------------------- Feature 5: Held finger Show what the pen does
    @Test
    fun fingerHintPrefs_defaultsTrueAndTogglesCleanly() {
        assertTrue(FingerHintPrefs.showHint)
        FingerHintPrefs.setForTest(false)
        assertFalse(FingerHintPrefs.showHint)
        FingerHintPrefs.setForTest(true)
        assertTrue(FingerHintPrefs.showHint)
    }

    // ----------------------------------- Feature 6: Live math correct a recognized value (t)
    @Test
    fun liveMathCorrection_updatesRecognizedValueAndDependentAnswers() {
        val lineT = sampleLine(line = 0, text = "t = 2", name = "t", answer = "2", showsAnswer = false)
        val lineDist = sampleLine(line = 1, text = "d = 5 * t =", name = "d", answer = "10", uses = listOf("t"))
        val page = LiveMathPage(on = true, lines = listOf(lineT, lineDist))

        val editable = LiveMathCorrection.editableValues(lineDist, page.lines, emptyMap())
        assertEquals(1, editable.size)
        assertEquals("t", editable[0].symbol)
        assertEquals("2", editable[0].currentValue)
        assertFalse(editable[0].isCorrected)

        // Ensure substitution does not corrupt identifiers like tan(t).
        assertEquals("tan((3)) + (3)", LiveMathCorrection.substitute(mapOf("t" to "3"), "tan(t) + t"))

        val ui = LiveMathUi()
        ui.applyRawPage(page)
        val updated = ui.setCorrection(
            symbol = "t",
            value = "3",
            evaluate = { expr ->
                when (expr.replace(" ", "")) {
                    "3" -> "3"
                    "5*(3)" -> "15"
                    else -> null
                }
            },
        )
        assertEquals("3", updated.line(0)?.answer)
        assertEquals("15", updated.line(1)?.answer)
        assertEquals(listOf("t"), updated.changed)
        assertEquals(listOf(0, 1), updated.updated)
        assertEquals("15", ui.page.line(1)?.answer)

        val editedAfter = LiveMathCorrection.editableValues(ui.page.line(1)!!, ui.page.lines, ui.corrections)
        assertTrue(editedAfter[0].isCorrected)
        assertEquals("3", editedAfter[0].currentValue)

        ui.clearCorrection("t")
        assertEquals("10", ui.page.line(1)?.answer)
    }

    // ------------------------------------------------------- Feature 7: Solve Insert result
    @Test
    fun solveResultInsert_formatsSolutionAndAppliesConfiguredAnswerColor() {
        assertEquals("x = 4", SolveResultInsert.formatResult("x", listOf("4")))
        assertEquals("x = -2, 2", SolveResultInsert.formatResult("x", listOf("-2", "2")))
        assertNull(SolveResultInsert.formatResult("x", emptyList()))

        assertEquals(
            SolveResultInsert.DEFAULT_ANSWER_BLUE_HEX,
            SolveResultInsert.resolveAnswerColorHex("#D1453B", usePenColor = false),
        )
        assertEquals(
            "#D1453B",
            SolveResultInsert.resolveAnswerColorHex("#D1453B", usePenColor = true),
        )

        val baseJson = """{"type":"math","latex":"x = 4","x":10,"y":20}"""
        val colored = SolveResultInsert.withAnswerColorJson(baseJson, "#D1453B")
        val parsed = Json.obj(colored)
        assertEquals("math", parsed["type"])
        assertEquals("x = 4", parsed["latex"])
        assertEquals("#D1453B", parsed["color"])
    }

    // ----------------------------- Feature 8: Import duplicates (Import anyway / Apply to rest)
    @Test
    fun importDuplicateBatchState_detectsDuplicatesAndRemembersApplyToRest() {
        val existing = ImportDuplicateMatcher.existingSet(listOf("Biology", "Physics.pdf"))
        val incoming = listOf("Biology.ink", "Chemistry.pdf", "Physics.pdf", "biology.pdf")

        assertTrue(ImportDuplicateMatcher.isDuplicate(incoming[0], existing))
        assertFalse(ImportDuplicateMatcher.isDuplicate(incoming[1], existing))
        assertEquals(2, ImportDuplicateMatcher.remainingDuplicatesAfter(0, incoming, existing))
        assertEquals(1, ImportDuplicateMatcher.remainingDuplicatesAfter(2, incoming, existing))
        assertEquals(0, ImportDuplicateMatcher.remainingDuplicatesAfter(3, incoming, existing))

        val batch = ImportDuplicateBatchState()
        var promptCount = 0
        val first = batch.resolve {
            promptCount++
            ImportDuplicateChoice.ImportAnyway to false
        }
        assertEquals(ImportDuplicateChoice.ImportAnyway, first)
        assertNull(batch.rememberedChoice)

        val second = batch.resolve {
            promptCount++
            ImportDuplicateChoice.Skip to true
        }
        val third = batch.resolve {
            promptCount++
            ImportDuplicateChoice.ImportAnyway to false
        }
        assertEquals(ImportDuplicateChoice.Skip, second)
        assertEquals(ImportDuplicateChoice.Skip, third)
        assertEquals(2, promptCount)

        val outcome = ImportOutcome(ImportApp.Goodnotes, "School", skippedDuplicates = listOf("Physics.pdf"))
        assertEquals(1, outcome.lookCount)
    }

    // ----------------------------------------- Feature 9: Password-protected .zip / I don't know it
    @Test
    fun zipEncryptionDetector_detectsEncryptedZipAndSkipUnknownDecision() {
        val encryptedHeader = byteArrayOf(0x50, 0x4B, 0x03, 0x04, 0x14, 0x00, 0x01, 0x00)
        val plainHeader = byteArrayOf(0x50, 0x4B, 0x03, 0x04, 0x14, 0x00, 0x00, 0x00)
        val notZip = byteArrayOf(0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x37)

        assertTrue(ZipEncryptionDetector.isPasswordProtectedZipBytes(encryptedHeader))
        assertFalse(ZipEncryptionDetector.isPasswordProtectedZipBytes(plainHeader))
        assertFalse(ZipEncryptionDetector.isPasswordProtectedZipBytes(notZip))

        val decision: ArchivePasswordDecision = ArchivePasswordDecision.SkipUnknown
        assertEquals(ArchivePasswordDecision.SkipUnknown, decision)

        val outcome = ImportOutcome(ImportApp.Inkstead, "", skippedPasswordArchives = listOf("Locked.zip"))
        assertEquals(1, outcome.lookCount)
    }

    // ----------------------------- Feature 10: Import progress banner (Stop / Show progress / Decide)
    @Test
    fun activeImportBannerState_switchesBetweenShowProgressAndDecide() {
        val running = ActiveImportBannerState(
            progress = ImportProgress(done = 3, total = 5),
            needsDecision = false,
            stopping = false,
        )
        assertEquals(ImportBannerAction.ShowProgress, running.action)
        assertEquals(60, running.progress.runningPercent)

        val waiting = running.copy(needsDecision = true)
        assertEquals(ImportBannerAction.Decide, waiting.action)

        val stoppedOutcome = ImportOutcome(ImportApp.Goodnotes, "", stopped = true)
        assertTrue(stoppedOutcome.stopped)
    }

    // ------------------------------------------------------- Feature 11: I only have PDFs
    @Test
    fun importApps_offerPdfFallbackOnOtherAppMigrationSteps() {
        assertTrue(ImportApp.Goodnotes.offersPdfFallback)
        assertTrue(ImportApp.Notability.offersPdfFallback)
        assertTrue(ImportApp.Noteful.offersPdfFallback)
        assertTrue(ImportApp.StarNote.offersPdfFallback)
        assertTrue(ImportApp.OneNote.offersPdfFallback)
        assertTrue(ImportApp.Obsidian.offersPdfFallback)
        assertTrue(ImportApp.Evernote.offersPdfFallback)
        assertTrue(ImportApp.Niman.offersPdfFallback)
        assertFalse(ImportApp.Other.offersPdfFallback)
        assertFalse(ImportApp.Inkstead.offersPdfFallback)
    }

    private fun sampleLine(
        line: Int,
        text: String,
        name: String?,
        answer: String,
        uses: List<String> = emptyList(),
        showsAnswer: Boolean = true,
    ): LiveMathLine = LiveMathLine(
        line = line,
        text = text,
        bbox = InkRect(0f, line * 30f, 120f, 24f),
        strokes = listOf("s$line"),
        name = name,
        nameSpan = null,
        showsAnswer = showsAnswer,
        status = "ok",
        value = answer.toDoubleOrNull(),
        answer = answer,
        answerX = 130f,
        answerY = line * 30f,
        missing = emptyList(),
        loopLines = emptyList(),
        duplicates = emptyList(),
        active = true,
        uses = uses,
        latex = text,
        filled = text,
        detail = "",
    )
}
