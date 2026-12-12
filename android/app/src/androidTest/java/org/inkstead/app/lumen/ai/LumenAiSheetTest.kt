// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import android.content.res.Configuration
import android.os.SystemClock
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.ai.AiAskTurn
import org.inkstead.app.ai.Anchor
import org.inkstead.app.ai.AnchorKind
import org.inkstead.app.ai.AskEntry
import org.inkstead.app.ai.EngineInfo
import org.inkstead.app.ai.Outcome
import org.inkstead.app.ai.Part
import org.inkstead.app.ai.PartStyle
import org.inkstead.app.ai.Passage
import org.inkstead.app.ai.SourceKind
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LumenCanvas
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenAiSheetTest {
    @get:Rule val compose = createComposeRule()

    private val review = InstrumentationRegistry.getArguments().getString("aiReview")

    private var opened: Passage? = null
    private lateinit var sourceLabel: String
    private lateinit var madeLabel: String

    private fun show(enabled: Boolean) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val arabic = review == "ar"
        val config = Configuration(context.resources.configuration).apply {
            setLocale(if (arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH)
        }
        val resources = context.createConfigurationContext(config).resources
        sourceLabel = resources.getString(R.string.ai_source_n, 1)
        madeLabel = resources.getString(R.string.lumen_ai_made)
        val question = if (arabic) "متى نعاير المصيدة؟" else "When should we calibrate the trap?"
        val answer = if (arabic) "نعاير المصيدة قبل كل جلسة." else "Calibrate the trap before each session."
        val source = Passage(
            "lab", 1, if (arabic) "مختبر.md" else "Physics lab.md", SourceKind.Note, Anchor(AnchorKind.Line),
            "", answer, 10, true,
        )
        val outcome = Outcome(
            answer, listOf(Part(answer, PartStyle.Paragraph, listOf(1))), listOf(source),
            engine = EngineInfo("local", "Local", "", "", false, 1024),
        )
        val entry = AskEntry(question, outcome = outcome, running = false)
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Ai, enabled) }
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalResources provides resources,
                LocalConfiguration provides config,
                LocalLayoutDirection provides if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = review == "dark") {
                    LumenCanvas(Modifier.fillMaxSize()) {
                        Box(Modifier.align(Alignment.Center).widthIn(max = 600.dp).verticalScroll(rememberScrollState()).padding(Spacing.s4)) {
                            AiAskTurn(entry, showRefs = true) { opened = it }
                        }
                    }
                }
            }
        }
        compose.onNodeWithText(question).assertExists()
    }

    @Test
    fun classicSheet() {
        show(false)
        compose.onNodeWithTag("lumenAiOutput").assertDoesNotExist()
        compose.onNodeWithContentDescription(sourceLabel).performScrollTo().performClick()
        compose.runOnIdle { assertEquals("lab", opened?.id) }
    }

    @Test
    fun lumenSheet() {
        show(true)
        compose.onNodeWithTag("lumenAiOutput").assertIsDisplayed()
        compose.onNodeWithContentDescription(madeLabel).assertIsDisplayed()
        compose.onNodeWithContentDescription(sourceLabel).performScrollTo().performClick()
        compose.runOnIdle { assertEquals("lab", opened?.id) }
        if (review != null) SystemClock.sleep(15_000)
    }
}
