// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.unit.LayoutDirection
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.display.EinkMotion
import org.inkstead.inkdesign.LumenMotion
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.inMode
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The named animations of design/motion.md, and that the app moves only with them (InkMotion). */
class MotionTest {
    @After
    fun resetMotion() {
        EinkMotion.off = false
        EinkMotion.systemScale = 1f
    }

    @Test
    fun namedAnimationsUseTheSpecsTokens() {
        // Lumen: an ordinary crossfade is the fade (180 ms ease-out); Reduce Motion has its own 160 ms linear fade.
        assertEquals(Motion.medium, Motion.crossfade.durationMillis)
        assertEquals(Motion.easeOut, Motion.crossfade.easing)
        assertEquals(Motion.reducedCrossfade, Motion.reducedFade.durationMillis)
        assertEquals(Motion.easeLinear, Motion.reducedFade.easing)
        assertEquals(Motion.toastRise, Motion.toast.durationMillis)
        assertEquals(Motion.medium, Motion.popover.durationMillis)
        assertEquals(Motion.easeIn, Motion.popover.exitEasing)
        assertEquals(Motion.easeIn, Motion.toast.exitEasing)
        assertEquals(Motion.long, Motion.pageTurn.durationMillis)
        assertEquals(Motion.extraLong, Motion.openNotebook.durationMillis)
        assertEquals(Motion.easeEmphasized, Motion.openNotebook.easing)
        assertEquals(Motion.springSmooth, Motion.sheet.spring)
        assertEquals(Motion.springSmooth, Motion.panel.spring)
        // The Recent shelf settles on a card and reorders with spring-smooth (design/motion.md).
        assertEquals(Motion.springSmooth, Motion.recentShelf.spring)
        assertEquals(Motion.springSnappy, Motion.select.spring)
        assertNull(Motion.crossfade.spring)
        assertEquals(0.94f, Motion.scaleEnter)
        assertEquals(4000, Motion.toastHold)
    }

    @Test
    fun lumenMotionTokensFallBackToTheCrossfadeAndAreOffInEink() {
        // Material 3 MotionScheme.standard springs on Android (review/motion/HANDOFF.md).
        assertEquals(Motion.springSpatialFast, Motion.quick.named.spring)
        assertEquals(Motion.springSpatialDefault, Motion.standard.named.spring)
        assertEquals(Motion.springSpatialSlow, Motion.emphasized.named.spring)
        assertEquals(Motion.springEffectsDefault, Motion.fade.named.spring)
        for (token in listOf(Motion.quick, Motion.standard, Motion.emphasized, Motion.fade)) {
            assertEquals(Motion.reducedFade, token.forMode(reduced = true, eink = false))
            assertNull(token.forMode(reduced = false, eink = true))
        }
        // The breathe loop: 3.8 s forward and back, held still with Reduce Motion, gone in e-ink mode.
        assertTrue(Motion.breathe.loops)
        assertEquals(3800, Motion.breathe.named.durationMillis)
        assertNull(Motion.breathe.forMode(reduced = true, eink = false))
        assertNull(Motion.breathe.forMode(reduced = false, eink = true))
    }

    @Test
    fun lumenHelpersUseTheLumenTokensAndTheirFallbacks() {
        val motion = File("src/main/java/org/inkstead/app/design/InkMotion.kt").readText()
        // Each Lumen helper asks the mode first and takes its animation from a Lumen token.
        for ((helper, token) in listOf(
            "fun LumenRoll(" to "Motion.quick.inMode(mode)",
            "fun <T> LumenSwap(" to "Motion.standard.inMode(mode)",
            "fun Modifier.lumenStagger(" to "Motion.standard.inMode(mode)",
            "fun Modifier.lumenStrike(" to "Motion.reducedFade",
        )) {
            val body = motion.substringAfter(helper, missingDelimiterValue = "")
            assertTrue("$helper is missing", body.isNotEmpty())
            val own = body.substringBefore("\n}\n")
            assertTrue("$helper reads lumenMotionMode()", "lumenMotionMode()" in own)
            assertTrue("$helper uses $token", token in own)
        }
        // A roll is the quick token in full, the reduced 160 ms crossfade with Reduce motion, nothing in e-ink.
        assertEquals(Motion.springSpatialFast, Motion.quick.inMode(LumenMotionMode.Full)!!.spring)
        assertEquals(Motion.reducedCrossfade, Motion.quick.inMode(LumenMotionMode.Reduced)!!.durationMillis)
        assertNull(Motion.quick.inMode(LumenMotionMode.Eink))
        // Stagger: the first six items, Motion.stagger apart; the blur only from API 31 (minSdk is 29).
        assertEquals(5 * Motion.stagger, LumenMotion.staggerDelayMillis(9, LumenMotionMode.Full))
        assertFalse(LumenMotion.blursIn(29))
        // Strike and horizontal rolls mirror in right-to-left.
        assertEquals(1f, LumenMotion.strikeOrigin(LayoutDirection.Rtl).pivotFractionX)
        assertEquals(-LumenMotion.readingSign(true, LayoutDirection.Ltr), LumenMotion.readingSign(true, LayoutDirection.Rtl))
    }

    @Test
    fun loopsAndBlursOnlyInTheMotionHelpers() {
        // The breathe loop runs only through rememberLumenBreathe (live, motion in full); blur-to-sharp only through InkMotion.
        val offenders = sources().filter { file ->
            val text = file.readLines().filterNot { it.trimStart().startsWith("import ") }.joinToString("\n")
            "BlurEffect(" in text || "rememberInfiniteTransition(" in text
        }
        assertTrue("Use rememberLumenBreathe and the Lumen helpers in InkMotion: $offenders", offenders.isEmpty())
    }

    @Test
    fun eInkModeAndRemoveAnimationsStopEveryAnimation() {
        assertEquals(1f, EinkMotion.scaleFactor)
        EinkMotion.systemScale = 0.5f
        assertEquals(0.5f, EinkMotion.scaleFactor)
        EinkMotion.systemScale = 0f
        assertEquals(0f, EinkMotion.scaleFactor)
        EinkMotion.systemScale = 1f
        EinkMotion.off = true
        assertEquals(0f, EinkMotion.scaleFactor)
    }

    @Test
    fun theOpenNotebookGrowsFromItsTileAndBack() {
        val tile = Rect(100f, 200f, 260f, 413f)
        val full = Rect(0f, 0f, 1600f, 2560f)
        assertEquals(tile, inkOpenFrame(tile, full, 0f, opening = true))
        assertEquals(full, inkOpenFrame(tile, full, 1f, opening = true))
        assertEquals(full, inkOpenFrame(tile, full, 0f, opening = false))
        assertEquals(tile, inkOpenFrame(tile, full, 1f, opening = false))
        // The tile's picture is gone halfway; a closing page stays solid for more than half.
        assertEquals(1f, inkOpenCoverAlpha(0f))
        assertEquals(0f, inkOpenCoverAlpha(0.5f))
        assertEquals(1f, inkCloseAlpha(0.5f))
        assertEquals(0f, inkCloseAlpha(1f))
    }

    @Test
    fun fullScreensSlideOverTheLibraryAndLeaveOverIt() {
        assertEquals(0f, inkScreenTransform(0, 1, LayoutDirection.Ltr).targetContentZIndex)
        assertEquals(0f, inkScreenTransform(1, 2, LayoutDirection.Rtl).targetContentZIndex)
        assertEquals(-1f, inkScreenTransform(2, 1, LayoutDirection.Ltr).targetContentZIndex)
        assertEquals(-1f, inkScreenTransform(1, 0, LayoutDirection.Ltr).targetContentZIndex)
    }

    @Test
    fun animationsAreOffWithEinkAndRemoveAnimations() {
        assertTrue(inkAnimates())
        EinkMotion.systemScale = 0f
        assertFalse(inkAnimates())
        EinkMotion.systemScale = 1f
        EinkMotion.off = true
        assertFalse(inkAnimates())
    }

    @Test
    fun theAppAnimatesOnlyWithTheNamedAnimations() {
        // Compose's defaults (a spring for fadeIn(), fadeIn() + expandIn() for AnimatedVisibility)
        // would move differently from the iPad and HarmonyOS apps.
        val raw = Regex("""(?<![\w.])(tween|spring|keyframes|fadeIn|fadeOut|slideInVertically|slideOutVertically|slideInHorizontally|slideOutHorizontally|scaleIn|scaleOut|expandVertically|shrinkVertically|expandHorizontally|shrinkHorizontally|expandIn|shrinkOut)\(""")
        val offenders = mutableListOf<String>()
        for (file in sources()) {
            val text = file.readText()
            text.lines().forEachIndexed { i, line ->
                if (!line.trimStart().startsWith("import ") && raw.containsMatchIn(line)) offenders += "${file.path}:${i + 1}"
            }
            for (call in calls(text, Regex("""\bAnimatedVisibility\("""))) {
                if ("enter =" !in call || "exit =" !in call) offenders += "${file.path}: AnimatedVisibility without enter and exit"
            }
            for (call in calls(text, Regex("""\banimate\w+AsState\("""))) {
                if ("Motion." !in call) offenders += "${file.path}: animate*AsState without a Motion spec"
            }
            for (call in calls(text, Regex("""\bCrossfade\("""))) {
                if ("Motion." !in call) offenders += "${file.path}: Crossfade without a Motion spec"
            }
        }
        assertTrue("Use InkMotion (inkSlideIn, inkPopIn, inkRevealIn, inkFadeIn) or Motion.<name>.spec(): $offenders", offenders.isEmpty())
    }

    private fun sources(): List<File> = File("src/main").walkTopDown()
        .filter { it.isFile && it.extension == "kt" && it.name != "InkMotion.kt" && it.name != "Tokens.kt" }
        .toList()

    /** Every call that [opening] (ending in its parenthesis) finds in [text], up to the matching one. */
    private fun calls(text: String, opening: Regex): List<String> = opening.findAll(text)
        .filter { m -> !text.substring(text.lastIndexOf('\n', m.range.first) + 1, m.range.first).trimStart().startsWith("import") }
        .map { m ->
            var depth = 0
            var end = m.range.last
            while (end < text.length) {
                when (text[end]) {
                    '(' -> depth++
                    ')' -> depth--
                }
                if (depth == 0) break
                end++
            }
            text.substring(m.range.first, minOf(end + 1, text.length))
        }
        .toList()
}
