// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PLT-03: one build for Google Play, F-Droid, BOOX and older Huawei tablets, without Google Play
 * services, Firebase or ML Kit. checkNoGoogleServices reads the resolved classpath; this keeps the
 * version catalog, the build file and the sources clear, and the check wired in.
 */
class NoGoogleServicesTest {

    private val module = File(".").absoluteFile.let { if (File(it, "proguard-rules.pro").isFile) it else File(it, "app") }
    private val forbidden = listOf("com.google.android.gms", "com.google.firebase", "com.google.mlkit", "com.google.android.datatransport")

    @Test
    fun theCatalogAndTheBuildNameNoGoogleServices() {
        for (file in listOf(File(module, "../gradle/libs.versions.toml"), File(module, "build.gradle.kts"))) {
            val lines = file.readLines().filter { line -> forbidden.any { it in line } && !line.trimStart().startsWith("\"") }
            assertTrue("${file.name} names Google services: $lines", lines.isEmpty())
        }
    }

    @Test
    fun noSourceImportsGoogleServices() {
        val sources = File(module, "src").walkTopDown().filter { it.isFile && it.extension == "kt" }.toList()
        assertTrue("found no sources", sources.size > 100)
        val found = sources.filter { f -> f.readLines().any { line -> line.startsWith("import ") && forbidden.any { it in line } } }
        assertTrue("Google services imported in: ${found.map { it.name }}", found.isEmpty())
    }

    @Test
    fun noBuildFlagSplitsTheApp() {
        val build = File(module, "build.gradle.kts").readText()
        assertTrue("a second build is back (inkstead.fdroid)", "inkstead.fdroid" !in build)
    }

    @Test
    fun theCheckRunsBeforeEveryBuildAndWithTheUnitTests() {
        val build = File(module, "build.gradle.kts").readLines()
        val hook = build.single { "dependsOn(google)" in it }
        for (task in listOf("assemble", "bundle")) {
            assertTrue("$task is not made to run checkNoGoogleServices: $hook", "\"$task\$cap\"" in hook)
        }
        assertTrue("testDebugUnitTest does not run the release check", build.any { "dependsOn(\"checkNoGoogleServicesRelease\")" in it })
    }
}
