// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.launcher

import android.content.pm.PackageManager
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.*
import org.junit.Test
import org.w3c.dom.Element

class LauncherIconsTest {
    private fun xml(path: String) = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        .parse(File("src/main/$path")).documentElement

    private fun Element.nodes(tag: String): List<Element> {
        val nodes = getElementsByTagName(tag)
        return List(nodes.length) { nodes.item(it) as Element }
    }

    private fun Element.name() = getAttribute("android:name")
    private val manifest = xml("AndroidManifest.xml")
    private val aliases = manifest.nodes("activity-alias").associateBy { it.name().substringAfterLast('.') }

    @Test fun launcherOnlyOnStableAliasesWithShortcutMetadata() {
        assertEquals(setOf("LumenArch", "PaperArch", "LightOn", "NibArch", "OneStroke"), aliases.keys)
        assertEquals(aliases.keys, LauncherIcon.entries.map { it.alias }.toSet())
        assertEquals(5, manifest.nodes("category").count { it.name() == "android.intent.category.LAUNCHER" })
        for ((key, alias) in aliases) {
            assertEquals(".launcher.$key", alias.name())
            assertEquals(".MainActivity", alias.getAttribute("android:targetActivity"))
            assertEquals("true", alias.getAttribute("android:exported"))
            assertEquals("android.intent.action.MAIN", alias.nodes("action").single().name())
            assertEquals("android.intent.category.LAUNCHER", alias.nodes("category").single().name())
            val metadata = alias.nodes("meta-data").single()
            assertEquals("android.app.shortcuts", metadata.name())
            assertEquals("@xml/shortcuts_knowledge", metadata.getAttribute("android:resource"))
        }
    }

    @Test fun everyBatchReplacesAllOldOverridesWithExactlyOneLauncher() {
        val defaults = LauncherIcon.entries.associateWith {
            aliases.getValue(it.alias).getAttribute("android:enabled").toBoolean()
        }
        assertEquals(listOf(LauncherIcon.Lumen), defaults.filterValues { it }.keys.toList())
        for (old in LauncherIcon.entries) for (choice in LauncherIcon.entries) {
            val batch = LauncherIcon.overrides(choice)
            assertEquals(defaults.keys, batch.keys)
            val enabled = (LauncherIcon.overrides(old) + batch).filter { (icon, override) ->
                when (override) {
                    PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> defaults.getValue(icon)
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
                    else -> error("Invalid component override")
                }
            }
            assertEquals(setOf(choice), enabled.keys)
        }
    }

    @Test fun restoreAndFlagOffReturnToManifestDefaults() {
        for (icon in LauncherIcon.entries) {
            assertEquals(icon, LauncherIcon.desired(icon.alias, true, 33))
            assertEquals(LauncherIcon.Lumen, LauncherIcon.desired(icon.alias, false, 37))
            for (api in 29..32) {
                assertEquals(icon, LauncherIcon.desired(icon.alias, true, api))
                assertEquals(LauncherIcon.Lumen, LauncherIcon.desired(icon.alias, false, api))
            }
        }
        assertEquals(LauncherIcon.Lumen, LauncherIcon.desired("retired", true, 33))
        assertEquals(LauncherIcon.Lumen, LauncherIcon.desired(null, true, 33))
        assertTrue(LauncherIcon.overrides(LauncherIcon.Lumen).values.all { it == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT })
    }

    @Test fun legacySwitchConfirmsDestinationBeforeDisablingSourceOnEveryTransition() {
        for (old in LauncherIcon.entries) for (choice in LauncherIcon.entries) {
            val states = LauncherIcon.overrides(old).toMutableMap()
            val writes = mutableListOf<Pair<LauncherIcon, Int>>()
            var confirmed = false
            LauncherIcons.reconcileLegacy(
                choice,
                read = { icon ->
                    val state = states.getValue(icon)
                    if (icon == choice && state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) confirmed = true
                    state
                },
                write = { icon, state ->
                    if (state == PackageManager.COMPONENT_ENABLED_STATE_DISABLED) assertTrue(confirmed)
                    writes.add(icon to state)
                    states[icon] = state
                },
            )
            val expected = if (old == choice) emptyList() else listOf(
                choice to PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                old to PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            )
            assertEquals(expected, writes)
        }
    }

    @Test fun legacyRefusedOrUnconfirmedEnableNeverDisablesThePreviousAlias() {
        val states = LauncherIcon.overrides(LauncherIcon.Paper)
        val writes = mutableListOf<LauncherIcon>()
        LauncherIcons.reconcileLegacy(LauncherIcon.Nib, states::getValue, { icon, _ -> writes.add(icon) })
        assertEquals(listOf(LauncherIcon.Nib), writes)
        writes.clear()
        try {
            LauncherIcons.reconcileLegacy(LauncherIcon.Nib, states::getValue, { icon, _ ->
                writes.add(icon)
                throw SecurityException("Managed device")
            })
            fail("Expected the caller to handle a refused change")
        } catch (_: SecurityException) {
            assertEquals(listOf(LauncherIcon.Nib), writes)
        }
    }

    @Test fun nextStopRepairsInterruptedSwitchEvenWhenTheChoiceIsAlreadyEnabled() {
        val states = LauncherIcon.overrides(LauncherIcon.Lumen).toMutableMap()
        var background = true
        val choice = LauncherIcon.Stroke
        val writes = mutableListOf<LauncherIcon>()
        fun stop() = LauncherIcons.reconcileLegacy(
            choice, states::getValue,
            write = { icon, state ->
                states[icon] = state
                writes.add(icon)
                background = false
            },
            stillBackground = { background },
        )
        stop()
        assertEquals(listOf(choice), writes)
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT, states[LauncherIcon.Lumen])
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, states[choice])
        background = true
        stop()
        assertEquals(listOf(choice, LauncherIcon.Lumen), writes)
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_DISABLED, states[LauncherIcon.Lumen])
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, states[choice])
        background = true
        stop()
        assertEquals(2, writes.size)
    }

    @Test fun eachAdaptiveIconHasThreeVectorLayers() {
        val icons = aliases.values.map { it.getAttribute("android:icon").substringAfter('/') }
        assertEquals(5, icons.distinct().size)
        for (icon in icons) {
            val adaptive = xml("res/mipmap-anydpi/$icon.xml")
            assertEquals("adaptive-icon", adaptive.tagName)
            for (layer in listOf("background", "foreground", "monochrome")) {
                val name = adaptive.nodes(layer).single().getAttribute("android:drawable").substringAfter('/')
                val vector = xml("res/drawable/$name.xml")
                assertEquals("vector", vector.tagName)
                assertEquals("108dp", vector.getAttribute("android:width"))
                assertEquals("108dp", vector.getAttribute("android:height"))
            }
        }
    }

    @Test fun permanentActivitiesHandleFilesSharesAndShortcutTargets() {
        val activities = manifest.nodes("activity").filter { it.getAttribute("android:enabled") != "false" }
        val main = activities.single { it.name() == ".MainActivity" }
        assertEquals("true", main.getAttribute("android:exported"))
        assertTrue(main.nodes("action").map { it.name().substringAfterLast('.') }.containsAll(listOf("SEND", "SEND_MULTIPLE", "VIEW")))
        for (intent in xml("res/xml/shortcuts_knowledge.xml").nodes("intent")) {
            val target = intent.getAttribute("android:targetClass").removePrefix("org.inkstead.app")
            assertTrue(target, activities.any { it.name() == target })
        }
    }
}
