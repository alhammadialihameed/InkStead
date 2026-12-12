// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.ai.*

class RoundSevenPrivacyTest {
    @Test fun invalidOrDefaultedPrivacyCannotAuthorizeRequests() {
        val values = AiValues()
        val rules = ExcludeRules()
        for ((raw, exclusions) in listOf(
            """{"privateLocal":false}""" to null,
            """{"consent":"unrecognized"}""" to null,
            null to """{"tags":"private"}""",
            null to """{"folders":["personal"]}""",
        )) {
            val result = runCatching { verifyStoredPrivacy(raw, exclusions, values, rules) }
            assertTrue(result.isFailure)
        }
    }

    @Test fun missingSettingsAndExplicitEmptyExclusionsAreValid() {
        verifyStoredPrivacy(null, null, AiValues(), ExcludeRules())
        verifyStoredPrivacy("""{"logDays":90}""", """{"tags":[],"folders":[]}""", AiValues(), ExcludeRules(emptyList()))
    }

    @Test fun refusedWriteKeepsVerifiedValueAndRetries() {
        var stored = false
        var refused = true
        val settings = VerifiedSettings { stored }
        settings.write { check(!refused); stored = true }
        assertEquals(false, settings.value)
        assertTrue(settings.failed)
        refused = false
        settings.retry()
        assertEquals(true, settings.value)
        assertFalse(settings.failed)
    }

    @Test fun unknownIsDistinctFromEmptyEvenAfterWrite() {
        var readable = false
        val settings = VerifiedSettings { check(readable); emptyList<String>() }
        assertNull(settings.value)
        readable = true
        settings.retry()
        assertEquals(emptyList<String>(), settings.value)
        settings.write { readable = false }
        assertNull(settings.value)
    }
}
