// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.foundation.shape.CornerSize
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.inkdesign.LumenMotionMode
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * The Lumen notebook's tray rules: the flag, where a dropped tray lands (the core's answer, passed on as it is), the
 * layout of each dock, the place kept per device class, the landing spring's start and the Settings choices.
 */
class LumenNotebookTest {
    @Test fun favoritesFollowSavedPenOrderWithoutDuplicateInks() {
        val pens = PenDefaults.presets
        val saved = listOf(pens[2], pens.last(), pens[2], pens[1])
        assertEquals(listOf(pens[2].style.color, pens[1].style.color), trayFavorites(PenTool.Fountain, saved).take(2))
        assertEquals(pens.last().style.color, trayFavorites(PenTool.Highlighter, saved).first())
        assertEquals(PenDefaults.trayColors(PenTool.Tape).take(2), trayFavorites(PenTool.Tape, saved).take(2))
    }

    @Test
    fun defaultToolsFollowTheWindowAndAvailableCanvas() {
        val phone = listOf(EditorTool.Fountain, EditorTool.Highlighter, EditorTool.Eraser, EditorTool.Lasso)
        assertEquals(phone, lumenTools(true, true, EditorTool.Eraser))
        assertEquals(EditorTool.Pencil, lumenTools(true, true, EditorTool.Pencil).first())
        val tablet = listOf(EditorTool.Fountain, EditorTool.Ballpoint, EditorTool.Pencil, EditorTool.Highlighter, EditorTool.Eraser, EditorTool.Lasso)
        assertEquals(tablet, lumenTools(false, false, EditorTool.Fountain))
        assertEquals(tablet + EditorTool.Shapes, lumenTools(false, true, EditorTool.Fountain))
    }

    /** Stands in for the core: says what it was asked and answers [answer]. */
    private class FakeCore(var answer: LumenTrayDock = LumenTrayDock.Bottom) : LumenTrayCore {
        val asked = mutableListOf<List<Double>>()
        val store = LumenMemoryTrayStore()
        override val snapDistance: Double = 48.0

        override fun snap(
            dropX: Double,
            dropY: Double,
            areaWidth: Double,
            areaHeight: Double,
            trayWidth: Double,
            trayHeight: Double,
            snapDistance: Double,
        ): LumenTrayDock {
            asked += listOf(dropX, dropY, areaWidth, areaHeight, trayWidth, trayHeight, snapDistance)
            return answer
        }

        override fun store(library: InkLibraryHandle): LumenTrayStore = store
    }

    private val area = Size(1000f, 800f)
    private val tray = Size(400f, 86f)

    @Before
    fun writeAtOnce() {
        LumenTrayWrites.inline = true
    }

    @After
    fun writeLater() {
        LumenTrayWrites.inline = false
    }

    @Test
    fun theNotebookFlagIsOffByDefault() {
        val flags = LumenFlags(read = { "false" }, write = { _, _ -> }, debugBuild = false)
        assertFalse(flags.notebook)
        flags.set(LumenArea.Notebook, true)
        assertTrue(flags.notebook)
        assertEquals("lumen.notebook", LumenArea.Notebook.key)
    }

    @Test
    fun theCoreDecidesWhereADroppedTrayLands() {
        val core = FakeCore(LumenTrayDock.Left)
        val landing = LumenTraySnap.landing(Offset(20f, 400f), area, tray, core)
        assertEquals(LumenTrayDock.Left, landing)
        // The finger, the area, the tray and the core's own distance, as they are.
        assertEquals(listOf(20.0, 400.0, 1000.0, 800.0, 400.0, 86.0, 48.0), core.asked.single())
        core.answer = LumenTrayDock.Floating(0.4, 0.6)
        assertEquals(LumenTrayDock.Floating(0.4, 0.6), LumenTraySnap.landing(Offset(400f, 480f), area, tray, core))
    }

    @Test
    fun withoutTheCoreTheTrayStaysAtTheBottom() {
        assertEquals(LumenTrayDock.Bottom, LumenTraySnap.landing(Offset(10f, 10f), area, tray, core = null))
        assertEquals(48.0, LumenTraySnap.distance(core = null), 0.0)
    }

    @Test
    fun eachDockHasItsPlace() {
        val m = 16f
        assertEquals(Offset(500f, 800f - m - 43f), LumenTrayLayout.centre(LumenTrayDock.Bottom, area, tray, m))
        assertEquals(Offset(500f, m + 43f), LumenTrayLayout.centre(LumenTrayDock.Top, area, tray, m))
        val rail = Size(86f, 400f)
        assertEquals(Offset(m + 43f, 400f), LumenTrayLayout.centre(LumenTrayDock.Left, area, rail, m))
        assertEquals(Offset(1000f - m - 43f, 400f), LumenTrayLayout.centre(LumenTrayDock.Right, area, rail, m))
        assertEquals(Offset(500f, 400f), LumenTrayLayout.centre(LumenTrayDock.Floating(0.5, 0.5), area, tray, m))
        // A floating tray stays whole inside the margins.
        assertEquals(Offset(m + 200f, 800f - m - 43f), LumenTrayLayout.centre(LumenTrayDock.Floating(0.0, 1.0), area, tray, m))
    }

    @Test
    fun theInspectorMovesASideOrFloatingTrayInward() {
        val m = 16f
        val rail = Size(86f, 400f)
        val inset = 356f
        assertEquals(Offset(1000f - inset - m - 43f, 400f), LumenTrayLayout.centre(LumenTrayDock.Right, area, rail, m, rightInset = inset))
        val floating = LumenTrayLayout.centre(LumenTrayDock.Floating(0.9, 0.5), area, tray, m, rightInset = inset)
        assertEquals(1000f - inset - m - 200f, floating.x, 0.01f)
        // The left rail is not on the inspector's side.
        assertEquals(Offset(m + 43f, 400f), LumenTrayLayout.centre(LumenTrayDock.Left, area, rail, m, rightInset = inset))
    }

    @Test
    fun theFirstPlaceIsTheClassicToolbarsAndADropIsKeptPerDeviceClass() {
        val core = FakeCore(LumenTrayDock.Right)
        val store = LumenMemoryTrayStore()
        val tablet = LumenTrayState(store, LumenTrayDeviceClass.Tablet, ToolbarPlacement.Floating, core)
        // The classic bottom-centre tray is the bottom dock; its top and sides carry over.
        assertEquals(LumenTrayDock.Bottom, tablet.dock)
        assertEquals(LumenTrayDock.Left, LumenTrayState(LumenMemoryTrayStore(), LumenTrayDeviceClass.Tablet, ToolbarPlacement.Left, core).dock)
        tablet.measured(Size(400.4f, 85.6f))
        assertEquals(Size(400f, 86f), tablet.traySize)
        tablet.dragged(Offset(300f, -10f), Offset(990f, 400f), area)
        assertTrue(tablet.dragging)
        assertEquals(LumenTrayDock.Right, tablet.hotDock)
        assertEquals(LumenTrayDock.Right, tablet.drop(Offset(990f, 400f), area))
        assertFalse(tablet.dragging)
        assertNull(tablet.hotDock)
        assertEquals(Offset.Zero, tablet.drag)
        assertEquals(LumenTrayDock.Right, store.position(LumenTrayDeviceClass.Tablet))
        // The phone's place is its own.
        assertNull(store.position(LumenTrayDeviceClass.Phone))
        assertEquals(LumenTrayDock.Right, LumenTrayState(store, LumenTrayDeviceClass.Tablet, ToolbarPlacement.Top, core).dock)
        assertEquals(LumenTrayDock.Top, LumenTrayState(store, LumenTrayDeviceClass.Phone, ToolbarPlacement.Top, core).dock)
    }

    @Test
    fun aFloatingDropIsNoHotZoneAndFoldingIsUndoneByALanding() {
        val core = FakeCore(LumenTrayDock.Floating(0.5, 0.5))
        val state = LumenTrayState(LumenMemoryTrayStore(), LumenTrayDeviceClass.Phone, ToolbarPlacement.Floating, core)
        state.dragged(Offset(10f, 10f), Offset(500f, 400f), area)
        assertNull(state.hotDock)
        state.folded = true
        state.place(LumenTrayDock.Top)
        assertFalse(state.folded)
        state.cancelDrag()
        assertFalse(state.dragging)
    }

    @Test
    fun theLibrarysOwnStoreComesFromTheCore() {
        val core = FakeCore()
        val library = java.lang.reflect.Proxy.newProxyInstance(javaClass.classLoader, arrayOf(InkLibraryHandle::class.java)) { _, _, _ -> null } as InkLibraryHandle
        assertSame(core.store, LumenTrayBridge.store(library, core))
        assertSame(LumenTrayBridge.fallback, LumenTrayBridge.store(library, core = null))
        assertSame(LumenTrayBridge.fallback, LumenTrayBridge.store(null, core))
    }

    @Test
    fun theLandingSpringStartsAtTheReleaseSpeedHeldAtEightWaysASecond() {
        val from = Offset(0f, 0f)
        val to = Offset(100f, 0f)
        // 300 px/s toward a place 100 px away: three ways a second, sideways speed dropped.
        assertOffset(Offset(300f, 0f), LumenTrayMotion.startVelocity(Offset(300f, 999f), from, to))
        // A flick of 20 000 px/s is held at eight ways a second.
        assertOffset(Offset(800f, 0f), LumenTrayMotion.startVelocity(Offset(20_000f, 0f), from, to))
        assertOffset(Offset(-800f, 0f), LumenTrayMotion.startVelocity(Offset(-20_000f, 0f), from, to))
        assertOffset(Offset.Zero, LumenTrayMotion.startVelocity(Offset(5000f, 5000f), from, from))
    }

    // Offset equality tells 0 from -0; the speed only has to be right.
    private fun assertOffset(expected: Offset, actual: Offset) {
        assertEquals(expected.x, actual.x, 0.001f)
        assertEquals(expected.y, actual.y, 0.001f)
    }

    @Test
    fun theTrayJumpsWithReduceMotionNoAnimationsAndEink() {
        assertTrue(trayAnimates(LumenMotionMode.Full, animatorOn = true))
        assertFalse(trayAnimates(LumenMotionMode.Reduced, animatorOn = true))
        assertFalse(trayAnimates(LumenMotionMode.Eink, animatorOn = true))
        assertFalse(trayAnimates(LumenMotionMode.Full, animatorOn = false))
    }

    @Test
    fun leftAndRightArePhysicalAndTheDeviceClassFollowsTheSmallestWidth() {
        assertTrue(LumenTrayDock.Left.vertical)
        assertTrue(LumenTrayDock.Right.vertical)
        assertFalse(LumenTrayDock.Bottom.vertical)
        assertTrue(LumenTrayDock.Floating(0.2, 0.2).floating)
        assertEquals(LumenTrayDeviceClass.Tablet, LumenTrayDeviceClass.of(600))
        assertEquals(LumenTrayDeviceClass.Phone, LumenTrayDeviceClass.of(599))
    }

    @Test
    fun settingsOffersFivePlacesAndKeepsAFloatingTrayWhereItFloats() {
        assertEquals(5, LumenTrayChoice.entries.size)
        assertEquals(LumenTrayChoice.Floating, LumenTrayChoice.of(LumenTrayDock.Floating(0.1, 0.9)))
        assertEquals(LumenTrayDock.Floating(0.1, 0.9), LumenTrayChoice.Floating.dock(LumenTrayDock.Floating(0.1, 0.9)))
        assertEquals(LumenTrayDock.Floating(0.5, 0.5), LumenTrayChoice.Floating.dock(LumenTrayDock.Left))
        LumenTrayChoice.entries.filter { it != LumenTrayChoice.Floating }.forEach { choice ->
            assertEquals(choice, LumenTrayChoice.of(choice.dock(LumenTrayDock.Bottom)))
        }
    }

    @Test
    fun thePageNumberRollsWithThePagingMirroredRightToLeft() {
        assertTrue(LumenPageRoll.rollsUp(forward = true, rightToLeft = false))
        assertFalse(LumenPageRoll.rollsUp(forward = false, rightToLeft = false))
        assertFalse(LumenPageRoll.rollsUp(forward = true, rightToLeft = true))
        assertTrue(LumenPageRoll.rollsUp(forward = false, rightToLeft = true))
    }

    @Test
    fun phoneBottomTrayFitsAllToolsColoursFingerAndFold() {
        val margin = LumenTrayLayout.margin(compact = true)
        val narrowAvailable = (360f - 2f * margin).dp
        assertTrue(
            "360 dp phone tray fits all four tools, three colours, finger and fold",
            phoneTrayTotalWidth(narrowAvailable) <= narrowAvailable,
        )
        val standardAvailable = (412f - 2f * margin).dp
        assertTrue(
            "412 dp phone tray fits all four tools, three colours, finger and fold",
            phoneTrayTotalWidth(standardAvailable) <= standardAvailable,
        )
        // Compact tray shows four tools (pen, highlighter, eraser, lasso).
        assertEquals(4, lumenTools(compact = true, shapes = true, current = org.inkstead.app.ink.EditorTool.Fountain).size)
    }

    @Test
    fun writeHintHidesWhileABottomCardIsShown() {
        assertTrue(
            showsWriteHint(
                hasTray = true, isBoard = false, bare = false, reading = false,
                penBoxOpen = false, hasToast = false, hasBottomCard = false, hintRequested = true,
            ),
        )
        assertFalse(
            showsWriteHint(
                hasTray = true, isBoard = false, bare = false, reading = false,
                penBoxOpen = false, hasToast = false, hasBottomCard = true, hintRequested = true,
            ),
        )
    }

    /** The tray's rect in [area] at [dock], as the layer lays it out. */
    private fun trayRect(dock: LumenTrayDock, area: Size, tray: Size, margin: Float): Rect {
        val c = LumenTrayLayout.centre(dock, area, tray, margin)
        return Rect(c.x - tray.width / 2, c.y - tray.height / 2, c.x + tray.width / 2, c.y + tray.height / 2)
    }

    @Test
    fun theTopHintNeverCoversTheTrayInAnyDock() {
        val base = 72f
        val gap = 12f
        // A tablet and a phone, each with a row and a rail as the layer measures them.
        listOf(
            Triple(Size(1180f, 760f), Size(640f, 68f), Size(68f, 600f)),
            Triple(Size(411f, 700f), Size(387f, 68f), Size(68f, 520f)),
        ).forEach { (area, row, rail) ->
            val docks = listOf(
                LumenTrayDock.Top, LumenTrayDock.Bottom, LumenTrayDock.Left, LumenTrayDock.Right,
                LumenTrayDock.Floating(0.5, 0.05), LumenTrayDock.Floating(0.5, 0.12), LumenTrayDock.Floating(0.3, 0.5),
            )
            docks.forEach { dock ->
                val tray = trayRect(dock, area, if (dock.vertical) rail else row, 16f)
                val room = LumenHintRoom.of(tray, area, base, LumenHintRoom.HEIGHT, gap)
                val band = room.band(area.width, LumenHintRoom.HEIGHT)
                assertFalse("$dock in $area: the hint's band $band covers the tray $tray", band.overlaps(tray))
                assertTrue("$dock in $area: the hint keeps room", band.width >= 200f)
                assertTrue("$dock in $area: the hint stays below the page pill", room.top >= base)
            }
        }
    }

    @Test
    fun theHintMovesOnlyForATrayInItsWay() {
        val area = Size(1180f, 760f)
        val bottom = trayRect(LumenTrayDock.Bottom, area, Size(640f, 68f), 16f)
        assertEquals(LumenHintRoom(72f, 0f, 0f), LumenHintRoom.of(bottom, area, 72f, LumenHintRoom.HEIGHT, 12f))
        assertEquals(LumenHintRoom(72f, 0f, 0f), LumenHintRoom.of(Rect.Zero, area, 72f, LumenHintRoom.HEIGHT, 12f))
        // A rail in the band on the right: the hint keeps clear of it from that side, and from no other.
        val right = Rect(1096f, 100f, 1164f, 700f)
        assertEquals(LumenHintRoom(72f, 0f, 1180f - 1096f + 12f), LumenHintRoom.of(right, area, 72f, LumenHintRoom.HEIGHT, 12f))
        val top = trayRect(LumenTrayDock.Top, area, Size(640f, 68f), 16f)
        assertEquals(LumenHintRoom(16f + 68f + 12f, 0f, 0f), LumenHintRoom.of(top, area, 72f, LumenHintRoom.HEIGHT, 12f))
    }

    @Test
    fun thePenCardHasTheRoomBesideTheTray() {
        // A phone: beside a 68 dp rail the card keeps the rest of the width; over a bottom row, the rest of the height.
        val phone = Size(411f, 700f)
        assertEquals(Size(411f - 68f - 24f - 12f, 700f - 24f), LumenTrayLayout.cardRoom(true, phone, Size(68f, 520f), 12f, 12f))
        assertEquals(Size(411f - 24f, 700f - 68f - 24f - 12f), LumenTrayLayout.cardRoom(false, phone, Size(387f, 68f), 12f, 12f))
    }

    @Test
    fun compactPhoneTrayFitsAllToolsSwatchesWheelFingerAndFold() {
        assertTrue(phoneTrayTotalWidth(379.dp) <= 379.dp)
        assertTrue(phoneTrayTotalWidth(328.dp) <= 328.dp)
    }

    @Test
    fun trayTargetsStayFullSizeAndScrollOnlyWhenNecessary() {
        for (compact in listOf(true, false)) {
            for (width in listOf(250, 328, 336, 379, 388, 512, 840, 1200)) {
                val metrics = trayRowMetrics(compact, width.dp)
                val room = width.dp - (48.dp + metrics.sepWidth + metrics.actionWidth + metrics.foldWidth + metrics.endPadding)
                for (tools in listOf(4, 5, 7)) {
                    val colors = if (compact) 3 else 5
                    val fit = fitTrayMiddle(room, metrics, tools, colors)
                    for (size in listOf(metrics.actionWidth, metrics.foldWidth, fit.toolWidth, fit.swatchWidth)) {
                        assertEquals(48.dp, size)
                    }
                    assertTrue(fit.swatchDiameter + 6.dp <= fit.swatchWidth)
                    if (room >= 48.dp * (tools + colors) + metrics.sepWidth) {
                        assertEquals("unnecessary overflow at $width", null, fit.viewport)
                    } else {
                        val viewport = requireNotNull(fit.viewport)
                        assertTrue(viewport >= 48.dp && viewport <= room)
                        assertEquals(0f, viewport.value % 48f, 0f)
                        assertTrue("another target could fit", viewport + 48.dp > room)
                    }
                }
            }
        }
    }

    @Test
    fun aSplitScreenTrayScrollsAndStopsOnASlotEdge() {
        val metrics = trayRowMetrics(compact = true, availableWidth = 250.dp)
        val fit = fitTrayMiddle(150.dp, metrics, toolCount = 4, swatchCount = 3)
        assertEquals(144.dp, fit.viewport)
        assertEquals(48.dp, fit.toolWidth)
        assertEquals(48.dp, fit.swatchWidth)
    }

    @Test
    fun lumenPenOptionsWrapColorsAndFavouriteChipsWithoutClipping() {
        val controls = java.io.File("src/main/java/org/inkstead/app/lumen/notebook/LumenPenControls.kt").readText()
            .substringAfter("internal fun LumenPenControls(").substringBefore("private fun PenChoices(")
        assertTrue(controls.contains("FlowRow("))
        assertFalse(controls.contains("horizontalScroll"))
        val penBox = java.io.File("src/main/java/org/inkstead/app/editor/PenBox.kt").readText()
        assertTrue(penBox.contains("PresetRow(state, actions, localizeDefaults, wrap = true)"))
        assertTrue(penBox.contains("testTag(\"presetFlow\")"))
    }

    @Test
    fun lumenPenSheetUsesFullToolTitlesAndOneDecimalPresets() {
        assertEquals(R.string.tool_fountain, lumenPenSheetTitle(EditorTool.Fountain, PenTool.Fountain))
        assertEquals(R.string.tool_fountain, lumenPenSheetTitle(EditorTool.Lasso, PenTool.Fountain))
        assertEquals(R.string.tool_eraser, lumenPenSheetTitle(EditorTool.Eraser, PenTool.Fountain))
        assertEquals(R.string.tool_ballpoint, lumenPenSheetTitle(EditorTool.Ballpoint, PenTool.Ballpoint))
        assertEquals(R.string.tool_pencil, lumenPenSheetTitle(EditorTool.Pencil, PenTool.Pencil))
        assertEquals(R.string.tool_highlighter, lumenPenSheetTitle(EditorTool.Highlighter, PenTool.Highlighter))
        assertEquals("0.3", lumenWidthMmLabel(PenDefaults.mm(0.3f)))
        assertEquals("0.5", lumenWidthMmLabel(PenDefaults.mm(0.5f)))
        assertEquals("0.7", lumenWidthMmLabel(PenDefaults.mm(0.7f)))
        assertEquals("1.0", lumenWidthMmLabel(PenDefaults.mm(1f)))
        assertEquals("0.35", lumenWidthMmLabel(PenDefaults.mm(0.35f)))
    }

    @Test
    fun connectedPenChoicesMorphSelectedPillAndKeepGenuineToolGates() {
        val round = CornerSize(50)
        val inner = CornerSize(8.dp)
        val first = connectedChoiceShape(0, 4, selected = false)
        assertEquals(round, first.topStart)
        assertEquals(round, first.bottomStart)
        assertEquals(inner, first.topEnd)
        assertEquals(inner, first.bottomEnd)
        val selected = connectedChoiceShape(1, 4, selected = true)
        assertEquals(round, selected.topStart)
        assertEquals(round, selected.topEnd)
        val last = connectedChoiceShape(3, 4, selected = false)
        assertEquals(inner, last.topStart)
        assertEquals(round, last.topEnd)
        val prefs = java.io.File("src/main/java/org/inkstead/app/lumen/notebook/LumenPenControls.kt").readText()
            .substringAfter("internal fun PenPreferences(")
        assertTrue(prefs.contains("if (pen == PenTool.Watercolor)"))
        assertTrue(prefs.contains("if (pen == PenTool.Highlighter)"))
        assertTrue(prefs.contains("if (state.highlighterFill)"))
    }
}
