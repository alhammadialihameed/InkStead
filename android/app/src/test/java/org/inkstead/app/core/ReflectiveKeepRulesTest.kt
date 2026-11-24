// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The bridges load their adapters by name (`Class.forName(...).getField("INSTANCE")`). R8 removes
 * a class nothing names in code, so every such name needs a keep rule in proguard-rules.pro, or a
 * release build silently runs on the stubs (in November 2026: the page flow, notebook settings, ink
 * tools, page history and more).
 */
class ReflectiveKeepRulesTest {

    private val module = File(".").absoluteFile.let { if (File(it, "proguard-rules.pro").isFile) it else File(it, "app") }

    /** Unconditional `-keep class <pattern> {` rules (not `implements`/`extends` ones), as regular expressions. */
    private fun keepPatterns(): List<Regex> =
        Regex("""^-keep class (\S+) \{""", RegexOption.MULTILINE).findAll(File(module, "proguard-rules.pro").readText())
            .map { it.groupValues[1] }
            .filter { it.startsWith("org.inkstead") }
            .map { glob -> Regex(glob.split("**").joinToString(".*") { part -> part.split("*").joinToString("[^.]*") { Regex.escape(it) } }) }
            .toList()

    /** The classes the app names in a string where it also calls Class.forName, and that exist in its sources. */
    private fun loadedByName(): Set<String> {
        val sources = File(module, "src").walkTopDown().filter { it.isFile && it.extension == "kt" }.toList()
        val declared = sources.flatMap { f ->
            Regex("""^(?:internal |private )?(?:object|class) ([A-Z]\w*)""", RegexOption.MULTILINE).findAll(f.readText()).map { it.groupValues[1] }
        }.toSet()
        return sources.filter { "Class.forName" in it.readText() }
            .flatMap { f -> Regex(""""(org\.inkstead\.app(?:\.[a-z]\w*)+\.([A-Z]\w*))"""").findAll(f.readText()).map { it.groupValues[1] to it.groupValues[2] } }
            .filter { (_, simple) -> simple in declared }
            .map { it.first }
            .toSet()
    }

    @Test
    fun everyAdapterLoadedByNameIsKept() {
        val patterns = keepPatterns()
        val names = loadedByName()
        assertTrue("found no adapters loaded by name", names.size > 10)
        val missing = names.filter { name -> patterns.none { it.matches(name) } }
        assertTrue("no keep rule in proguard-rules.pro for: $missing", missing.isEmpty())
    }

    /** The check runs before both release artifacts, the APK and the Play bundle (#425). */
    @Test
    fun theCheckRunsBeforeTheApkAndTheBundle() {
        val hook = File(module, "build.gradle.kts").readLines().single { "dependsOn(adapters)" in it }
        for (task in listOf("assemble", "bundle")) {
            assertTrue("$task is not made to run checkReflectiveAdapters: $hook", "\"$task\$cap\"" in hook)
        }
    }
}
