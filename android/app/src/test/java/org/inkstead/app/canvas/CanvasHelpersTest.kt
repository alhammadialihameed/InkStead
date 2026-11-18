// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.editor.HoldToShape
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.RulerPose
import org.inkstead.app.ink.SelectKinds
import org.inkstead.app.ink.StubCanvasGeometry
import org.inkstead.app.inkblock.InkBlockSizing
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CanvasHelpersTest {

    @Test
    fun prefsRoundTripThroughAMap() {
        val p = CanvasPrefs(holdToShape = HoldToShape.Off, eraseFilter = EraseFilter(highlights = true, color = "#FF0000FF"), lassoKinds = SelectKinds(images = false), rulerUnit = "in", easternDigits = true)
        assertEquals(p, CanvasPrefs.fromMap(p.toMap()))
        assertEquals(CanvasPrefs(), CanvasPrefs.fromMap(emptyMap()))
    }

    @Test
    fun rulerMeasuresInCentimetresAndEasternDigits() {
        assertEquals("10.0 cm", RulerMath.formatLength(PenDefaults.mm(100f), "cm", 1f, false))
        assertEquals("١٠٫٠ cm", RulerMath.formatLength(PenDefaults.mm(100f), "cm", 1f, true))
        assertEquals("45.0°", RulerMath.formatAngle(45f, false))
        val pose = RulerPose("ruler", 100f, 100f, 0f)
        val (x, y) = RulerMath.project(pose, 150f, 90f)
        assertEquals(150f, x, 0.01f)
        assertEquals(100f, y, 0.01f)
        assertTrue(RulerMath.nearEdge(pose, 150f, 96f))
        assertFalse(RulerMath.nearEdge(pose, 150f, 30f))
        val (snapped, did) = RulerMath.snapped(pose.copy(angleDeg = 44.2f)) { StubCanvasGeometry.snapRulerAngle(it) }
        assertTrue(did)
        assertEquals(45f, snapped.angleDeg, 0.001f)
    }

    @Test
    fun theRulerMeasuresInInchesInTheUs() {
        // Ruler T6: inches for en-US, centimetres elsewhere; a chosen unit stays.
        assertEquals("in", defaultRulerUnit("US"))
        assertEquals("cm", defaultRulerUnit("NL"))
        assertEquals("cm", defaultRulerUnit("SA"))
        assertEquals("cm", CanvasPrefs.fromMap(mapOf("rulerUnit" to "cm")).rulerUnit)
        assertEquals("in", CanvasPrefs.fromMap(mapOf("rulerUnit" to "in")).rulerUnit)
    }

    @Test
    fun holdToShapeReadsTheOldSwitch() {
        assertEquals(HoldToShape.Off, CanvasPrefs.fromMap(mapOf("holdForShape" to "false")).holdToShape)
        assertEquals(HoldToShape.Short, CanvasPrefs.fromMap(mapOf("holdForShape" to "true", "holdDelayMs" to "600")).holdToShape)
        assertEquals(HoldToShape.Long, CanvasPrefs.fromMap(CanvasPrefs(holdToShape = HoldToShape.Long).toMap()).holdToShape)
        assertEquals(HoldToShape.Short, CanvasPrefs.fromMap(emptyMap()).holdToShape)
    }

    @Test
    fun laserFades() {
        val l = LaserTrail(fadeMs = 1000)
        l.add(0f, 0f, 0)
        l.add(10f, 0f, 100)
        assertFalse(l.isEmpty(500))
        assertTrue(l.isEmpty(5000))
    }

    @Test
    fun zoomWindowAdvancesAndWraps() {
        val z = ZoomWindow.start(595f, 842f, 800f, 200f, 1f, 3f, rtl = false)
        val next = z.advance()
        assertTrue(next.frame.x > z.frame.x)
        val line = z.newLine()
        assertTrue(line.frame.y > z.frame.y)
        val rtl = ZoomWindow.start(595f, 842f, 800f, 200f, 1f, 3f, rtl = true)
        assertTrue(rtl.frame.right > 500f)
    }

    @Test
    fun outlineIndentStopsAtSixLevels() {
        val items = (0 until 6).map { OutlineItem("o$it", "T$it", "p", it * 10f, if (it == 0) "" else "o${it - 1}", "a$it", false) }
        val rows = OutlineTree.rows(items, defaultLevels = 10)
        assertEquals(6, rows.size)
        assertNull(OutlineTree.indent(items + OutlineItem("x", "X", "p", 99f, "o4", "b", false), "x"))
        val flat = listOf(OutlineItem("a", "A", "p", 0f, "", "a", false), OutlineItem("b", "B", "p", 1f, "", "b", false))
        assertEquals("a", OutlineTree.indent(flat, "b")!!.parent)
        assertNull(OutlineTree.indent(flat, "a"))
    }

    @Test
    fun textEditsSpliceAndContinueLists() {
        assertEquals(TextEdits.Splice(5, 0, " there"), TextEdits.diff("Hello", "Hello there"))
        assertEquals(TextEdits.Splice(0, 1, "J"), TextEdits.diff("Hello", "Jello"))
        assertNull(TextEdits.diff("same", "same"))
        val r = TextEdits.enter("- milk", 6)!!
        assertEquals("- milk\n- ", r.text)
        assertEquals("**bold**", TextEdits.toggleWrap("bold", 0, 4, "**").text)
        assertEquals(true, TextEdits.isRtl("مرحبا world"))
        assertEquals(false, TextEdits.isRtl("Hello"))
    }

    @Test
    fun tableCellsRunRightToLeft() {
        val json = TableLayout.newJson(0f, 0f, 2, 3, rtl = true)
        val t = TableLayout.parse(org.inkstead.app.ink.Json.obj(json))
        assertEquals(288f, t.width, 0.01f)
        assertEquals(192f, t.cellRect(0, 0).x, 0.01f)
        assertEquals(0 to 0, t.cellAt(250f, 10f))
        assertEquals(1 to 2, t.cellAt(10f, 40f))
        assertEquals(1 to 0, t.next(0, 2, back = false))
        assertNull(t.next(1, 2, back = false))
    }

    @Test
    fun imagesFitTheViewAndShrinkToTheLimit() {
        assertEquals(4096 to 3072, ImageLayout.storedSize(8000, 6000, original = false))
        assertEquals(8000 to 6000, ImageLayout.storedSize(8000, 6000, original = true))
        val one = ImageLayout.place(listOf(1000 to 500), InkRect(0f, 0f, 595f, 842f), 595f).single()
        assertTrue(one.width <= 476f + 0.01f)
        val grid = ImageLayout.place(List(4) { 400 to 300 }, InkRect(0f, 0f, 595f, 842f), 595f)
        assertEquals(4, grid.size)
        assertTrue(grid[1].x > grid[0].x && grid[2].y > grid[0].y)
    }

    @Test
    fun checkMarksAndScribblesAreTold() {
        val box = InkRect(100f, 100f, 18f, 18f)
        val tick = listOf(100f to 108f, 104f to 113f, 107f to 116f, 112f to 106f, 116f to 96f, 119f to 90f)
            .mapIndexed { i, (x, y) -> InkPoint(x, y, 0.5f, Float.NaN, Float.NaN, i) }
        assertTrue(CheckMark.isCheck(tick, box))
        val dash = (0..5).map { InkPoint(100f + it * 3f, 108f, 0.5f, Float.NaN, Float.NaN, it) }
        assertFalse(CheckMark.isCheck(dash, box))
    }

    @Test
    fun whiteboardZoomAndMinimap() {
        val limits = WhiteboardMath.scaleLimits(2f)
        assertEquals(2f * 160f / 72f * 0.05f, limits.start, 0.001f)
        val t = WhiteboardMath.fitContent(InkRect(-1000f, -500f, 2000f, 1000f), 1000f, 800f, 20f, 2f)
        assertEquals(500f, t.toScreenX(0f), 0.5f)
        val m = MinimapGeometry(InkRect(0f, 0f, 1000f, 1000f), InkRect(0f, 0f, 200f, 200f), 160f, 120f)
        val (mx, my) = m.toMap(500f, 500f)
        val (wx, wy) = m.toWorld(mx, my)
        assertEquals(500f, wx, 0.01f)
        assertEquals(500f, wy, 0.01f)
        assertTrue(WhiteboardMath.dotSpacing(0.1f) * 0.1f >= 12f)
    }

    @Test
    fun inkBlocksGrowNearTheBottom() {
        assertEquals(200f, InkBlockSizing.afterStroke(200f, 100f), 0f)
        assertEquals(360f, InkBlockSizing.afterStroke(200f, 180f), 0f)
        assertEquals(128f, InkBlockSizing.resized(200f, -150f, 120f), 0f)
        assertEquals(0.5f, InkBlockSizing.displayScale(600f, 300f), 0f)
    }
}
