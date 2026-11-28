// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.editor.HoldToShape
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.SelectKinds

/**
 * The M4 canvas settings, with the defaults of the spec. They are kept per device (the Android
 * side stores them in shared preferences through [toMap] and [fromMap]); the spec marks several
 * as synced, which follows once the synced settings document carries them.
 */
data class CanvasPrefs(
    // Shapes (PEN-18)
    /** Hold to shape (PEN-18, #196): Off, Short (0.5 s) or Long (1 s); the core times it. */
    val holdToShape: HoldToShape = HoldToShape.Short,
    val snapAngles: Boolean = true,
    /** Diagram mode (PAG-21): drawn boxes become shapes with text, lines become connectors. */
    val diagramMode: Boolean = false,
    val connectorRoute: String = "elbow",
    val connectorHeads: String = "end",
    // Erasing (PEN-11, PEN-12)
    val scribbleToErase: Boolean = true,
    val eraseFilter: EraseFilter = EraseFilter.None,
    // Lasso (PEN-13)
    val lassoMostly: Boolean = true,
    val lassoKinds: SelectKinds = SelectKinds.All,
    val scaleLineWidth: Boolean = true,
    val lassoRect: Boolean = false,
    // Alignment (PEN-24, PAG-19)
    val smartAlign: Boolean = true,
    val snapGrid: Boolean = true,
    val snapObjects: Boolean = true,
    val snapRotate: Boolean = true,
    // Ruler (PEN-21)
    val rulerUnit: String = defaultRulerUnit(),
    val rulerScale: Float = 1f,
    val easternDigits: Boolean = false,
    // Tape (PEN-22)
    val tapeColor: String = PenDefaults.tapePalette.first(),
    val tapePattern: String = "solid",
    val tapeWidth: Float = PenDefaults.mm(8f),
    val tapeStraight: Boolean = true,
    // Laser (PEN-23)
    val laserTrail: Boolean = true,
    val laserColor: String = "#E5484DFF",
    val laserFadeMs: Int = 1500,
    // Zoom window (PEN-26)
    val zoomMagnification: Float = 3f,
    val zoomAutoAdvance: Boolean = true,
    // Pen gestures (PEN-06)
    val hoverPreview: Boolean = true,
    /** eraser, lasso, highlighter or nothing. */
    val sideButtonHold: String = "eraser",
    /** lasso, previous or nothing. */
    val sideButtonClick: String = "lasso",
    // Calligraphy (PEN-28)
    val nibAngle: Float = 30f,
    val nibRatio: Float = 6f,
    // Watercolor (PEN-34): how wet (0 Dry, 0.5 Medium, 1 Wet) and the paper texture.
    val watercolorWetness: Float = 0.5f,
    val watercolorTexture: Boolean = true,
    // Circle to lasso (PEN-35): "Circle to select" in Settings, Pen and handwriting (this device), and how
    // often its tip showed.
    val circleToSelect: Boolean = true,
    val circleTipsShown: Int = 0,
    // Text and objects (PAG-14, PAG-15, PAG-17)
    val typingStartsTextBox: Boolean = true,
    val textFont: String = "system",
    val textSize: Float = 14f,
    val textColor: String = "#1A1A1AFF",
    val markdownShortcuts: Boolean = true,
    val imageOriginal: Boolean = false,
    val stripLocation: Boolean = true,
    val playAnimations: Boolean = true,
    val lockImages: Boolean = false,
    // Links, space and reflow (PAG-12, PEN-25)
    val followLinksWithPen: Boolean = false,
    val pushSpaceToNext: Boolean = true,
    /** auto, ltr or rtl. */
    val reflowDirection: String = "auto",
    // Structure (PAG-11, PAG-13, PEN-20)
    val outlineLevels: Int = 2,
    val showMinimap: Boolean = true,
    val newLayerAbove: Boolean = true,
) {
    fun toMap(): Map<String, String> = linkedMapOf(
        "holdToShape" to holdToShape.stored,
        "snapAngles" to snapAngles.toString(),
        "diagramMode" to diagramMode.toString(),
        "connectorRoute" to connectorRoute,
        "connectorHeads" to connectorHeads,
        "scribbleToErase" to scribbleToErase.toString(),
        "eraseFilter" to encodeFilter(eraseFilter),
        "lassoMostly" to lassoMostly.toString(),
        "lassoKinds" to encodeKinds(lassoKinds),
        "scaleLineWidth" to scaleLineWidth.toString(),
        "lassoRect" to lassoRect.toString(),
        "smartAlign" to smartAlign.toString(),
        "snapGrid" to snapGrid.toString(),
        "snapObjects" to snapObjects.toString(),
        "snapRotate" to snapRotate.toString(),
        "rulerUnit" to rulerUnit,
        "rulerScale" to rulerScale.toString(),
        "easternDigits" to easternDigits.toString(),
        "tapeColor" to tapeColor,
        "tapePattern" to tapePattern,
        "tapeWidth" to tapeWidth.toString(),
        "tapeStraight" to tapeStraight.toString(),
        "laserTrail" to laserTrail.toString(),
        "laserColor" to laserColor,
        "laserFadeMs" to laserFadeMs.toString(),
        "zoomMagnification" to zoomMagnification.toString(),
        "zoomAutoAdvance" to zoomAutoAdvance.toString(),
        "hoverPreview" to hoverPreview.toString(),
        "sideButtonHold" to sideButtonHold,
        "sideButtonClick" to sideButtonClick,
        "nibAngle" to nibAngle.toString(),
        "nibRatio" to nibRatio.toString(),
        "watercolorWetness" to watercolorWetness.toString(),
        "watercolorTexture" to watercolorTexture.toString(),
        "circleToSelect" to circleToSelect.toString(),
        "circleTipsShown" to circleTipsShown.toString(),
        "typingStartsTextBox" to typingStartsTextBox.toString(),
        "textFont" to textFont,
        "textSize" to textSize.toString(),
        "textColor" to textColor,
        "markdownShortcuts" to markdownShortcuts.toString(),
        "imageOriginal" to imageOriginal.toString(),
        "stripLocation" to stripLocation.toString(),
        "playAnimations" to playAnimations.toString(),
        "lockImages" to lockImages.toString(),
        "followLinksWithPen" to followLinksWithPen.toString(),
        "pushSpaceToNext" to pushSpaceToNext.toString(),
        "reflowDirection" to reflowDirection,
        "outlineLevels" to outlineLevels.toString(),
        "showMinimap" to showMinimap.toString(),
        "newLayerAbove" to newLayerAbove.toString(),
    )

    companion object {
        /** Keys in shared preferences get this prefix, so they never meet the M1 and M6 keys. */
        const val KEY_PREFIX = "canvas."

        /** Reads stored values; anything missing or unreadable keeps its default. */
        fun fromMap(m: Map<String, String>): CanvasPrefs {
            val d = CanvasPrefs()
            fun b(k: String, def: Boolean) = m[k]?.toBooleanStrictOrNull() ?: def
            fun i(k: String, def: Int) = m[k]?.toIntOrNull() ?: def
            fun f(k: String, def: Float) = m[k]?.toFloatOrNull()?.takeIf { it.isFinite() } ?: def
            fun s(k: String, def: String, allowed: Collection<String>? = null) =
                m[k]?.takeIf { allowed == null || it in allowed } ?: def
            return CanvasPrefs(
                // Before #196 a switch and a delay: off stays off, any delay becomes Short.
                holdToShape = m["holdToShape"]?.let { HoldToShape.fromStored(it) }
                    ?: if (m["holdForShape"] == "false") HoldToShape.Off else d.holdToShape,
                snapAngles = b("snapAngles", d.snapAngles),
                diagramMode = b("diagramMode", d.diagramMode),
                connectorRoute = s("connectorRoute", d.connectorRoute, listOf("straight", "elbow", "curved")),
                connectorHeads = s("connectorHeads", d.connectorHeads, listOf("none", "start", "end", "both")),
                scribbleToErase = b("scribbleToErase", d.scribbleToErase),
                eraseFilter = m["eraseFilter"]?.let(::decodeFilter) ?: d.eraseFilter,
                lassoMostly = b("lassoMostly", d.lassoMostly),
                lassoKinds = m["lassoKinds"]?.let(::decodeKinds) ?: d.lassoKinds,
                scaleLineWidth = b("scaleLineWidth", d.scaleLineWidth),
                lassoRect = b("lassoRect", d.lassoRect),
                smartAlign = b("smartAlign", d.smartAlign),
                snapGrid = b("snapGrid", d.snapGrid),
                snapObjects = b("snapObjects", d.snapObjects),
                snapRotate = b("snapRotate", d.snapRotate),
                rulerUnit = s("rulerUnit", d.rulerUnit, listOf("cm", "in")),
                rulerScale = f("rulerScale", d.rulerScale).takeIf { it > 0f } ?: d.rulerScale,
                easternDigits = b("easternDigits", d.easternDigits),
                tapeColor = s("tapeColor", d.tapeColor),
                tapePattern = s("tapePattern", d.tapePattern, PenDefaults.tapePatterns),
                tapeWidth = f("tapeWidth", d.tapeWidth),
                tapeStraight = b("tapeStraight", d.tapeStraight),
                laserTrail = b("laserTrail", d.laserTrail),
                laserColor = s("laserColor", d.laserColor),
                laserFadeMs = i("laserFadeMs", d.laserFadeMs).takeIf { it in listOf(1000, 1500, 3000) } ?: d.laserFadeMs,
                zoomMagnification = f("zoomMagnification", d.zoomMagnification).coerceIn(2f, 6f),
                zoomAutoAdvance = b("zoomAutoAdvance", d.zoomAutoAdvance),
                hoverPreview = b("hoverPreview", d.hoverPreview),
                sideButtonHold = s("sideButtonHold", d.sideButtonHold, listOf("eraser", "lasso", "highlighter", "nothing")),
                sideButtonClick = s("sideButtonClick", d.sideButtonClick, listOf("lasso", "previous", "palette", "nothing")),
                nibAngle = f("nibAngle", d.nibAngle).coerceIn(0f, 90f),
                nibRatio = f("nibRatio", d.nibRatio).coerceIn(1f, 20f),
                watercolorWetness = f("watercolorWetness", d.watercolorWetness).coerceIn(0f, 1f),
                watercolorTexture = b("watercolorTexture", d.watercolorTexture),
                circleToSelect = b("circleToSelect", d.circleToSelect),
                circleTipsShown = i("circleTipsShown", d.circleTipsShown).coerceAtLeast(0),
                typingStartsTextBox = b("typingStartsTextBox", d.typingStartsTextBox),
                // Older versions stored `mono` and `caveat` (UI-27): read through the core's font names.
                textFont = m["textFont"]?.let(org.inkstead.app.ink.FontNames::of)
                    ?.takeIf { it in listOf("system", "serif", "monospace", "inkstead", "handwriting", "naskh", "sans-arabic") }
                    ?: d.textFont,
                textSize = f("textSize", d.textSize).coerceIn(8f, 96f),
                textColor = s("textColor", d.textColor),
                markdownShortcuts = b("markdownShortcuts", d.markdownShortcuts),
                imageOriginal = b("imageOriginal", d.imageOriginal),
                stripLocation = b("stripLocation", d.stripLocation),
                playAnimations = b("playAnimations", d.playAnimations),
                lockImages = b("lockImages", d.lockImages),
                followLinksWithPen = b("followLinksWithPen", d.followLinksWithPen),
                pushSpaceToNext = b("pushSpaceToNext", d.pushSpaceToNext),
                reflowDirection = s("reflowDirection", d.reflowDirection, listOf("auto", "ltr", "rtl")),
                outlineLevels = i("outlineLevels", d.outlineLevels).coerceIn(1, 6),
                showMinimap = b("showMinimap", d.showMinimap),
                newLayerAbove = b("newLayerAbove", d.newLayerAbove),
            )
        }

        /** "ink,highlights;color=#...;layer=l-1" style, readable in a preferences dump. */
        fun encodeFilter(f: EraseFilter): String {
            val kinds = listOfNotNull("ink".takeIf { f.ink }, "highlights".takeIf { f.highlights }, "shapes".takeIf { f.shapes }, "tape".takeIf { f.tape })
            return buildList {
                add(kinds.joinToString(","))
                f.color?.let { add("color=$it") }
                f.layer?.let { add("layer=$it") }
            }.joinToString(";")
        }

        fun decodeFilter(text: String): EraseFilter {
            val parts = text.split(';')
            val kinds = parts.firstOrNull().orEmpty().split(',').toSet()
            val values = parts.drop(1).mapNotNull { p -> p.split('=', limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }.toMap()
            return EraseFilter(
                ink = "ink" in kinds,
                highlights = "highlights" in kinds,
                shapes = "shapes" in kinds,
                tape = "tape" in kinds,
                color = values["color"]?.takeIf { it.isNotEmpty() },
                layer = values["layer"]?.takeIf { it.isNotEmpty() },
            )
        }

        fun encodeKinds(k: SelectKinds): String = listOfNotNull(
            "ink".takeIf { k.ink }, "highlights".takeIf { k.highlights }, "shapes".takeIf { k.shapes }, "tape".takeIf { k.tape },
            "images".takeIf { k.images }, "text".takeIf { k.text }, "stickers".takeIf { k.stickers },
        ).joinToString(",")

        fun decodeKinds(text: String): SelectKinds {
            val s = text.split(',').toSet()
            return SelectKinds("ink" in s, "highlights" in s, "shapes" in s, "tape" in s, "images" in s, "text" in s, "stickers" in s)
        }
    }
}

/** Inches where the country measures in inches (the US), centimetres elsewhere, as on iPad (PEN-21). */
fun defaultRulerUnit(country: String = java.util.Locale.getDefault().country): String =
    if (country == "US") "in" else "cm"
