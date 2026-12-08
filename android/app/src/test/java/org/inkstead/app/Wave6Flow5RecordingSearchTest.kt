// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.inkstead.app.audio.AudioImport
import org.inkstead.app.audio.LongRecordingGuard
import org.inkstead.app.audio.StorageSpaceHelper
import org.inkstead.app.editor.ConvertToTextLogic
import org.inkstead.app.ink.InkRect
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.QuickSwitcherCommand
import org.inkstead.app.library.SavedSearchHelper
import org.inkstead.app.library.SearchDateFilter
import org.inkstead.app.library.SearchFilterMatcher
import org.inkstead.app.library.SearchSyntax
import org.inkstead.app.library.SwitcherRows
import org.inkstead.app.speech.SpeechDownloadKind
import org.inkstead.app.speech.SpeechDownloadPhase
import org.inkstead.app.speech.SpeechDownloadTracker
import org.inkstead.app.speech.SpeechLogic
import org.inkstead.app.speech.SpeechSettings
import org.inkstead.app.speech.TranscriptState
import org.inkstead.app.speech.VoiceMessage
import org.inkstead.app.speech.VoiceMessageKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.zip.ZipInputStream

class Wave6Flow5RecordingSearchTest {

    // 1. Long recording: Keep going or Stop recording
    @Test
    fun longRecordingGuardPromptsAtThresholdAndRespectsKeepGoing() {
        assertEquals(2L * 60L * 60L * 1000L, LongRecordingGuard.DEFAULT_THRESHOLD_MS)
        val guard = LongRecordingGuard(thresholdMs = 60_000L)
        assertFalse(guard.shouldPrompt("rec-1", 59_999L, paused = false))
        assertFalse(guard.shouldPrompt("rec-1", 60_000L, paused = true))
        assertTrue(guard.shouldPrompt("rec-1", 60_000L, paused = false))

        guard.keepGoing("rec-1")
        assertFalse(guard.shouldPrompt("rec-1", 120_000L, paused = false))
        // A new recording triggers again.
        assertTrue(guard.shouldPrompt("rec-2", 60_000L, paused = false))

        guard.reset()
        assertTrue(guard.shouldPrompt("rec-1", 60_000L, paused = false))
    }

    // 2. Recording storage: Free up space
    @Test
    fun storageSpaceHelperDetectsErrorsAndClearsOnlySafeCaches() {
        assertTrue(StorageSpaceHelper.isStorageError("ENOSPC: no space left on device"))
        assertTrue(StorageSpaceHelper.isStorageError("Not enough space to download model"))
        assertFalse(StorageSpaceHelper.isStorageError("Connection timed out"))
        assertFalse(StorageSpaceHelper.isStorageError(null))

        val root = Files.createTempDirectory("inkstead-cache-test").toFile()
        try {
            val exportDir = File(root, "export").apply { mkdirs() }
            val tempFile = File(exportDir, "old.pdf").apply { writeBytes(ByteArray(1024)) }
            val partFile = File(root, "model.part").apply { writeBytes(ByteArray(512)) }
            val userNote = File(root, "important.md").apply { writeText("keep me") }

            val freed = StorageSpaceHelper.clearSafeCaches(root)
            assertEquals(1536L, freed)
            assertFalse(tempFile.exists())
            assertFalse(partFile.exists())
            assertTrue(userNote.exists())
            assertEquals("keep me", userNote.readText())
        } finally {
            root.deleteRecursively()
        }
    }

    // 3. Export with transcript
    @Test
    fun writeTranscriptBundleCreatesZipWithAudioAndTranscript() {
        val tempAudio = Files.createTempFile("inkstead-rec", ".m4a").toFile()
        try {
            val audioBytes = byteArrayOf(0x00, 0x01, 0x02, 0x03, 0x42)
            tempAudio.writeBytes(audioBytes)
            val transcript = "# Lecture 1\n\nCell division begins with mitosis.\n"
            val out = ByteArrayOutputStream()

            AudioImport.writeTranscriptBundle(
                audioFile = tempAudio,
                audioEntryName = "Lecture 1.m4a",
                transcriptText = transcript,
                transcriptEntryName = "Lecture 1.md",
                out = out,
            )

            val entries = mutableMapOf<String, ByteArray>()
            ZipInputStream(ByteArrayInputStream(out.toByteArray())).use { zip ->
                var entry = zip.nextEntry
                while (entry != null) {
                    entries[entry.name] = zip.readBytes()
                    entry = zip.nextEntry
                }
            }
            assertEquals(setOf("Lecture 1.m4a", "Lecture 1.md"), entries.keys)
            assertTrue(audioBytes.contentEquals(entries["Lecture 1.m4a"]))
            assertEquals(transcript, entries["Lecture 1.md"]?.toString(Charsets.UTF_8))
        } finally {
            tempAudio.delete()
        }
    }

    // 4. Convert to text: Insert into note / Replace with text box
    @Test
    fun convertToTextBuildsTextBoxJsonAndAppendsCleanlyToNote() {
        val json = ConvertToTextLogic.textBoxJson("  Mitosis stages  ", InkRect(40f, 80f, 120f, 30f))
        assertTrue(json.contains("\"type\":\"text\""))
        assertTrue(json.contains("\"md\":\"Mitosis stages\""))
        // Minimum readable width is enforced.
        assertTrue(json.contains("\"w\":160"))

        assertEquals("New paragraph\n", ConvertToTextLogic.appendToNoteText("", "New paragraph"))
        assertEquals(
            "# Biology\n\nExisting line\n\nNew paragraph\n",
            ConvertToTextLogic.appendToNoteText("# Biology\n\nExisting line\n", "  New paragraph  "),
        )
    }

    // 5. Transcript options & Re-transcribe with another model or language
    @Test
    fun speechSettingsJobOptionsOverridesModelAndLanguage() {
        val settings = SpeechSettings(language = "auto", model = "small-q5_1")
        val retranscribe = settings.jobOptions(again = true, lang = "nl", model = "medium-q5_0")
        assertTrue(retranscribe.again)
        assertEquals("nl", retranscribe.lang)
        assertEquals("medium-q5_0", retranscribe.model)
    }

    // 6. Speech models: Pause download & Resume
    @Test
    fun speechDownloadTrackerHandlesPauseResumeAndStorageFailure() {
        val tracker = SpeechDownloadTracker()
        tracker.start("small-q5_1", SpeechDownloadKind.Speech, 1000L)
        tracker.updateProgress("small-q5_1", 400L, 1000L)
        assertEquals(SpeechDownloadPhase.Downloading, tracker.record("small-q5_1")?.phase)
        assertEquals(0.4f, tracker.record("small-q5_1")?.progress ?: 0f, 0.001f)

        tracker.markPaused("small-q5_1")
        assertEquals(SpeechDownloadPhase.Paused, tracker.record("small-q5_1")?.phase)
        // Cancellation error after user pause must not overwrite Paused state.
        tracker.finishFailure("small-q5_1", "Download stopped")
        assertEquals(SpeechDownloadPhase.Paused, tracker.record("small-q5_1")?.phase)
        assertEquals(400L, tracker.record("small-q5_1")?.bytes)

        // Resume continues from prior bytes.
        tracker.start("small-q5_1", SpeechDownloadKind.Speech, 1000L)
        assertEquals(SpeechDownloadPhase.Downloading, tracker.record("small-q5_1")?.phase)
        assertEquals(400L, tracker.record("small-q5_1")?.bytes)

        tracker.finishFailure("small-q5_1", "No space left on device")
        assertEquals(SpeechDownloadPhase.Failed, tracker.record("small-q5_1")?.phase)
        assertTrue(tracker.record("small-q5_1")?.isStorageError == true)

        tracker.start("small-q5_1", SpeechDownloadKind.Speech, 1000L)
        tracker.finishSuccess("small-q5_1")
        assertNull(tracker.record("small-q5_1"))
    }

    // 7. Speech language: Detect per passage
    @Test
    fun speechDefaultLanguageUsesAutoPerPassageDetection() {
        val defaults = SpeechSettings()
        assertEquals("auto", defaults.language)
        assertEquals("auto", defaults.jobOptions().lang)
        assertEquals("auto", SpeechSettings.languages.first())
    }

    // 8. Voice notes: Search voice notes
    @Test
    fun filterVoiceMessagesMatchesTranscriptDateAndConversation() {
        val zone = ZoneOffset.UTC
        val t1 = LocalDate.of(2026, 11, 10).atStartOfDay(zone).toInstant().toEpochMilli()
        val t2 = LocalDate.of(2026, 12, 1).atStartOfDay(zone).toInstant().toEpochMilli()
        val m1 = VoiceMessage(
            id = "m1",
            kind = VoiceMessageKind.Voice,
            atMs = t1,
            heading = "Nov 10, 2026, 09:00",
            audioPath = "Voice notes/audio/1.m4a",
            photoPath = null,
            durationMs = 12_000,
            lang = "en",
            model = "small",
            text = "Remember to review cellular respiration",
            transcript = TranscriptState.Done,
            doneMs = 12_000,
            message = "",
        )
        val m2 = VoiceMessage(
            id = "m2",
            kind = VoiceMessageKind.Text,
            atMs = t2,
            heading = "Dec 1, 2026, 14:30",
            audioPath = null,
            photoPath = null,
            durationMs = 0,
            lang = "nl",
            model = "",
            text = "Boodschappenlijst voor morgen",
            transcript = TranscriptState.Done,
            doneMs = 0,
            message = "",
        )
        val all = listOf(m1, m2)
        assertEquals(listOf(m1), SpeechLogic.filterVoiceMessages(all, "respiration", "Biology", zone))
        assertEquals(listOf(m2), SpeechLogic.filterVoiceMessages(all, "2026-12-01", "Inbox", zone))
        assertEquals(listOf(m1, m2), SpeechLogic.filterVoiceMessages(all, "biology", "Biology", zone))
        assertTrue(SpeechLogic.filterVoiceMessages(all, "nonexistent", "Inbox", zone).isEmpty())
    }

    // 9. Search filters: Date, Color, Titles & SavedSearch compatibility
    @Test
    fun searchFiltersParseMatchAndRoundTripWithSavedSearch() {
        var q = "mitosis"
        q = SearchSyntax.withDate(q, SearchSyntax.DATE_LAST_7_DAYS)
        q = SearchSyntax.withColor(q, "blue")
        q = SearchSyntax.withTitlesOnly(q, true)

        assertEquals("last7d", SearchSyntax.dateOf(q))
        assertEquals("blue", SearchSyntax.colorOf(q))
        assertTrue(SearchSyntax.titlesOnly(q))
        assertEquals("mitosis", SearchSyntax.coreQuery(q))
        assertEquals("mitosis", SearchSyntax.withoutFilters(q))

        // SavedSearch round-trip preserves Date, Color, Titles alongside folder/tag/kind.
        val full = SearchSyntax.withTag(SearchSyntax.withFolder(q, "Biology"), "exam")
        val saved = SavedSearchHelper.fromQuery("Recent Bio Titles", full)
        assertEquals("Biology", saved.folder)
        assertEquals("exam", saved.tag)
        val restored = SavedSearchHelper.toQuery(saved)
        assertEquals("last7d", SearchSyntax.dateOf(restored))
        assertEquals("blue", SearchSyntax.colorOf(restored))
        assertTrue(SearchSyntax.titlesOnly(restored))

        // Matcher tests for Date (Last7Days, Created30Days, CustomRange), Color, and Titles.
        val zone = ZoneOffset.UTC
        val nowMs = LocalDate.of(2026, 12, 8).atStartOfDay(zone).toInstant().toEpochMilli()
        val recentItem = LibraryItem(
            path = "Biology/Mitosis.md",
            name = "Mitosis",
            kind = ItemKind.Note,
            parent = "Biology",
            modifiedMs = nowMs - 2L * 24 * 60 * 60 * 1000,
            createdMs = nowMs - 5L * 24 * 60 * 60 * 1000,
            size = 100,
            color = null,
        )
        val oldItem = recentItem.copy(
            path = "History/Rome.md",
            name = "Rome",
            parent = "History",
            modifiedMs = nowMs - 40L * 24 * 60 * 60 * 1000,
            createdMs = nowMs - 45L * 24 * 60 * 60 * 1000,
        )
        val folderColors = mapOf("Biology" to "blue", "History" to "red")

        assertTrue(
            SearchFilterMatcher.matches(
                path = recentItem.path,
                title = recentItem.name,
                isTitleHit = true,
                item = recentItem,
                folderColors = folderColors,
                query = q,
                nowMs = nowMs,
                zone = zone,
            ),
        )
        assertFalse(
            SearchFilterMatcher.matches(
                path = oldItem.path,
                title = oldItem.name,
                isTitleHit = true,
                item = oldItem,
                folderColors = folderColors,
                query = q,
                nowMs = nowMs,
                zone = zone,
            ),
        )

        val custom = SearchDateFilter.encodeCustom("2026-12-01", "2026-12-10")
        assertNotNull(custom)
        assertEquals("2026-12-01..2026-12-10", custom)
        assertTrue(
            SearchFilterMatcher.matches(
                path = recentItem.path,
                title = recentItem.name,
                isTitleHit = false,
                item = recentItem,
                folderColors = folderColors,
                query = "date:$custom",
                nowMs = nowMs,
                zone = zone,
            ),
        )
    }

    // 10. Quick switcher: Search everywhere for "…" & commands
    @Test
    fun quickSwitcherIncludesSearchEverywhereAndCommandsWithAiGating() {
        val noAi = SwitcherRows.rows("dark", emptyList(), aiEnabled = false)
        assertTrue(noAi.any { it is SwitcherRows.Row.Create && it.name == "dark" })
        assertTrue(noAi.any { it is SwitcherRows.Row.SearchEverywhere && it.query == "dark" })
        assertTrue(noAi.any { it is SwitcherRows.Row.Command && it.command == QuickSwitcherCommand.DarkTheme })
        assertFalse(noAi.any { it is SwitcherRows.Row.Command && it.command == QuickSwitcherCommand.SummarizeNotebook })

        val summarizeOff = QuickSwitcherCommand.matching("summarize", aiEnabled = false)
        assertTrue(summarizeOff.isEmpty())

        val summarizeOn = QuickSwitcherCommand.matching("summarize", aiEnabled = true)
        assertEquals(listOf(QuickSwitcherCommand.SummarizeNotebook), summarizeOn)
        assertTrue(QuickSwitcherCommand.SummarizeNotebook.isAi)

        val allWithAi = QuickSwitcherCommand.matching("", aiEnabled = true)
        assertEquals(
            listOf(
                QuickSwitcherCommand.DarkTheme,
                QuickSwitcherCommand.ExportPdf,
                QuickSwitcherCommand.StartRecording,
                QuickSwitcherCommand.SummarizeNotebook,
            ),
            allWithAi,
        )
    }
}
