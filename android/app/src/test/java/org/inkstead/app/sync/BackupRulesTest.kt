// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * What a system backup or a device transfer may copy (release review #877, docs/spec privacy point 6): the manifest
 * names both rule files, and both leave out every preference file that holds a secret sealed by this device's
 * Android Keystore (KeystoreSecrets, BiometricKeystore).
 */
class BackupRulesTest {
    private val res = File("src/main/res/xml")
    private val sealed = setOf("ai_keys.xml", "backup_passwords.xml", "inkstead-encryption-biometric.xml")

    private fun doc(file: File) = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file)

    private fun excludedPrefs(file: File, parent: String? = null): Set<String> {
        val root = doc(file).documentElement
        val scope = if (parent == null) listOf(root) else (0 until root.getElementsByTagName(parent).length).map { root.getElementsByTagName(parent).item(it) as org.w3c.dom.Element }
        assertTrue("$file has <$parent>", scope.isNotEmpty())
        return scope.flatMap { e ->
            val ex = e.getElementsByTagName("exclude")
            (0 until ex.length).map { ex.item(it) as org.w3c.dom.Element }
                .filter { it.getAttribute("domain") == "sharedpref" }
                .map { it.getAttribute("path") }
        }.toSet()
    }

    @Test
    fun manifestNamesBothRuleFiles() {
        val manifest = File("src/main/AndroidManifest.xml").readText()
        assertTrue(manifest.contains("android:dataExtractionRules=\"@xml/data_extraction_rules\""))
        assertTrue(manifest.contains("android:fullBackupContent=\"@xml/backup_rules\""))
    }

    @Test
    fun sealedSecretsNeverLeaveTheDevice() {
        val rules = File(res, "data_extraction_rules.xml")
        assertEquals(sealed, excludedPrefs(rules, "cloud-backup"))
        assertEquals(sealed, excludedPrefs(rules, "device-transfer"))
        assertEquals(sealed, excludedPrefs(File(res, "backup_rules.xml")))
    }

    private fun excluded(file: File, parent: String?, domain: String): Set<String> {
        val root = doc(file).documentElement
        val scope = if (parent == null) listOf(root) else (0 until root.getElementsByTagName(parent).length).map { root.getElementsByTagName(parent).item(it) as org.w3c.dom.Element }
        return scope.flatMap { e ->
            val ex = e.getElementsByTagName("exclude")
            (0 until ex.length).map { ex.item(it) as org.w3c.dom.Element }.filter { it.getAttribute("domain") == domain }.map { it.getAttribute("path") }
        }.toSet()
    }

    /** Camera photos that wait to be added to a note stay on this device, also when Android's default changes. */
    @Test
    fun waitingCameraPhotosNeverLeaveTheDevice() {
        val rules = File(res, "data_extraction_rules.xml")
        val folder = "no_backup/pending-photos"
        assertTrue(folder in excluded(rules, "cloud-backup", "root"))
        assertTrue(folder in excluded(rules, "device-transfer", "root"))
        assertTrue(folder in excluded(File(res, "backup_rules.xml"), null, "root"))
        val code = File("src/main/java/org/inkstead/app/capture/PendingPhotos.kt").readText()
        assertTrue(code.contains("File(context.noBackupFilesDir, FOLDER)"))
        assertTrue(code.contains("private const val FOLDER = \"pending-photos\""))
    }

    @Test
    fun theSealedPreferenceFilesAreTheOnesTheAppWrites() {
        val src = File("src/main/java/org/inkstead/app")
        val code = src.walkTopDown().filter { it.extension == "kt" }.joinToString("\n") { it.readText() }
        sealed.map { it.removeSuffix(".xml") }.forEach { name -> assertTrue("$name is still a preference file", code.contains("\"$name\"")) }
    }
}
