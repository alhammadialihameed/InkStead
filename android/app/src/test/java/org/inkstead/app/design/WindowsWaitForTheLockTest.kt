// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Nothing shows above the app lock: whatever opens a window of its own asks `mayOpenWindow` first.
 * This reads the source, so it finds a window that forgets to ask. It can't see the windows that
 * libraries open by themselves; AppLockCover hides those that are open when the app locks.
 */
class WindowsWaitForTheLockTest {
    private val app = File("src")
    private val design = File("../inkdesign/src")

    private fun sources(vararg roots: File) = roots.flatMap { root ->
        assertTrue("${root.absolutePath} isn't there", root.isDirectory)
        root.walkTopDown().filter { it.isFile && it.extension == "kt" && listOf("/test/", "/androidTest/").none { t -> t in it.path } }
    }

    private fun code(line: String) = line.substringBefore("//").trimStart().takeUnless { it.startsWith("*") || it.startsWith("import ") }.orEmpty()

    /** The lines of [roots] that [pattern] finds, as "file:line", unless [skip] says otherwise. */
    private fun found(pattern: Regex, vararg roots: File, skip: (File, List<String>, Int) -> Boolean = { _, _, _ -> false }) =
        sources(*roots).flatMap { file ->
            val lines = file.readLines()
            lines.indices.filter { pattern.containsMatchIn(code(lines[it])) && !skip(file, lines, it) }.map { "${file.name}:${it + 1}" }
        }

    @Test
    fun everyWindowAsksBeforeItOpens() {
        val opens = Regex("""(?<![\w])(AlertDialog|BasicAlertDialog|Dialog|ModalBottomSheet|DropdownMenu|ExposedDropdownMenu|Popup|DatePickerDialog|TimePickerDialog)\(""")
        val missing = found(opens, app, design) { file, lines, at ->
            // The asking is in the same function, or in the call itself (a menu's `expanded`).
            val start = (at downTo 0).firstOrNull { Regex("""^\s*(\w+ )*fun """).containsMatchIn(lines[it]) } ?: 0
            lines[at].contains("fun ") || lines.subList(start, minOf(at + 3, lines.size)).any { "mayOpenWindow(" in code(it) } ||
                // Opened by a tap while unlocked and hidden by AppLockCover when the app locks.
                (file.name == "SettingsMore.kt" && "android.app.TimePickerDialog(" in lines[at])
        }
        assertEquals("These windows could open above the app lock: ask mayOpenWindow() first", emptyList<String>(), missing)
    }

    @Test
    fun theAppMakesNoWindowsAnotherWay() {
        val views = Regex("""(?<![\w])(PopupWindow|ListPopupWindow|PopupMenu|AlertDialog\.Builder|MaterialAlertDialogBuilder|Presentation)\(|[wW]indowManager\w*\??\.addView\(|DialogFragment\(""")
        // The slide on another display closes itself while the app is locked (SlidesScreen).
        val others = found(views, app, design) { _, lines, at -> lines[at].startsWith("class SlidePresentation(") }
        assertEquals("These windows skip the app lock's rule", emptyList<String>(), others)
        val slides = File(app, "main/java/org/inkstead/app/slides/SlidesScreen.kt").readText()
        assertTrue("if (!external || appLocked || presentation.value != null) return" in slides)
        assertEquals(1, slides.split("SlidePresentation(context, display).").size - 1)
    }

    @Test
    fun onlyTheLockScreenOpensWhileTheAppIsLocked() {
        val provides = found(Regex("""LocalAppLocked provides"""), app, design).map { it.substringBefore(':') }
        assertEquals(listOf("AppLockUi.kt", "MainActivity.kt"), provides.sorted())
        assertEquals(1, found(Regex("""LocalAppLocked provides false"""), app, design).size)
    }

    @Test
    fun requestsAreAnsweredInOnePlaceThatChecksTheLock() {
        // Elsewhere only InkRepository.answerPairing is called, which goes through PairingAnswers.
        val pairing = found(Regex("""(?<![\w])(?:\w+\.)?answerPairing\("""), app) { _, lines, at ->
            "fun answerPairing(" in lines[at] || "repository.answerPairing(" in lines[at]
        }
        assertEquals(listOf("PairingAnswers.kt"), pairing.map { it.substringBefore(':') })
        // The service the screens use is always wrapped.
        val joins = found(Regex("""answerJoinRequest\("""), app) { _, lines, at -> "fun answerJoinRequest(" in lines[at] }
            .map { it.substringBefore(':') }.distinct()
        assertEquals(listOf("AnswersWaitForUnlock.kt", "SharingScreens.kt"), joins.sorted())
    }
}
