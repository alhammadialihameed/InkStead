// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.StubDocuments
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.lumen.LumenArea
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PdfPasswordFlowTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var library: FlowLibrary

    // The synthetic reader password in make_fixtures.py includes both spaces.
    private val password = " test reader "

    @Before
    fun setUp() {
        assertTrue("needs the native core", CoreBridge.core.isNative)
        assertFalse("needs native document bindings", DocumentBridge.documents is StubDocuments)
        library = FlowLibrary("pdf-password")
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    // Test APK assets are byte copies of inkstead-core/tests/fixtures/documents.
    private fun install(name: String): ByteArray {
        val bytes = InstrumentationRegistry.getInstrumentation().context.assets.open(name).use { it.readBytes() }
        library.root.resolve(name).writeBytes(bytes)
        return bytes
    }

    private fun startReaderApp(locked: () -> Boolean = { false }) {
        val settings = AppSettings.inMemory()
        compose.runOnUiThread { compose.activity.enableEdgeToEdge() }
        val window = compose.activity.window
        for (area in LumenArea.entries) {
            assertTrue("Expected Lumen by default for $area", settings.lumen.isOn(area))
        }
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalInkRepository provides library.repository,
                LocalAppLocked provides locked(),
            ) {
                InksteadTheme {
                    SystemBarIcons(window)
                    AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) }
                }
            }
        }
    }

    private fun openItem(name: String) {
        compose.openAllNotes()
        val item = hasTagStarting("item-$name")
        // In compact height the recent strip can fill the viewport before the grid composes.
        val recent = hasTestTag("recent-$name.pdf")
        compose.waitOrSay("library item $name") {
            compose.onAllNodes(item or recent).fetchSemanticsNodes().isNotEmpty()
        }
        val visible = if (compose.onAllNodes(recent).fetchSemanticsNodes().isNotEmpty()) recent else item
        compose.onNode(visible).performScrollTo().assertIsDisplayed().performClick()
    }

    private fun expectPrompt() {
        compose.waitForTag("pdfPasswordPrompt", 20_000)
        compose.onNodeWithTag("pdfPasswordOpen").assertIsNotEnabled()
        compose.onNodeWithTag("pdfReader").assertDoesNotExist()
    }

    private fun submit(value: String, useKeyboard: Boolean = false) {
        val field = compose.onNodeWithTag("pdfPasswordField")
        field.performTextInput(value)
        val open = compose.onNodeWithTag("pdfPasswordOpen").assertIsEnabled()
        if (useKeyboard) {
            field.performImeAction()
        } else {
            open.performScrollTo().assertIsDisplayed().performClick()
        }
    }

    private fun expectReader() {
        compose.waitForTag("pdfReader", 20_000)
        compose.waitForTag("lumen.pagePill", 20_000)
        compose.waitForTag("inkSurface", 20_000)
        compose.onNodeWithTag("pdfPasswordPrompt").assertDoesNotExist()
    }

    private fun <T> withProtectedDocument(block: (DocumentHandle) -> T): T {
        val doc = DocumentBridge.documents.openPdfWithPassword(library.repository.library, "protected.pdf", password)
        return try {
            block(doc)
        } finally {
            doc.close()
        }
    }

    @Test
    fun ownerOnlyRestrictionsDoNotPromptForAReaderPassword() {
        val original = install("locked.pdf")
        startReaderApp()
        openItem("locked")
        expectReader()
        compose.onNodeWithTag("pdfBack").performClick()
        compose.openAllNotes()
        assertArrayEquals(original, library.root.resolve("locked.pdf").readBytes())
    }

    @Test
    fun cancelRetryAndReopenPreserveTheHighlightAndEncryptedBytes() {
        val original = install("protected.pdf")
        val file = library.root.resolve("protected.pdf")
        startReaderApp()
        openItem("protected")
        expectPrompt()
        // Leave the empty prompt visible for external design review only when requested.
        if (InstrumentationRegistry.getArguments().getString("reviewPdfPrompt") == "true") {
            compose.waitForIdle()
            Thread.sleep(45_000)
        }
        compose.onNodeWithTag("pdfPasswordField").performTextInput("unfinished")
        compose.onNodeWithTag("pdfPasswordCancel").performScrollTo().assertIsDisplayed().performClick()
        compose.waitForNoTag("pdfPasswordPrompt")
        compose.openAllNotes()
        assertArrayEquals(original, file.readBytes())

        openItem("protected")
        expectPrompt()
        submit(password.trim())
        compose.waitForText(text(R.string.pdf_password_wrong))
        expectPrompt()
        assertArrayEquals(original, file.readBytes())
        submit(password)
        expectReader()
        val mark = withProtectedDocument { doc ->
            val highlight = doc.addHighlight(
                0, listOf(DocRect(70f, 60f, 140f, 16f)), null, "", "#FFD60080", "Keep this note",
            )
            doc.save()
            highlight
        }
        compose.onNodeWithTag("pdfBack").performClick()
        compose.waitForNoTag("pdfReader")
        openItem("protected")
        expectPrompt()
        submit(password)
        expectReader()
        withProtectedDocument { doc -> assertEquals(mark, doc.highlights().single()) }
        // A shared native handle can still hold the mark in memory. Check the sidecar too.
        assertTrue(library.root.resolve("protected.pdf.md").readText().contains(mark.note))
        compose.onNodeWithTag("pdfBack").performClick()
        compose.openAllNotes()
        assertArrayEquals(original, file.readBytes())
    }

    @Test
    fun appLockClearsPendingInputAndEndsTheUnlockedSession() {
        val original = install("protected.pdf")
        val locked = mutableStateOf(false)
        startReaderApp { locked.value }
        openItem("protected")
        expectPrompt()
        compose.onNodeWithTag("pdfPasswordField").performTextInput("unfinished")
        compose.runOnIdle { locked.value = true }
        compose.waitForNoTag("pdfPasswordPrompt")
        compose.runOnIdle { locked.value = false }
        expectPrompt()
        submit(password, useKeyboard = true)
        expectReader()
        compose.runOnIdle { locked.value = true }
        compose.waitForNoTag("pdfReader")
        compose.runOnIdle { locked.value = false }
        expectPrompt()
        compose.onNodeWithTag("pdfPasswordCancel").performScrollTo().assertIsDisplayed().performClick()
        compose.openAllNotes()
        assertArrayEquals(original, library.root.resolve("protected.pdf").readBytes())
    }
}
