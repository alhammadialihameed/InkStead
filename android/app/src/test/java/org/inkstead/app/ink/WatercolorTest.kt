// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.display.DisplaySettings
import org.inkstead.app.editor.WatercolorRenderer
import org.inkstead.app.inktools.FingerModifiers
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The watercolor brush (PEN-34) without the core: the core's numbers in Kotlin and the pen's place in the app. */
class WatercolorTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private fun style(wet: Float, texture: Boolean = true) =
        PenStyle(PenTool.Watercolor, "#286EC8FF", 24f, wetness = wet, texture = texture)

    private val outline: FloatArray = run {
        // A 240 × 24 pt band, as a stroke's filled outline.
        floatArrayOf(20f, 38f, 260f, 38f, 260f, 62f, 20f, 62f)
    }

    @Test
    fun theTileIsTheCoresSeamlessTile() {
        val t = Watercolor.tile()
        assertEquals(64 * 64, t.size)
        // The core's fixed reference values (ink::watercolor tests).
        val u = { i: Int -> t[i].toInt() and 0xff }
        assertArrayEquals(intArrayOf(123, 117, 78, 81, 46), intArrayOf(u(0), u(1), u(64), u(4095), u(2080)))
        val mean = (0 until t.size).sumOf { u(it) } / t.size.toDouble()
        assertTrue("mean $mean", mean in 100.0..156.0)
        // A tile further on is the same cell, from the page's corner.
        val span = 64 * Watercolor.TILE_CELL_PT.toDouble()
        assertEquals(Watercolor.tileAt(t, 10.0, 20.0), Watercolor.tileAt(t, 10.0 + span, 20.0 - span), 0.0)
        assertArrayEquals(t, StubCanvasGeometry.watercolorTile())
    }

    @Test
    fun theTextureMaskKeepsTheFactorAndTheLayerScalesItBack() {
        val t = Watercolor.tile()
        val mask = Watercolor.textureMask(t, 0.35f)
        for (i in listOf(0, 1, 64, 2080, 4095)) {
            val factor = Watercolor.textureFactor(0.35f, (t[i].toInt() and 0xff) / 255.0)
            val back = (mask[i].toInt() and 0xff) / 255.0 * 1.35
            assertEquals(factor, back, 0.006)
        }
        assertEquals(1.35, Watercolor.textureFactor(0.35f, 1.0), 1e-6)
        assertEquals(0.65, Watercolor.textureFactor(0.35f, 0.0), 1e-6)
    }

    @Test
    fun wetterPaintIsPalerRunsFurtherAndHasADarkerRim() {
        val dry = Watercolor.paint(style(0f), "s-a", outline, darkPage = false, eInk = false)
        val wet = Watercolor.paint(style(1f), "s-a", outline, darkPage = false, eInk = false)
        assertTrue(wet.bodyAlpha < dry.bodyAlpha)
        assertTrue(wet.bleedPt > dry.bleedPt)
        assertTrue(wet.edgeAlpha > dry.edgeAlpha)
        assertEquals(0.42f, dry.bodyAlpha, 1e-5f)
        assertEquals(24f * 0.18f, wet.edgeWidthPt, 1e-4f)
        assertEquals(0.35f, dry.textureStrength, 0f)
        assertEquals(0f, Watercolor.paint(style(0.5f, texture = false), "s-a", outline, false, false).textureStrength, 0f)
    }

    @Test
    fun eInkIsAFlatTintAndADarkPageLightensThePaint() {
        val e = Watercolor.paint(style(0.8f), "s-a", outline, darkPage = false, eInk = true)
        assertEquals(0f, e.edgeAlpha, 0f)
        assertEquals(0f, e.bleedPt, 0f)
        assertEquals(0f, e.textureStrength, 0f)
        assertEquals(0, e.stamps.size)
        // The core's value for rgb(40, 110, 200).
        assertEquals("#89AFE1FF", Watercolor.paint(style(0.8f), "s-a", outline, darkPage = true, eInk = false).color)
        assertEquals("#286EC8FF", Watercolor.paintColor("#286EC8FF", false))
    }

    @Test
    fun theSameStrokeHasTheSamePoolsInsideItsOutline() {
        val a = Watercolor.paint(style(0.5f), "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E", outline, false, false)
        val b = Watercolor.paint(style(0.5f), "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0E", outline, false, false)
        val c = Watercolor.paint(style(0.5f), "s-01K9ZQ2V6Y3W4X5Z6A7B8C9D0F", outline, false, false)
        assertArrayEquals(a.stamps, b.stamps, 0f)
        assertFalse(a.stamps.contentEquals(c.stamps))
        assertTrue(a.stamps.isNotEmpty() && a.stamps.size % 4 == 0)
        // About one pool per width² of area: 240 × 24 / 24² = 10.
        assertEquals(10, a.stamps.size / 4)
        for (i in 0 until a.stamps.size / 4) assertTrue(Geometry.pointInPolygon(a.stamps[4 * i], a.stamps[4 * i + 1], outline))
    }

    @Test
    fun theWetnessStepsAndTheBlurRadius() {
        assertEquals(listOf(0f, 0.5f, 1f), StubCanvasGeometry.watercolorWetnessSteps())
        assertEquals(0, Watercolor.wetnessStep(0.1f))
        assertEquals(1, Watercolor.wetnessStep(0.5f))
        assertEquals(2, Watercolor.wetnessStep(0.9f))
        assertNull(WatercolorRenderer.blurRadiusPt(0.2f, 2f))
    }

    /**
     * PEN-34 T5: the blur is the core's. The core blurs a σ of n px with three box blurs of radius
     * r = round(n √3), whose spread is √(r (r + 1)) px (HarmonyOS's referenceBlur, the iPad's blur); and
     * Android's BlurMaskFilter turns a radius into σ = 0.57735 × radius + 0.5 in the canvas's own units
     * (pt here), scaled by its matrix. At wetness 1.0 (bleed 4.8 pt, rim 2.16 pt at 2 px per pt) the
     * renderer drew σ 10.1 and 4.8 px where the core has 17.5 and 7.5 px.
     */
    @Test
    fun theBlurMatchesTheCoresReferenceBlur() {
        assertEquals(Math.sqrt(306.0).toFloat(), WatercolorRenderer.referenceSigmaPx(9.6f)!!, 1e-4f)  // r = 17
        assertEquals(Math.sqrt(56.0).toFloat(), WatercolorRenderer.referenceSigmaPx(4.32f)!!, 1e-4f)  // r = 7
        assertEquals(Math.sqrt(2.0).toFloat(), WatercolorRenderer.referenceSigmaPx(0.5f)!!, 1e-4f)    // r = 1
        assertNull(WatercolorRenderer.referenceSigmaPx(0.4f))
        for ((sigmaPt, scale) in listOf(4.8f to 2f, 2.16f to 2f, 1.2f to 1f, 4.8f to 4f)) {
            val radius = WatercolorRenderer.blurRadiusPt(sigmaPt, scale)!!
            val drawnPx = (0.57735f * radius + 0.5f) * scale
            assertEquals("σ $sigmaPt pt at $scale", WatercolorRenderer.referenceSigmaPx(sigmaPt * scale)!!, drawnPx, 1e-3f)
        }
    }

    @Test
    fun theBrushHasItsPlaceInTheApp() {
        assertEquals(EditorTool.Watercolor, EditorTool.of(PenTool.Watercolor))
        assertEquals(PenDefaults.mm(14f), PenDefaults.defaultStyle(PenTool.Watercolor).width, 0.01f)
        // Three steps (0.3, 0.5, 1.0 mm) times 8; the default stays 14 mm, set with the Width slider.
        assertEquals(listOf(2.4f, 4f, 8f).map { PenDefaults.mm(it) }, PenDefaults.widthOptions(PenTool.Watercolor))
        assertEquals(0.36f, PenDefaults.opacity(PenTool.Watercolor), 0f)
        assertEquals("pen", FingerModifiers.groupOf("watercolor"))
        assertTrue("watercolor" in DisplaySettings.TOOLBAR_CHOICES.available)
        assertEquals("#1F5FBFFF", PenStyle.of(PenDefaults.defaultStyle(PenTool.Watercolor)).color)
    }

    @Test
    fun strokesCarryWetnessAndTextureAndTheStubPaintsThem() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Paint").id)
        val editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        val canvas = CanvasController(editor)
        canvas.setPrefs(canvas.state.prefs.copy(watercolorWetness = 1f, watercolorTexture = false))
        val pen = canvas.penStyle(StrokeStyle(PenTool.Watercolor, "#286EC8FF", 24f))
        assertEquals(1f, pen.wetness, 0f)
        assertFalse(pen.texture)
        // Other pens keep the defaults.
        assertEquals(0.5f, canvas.penStyle(StrokeStyle(PenTool.Ballpoint, "#000000FF", 1f)).wetness, 0f)

        editor.selectTool(EditorTool.Watercolor)
        val line = (0..20).map { InkPoint(100f + it * 10f, 300f, 0.5f, Float.NaN, Float.NaN, it * 8) }
        editor.commitStroke(line)
        val stroke = editor.scene.strokes().last()
        assertEquals(PenTool.Watercolor, stroke.style.tool)
        val page = editor.canvasPage!!
        assertNotNull(page.watercolorPaint(stroke.id, false, false))
        val ink = editor.scene.strokes().first { it.style.tool != PenTool.Watercolor }
        assertNull(page.watercolorPaint(ink.id, false, false))
        assertNotEquals(0f, StubCanvasGeometry.watercolorImageDiff(byteArrayOf(0, 0, 0, 0), byteArrayOf(0, 0, 90, 0), 24))
        assertEquals(0f, StubCanvasGeometry.watercolorImageDiff(byteArrayOf(0, 0, 0, 0), byteArrayOf(0, 0, 20, 0), 24))
    }
}
