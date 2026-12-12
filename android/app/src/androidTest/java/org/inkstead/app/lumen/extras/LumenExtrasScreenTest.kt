// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.extras

import org.inkstead.app.lumen.share.reviewShot
import org.inkstead.app.lumen.share.exchangeReview
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.unit.dp
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.waitForDrawnText
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class LumenExtrasScreenTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.filesDir, "extras-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun cleanUp() {
        folder.deleteRecursively()
    }

    private fun show(enabled: Boolean, language: String = "en", dark: Boolean = false) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(StubCore(), folder.path, null, { null }, { handler.post(it) })
        val library = repository.library
        val physics = library.createFolder("", "Physics 201").path
        library.trashItem(library.createNotebookIn(physics, "Lecture 9").path)
        library.trashItem(library.createNote("", "Grocery list").path)
        library.trashItem(library.createNote(physics, "Old syllabus").path)
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Extras, enabled) }
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val localized = context.createConfigurationContext(config)
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                androidx.compose.ui.platform.LocalDensity provides org.inkstead.app.lumen.share.reviewDensity(),
                LocalConfiguration provides config,
                LocalResources provides localized.resources,
                LocalContext provides localized,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    val snackbar = androidx.compose.runtime.remember { androidx.compose.material3.SnackbarHostState() }
                    org.inkstead.app.ui.TrashScreen(repository, snackbar, Modifier.fillMaxSize())
                }
            }
        }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("trash").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test fun restoreAllShowsPlanAndRestores() {
        show(true)
        compose.onNodeWithTag("restoreAll").assertDoesNotExist()
        compose.onNodeWithTag("trashMenu").performClick()
        compose.onNodeWithTag("restoreAll").performClick()
        compose.waitForDrawnText(compose.onNodeWithTag("confirm"))
        org.inkstead.app.lumen.ReadingShot.Light.save("extras", "restore-all")
        compose.onNodeWithTag("confirm").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("lumenEmpty").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test fun mixedFolderShowsLockWithoutRestoreAction() {
        val folder = org.inkstead.app.library.TrashEntry("b", "Archive", org.inkstead.app.library.ItemKind.Folder, "", 0, 3, true)
        compose.setContent {
            InksteadTheme { LumenTrash(listOf(folder), Modifier, {}, {}, {}, {}) }
        }
        compose.onNodeWithText(folder.name, substring = true).assertDoesNotExist()
        compose.onNodeWithContentDescription(folder.name, substring = true).assertDoesNotExist()
        compose.waitForDrawnText(compose.onNodeWithTag("trashLocked"))
        compose.onNodeWithTag("restore").assertDoesNotExist()
        org.inkstead.app.lumen.ReadingShot.Light.save("extras", "locked-folder")
    }

    @Test
    fun classic() {
        show(false)
        compose.onNodeWithTag("trash").assertIsDisplayed()
        compose.onNodeWithTag("lumenTrash").assertDoesNotExist()
    }

    @Test
    fun permanentDeletionStillRequiresConfirmation() {
        show(true)
        compose.onAllNodesWithTag("deletePermanently")[0].performClick()
        compose.waitForDrawnText(compose.onNodeWithTag("confirm"))
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            org.inkstead.app.lumen.ReadingShot.Light.save("round-8", "delete-permanently")
        }
    }

    @Test
    fun emptyingStillRequiresConfirmation() {
        show(true)
        compose.onNodeWithTag("lumenTrash").performScrollToNode(hasTestTag("emptyTrash"))
        compose.onNodeWithTag("emptyTrash").performClick()
        compose.onNodeWithTag("confirm").assertIsDisplayed()
    }

    @Test fun lightEnglish() = review("en", false)
    @Test fun darkEnglish() = review("en", true)
    @Test fun lightArabic() = review("ar", false)

    private fun review(language: String, dark: Boolean) {
        show(true, language, dark)
        compose.onNodeWithTag("lumenTrash").assertIsDisplayed()
        assertTrue(compose.onAllNodesWithTag("restore").fetchSemanticsNodes().size == 3)
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            val mode = if (dark) "dark" else "light"
            val output = File(context.filesDir, "lumen-review/extras").apply { mkdirs() }
            val image = compose.onRoot().captureToImage().asAndroidBitmap()
            File(output, "$mode-$language.png").outputStream().use { assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        }
    }

    @Test fun retentionPrecedesTheRestoreActions() {
        show(true, if (exchangeReview == "ar") "ar" else "en", exchangeReview == "dark")
        val hint = compose.onNodeWithTag("trashRetention").assertIsDisplayed().fetchSemanticsNode()
        val restore = compose.onAllNodesWithTag("restore")[0].fetchSemanticsNode()
        assertTrue(hint.boundsInRoot.bottom <= restore.boundsInRoot.top)
        compose.onAllNodesWithTag("restore")[0].assertHeightIsAtLeast(48.dp).assertHasClickAction()
        compose.onAllNodesWithTag("deletePermanently")[0].assertHeightIsAtLeast(48.dp).assertHasClickAction()
        compose.reviewShot("Extras")
    }
}
