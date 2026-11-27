// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.FolderLayout
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.ImportProgress
import org.inkstead.app.library.SortField
import org.inkstead.app.library.SortOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDateTime
import java.time.ZoneId

/** Flows 1, 8 and 11: the logic this round adds to the library, Settings and the first run. */
class AppOnlyRoundTest {

    // ---------------------------------------------------------------- restore defaults per group

    @Test
    fun motionIsSystemOnOrOffAndOffIsSynced() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }
        assertEquals(0, settings.motionChoice)
        settings.updateMotion(2)
        assertEquals(2, settings.motionChoice)
        assertFalse(settings.reduceMotion)
        assertTrue(settings.reduceMotionOff)
        assertEquals("true", written[AppSettings.KEY_REDUCE_MOTION_OFF])
        assertEquals("false", written[AppSettings.KEY_REDUCE_MOTION_SYNCED])
        settings.updateMotion(1)
        assertEquals(1, settings.motionChoice)
        assertFalse(settings.reduceMotionOff)
        // Another device turned Off on: it comes in through the synced settings.
        settings.applySynced { k -> if (k == AppSettings.KEY_REDUCE_MOTION_OFF) "true" else if (k == AppSettings.KEY_REDUCE_MOTION_SYNCED) "false" else null }
        assertEquals(2, settings.motionChoice)
        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertEquals(0, settings.motionChoice)
    }


    @Test
    fun restoreDefaultsPutsBackOnlyItsGroupsNewSettings() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }
        settings.updateTapTimeout(TapTimeout.Long)
        settings.updateReduceMotion(true)
        settings.updateShowStreak(false)
        settings.updateStudyReminder(StudyReminderTime(7, 30))
        settings.updateSyncStopAlert(false)
        settings.updateContrast(true)
        assertEquals("350", written[AppSettings.KEY_TAP_TIMEOUT_SYNCED])
        assertEquals("\"07:30\"", written[AppSettings.KEY_REMINDER_SYNCED])

        assertTrue(settings.restoreDefaults(SettingsGroup.Gestures))
        assertEquals(TapTimeout.Normal, settings.tapTimeout)
        assertEquals("250", written[AppSettings.KEY_TAP_TIMEOUT_SYNCED])
        // Accessibility's motion and contrast stay until its own restore.
        assertTrue(settings.reduceMotion)
        assertTrue(settings.restoreDefaults(SettingsGroup.Accessibility))
        assertFalse(settings.reduceMotion)
        assertFalse(settings.contrast)
        assertEquals("false", written[AppSettings.KEY_REDUCE_MOTION_SYNCED])

        assertFalse(settings.syncStopAlert)
        assertTrue(settings.restoreDefaults(SettingsGroup.Sync))
        assertTrue(settings.syncStopAlert)

        // The toolbar goes back to its default tools.
        settings.display.removeTool(settings.display.toolbar.tools.first())
        val changed = settings.display.toolbar
        assertTrue(settings.restoreDefaults(SettingsGroup.Toolbar))
        assertTrue(settings.display.toolbar.tools.size > changed.tools.size)

        // Study has no restore link; its settings stay.
        assertFalse(settings.restoreDefaults(SettingsGroup.Study))
        assertFalse(settings.showStreak)
        assertEquals(StudyReminderTime(7, 30), settings.studyReminder)
    }

    @Test
    fun markdownRestoreKeepsTheFoldersOwnTemplates() {
        val knowledge = KnowledgeSettings(null)
        knowledge.set(KnowledgeSettings.CODE_LINE_NUMBERS, true)
        knowledge.set(KnowledgeSettings.DAILY_FOLDER, "Journal")
        knowledge.setFolderTemplate("School", "Templates/Lecture.md")
        knowledge.restoreDefaults()
        assertFalse(knowledge.bool(KnowledgeSettings.CODE_LINE_NUMBERS))
        assertEquals("Daily notes", knowledge[KnowledgeSettings.DAILY_FOLDER])
        assertEquals("Templates/Lecture.md", knowledge.folderTemplate("School"))
    }

    @Test
    fun theNewSyncedSettingsComeInFromOtherDevices() {
        val settings = AppSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { k, v -> written[k] = v }
        val synced = mapOf(
            AppSettings.KEY_TEXT_SCALE_SYNCED to "130",
            AppSettings.KEY_TAP_TIMEOUT_SYNCED to "200",
            AppSettings.KEY_REDUCE_MOTION_SYNCED to "true",
            AppSettings.KEY_STREAK_SYNCED to "false",
            AppSettings.KEY_REMINDER_SYNCED to "\"20:15\"",
        )
        settings.applySyncedChoices { synced[it] }
        assertEquals(130, settings.textScale)
        assertEquals(TapTimeout.Short, settings.tapTimeout)
        assertTrue(settings.reduceMotion)
        assertFalse(settings.showStreak)
        assertEquals(StudyReminderTime(20, 15), settings.studyReminder)
        // "off" turns the reminder off.
        settings.applySyncedChoices { if (it == AppSettings.KEY_REMINDER_SYNCED) "\"off\"" else synced[it] }
        assertNull(settings.studyReminder)
        // Never synced: this device's values go out, numbers as JSON numbers.
        val fresh = AppSettings.inMemory()
        val out = HashMap<String, String>()
        fresh.syncWriter = { k, v -> out[k] = v }
        fresh.applySyncedChoices { null }
        assertEquals("100", out[AppSettings.KEY_TEXT_SCALE_SYNCED])
        assertEquals("250", out[AppSettings.KEY_TAP_TIMEOUT_SYNCED])
        assertEquals("true", out[AppSettings.KEY_STREAK_SYNCED])
        assertEquals("\"off\"", out[AppSettings.KEY_REMINDER_SYNCED])
    }

    @Test
    fun textSizeAndTapTimeoutSnapToTheirChoices() {
        assertEquals(100, TextScale.clean(null))
        assertEquals(115, TextScale.clean(118))
        assertEquals(150, TextScale.clean(300))
        assertEquals(85, TextScale.clean(10))
        assertEquals(1.3f * 1.5f, TextScale.fontScale(1.3f, 150), 0.0001f)
        assertEquals(TapTimeout.Normal, TapTimeout.fromMs(null))
        assertEquals(TapTimeout.Short, TapTimeout.fromMs(210))
        assertEquals(TapTimeout.Long, TapTimeout.fromMs(400))
    }

    // ---------------------------------------------------------------- the study reminder

    @Test
    fun theReminderIsTodayUntilItsTimeThenTomorrow() {
        val zone = ZoneId.of("Europe/Amsterdam")
        val time = StudyReminderTime(19, 0)
        fun at(text: String) = LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()
        assertEquals(at("2026-11-07T19:00"), time.nextAfter(at("2026-11-07T08:00"), zone))
        assertEquals(at("2026-11-08T19:00"), time.nextAfter(at("2026-11-07T19:00"), zone))
        assertEquals(at("2026-11-08T19:00"), time.nextAfter(at("2026-11-07T21:30"), zone))
        // Summer time ends on 25 October 2026: the reminder stays at 19:00 on the clock.
        assertEquals(at("2026-10-25T19:00"), time.nextAfter(at("2026-10-24T20:00"), zone))
    }

    @Test
    fun theReminderTimeIsStoredAsHoursAndMinutes() {
        assertEquals("19:00", StudyReminderTime.encode(StudyReminderTime.DEFAULT))
        assertEquals("off", StudyReminderTime.encode(null))
        assertEquals(StudyReminderTime(7, 5), StudyReminderTime.decode("07:05"))
        assertNull(StudyReminderTime.decode("off"))
        assertNull(StudyReminderTime.decode("25:00"))
        assertNull(StudyReminderTime.decode(null))
        // Western digits whatever the language.
        val before = java.util.Locale.getDefault()
        java.util.Locale.setDefault(java.util.Locale.forLanguageTag("ar-EG"))
        try {
            assertEquals("07:05", StudyReminderTime(7, 5).toString())
        } finally {
            java.util.Locale.setDefault(before)
        }
    }

    // ---------------------------------------------------------------- import progress

    @Test
    fun theSidebarPercentNeverSaysDoneBeforeTheEnd() {
        assertEquals(0, ImportProgress(0, 12).runningPercent)
        assertEquals(62, ImportProgress(132, 212).runningPercent)
        assertEquals(99, ImportProgress(12, 12).runningPercent)
        // One import call with no steps inside: no number, the line says "Importing".
        assertNull(ImportProgress(0, 1).runningPercent)
        assertNull(ImportProgress(0, 0).runningPercent)
    }

    // ---------------------------------------------------------------- sort default

    @Test
    fun aFolderWithoutItsOwnViewIsSortedByLastEdited() {
        assertEquals(SortOrder(SortField.Modified, ascending = false, foldersFirst = true), FolderView.Default.sort)
        assertEquals(FolderLayout.Grid, FolderView.Default.layout)
        assertEquals(FolderView.Default, FolderView.decode(null))
        // A folder whose order was chosen keeps it.
        assertEquals(SortField.Name, FolderView.decode("list,name,asc,first").sort.field)
        val settings = AppSettings.inMemory()
        assertEquals(SortField.Modified, settings.folderView("School").sort.field)
        settings.setFolderView("School", FolderView(FolderLayout.List, SortOrder.Default))
        assertEquals(SortField.Name, settings.folderView("School").sort.field)
        assertEquals(SortField.Modified, settings.folderView("Work").sort.field)
    }

    // ---------------------------------------------------------------- tips you have seen

    @Test
    fun seenTipsAreListedLatestFirstWithTheirDay() {
        val map = HashMap<String, String>()
        var now = 1_000L
        fun tips(session: TipSession) = Tips({ map[it] }, { k, v -> map[k] = v }, session) { now }
        val session = TipSession()
        val first = tips(session)
        assertTrue(first.seenList.isEmpty())
        assertTrue(first.offer(TipId.WriteHint))
        first.dismiss()
        session.newOpen()
        now = 5_000L
        assertTrue(first.offer(TipId.TwoFingerUndo))
        // Kept on the device: a new start reads the same list.
        val again = tips(TipSession())
        assertEquals(listOf(SeenTip(TipId.TwoFingerUndo, 5_000L), SeenTip(TipId.WriteHint, 1_000L)), again.seenList)
        // A tip seen before times were kept is listed last, without a day.
        map[Tips.KEY_SEEN] = map[Tips.KEY_SEEN] + ",lassoDrag"
        assertEquals(SeenTip(TipId.LassoDrag, null), tips(TipSession()).seenList.last())
        again.reset()
        assertTrue(tips(TipSession()).seenList.isEmpty())
        assertEquals(emptyMap<TipId, Long>(), Tips.parseTimes("nonsense,undo:x"))
    }

    @Test
    fun aSeenTipSaysTodayYesterdayOrItsDate() {
        val zone = ZoneId.of("Asia/Baghdad")
        fun at(text: String) = LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()
        val now = at("2026-11-07T10:00")
        assertEquals(SeenDay.Today, SeenWhen.day(at("2026-11-07T00:05"), now, zone))
        assertEquals(SeenDay.Yesterday, SeenWhen.day(at("2026-11-06T23:59"), now, zone))
        assertEquals(SeenDay.Earlier, SeenWhen.day(at("2026-11-05T12:00"), now, zone))
    }

    // ---------------------------------------------------------------- first run: the pen's name

    @Test
    fun aPenIsNamedOnlyWhenTheSystemGivesAName() {
        assertEquals("Galaxy S Pen Pro", PenNames.shown("Galaxy S Pen Pro", external = true))
        assertEquals("Lenovo Precision Pen", PenNames.shown(" Lenovo  Precision Pen ", external = false))
        // A screen's digitizer is named for its driver.
        assertNull(PenNames.shown("sec_e-pen", external = false))
        assertNull(PenNames.shown("uinput-goodix", external = false))
        assertNull(PenNames.shown("Wacom HID 52B9 Pen", external = false))
        assertNull(PenNames.shown("goodix_ts", external = false))
        assertNull(PenNames.shown("Pen", external = false))
        assertNull(PenNames.shown(null, external = true))
    }

    @Test
    fun theFirstNotebookToldOnceWhenLeftWithInk() {
        FirstNotebook.made("Untitled notebook")
        FirstNotebook.closed("Other", strokes = 4)
        assertNull(FirstNotebook.left)
        FirstNotebook.closed("Untitled notebook", strokes = 4)
        assertEquals("Untitled notebook", FirstNotebook.left)
        FirstNotebook.left = null
        // Once only; and an empty first notebook says nothing.
        FirstNotebook.closed("Untitled notebook", strokes = 4)
        assertNull(FirstNotebook.left)
        FirstNotebook.made("Untitled notebook 2")
        FirstNotebook.closed("Untitled notebook 2", strokes = 0)
        assertNull(FirstNotebook.left)
    }

    // ---------------------------------------------------------------- licenses

    @Test
    fun licensesListEveryCrateOfTheCoresLockFile() {
        val asset = File("src/main/assets/${CoreCrates.ASSET}")
        val crates = CoreCrates.parse(asset.readText())
        val lock = File("../../core/Cargo.lock").readText()
        val fromLock = lock.split("[[package]]").drop(1)
            .filter { it.contains("source = \"registry+") }
            .map { block ->
                val name = Regex("""name = "([^"]+)"""").find(block)!!.groupValues[1]
                val version = Regex("""version = "([^"]+)"""").find(block)!!.groupValues[1]
                "$name $version"
            }.toSet()
        assertEquals("run tools/licenses/write-licenses.py android", fromLock, crates.map { it.name }.toSet())
        assertTrue(crates.all { it.license.isNotBlank() })
        assertTrue(crates.any { it.name.startsWith("serde ") })
    }
}
