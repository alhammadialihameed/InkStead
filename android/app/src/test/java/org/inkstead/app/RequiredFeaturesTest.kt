// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Which devices Google Play offers the app to. Play reads a permission as a required hardware
 * feature unless the manifest declares that feature itself (developer.android.com, "uses-feature",
 * permissions that imply feature requirements). CAMERA without its own android.hardware.camera
 * entry made a back camera required, so Play left out every device without one, such as the BOOX
 * Tab X. Each feature the app uses works without it, so none may be required.
 */
class RequiredFeaturesTest {
    private val android = "http://schemas.android.com/apk/res/android"
    private val manifest = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        .newDocumentBuilder().parse(File("src/main/AndroidManifest.xml")).documentElement

    private fun elements(tag: String) = manifest.getElementsByTagName(tag).let { list ->
        (0 until list.length).map { list.item(it) as org.w3c.dom.Element }
    }

    private val permissions = elements("uses-permission").map { it.getAttributeNS(android, "name") }.toSet()

    /** Each declared feature and whether it is required (the default is true). */
    private val features = elements("uses-feature").associate {
        it.getAttributeNS(android, "name") to (it.getAttributeNS(android, "required") != "false")
    }

    /** The features Play infers from the permissions the app asks for. */
    private val implied = mapOf(
        "android.permission.CAMERA" to listOf("android.hardware.camera", "android.hardware.camera.autofocus"),
        "android.permission.RECORD_AUDIO" to listOf("android.hardware.microphone"),
        "android.permission.CHANGE_WIFI_MULTICAST_STATE" to listOf("android.hardware.wifi"),
        "android.permission.ACCESS_WIFI_STATE" to listOf("android.hardware.wifi"),
        "android.permission.CHANGE_WIFI_STATE" to listOf("android.hardware.wifi"),
        "android.permission.BLUETOOTH" to listOf("android.hardware.bluetooth"),
        "android.permission.BLUETOOTH_CONNECT" to listOf("android.hardware.bluetooth"),
        "android.permission.ACCESS_COARSE_LOCATION" to listOf("android.hardware.location", "android.hardware.location.network"),
        "android.permission.ACCESS_FINE_LOCATION" to listOf("android.hardware.location", "android.hardware.location.gps"),
        "android.permission.READ_PHONE_STATE" to listOf("android.hardware.telephony"),
        "android.permission.CALL_PHONE" to listOf("android.hardware.telephony"),
        "android.permission.NFC" to listOf("android.hardware.nfc"),
    )

    @Test
    fun noDeclaredFeatureIsRequired() {
        assertEquals(emptyList<String>(), features.filterValues { it }.keys.toList())
    }

    @Test
    fun everyFeatureAPermissionImpliesIsDeclaredOptional() {
        val missing = permissions.flatMap { implied[it].orEmpty() }.filter { features[it] != false }
        assertEquals(emptyList<String>(), missing)
    }

    /** Play assumes a touchscreen unless told otherwise; ChromeOS with a mouse has none (docs/spec/10-platforms.md). */
    @Test
    fun touchscreenIsOptional() {
        assertTrue(features["android.hardware.touchscreen"] == false)
    }
}
