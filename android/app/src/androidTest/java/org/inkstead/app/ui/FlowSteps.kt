// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import java.io.File

/**
 * Steps the Phase 4 flow walks share (checklist 47): a library of its own on the native core, the app in the layout
 * this window takes, and the way to All notes and the other places on a phone, a tablet and a foldable.
 */
internal class FlowLibrary(name: String) {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    val dir: File = File(context.filesDir, "$name-${System.nanoTime()}").apply { mkdirs() }
    val root: File = File(dir, "Library").apply { mkdirs() }
    val repository: InkRepository by lazy {
        val handler = Handler(Looper.getMainLooper())
        InkRepository(CoreBridge.core, root.path, null, { null }, { handler.post(it) })
    }

    fun delete() {
        dir.deleteRecursively()
    }
}

/** A text of the app in the device's language. */
internal fun text(id: Int): String = InstrumentationRegistry.getInstrumentation().targetContext.getString(id)

/** The whole app on [library], laid out as this window lays it out. */
internal fun ComposeContentTestRule.startApp(library: FlowLibrary) = setContent {
    CompositionLocalProvider(LocalInkRepository provides library.repository) {
        InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
    }
}

internal fun ComposeTestRule.waitForTag(tag: String, ms: Long = 10_000) = waitOrSay("tag $tag", ms) {
    onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
}

internal fun ComposeTestRule.waitForText(text: String, ms: Long = 10_000) = waitOrSay("text \"$text\"", ms) {
    onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty()
}

internal fun ComposeTestRule.waitForNoTag(tag: String, ms: Long = 10_000) = waitOrSay("no tag $tag", ms) {
    onAllNodesWithTag(tag).fetchSemanticsNodes().isEmpty()
}

/** Waits for [condition]; when it doesn't come, the failure names what it waited for and the tags on the screen. */
internal fun ComposeTestRule.waitOrSay(what: String, ms: Long = 10_000, condition: () -> Boolean) {
    try {
        waitUntil(ms, condition)
    } catch (e: ComposeTimeoutException) {
        throw AssertionError("waited ${ms} ms for $what; on screen: ${tagsOnScreen()}", e)
    }
}

/** The test tags of every window of the app (popups and dialogs too), in tree order. */
internal fun ComposeTestRule.tagsOnScreen(): String = runCatching {
    onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.TestTag), useUnmergedTree = true)
        .fetchSemanticsNodes(atLeastOneRootRequired = false)
        .mapNotNull { it.config.getOrNull(SemanticsProperties.TestTag) }
        .distinct().joinToString(", ")
}.getOrElse { "(none: ${it.message?.take(80)})" }

/** A node whose test tag starts with [prefix] (a library tile is tagged with the item's name). */
internal fun hasTagStarting(prefix: String) = SemanticsMatcher("tag starts with $prefix") {
    it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(prefix) == true
}

/** All notes: the rail's place beside the sidebar, Notes' home row on a phone. */
internal fun ComposeTestRule.openAllNotes() {
    waitOrSay("library, home-allNotes or rail-AllNotes") {
        onAllNodesWithTag("library").fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty() ||
            onAllNodesWithTag("home-allNotes").fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty() ||
            onAllNodesWithTag("rail-AllNotes").fetchSemanticsNodes(atLeastOneRootRequired = false).isNotEmpty()
    }
    if (onAllNodesWithTag("home-allNotes").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("home-allNotes").performClick()
    } else if (onAllNodesWithTag("rail-AllNotes").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("rail-AllNotes").performClick()
    }
    waitForTag("library")
}

/** One of the main places ([label], as the bar and the rail name it): the rail beside the sidebar, a tab on a phone. */
internal fun ComposeTestRule.openPlace(rail: String, label: String) {
    waitUntil(10_000) {
        onAllNodesWithTag("rail-$rail").fetchSemanticsNodes().isNotEmpty() ||
            onAllNodesWithTag("bottomBar").fetchSemanticsNodes().isNotEmpty()
    }
    if (onAllNodesWithTag("rail-$rail").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("rail-$rail").performClick()
    } else {
        onNode(hasText(label) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
    }
}
