// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.math.FeatureKind
import org.inkstead.app.math.GraphCurve
import org.inkstead.app.math.GraphFeature
import org.inkstead.app.math.GraphPlot
import org.inkstead.app.math.MathAbilities
import org.inkstead.app.math.MathAnswer
import org.inkstead.app.math.MathCandidate
import org.inkstead.app.math.MathFailure
import org.inkstead.app.math.MathRecognition
import org.inkstead.app.math.MathSettings
import org.inkstead.app.math.MathSolution
import org.inkstead.app.math.MathSupport
import org.inkstead.app.recognize.HandwritingReaders
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchSupport
import org.inkstead.app.search.SourceHit
import org.inkstead.app.search.SourceResults
import org.inkstead.app.search.SourceSearch
import org.inkstead.core.InkLibrary
import org.inkstead.core.GraphFeatureKind as FfiFeatureKind
import org.inkstead.core.HitSource as FfiHitSource
import org.inkstead.core.ItemKind as FfiItemKind
import org.inkstead.core.MathException
import org.inkstead.core.MathSettings as FfiMathSettings
import org.inkstead.core.SearchResults as FfiSearchResults
import org.inkstead.core.graphFeatures
import org.inkstead.core.graphObjectJson as ffiGraphObjectJson
import org.inkstead.core.graphParameters
import org.inkstead.core.graphPlot
import org.inkstead.core.graphTrace
import org.inkstead.core.mathAbilities
import org.inkstead.core.mathDisplayText
import org.inkstead.core.mathEngineAvailable
import org.inkstead.core.mathEvaluate
import org.inkstead.core.mathFormatNumber
import org.inkstead.core.mathLatex
import org.inkstead.core.mathObjectJson as ffiMathObjectJson
import org.inkstead.core.mathSolve

/**
 * The M5 search of the bindings (AUD-14) adapted to [SearchSupport]. Compiled only when the
 * bindings have it; SearchMathBridge loads it by name.
 */
object NativeSourceSearch : SearchSupport {
    override fun search(library: InkLibraryHandle): SourceSearch? = (library as? NativeLibrary)?.let { NativeLibrarySearch(it.lib) }
}

private class NativeLibrarySearch(private val lib: InkLibrary) : SourceSearch {
    override fun searchAll(query: String, limit: Int): SourceResults = lib.searchAll(query, limit.coerceAtLeast(1).toUInt()).toApp()

    override fun searchIn(path: String, query: String, limit: Int): SourceResults =
        lib.searchIn(path, query, limit.coerceAtLeast(1).toUInt()).toApp()

    override fun refreshSearchSources(path: String) = lib.refreshSearchSources(path)

    override fun pendingPages(): Int = lib.searchPendingPages().toInt()
}

private fun FfiSearchResults.toApp() = SourceResults(
    hits = hits.map { h ->
        SourceHit(
            path = h.path,
            title = h.title,
            kind = when (h.kind) {
                FfiItemKind.FOLDER -> ItemKind.Folder
                FfiItemKind.NOTEBOOK -> ItemKind.Notebook
                FfiItemKind.NOTE -> ItemKind.Note
                FfiItemKind.FILE -> ItemKind.File
            },
            source = when (h.source) {
                FfiHitSource.TITLE -> HitSource.Title
                FfiHitSource.TEXT -> HitSource.Text
                FfiHitSource.HANDWRITING -> HitSource.Handwriting
                FfiHitSource.SCAN -> HitSource.Scan
                FfiHitSource.PDF -> HitSource.Pdf
                FfiHitSource.TRANSCRIPT -> HitSource.Transcript
            },
            snippet = h.snippet,
            line = h.line.toInt(),
            page = h.page?.toInt(),
            pageId = h.pageId,
            target = h.target,
            atMs = h.atMs,
            endMs = h.endMs,
            speaker = h.speaker,
            boxes = h.boxes.map { it.toApp() },
            likely = h.likely,
        )
    },
    pendingPages = pendingPages.toInt(),
)

/**
 * The M5 math and graphs of the bindings (AUD-18, AUD-19) adapted to [MathSupport]. [recognize]
 * uses the core's math model when it is downloaded; otherwise it hands the handwriting recognizer
 * (HandwritingReaders; none until the core engine comes, AUD-12) to the core, which reads the
 * strokes as text and turns the words into a formula, as Vision does on the iPad. With neither it
 * returns null.
 */
object NativeMath : MathSupport {
    override val hasMathModel: Boolean get() = mathEngineAvailable()

    private fun MathSettings.ffi() = FfiMathSettings(decimals.coerceIn(0, 12).toUInt(), degrees, separator)

    private inline fun <T> call(block: () -> T): T =
        try {
            block()
        } catch (e: MathException.Failed) {
            throw MathFailure(e.code, e.detail)
        }

    override fun evaluate(formula: String, settings: MathSettings): MathAnswer = call {
        mathEvaluate(formula, settings.ffi()).let { MathAnswer(it.value, it.text, it.latex) }
    }

    override fun solve(formula: String, settings: MathSettings, from: Double, to: Double): MathSolution = call {
        mathSolve(formula, settings.ffi(), from, to).let { MathSolution(it.variable, it.values, it.texts, it.exact) }
    }

    override fun latex(formula: String, settings: MathSettings): String = call { mathLatex(formula, settings.ffi()) }

    override fun displayText(formula: String, settings: MathSettings): String = call { mathDisplayText(formula, settings.ffi()) }

    override fun abilities(formula: String, settings: MathSettings): MathAbilities = call {
        mathAbilities(formula, settings.ffi()).let { MathAbilities(it.evaluate, it.solve, it.graph, it.unknowns) }
    }

    override fun formatNumber(value: Double, settings: MathSettings): String = mathFormatNumber(value, settings.ffi())

    override fun mathObjectJson(latex: String, x: Float, y: Float, fromStrokes: List<String>): String =
        ffiMathObjectJson(latex, x.toDouble(), y.toDouble(), fromStrokes)

    override fun plot(objectJson: String, widthPx: Int, heightPx: Int, settings: MathSettings): GraphPlot {
        val p = graphPlot(objectJson, widthPx.coerceIn(1, 4096).toUInt(), heightPx.coerceIn(1, 4096).toUInt(), settings.ffi())
        return GraphPlot(
            p.xmin, p.xmax, p.ymin, p.ymax, p.xTicks, p.yTicks,
            p.curves.map { c -> GraphCurve(c.segments.map { it.toDoubleArray() }, c.points.toDoubleArray(), c.color, c.style, c.error, c.label) },
        )
    }

    override fun features(objectJson: String, settings: MathSettings): List<GraphFeature> =
        graphFeatures(objectJson, settings.ffi()).map { f ->
            GraphFeature(
                kind = when (f.kind) {
                    FfiFeatureKind.ZERO -> FeatureKind.Zero
                    FfiFeatureKind.MINIMUM -> FeatureKind.Minimum
                    FfiFeatureKind.MAXIMUM -> FeatureKind.Maximum
                    FfiFeatureKind.INTERSECTION -> FeatureKind.Intersection
                },
                x = f.x,
                y = f.y,
                series = f.series.toInt(),
                other = f.other?.toInt(),
            )
        }

    override fun trace(objectJson: String, series: Int, x: Double, y: Double, settings: MathSettings): org.inkstead.app.math.GraphPoint? =
        graphTrace(objectJson, series.coerceAtLeast(0).toUInt(), x, y, settings.ffi())?.let { org.inkstead.app.math.GraphPoint(it.x, it.y) }

    override fun graphObjectJson(exprs: List<String>, x: Float, y: Float, settings: MathSettings): String =
        ffiGraphObjectJson(exprs, x.toDouble(), y.toDouble(), settings.ffi())

    override fun parameters(exprs: List<String>, settings: MathSettings): List<String> = graphParameters(exprs, settings.ffi())

    /** With a handwriting recognizer (none yet, AUD-12), or with the downloaded math model. */
    override val canRecognize: Boolean get() = HandwritingReaders.platform != null || mathEngineAvailable()

    override fun recognize(page: InkPageHandle, ids: List<String>, settings: MathSettings): MathRecognition? {
        val inkPage = (page as? NativePage)?.page ?: return null
        // The core's math model reads the strokes itself when it is installed.
        inkPage.recognizeMathWithModel(ids, settings.ffi())?.let { r ->
            return MathRecognition(r.candidates.map { MathCandidate(it.latex, it.conf) }, r.engine, r.fromText)
        }
        val reader = HandwritingReaders.platform ?: return null
        val r = inkPage.recognizeMath(ids, ReaderAdapter(reader), recognizeSettings(), settings.ffi())
        return MathRecognition(r.candidates.map { MathCandidate(it.latex, it.conf) }, r.engine, r.fromText)
    }
}
