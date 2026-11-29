// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import android.content.res.Configuration
import android.view.ContextThemeWrapper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.util.Locale

/**
 * What the Phase 5 audits check on a whole screen, every window of it (the app, a dialog, a sheet, a menu's popup):
 * each control TalkBack can press has a name and a touch target of at least 48 dp (design/accessibility.md, Material 3),
 * no text is cut off or ellipsized and no node is clipped outside a list that scrolls, and in right to left the order
 * mirrors. Shared by FlowsAccessibilityAuditTest and PlacesReadersLargeTextRtlTest.
 */
internal object ScreenAudit {
    /** Android's largest font size. */
    const val LARGEST = 2f

    private val target get() = InstrumentationRegistry.getInstrumentation().targetContext

    private fun configuration(arabic: Boolean, fontScale: Float) = Configuration(target.resources.configuration).apply {
        if (arabic) {
            setLocale(Locale.forLanguageTag("ar"))
            setLayoutDirection(Locale.forLanguageTag("ar"))
        }
        this.fontScale = fontScale
    }

    /** A text of the app in Arabic or in the device's language. */
    fun text(id: Int, arabic: Boolean): String =
        if (arabic) target.createConfigurationContext(configuration(true, 1f)).getString(id) else target.getString(id)

    /**
     * The app at [fontScale], in Arabic and right to left when [arabic]. The context wraps the activity, so code that
     * looks for the activity behind it still finds it.
     */
    @Composable
    fun Show(arabic: Boolean, fontScale: Float = LARGEST, content: @Composable () -> Unit) {
        val base = LocalContext.current
        val density = LocalDensity.current
        val config = remember(arabic, fontScale) { configuration(arabic, fontScale) }
        val context = remember(base, config) { ContextThemeWrapper(base, 0).apply { applyOverrideConfiguration(config) } }
        CompositionLocalProvider(
            LocalContext provides context,
            LocalConfiguration provides config,
            LocalResources provides context.resources,
            LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            LocalDensity provides Density(density.density, fontScale),
        ) { content() }
    }

    private fun tagOf(n: SemanticsNode) = n.config.getOrNull(SemanticsProperties.TestTag) ?: ""

    private fun nameOf(n: SemanticsNode): String = listOfNotNull(
        n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
        n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text },
        n.config.getOrNull(SemanticsProperties.EditableText)?.text,
        n.config.getOrNull(SemanticsActions.OnClick)?.label,
    ).joinToString().trim()

    private fun descendants(n: SemanticsNode): List<SemanticsNode> = n.children.flatMap { listOf(it) + descendants(it) }

    private fun hidden(n: SemanticsNode) =
        n.config.contains(SemanticsProperties.InvisibleToUser) || n.config.contains(SemanticsProperties.HideFromAccessibility)

    /** In a list that scrolls: its part out of view is clipped there on purpose. */
    private fun scrolls(n: SemanticsNode): Boolean {
        var p = n.parent
        while (p != null) {
            if (p.config.contains(SemanticsActions.ScrollBy)) return true
            p = p.parent
        }
        return false
    }

    /** An ellipsis, lines taller than the box, or a line wider than it. */
    private fun cutOff(r: TextLayoutResult): Boolean =
        r.didOverflowHeight || (0 until r.lineCount).any { r.isLineEllipsized(it) } ||
            (0 until r.lineCount).any { r.getLineRight(it) - r.getLineLeft(it) > r.size.width + 1f }

    /**
     * What is wrong on the screen now, one line each, named by [screen]. [allowed] keeps a problem that is there on
     * purpose (its line starts with the control's tag or name), each with its reason where the test lists it.
     */
    fun audit(compose: ComposeTestRule, screen: String, atLeast: Int = 3, allowed: (String) -> Boolean = { false }): List<String> {
        compose.waitForIdle()
        val px = compose.density.density
        val problems = mutableListOf<String>()
        var checked = 0
        // Controls, on the merged tree (a button's text is its name).
        for (root in compose.onAllNodes(isRoot()).fetchSemanticsNodes(atLeastOneRootRequired = false)) {
            for (n in listOf(root) + descendants(root)) {
                val pressable = n.config.contains(SemanticsActions.OnClick) || n.config.contains(SemanticsActions.OnLongClick)
                val t = n.touchBoundsInRoot
                if (!pressable || hidden(n) || t.width <= 0f || t.height <= 0f) continue
                // Scrolled partly out of view: checked where it shows.
                if (scrolls(n) && (n.boundsInRoot.width < n.size.width - 1.5f || n.boundsInRoot.height < n.size.height - 1.5f)) continue
                checked++
                val name = nameOf(n)
                val tag = tagOf(n).ifEmpty { "?" }
                if (name.isEmpty()) problems += "[$screen] $tag: no label"
                if (t.width < 48 * px - 1 || t.height < 48 * px - 1) {
                    problems += "[$screen] $tag '$name': ${"%.0f".format(t.width / px)}×${"%.0f".format(t.height / px)} dp"
                }
            }
        }
        // Texts and clipping, on the unmerged tree (each text keeps its own layout).
        for (root in compose.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false)) {
            for (n in descendants(root)) {
                if (hidden(n) || scrolls(n)) continue
                val name = nameOf(n).ifEmpty { tagOf(n) }
                val layout = n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
                if (layout != null) {
                    val results = mutableListOf<TextLayoutResult>()
                    if (layout(results) && results.any { cutOff(it) }) problems += "[$screen] ${tagOf(n).ifEmpty { "?" }} '$name': cut off"
                }
                val b = n.boundsInRoot
                if (n.size.width > 0 && n.size.height > 0 && b.width > 0f && (n.size.width - b.width > 1.5f || n.size.height - b.height > 1.5f)) {
                    problems += "[$screen] ${tagOf(n).ifEmpty { "?" }} '$name': clipped to ${b.width.toInt()}×${b.height.toInt()} of ${n.size.width}×${n.size.height} px"
                }
            }
        }
        // An audit that saw no controls proves nothing.
        if (checked < atLeast) problems += "[$screen] only $checked controls found"
        return problems.distinct().filterNot { line -> allowed(line.substringAfter("] ")) }
    }

    /** The middle of the first node [matcher] finds, as a share of its window's width, or null while it isn't there. */
    private fun across(compose: ComposeTestRule, matcher: SemanticsMatcher): Float? {
        val node = compose.onAllNodes(matcher, useUnmergedTree = true).fetchSemanticsNodes(atLeastOneRootRequired = false).firstOrNull()
            ?: return null
        var root = node
        while (root.parent != null) root = root.parent!!
        val width = root.size.width.takeIf { it > 0 } ?: return null
        return node.boundsInRoot.center.x / width
    }

    /** In right to left [tag], a control at the start edge, is on the right; null when it is, or isn't there. */
    fun onTheRight(compose: ComposeTestRule, screen: String, tag: String): String? {
        val x = across(compose, hasTestTag(tag)) ?: return null
        return if (x > 0.5f) null else "[$screen] $tag is at ${"%.2f".format(x)} of the width: not on the right in right to left"
    }

    /** In right to left [first] (before [second] in English) is right of it; null when it is, or either isn't there. */
    fun mirrored(compose: ComposeTestRule, screen: String, first: String, second: String): String? =
        mirrored(compose, screen, hasTestTag(first), hasTestTag(second), first, second)

    /** As [mirrored] with tags, for nodes found otherwise (a tab by its name in the bottom bar). */
    fun mirrored(
        compose: ComposeTestRule,
        screen: String,
        first: SemanticsMatcher,
        second: SemanticsMatcher,
        firstName: String,
        secondName: String,
    ): String? {
        val a = across(compose, first) ?: return null
        val b = across(compose, second) ?: return null
        return if (a > b) null else "[$screen] $firstName (${"%.2f".format(a)}) is not right of $secondName (${"%.2f".format(b)}) in right to left"
    }
}
