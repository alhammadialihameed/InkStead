// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.withMoreContrast
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The Lumen kit of InkDesign: its motion core, surfaces, glow, selection pill, toast stack and predictive back. */
class LumenKitTest {
    @Test
    fun onlyStandardLightUsesNeutralTabletPenScrim() {
        assertEquals(Color(0x52000000), LumenTones.tabletPenScrim(InkTokens.light))
        for (ink in listOf(InkTokens.dark, InkTokens.paper, InkTokens.eink, InkTokens.light.withMoreContrast())) {
            assertEquals(ink.scrim, LumenTones.tabletPenScrim(ink))
        }
    }

    @Test
    fun einkWinsOverReduceMotion() {
        assertEquals(LumenMotionMode.Full, lumenMotionMode(reduced = false, eink = false))
        assertEquals(LumenMotionMode.Reduced, lumenMotionMode(reduced = true, eink = false))
        assertEquals(LumenMotionMode.Eink, lumenMotionMode(reduced = true, eink = true))
    }

    @Test
    fun tokensBecomeTheReducedCrossfadeOrNothing() {
        assertSame(Motion.standard.named, Motion.standard.inMode(LumenMotionMode.Full))
        assertSame(Motion.reducedFade, Motion.quick.inMode(LumenMotionMode.Reduced))
        assertEquals(160, Motion.quick.inMode(LumenMotionMode.Reduced)!!.durationMillis)
        assertNull(Motion.emphasized.inMode(LumenMotionMode.Eink))
        // The breathe loop holds still with Reduce motion and is gone in e-ink.
        assertNull(Motion.breathe.inMode(LumenMotionMode.Reduced))
        assertNull(Motion.breathe.inMode(LumenMotionMode.Eink))
        // Its light grows from 96 % to its own size, never past it.
        assertEquals(LumenMotion.BREATHE_LOW_SCALE, LumenMotion.breatheScale(LumenMotion.BREATHE_LOW_ALPHA), 0.0001f)
        assertEquals(1f, LumenMotion.breatheScale(1f), 0.0001f)
    }

    @Test
    fun onlyTheFirstSixItemsStagger() {
        val delays = (0..8).map { LumenMotion.staggerDelayMillis(it, LumenMotionMode.Full) }
        assertEquals(listOf(0, 40, 80, 120, 160, 200, 200, 200, 200), delays)
        assertEquals(Motion.stagger, delays[1])
        assertEquals(0, LumenMotion.staggerDelayMillis(4, LumenMotionMode.Reduced))
        assertEquals(0, LumenMotion.staggerDelayMillis(4, LumenMotionMode.Eink))
    }

    @Test
    fun blurNeedsApi31AndFadesBelow() {
        assertFalse(LumenMotion.blursIn(29))
        assertFalse(LumenMotion.blursIn(30))
        assertTrue(LumenMotion.blursIn(31))
    }

    @Test
    fun rollsFollowTheChangeAndMirrorInRtl() {
        assertEquals(1, LumenMotion.rollSign(4, 5))
        assertEquals(-1, LumenMotion.rollSign(5, 4))
        assertEquals(0, LumenMotion.rollSign(5, 5))
        // Paging forward moves toward the start edge: left in English, right in Arabic.
        assertEquals(-1, LumenMotion.readingSign(forward = true, LayoutDirection.Ltr))
        assertEquals(1, LumenMotion.readingSign(forward = true, LayoutDirection.Rtl))
        assertEquals(1, LumenMotion.readingSign(forward = false, LayoutDirection.Ltr))
    }

    @Test
    fun strikeDrawsFromTheReadingStart() {
        assertEquals(TransformOrigin(0f, 0.5f), LumenMotion.strikeOrigin(LayoutDirection.Ltr))
        assertEquals(TransformOrigin(1f, 0.5f), LumenMotion.strikeOrigin(LayoutDirection.Rtl))
        assertEquals(0.5f, LumenMotion.DONE_ALPHA)
    }

    @Test
    fun cardsHaveAShadowOnlyOnLightSurfaces() {
        assertEquals(2.dp, LumenSurfaces.cardShadow(InkTokens.light, eink = false))
        assertEquals(2.dp, LumenSurfaces.cardShadow(InkTokens.paper, eink = false))
        assertEquals(0.dp, LumenSurfaces.cardShadow(InkTokens.dark, eink = false))
        assertEquals(0.dp, LumenSurfaces.cardShadow(InkTokens.hcDark, eink = false))
        assertEquals(0.dp, LumenSurfaces.cardShadow(InkTokens.eink, eink = true))
    }

    @Test
    fun theGlowIsGoneInHighContrastIncreaseContrastAndEink() {
        assertTrue(LumenGlowLight.shows(InkTokens.light))
        assertTrue(LumenGlowLight.shows(InkTokens.dark))
        assertFalse(LumenGlowLight.shows(InkTokens.hcLight))
        assertFalse(LumenGlowLight.shows(InkTokens.hcDark))
        assertFalse(LumenGlowLight.shows(InkTokens.eink))
        assertFalse(LumenGlowLight.shows(InkTokens.light.withMoreContrast()))
        // The large light sits at the leading top corner, mirrored in right-to-left.
        assertEquals(0f, LumenGlowLight.lights(rtl = false).first().x)
        assertEquals(1f, LumenGlowLight.lights(rtl = true).first().x)
        assertEquals(1f - LumenGlowLight.lights(rtl = false)[1].x, LumenGlowLight.lights(rtl = true)[1].x, 1e-6f)
    }

    @Test
    fun aSelectedRowCarriesALeadingAccentBarThatMirrorsInRightToLeft() {
        // A 200 x 52 px row, a 3 px bar 6 px in from the leading edge.
        val ltr = LumenPill.leadingEdgeBounds(200f, 52f, edge = 3f, inset = 6f, rtl = false)
        assertEquals(6f, ltr[0], 1e-4f)
        assertEquals(9f, ltr[2], 1e-4f)
        // Centred, a little under half the row's height.
        assertEquals(52f * LumenPill.LEADING_EDGE_SHARE, ltr[3] - ltr[1], 1e-4f)
        assertEquals(52f - ltr[3], ltr[1], 1e-4f)
        val rtl = LumenPill.leadingEdgeBounds(200f, 52f, edge = 3f, inset = 6f, rtl = true)
        assertEquals(200f - 9f, rtl[0], 1e-4f)
        assertEquals(200f - 6f, rtl[2], 1e-4f)
        assertEquals(ltr[1], rtl[1], 1e-4f)
        // Wide enough to see; inside a pill's round end at 52 px.
        assertTrue(LumenPill.leadingEdge >= 3.dp)
        assertTrue(LumenPill.leadingEdgeInset >= 6.dp)
    }

    @Test
    fun theSelectionPillCarriesAnAccentEdge() {
        assertEquals(1.5.dp, LumenPill.edge)
        for (theme in InkTokens.Theme.entries) {
            assertEquals(theme.colors.accent, SelectionPillTokens.edge(theme.colors))
        }
    }

    @Test
    fun selectedEdgeShowsOnlyInHighContrastAndEink() {
        assertFalse(needsSelectedEdge(InkTokens.light, eink = false))
        assertFalse(needsSelectedEdge(InkTokens.dark, eink = false))
        assertFalse(needsSelectedEdge(InkTokens.paper, eink = false))
        assertTrue(needsSelectedEdge(InkTokens.light, eink = true))
        assertTrue(needsSelectedEdge(InkTokens.eink, eink = false))
        assertTrue(needsSelectedEdge(InkTokens.eink, eink = true))
        assertTrue(needsSelectedEdge(InkTokens.hcLight, eink = false))
        assertTrue(needsSelectedEdge(InkTokens.hcDark, eink = false))
        assertTrue(needsSelectedEdge(InkTokens.light.withMoreContrast(), eink = false))
        assertTrue(needsSelectedEdge(InkTokens.dark.withMoreContrast(), eink = false))
        // The classic look (every Lumen area off) keeps the edge in every theme.
        for (theme in InkTokens.Theme.entries) assertTrue(needsSelectedEdge(theme.colors, eink = false, lumen = false))
    }

    @Test
    fun atMostTwoToastsStayAndOnlyTheFrontOneActs() {
        val state = LumenToastState()
        var undone = 0
        val first = state.show("Moved 1 to the trash.", "Undo") { undone++ }
        val second = state.show("Moved 2 to the trash.", "Undo") { undone++ }
        assertEquals(listOf(first, second), state.shown)
        // The one behind cannot be used.
        state.act(first)
        assertEquals(0, undone)
        val third = state.show("Moved 3 to the trash.")
        assertTrue(first.leaving)
        assertEquals(listOf(second, third), state.shown)
        assertEquals(LumenToastState.MAX_SHOWN, state.shown.size)
        assertSame(third, state.front)
        state.dismiss(third)
        assertSame(second, state.front)
        state.act(second)
        state.act(second)
        assertEquals(1, undone)
        assertTrue(second.leaving)
        assertNull(state.front)
        assertEquals(4000, Motion.toastHold)
    }

    @Test
    fun predictiveBackShrinksTowardNinetyPercentAndFollowsTheFingerOnlyWithFullMotion() {
        val full = LumenPredictiveBack.frame(1f, fromLeft = true, mode = LumenMotionMode.Full)
        assertEquals(0.9f, full.scale, 1e-6f)
        assertEquals(24.dp, full.shift)
        assertEquals(28.dp, full.corner)
        assertEquals((-24).dp, LumenPredictiveBack.frame(1f, fromLeft = false, mode = LumenMotionMode.Full).shift)
        assertEquals(0.95f, LumenPredictiveBack.frame(0.5f, fromLeft = true, mode = LumenMotionMode.Full).scale, 1e-6f)
        assertEquals(0.9f, LumenPredictiveBack.frame(3f, fromLeft = true, mode = LumenMotionMode.Full).scale, 1e-6f)
        assertTrue(LumenPredictiveBack.follows(LumenMotionMode.Full))
        // Reduce motion: nothing follows the finger; back is the crossfade after release.
        assertFalse(LumenPredictiveBack.follows(LumenMotionMode.Reduced))
        val reduced = LumenPredictiveBack.frame(1f, fromLeft = true, mode = LumenMotionMode.Reduced)
        assertEquals(1f, reduced.scale)
        assertEquals(0.dp, reduced.shift)
        assertEquals(0.dp, reduced.corner)
        assertEquals(1f, reduced.alpha)
        assertFalse(LumenPredictiveBack.follows(LumenMotionMode.Eink))
        val eink = LumenPredictiveBack.frame(1f, fromLeft = true, mode = LumenMotionMode.Eink)
        assertEquals(1f, eink.scale)
        assertEquals(1f, eink.alpha)
    }

    @Test
    fun theLumenElementsAnimateOnlyThroughTheLumenMotionCore() {
        // As MotionTest does for the app: no Compose default springs or tweens of their own.
        val raw = Regex("""(?<![\w.])(tween|spring|keyframes|fadeIn|fadeOut|slideInVertically|slideOutVertically|slideInHorizontally|slideOutHorizontally|scaleIn|scaleOut|expandVertically|shrinkVertically|expandIn|shrinkOut|animate\w+AsState)\(""")
        val files = File("src/main/kotlin/org/inkstead/inkdesign").listFiles { f -> f.name.startsWith("Lumen") && f.name != "LumenMotion.kt" }!!
        assertTrue(files.size >= 5)
        val offenders = files.flatMap { file ->
            file.readLines().mapIndexedNotNull { i, line ->
                "${file.name}:${i + 1}".takeIf { !line.trimStart().startsWith("import ") && raw.containsMatchIn(line) }
            }
        }
        assertTrue("Animate the Lumen elements through LumenMotion: $offenders", offenders.isEmpty())
    }
}
