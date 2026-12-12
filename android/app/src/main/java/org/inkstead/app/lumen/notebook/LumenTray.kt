// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.ink.InkLibraryHandle
import java.util.concurrent.Executors

/*
 * The Lumen pen tray's place (board pen.js `penRect`, `penZone`; kit shell.js TRAY_LOGIC; spec UI-06), behind
 * LumenArea.Notebook. The core decides: where a dropped tray lands (`toolbarSnap` with `toolbarSnapDistance`, 48 dp)
 * and the one synced position per device class (`InkLibrary.toolbarPosition`). This file only converts, lays out and
 * remembers what the core said.
 */

/**
 * Where the pen tray sits: docked to an edge, or floating with its centre at [Floating.x], [Floating.y] (fractions of
 * the page area). Left and right are the screen's and never mirror in Arabic: the tray follows the writing hand.
 */
sealed interface LumenTrayDock {
    data object Top : LumenTrayDock
    data object Bottom : LumenTrayDock
    data object Left : LumenTrayDock
    data object Right : LumenTrayDock
    data class Floating(val x: Double, val y: Double) : LumenTrayDock

    /** A side rail (left or right) rather than a row. */
    val vertical: Boolean get() = this == Left || this == Right

    val floating: Boolean get() = this is Floating

    /** What TalkBack says once the tray lands there. */
    val landedText: Int
        get() = when (this) {
            Top -> R.string.lumen_nb_docked_top
            Bottom -> R.string.lumen_nb_docked_bottom
            Left -> R.string.lumen_nb_docked_left
            Right -> R.string.lumen_nb_docked_right
            is Floating -> R.string.lumen_nb_floating
        }

    companion object {
        /** The classic toolbar's place, for a device class without a Lumen position yet; its bottom tray is the bottom dock. */
        fun classic(placement: ToolbarPlacement): LumenTrayDock = when (placement) {
            ToolbarPlacement.Top -> Top
            ToolbarPlacement.Left -> Left
            ToolbarPlacement.Right -> Right
            ToolbarPlacement.Floating -> Bottom
        }
    }
}

/** The device class a tray position belongs to: one for every tablet (also in a narrow window), one for every phone. */
enum class LumenTrayDeviceClass {
    Tablet,
    Phone,
    ;

    companion object {
        /** By the screen's smallest width, as the rest of the app tells a phone from a tablet. */
        fun of(smallestScreenWidthDp: Int): LumenTrayDeviceClass = if (smallestScreenWidthDp >= 600) Tablet else Phone
    }
}

/** Where the synced tray positions are kept. */
interface LumenTrayStore {
    fun position(deviceClass: LumenTrayDeviceClass): LumenTrayDock?

    fun setPosition(deviceClass: LumenTrayDeviceClass, dock: LumenTrayDock)
}

/** Positions held for this run only: the stub library, a build without the core's tray API, and the tests. */
class LumenMemoryTrayStore : LumenTrayStore {
    private val positions = HashMap<LumenTrayDeviceClass, LumenTrayDock>()

    override fun position(deviceClass: LumenTrayDeviceClass): LumenTrayDock? = synchronized(positions) { positions[deviceClass] }

    override fun setPosition(deviceClass: LumenTrayDeviceClass, dock: LumenTrayDock) {
        synchronized(positions) { positions[deviceClass] = dock }
    }
}

/** The core's tray API (#1099), adapted by NativeTray; [LumenTrayBridge] loads it by name. */
interface LumenTrayCore {
    /** How close to an edge a dropped tray docks, in dp (the core's 48). */
    val snapDistance: Double

    /**
     * Where a tray let go with the finger at [dropX], [dropY] lands: docked to the nearest edge within [snapDistance],
     * else floating with its centre there and the whole tray on the area. All values in dp from the area's top left.
     */
    fun snap(
        dropX: Double,
        dropY: Double,
        areaWidth: Double,
        areaHeight: Double,
        trayWidth: Double,
        trayHeight: Double,
        snapDistance: Double,
    ): LumenTrayDock

    /** The positions [library] keeps and syncs; null when it is not a library the core opened (the stub). */
    fun store(library: InkLibraryHandle): LumenTrayStore?
}

/** Finds NativeTray when the bindings carry the tray API (app/build.gradle.kts, hasTrayBindings). */
object LumenTrayBridge {
    internal const val NATIVE_TRAY_CLASS = "org.inkstead.app.core.NativeTray"

    val core: LumenTrayCore? by lazy { if (CoreBridge.core.isNative) load(NATIVE_TRAY_CLASS) else null }

    internal fun load(className: String): LumenTrayCore? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as LumenTrayCore
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }

    /** One run's positions where the library has no core: the stub library and the instrumented tests. */
    val fallback: LumenTrayStore = LumenMemoryTrayStore()

    /** The library's own store (synced through the core), or [fallback]. */
    fun store(library: InkLibraryHandle?, core: LumenTrayCore? = this.core): LumenTrayStore =
        library?.let { core?.store(it) } ?: fallback
}

/** The core's rule for a dropped tray. Nothing of it is worked out here. */
object LumenTraySnap {
    /** The snap distance in dp; 48 only names the core's value in a build without the core, where nothing snaps. */
    fun distance(core: LumenTrayCore? = LumenTrayBridge.core): Double = core?.snapDistance ?: 48.0

    /**
     * Where a tray let go with the finger at [finger] (dp in the page area) lands. A build without the core keeps the
     * tray at the bottom: the rule lives in the core only.
     */
    fun landing(finger: Offset, area: Size, tray: Size, core: LumenTrayCore? = LumenTrayBridge.core): LumenTrayDock =
        core?.snap(
            finger.x.toDouble(), finger.y.toDouble(),
            area.width.toDouble(), area.height.toDouble(),
            tray.width.toDouble(), tray.height.toDouble(),
            distance(core),
        ) ?: LumenTrayDock.Bottom
}

/**
 * Where the tray's centre goes in a page area for each dock (board pen.js `penRect`): a docked tray keeps [margin] from
 * its edge in the middle of it; a floating one stays whole inside the margins. [leftInset] and [rightInset] keep it
 * clear of a panel over that side of the page (the inspector on a tablet): a layout offset only, the stored position
 * stays. Every value in one unit (px or dp); left and right are the screen's.
 */
object LumenTrayLayout {
    fun margin(compact: Boolean): Float = if (compact) 12f else 16f

    fun centre(
        dock: LumenTrayDock,
        area: Size,
        tray: Size,
        margin: Float,
        leftInset: Float = 0f,
        rightInset: Float = 0f,
    ): Offset {
        val w = area.width
        val h = area.height
        val hw = tray.width / 2
        val hh = tray.height / 2
        val low = margin + leftInset + hw
        val high = w - margin - rightInset - hw
        // Kept on the free width; a tray wider than it stays where it would be without the panel.
        fun keepX(x: Float): Float = if (high >= low) x.coerceIn(low, high) else x
        fun keepY(y: Float): Float {
            val top = margin + hh
            val bottom = h - margin - hh
            return if (bottom >= top) y.coerceIn(top, bottom) else h / 2
        }
        return when (dock) {
            LumenTrayDock.Bottom -> Offset(keepX(w / 2), h - margin - hh)
            LumenTrayDock.Top -> Offset(keepX(w / 2), margin + hh)
            LumenTrayDock.Left -> Offset(margin + leftInset + hw, h / 2)
            LumenTrayDock.Right -> Offset(w - margin - rightInset - hw, h / 2)
            is LumenTrayDock.Floating -> Offset(
                if (high >= low) (dock.x.toFloat() * w).coerceIn(low, high) else w / 2,
                keepY(dock.y.toFloat() * h),
            )
        }
    }

    /**
     * The room the pen card has beside a tray of [tray] size in [area] (dp): beside a side rail ([vertical]) the width
     * the rail leaves, the full height; above or below a row the full width, the height the row leaves. Margins and
     * the [gap] to the tray are kept, so the card never covers the tray or leaves the area.
     */
    fun cardRoom(vertical: Boolean, area: Size, tray: Size, margin: Float, gap: Float): Size =
        if (vertical) {
            Size(area.width - tray.width - 2 * margin - gap, area.height - 2 * margin)
        } else {
            Size(area.width - 2 * margin, area.height - tray.height - 2 * margin - gap)
        }
}

/**
 * Where a hint at the top of the page (the first notebook's "Write anywhere", the point-shape hint) goes so it never
 * covers the tray: below a tray across its band, or beside a side rail. Dp in the page area, the screen's sides.
 */
data class LumenHintRoom(val top: Float, val left: Float, val right: Float) {
    /** The band the hint may take: the area's width less [left] and [right], from [top] down [height]. */
    fun band(areaWidth: Float, height: Float): Rect = Rect(left, top, areaWidth - right, top + height)

    companion object {
        /** A top hint's height to keep clear for: two lines, as one wraps once a side rail narrows its band. */
        const val HEIGHT: Float = 96f

        /**
         * [base] is where the hint goes with nothing in its way; [height] the hint's height (one line, or two once it
         * wraps); [gap] the room kept from the tray. A tray taller than it is wide (a side rail) pushes the hint
         * inward from its side; any other tray in the band pushes it down to below the tray.
         */
        fun of(tray: Rect, area: Size, base: Float, height: Float, gap: Float): LumenHintRoom {
            val free = LumenHintRoom(base, 0f, 0f)
            if (tray.isEmpty || tray.top >= base + height || tray.bottom <= base) return free
            if (tray.height > tray.width) {
                return if (tray.center.x < area.width / 2) {
                    free.copy(left = tray.right + gap)
                } else {
                    free.copy(right = area.width - tray.left + gap)
                }
            }
            return free.copy(top = tray.bottom + gap)
        }
    }
}

/** The landing spring's start (board DS-Motion-PenTray: the standard spring from the release velocity). */
object LumenTrayMotion {
    /** At most this many times the way to the landing place per second: a flick can't throw the tray off the screen. */
    const val MAX_WAYS_PER_SECOND: Float = 8f

    /**
     * The release [velocity] (px/s) along the way from [from] to [to], held at [MAX_WAYS_PER_SECOND] of that way; the
     * sideways part is dropped. Zero when the tray is already there.
     */
    fun startVelocity(velocity: Offset, from: Offset, to: Offset): Offset {
        val d = to - from
        val squared = d.x * d.x + d.y * d.y
        if (squared <= 1f) return Offset.Zero
        val along = ((velocity.x * d.x + velocity.y * d.y) / squared).coerceIn(-MAX_WAYS_PER_SECOND, MAX_WAYS_PER_SECOND)
        return d * along
    }
}

/**
 * One editor's pen tray: where it is, whether it is folded, and a drag in progress. The position comes from [store] for
 * [deviceClass] and goes back there once the tray lands. Sizes and points are in dp in the page area.
 */
@Stable
class LumenTrayState(
    private val store: LumenTrayStore,
    private val deviceClass: LumenTrayDeviceClass,
    classic: ToolbarPlacement,
    private val core: LumenTrayCore? = LumenTrayBridge.core,
) {
    /** Without a Lumen position yet, the tray starts where the classic toolbar was on this device. */
    var dock: LumenTrayDock by mutableStateOf(store.position(deviceClass) ?: LumenTrayDock.classic(classic))
        private set

    /** Folded into its active tool (a tap on the grip); a tap on that brings the tray back. */
    var folded: Boolean by mutableStateOf(false)

    /** How far the grip has moved the tray, while it is dragged. */
    var drag: Offset by mutableStateOf(Offset.Zero)
        private set

    var dragging: Boolean by mutableStateOf(false)
        private set

    /** The dock the tray would land in if let go now; null while it would float. */
    var hotDock: LumenTrayDock? by mutableStateOf(null)
        private set

    /** The tray's measured size in whole dp, for the snap and for what sits beside it. */
    var traySize: Size by mutableStateOf(Size.Zero)
        private set

    /**
     * Where the tray rests on the page area (dp, the screen's sides), with any inset for the inspector; it doesn't move
     * while the tray is dragged. Empty until the tray is laid out. What sits on the page, a hint, keeps clear of it.
     */
    var resting: Rect by mutableStateOf(Rect.Zero)
        private set

    /** The page area [resting] is in (dp). */
    var area: Size by mutableStateOf(Size.Zero)
        private set

    /** The tray was laid out at [rect] in [inArea]; a drag in progress doesn't count, nor a change under half a dp. */
    fun laidOut(rect: Rect, inArea: Size) {
        if (inArea != area) area = inArea
        if (dragging) return
        val r = resting
        val same = kotlin.math.abs(r.left - rect.left) < 0.5f && kotlin.math.abs(r.top - rect.top) < 0.5f &&
            kotlin.math.abs(r.right - rect.right) < 0.5f && kotlin.math.abs(r.bottom - rect.bottom) < 0.5f
        if (!same) resting = rect
    }

    /** A new measurement; less than a dp of change is the same size, so a fraction can't flip two layouts forever. */
    fun measured(size: Size) {
        val whole = Size(Math.round(size.width).toFloat(), Math.round(size.height).toFloat())
        if (whole != traySize) traySize = whole
    }

    /** Where the tray would land if let go with the finger at [finger] now, from the core. */
    fun landing(finger: Offset, area: Size): LumenTrayDock = LumenTraySnap.landing(finger, area, traySize, core)

    /** The grip moved the tray by [translation], the finger now at [finger]: the core says which edge it would dock to. */
    fun dragged(translation: Offset, finger: Offset, area: Size) {
        dragging = true
        drag = translation
        hotDock = landing(finger, area).takeUnless { it.floating }
    }

    /** The grip was let go at [finger]: the core says where the tray lands, and that place is kept for this device class. */
    fun drop(finger: Offset, area: Size): LumenTrayDock = landing(finger, area).also(::place)

    /** A drag that ended without a drop (the system took the touch back): the tray goes back to its dock. */
    fun cancelDrag() {
        drag = Offset.Zero
        dragging = false
        hotDock = null
    }

    /** Puts the tray in [next] (a drop, a TalkBack action or Settings) and keeps it. */
    fun place(next: LumenTrayDock) {
        dock = next
        cancelDrag()
        folded = false
        LumenTrayWrites.run { store.setPosition(deviceClass, next) }
    }

    /** Takes in a position another device set (sync), unless a drag is under way. */
    fun refresh() {
        if (dragging) return
        store.position(deviceClass)?.let { if (it != dock) dock = it }
    }

    /** The tray's centre now: its dock's place plus the drag. */
    fun centre(area: Size, margin: Float, leftInset: Float = 0f, rightInset: Float = 0f): Offset =
        LumenTrayLayout.centre(dock, area, traySize, margin, leftInset, rightInset) + drag
}

/** The core writes the synced setting to its database: off the main thread, one after another, in order. */
internal object LumenTrayWrites {
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "lumen-tray").apply { isDaemon = true } }

    /** Set by tests that need the write done before they read it back. */
    @Volatile
    var inline: Boolean = false

    fun run(write: () -> Unit) {
        if (inline) write() else executor.execute { runCatching(write) }
    }
}

/** The five places Settings offers; a floating tray chosen there starts in the middle of the page. */
enum class LumenTrayChoice(val label: Int, val tag: String) {
    Top(R.string.display_top, "top"),
    Bottom(R.string.lumen_nb_bottom, "bottom"),
    Left(R.string.display_left, "left"),
    Right(R.string.display_right, "right"),
    Floating(R.string.display_floating, "floating"),
    ;

    /** The dock this choice saves; a floating tray stays where it already floats. */
    fun dock(keeping: LumenTrayDock): LumenTrayDock = when (this) {
        Top -> LumenTrayDock.Top
        Bottom -> LumenTrayDock.Bottom
        Left -> LumenTrayDock.Left
        Right -> LumenTrayDock.Right
        Floating -> keeping as? LumenTrayDock.Floating ?: LumenTrayDock.Floating(0.5, 0.5)
    }

    companion object {
        fun of(dock: LumenTrayDock): LumenTrayChoice = when (dock) {
            LumenTrayDock.Top -> Top
            LumenTrayDock.Bottom -> Bottom
            LumenTrayDock.Left -> Left
            LumenTrayDock.Right -> Right
            is LumenTrayDock.Floating -> Floating
        }
    }
}
