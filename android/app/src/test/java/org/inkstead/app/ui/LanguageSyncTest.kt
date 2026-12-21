// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.library.SyncedSettings
import org.junit.Assert.assertEquals
import org.junit.Test

/** The app's language with sync on (SYN-10): a choice on this device stays, one from another device follows. */
class LanguageSyncTest {

    /** Stands in for the system's per-app language, which the system Settings page also changes. */
    private class FakeLocales(var current: String? = null) : AppLocales {
        override fun tag(): String? = current

        override fun set(tag: String?) {
            current = tag
        }
    }

    private class Setup {
        val locales = FakeLocales()
        val synced = HashMap<String, String>()
        val settings = AppSettings.inMemory().also {
            it.appLocales = locales
            it.syncWriter = { k, v -> synced[k] = v }
        }

        /** The library this device syncs; another library has its own synced language. */
        var library = "library-a"

        fun syncRound() = settings.applySynced(library) { synced[it] }

        fun syncedLanguage(): String? = synced[SyncedSettings.LANGUAGE]?.let(SyncedSettings::parseString)
    }

    @Test
    fun languagePickedOnTheSystemPageStaysAndIsSent() {
        val s = Setup()
        s.syncRound()
        assertEquals("system", s.syncedLanguage())
        s.syncRound()

        // Settings › Apps › Inkstead › Language, or the in-app row that opens it.
        s.locales.current = "nl-NL"
        s.syncRound()

        assertEquals(LanguageChoice.Dutch, s.settings.language)
        assertEquals("nl", s.syncedLanguage())
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
    }

    @Test
    fun aLanguagePickedRightAfterSyncWasTurnedOnStays() {
        val s = Setup()
        // The first round seeds the synced value; before the next round reads it back, the
        // language is changed on the system page (it recreates the activity, which reads again).
        s.syncRound()
        s.locales.current = "nl"
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
        assertEquals("nl", s.syncedLanguage())
    }

    @Test
    fun aReadFromBeforeTheWriteLandsDoesNotUndoTheChoice() {
        val s = Setup()
        s.syncRound()
        s.syncRound()
        s.locales.current = "nl"
        // The write goes out later; this round still reads the old value.
        s.settings.syncWriter = { _, _ -> }
        s.syncRound()
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
    }

    @Test
    fun languageChosenOnAnotherDeviceFollows() {
        val s = Setup()
        s.syncRound()
        s.syncRound()
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("ar")
        s.syncRound()
        assertEquals(LanguageChoice.Arabic, s.settings.language)

        // And back to the system language from there.
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("system")
        s.syncRound()
        assertEquals(LanguageChoice.System, s.settings.language)
    }

    @Test
    fun inAppChoiceIsSentAndStays() {
        val s = Setup()
        s.syncRound()
        s.settings.updateLanguage(LanguageChoice.Dutch)
        assertEquals("nl", s.syncedLanguage())
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
    }

    /** Found on the tablet: Dutch, then System default on the system page, went back to Dutch. */
    @Test
    fun goingBackToTheSystemLanguageRightAfterAnotherChoiceStays() {
        val s = Setup()
        s.syncRound()
        s.locales.current = "nl"
        s.syncRound()
        assertEquals("nl", s.syncedLanguage())
        // Before a round reads that "nl" back, System default is picked on the system page.
        s.locales.current = null
        s.syncRound()
        assertEquals(LanguageChoice.System, s.settings.language)
        assertEquals("system", s.syncedLanguage())
        s.syncRound()
        assertEquals(LanguageChoice.System, s.settings.language)
    }

    /** What this device sent once is not mistaken for its own echo after another device changed it. */
    @Test
    fun anotherDeviceGoingBackToWhatThisOneSentFollows() {
        val s = Setup()
        s.syncRound()
        s.locales.current = "nl"
        s.syncRound()
        s.syncRound()
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("ar")
        s.syncRound()
        assertEquals(LanguageChoice.Arabic, s.settings.language)
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("nl")
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
        assertEquals("nl", s.syncedLanguage())
    }

    /** What was read in one library says nothing about another: a joined library's language is taken in. */
    @Test
    fun anotherLibraryStartsWithNothingRead() {
        val s = Setup()
        s.syncRound()
        s.syncRound()
        // Sync off, Dutch picked here, then this device joins a library that follows the system language.
        s.locales.current = "nl"
        s.library = "library-b"
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("system")
        s.syncRound()
        assertEquals(LanguageChoice.System, s.settings.language)
        assertEquals("system", s.syncedLanguage())
    }

    @Test
    fun aJoiningDeviceTakesTheLibrarysLanguage() {
        val s = Setup()
        s.synced[SyncedSettings.LANGUAGE] = SyncedSettings.jsonString("nl")
        s.syncRound()
        assertEquals(LanguageChoice.Dutch, s.settings.language)
    }
}
