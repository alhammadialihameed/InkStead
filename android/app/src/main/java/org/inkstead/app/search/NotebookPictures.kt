// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.library.ItemKind
import java.io.File

// Pictures on notebook pages (a scan saved as notebook pages, a photo, a picture that came through
// sync) read for search, without Android imports so it is tested on the JVM. The core keeps what
// was read next to the picture (`Name.ink/assets/<file>.ocr.json`) and search finds it as a Scan
// hit; this decides which pictures still need reading, how many pages that is, and where a hit's
// words sit on the page.

/** A picture on a notebook page: [page] from 0, [rect] where it sits in pt, [turned] when rotated. */
data class PagePicture(val pageId: String, val page: Int, val src: String, val rect: InkRect, val turned: Boolean = false)

/** The pictures of one notebook still to read, in page order, each once. */
data class PicturesToRead(val pictures: List<PagePicture>) {
    /** The pages these pictures are on, for search's "N pages are still being recognized". */
    val pages: Int get() = pictures.map { it.pageId }.distinct().size

    companion object {
        val None = PicturesToRead(emptyList())
    }
}

object NotebookPictures {
    const val OCR_SUFFIX = ".ocr.json"

    /** Picture files a text reader can take. SVG and `.inkj` assets are vector art, not pictures. */
    private val PICTURE_EXTENSIONS = setOf("jpg", "jpeg", "png", "webp", "heic", "heif", "gif", "bmp")

    /** True for `assets/<file>` with a picture's extension. */
    fun isPicture(src: String): Boolean {
        if (!src.startsWith("assets/")) return false
        val name = src.removePrefix("assets/")
        if (name.isEmpty() || '/' in name) return false
        return name.substringAfterLast('.', "").lowercase() in PICTURE_EXTENSIONS
    }

    /** The pictures among the file names of `assets/` that have no `.ocr.json` yet, as `assets/<file>`. */
    fun unread(names: Collection<String>): Set<String> {
        val all = names.toSet()
        return names.filter { isPicture("assets/$it") && "$it$OCR_SUFFIX" !in all }.map { "assets/$it" }.toSet()
    }

    /** The page ids of `book.json` in order, deleted pages left out. */
    fun pageOrder(bookJson: String): List<String> {
        val pages = Json.obj(bookJson)["pages"] as? List<*> ?: return emptyList()
        return pages.mapNotNull { it as? Map<*, *> }
            .filter { it["deletedAt"] == null }
            .mapNotNull { p -> (p["id"] as? String)?.let { it to (p["order"] as? String).orEmpty() } }
            .sortedWith(compareBy({ it.second }, { it.first }))
            .map { it.first }
    }

    private val groupRegex = Regex("""<g\b([^>]*)>(.*?)</g>""", RegexOption.DOT_MATCHES_ALL)
    private val imageRegex = Regex("""<image\b([^>]*)/?>""")
    private val attrRegex = Regex("""([a-zA-Z:-]+)\s*=\s*"([^"]*)"""")

    /** The pictures in a page's SVG preview (`<page-id>.svg`), which the core writes on every save. */
    fun inSvg(svg: String, pageId: String, page: Int): List<PagePicture> {
        val out = ArrayList<PagePicture>()
        for (g in groupRegex.findAll(svg)) {
            val turned = "rotate(" in g.groupValues[1]
            for (m in imageRegex.findAll(g.groupValues[2])) {
                val a = attrRegex.findAll(m.groupValues[1]).associate { it.groupValues[1] to unescape(it.groupValues[2]) }
                val src = a["href"] ?: a["xlink:href"] ?: continue
                if (!isPicture(src)) continue
                fun f(name: String) = a[name]?.toFloatOrNull() ?: 0f
                out += PagePicture(pageId, page, src, InkRect(f("x"), f("y"), f("width"), f("height")), turned)
            }
        }
        return out
    }

    /** The pictures among a page's objects, for a page without an up-to-date preview. */
    fun inObjects(objects: List<CanvasObject>, pageId: String, page: Int): List<PagePicture> =
        objects.filter { it.kind == ObjectKind.Image }.mapNotNull { o ->
            val src = Json.obj(o.json)["src"] as? String ?: return@mapNotNull null
            if (!isPicture(src)) return@mapNotNull null
            PagePicture(pageId, page, src, InkRect(o.x, o.y, o.w, o.h), o.rot != 0f)
        }

    /** The [unread] pictures that are on a page, each once (the first page it is on), in page order. */
    fun toRead(pictures: List<PagePicture>, unread: Set<String>): PicturesToRead =
        PicturesToRead(pictures.filter { it.src in unread }.sortedBy { it.page }.distinctBy { it.src })

    /**
     * A word's box on the picture (in the picture's pixels, as the core stores it) as a box on the
     * page in pt. Null for a turned picture or a picture of unknown size: the word is not boxed then.
     */
    fun toPage(box: InkRect, picture: PagePicture, imageWidth: Float, imageHeight: Float): InkRect? {
        if (picture.turned || imageWidth <= 0f || imageHeight <= 0f) return null
        // The preview draws the picture "xMidYMid meet" in its box: scaled to fit, centred.
        val k = minOf(picture.rect.width / imageWidth, picture.rect.height / imageHeight)
        if (k <= 0f) return null
        val ox = picture.rect.x + (picture.rect.width - imageWidth * k) / 2
        val oy = picture.rect.y + (picture.rect.height - imageHeight * k) / 2
        return InkRect(ox + box.x * k, oy + box.y * k, box.width * k, box.height * k)
    }

    /**
     * Scan hits on notebook pictures (`assets/<file>`, without a page from the core) given the page
     * the picture is on and the words' boxes on that page, so they open there and are boxed.
     * [placesOf] gives a notebook's pictures by source, and the picture's size in pixels.
     */
    fun place(hits: List<SourceHit>, placesOf: (notebookPath: String) -> NotebookPlaces?): List<SourceHit> {
        val cache = HashMap<String, NotebookPlaces?>()
        return hits.map { hit ->
            if (hit.source != HitSource.Scan || hit.kind != ItemKind.Notebook || hit.pageId != null) return@map hit
            val src = hit.target?.takeIf { it.startsWith("assets/") } ?: return@map hit
            val places = cache.getOrPut(hit.path) { placesOf(hit.path) } ?: return@map hit
            val picture = places.pictures[src] ?: return@map hit
            val size = places.sizes(src)
            val boxes = if (size == null) emptyList() else hit.boxes.mapNotNull { toPage(it, picture, size.first, size.second) }
            hit.copy(page = picture.page, pageId = picture.pageId, boxes = boxes)
        }
    }

    private fun unescape(s: String) = s.replace("&quot;", "\"").replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
}

/** Where a notebook's pictures are: by source, and each picture's size in pixels when it was read. */
class NotebookPlaces(val pictures: Map<String, PagePicture>, val sizes: (String) -> Pair<Float, Float>?)

/**
 * Reads a notebook's pictures from its folder (`Name.ink/`): the page order from `book.json`, the
 * pictures from each page's SVG preview, and from the page's objects ([objectsOf], through the
 * core) where the preview is missing or older than the page. Reads files: not on the main thread.
 */
object NotebookPictureFiles {
    fun unread(dir: File): Set<String> = NotebookPictures.unread(File(dir, "assets").list()?.toList().orEmpty())

    fun pictures(dir: File, objectsOf: ((pageId: String) -> List<CanvasObject>?)? = null): List<PagePicture> {
        val book = File(dir, "book.json").takeIf { it.isFile }?.readText() ?: return emptyList()
        return NotebookPictures.pageOrder(book).flatMapIndexed { i, id ->
            val svg = File(dir, "$id.svg")
            val page = File(dir, "$id.inkj")
            val fresh = svg.isFile && (!page.isFile || svg.lastModified() >= page.lastModified())
            val fromObjects = if (fresh) null else objectsOf?.invoke(id)?.let { NotebookPictures.inObjects(it, id, i) }
            fromObjects ?: if (svg.isFile) NotebookPictures.inSvg(svg.readText(), id, i) else emptyList()
        }
    }

    /** The pictures of the notebook in [dir] still to read; empty without unread pictures, so a notebook costs one listing. */
    fun toRead(dir: File, objectsOf: ((pageId: String) -> List<CanvasObject>?)? = null): PicturesToRead {
        val unread = unread(dir)
        if (unread.isEmpty()) return PicturesToRead.None
        return NotebookPictures.toRead(pictures(dir, objectsOf), unread)
    }

    /** The size in pixels the picture [src] was read at, from its `.ocr.json`. */
    fun readSize(dir: File, src: String): Pair<Float, Float>? = runCatching {
        val ocr = Json.obj(File(dir, src + NotebookPictures.OCR_SUFFIX).readText())
        val page = (ocr["pages"] as? List<*>)?.firstOrNull() as? Map<*, *> ?: return null
        val w = (page["width"] as? Number)?.toFloat() ?: return null
        val h = (page["height"] as? Number)?.toFloat() ?: return null
        w to h
    }.getOrNull()

    /** Each picture at the first page it is on, with its size read from its `.ocr.json`. */
    fun places(dir: File): NotebookPlaces = NotebookPlaces(
        pictures(dir).groupBy { it.src }.mapValues { (_, list) -> list.minBy { it.page } },
    ) { src -> readSize(dir, src) }
}

/** Gives the Scan hits on notebook pictures their page and boxes ([NotebookPictures.place]), reading the notebooks' folders. */
fun SourceResults.placedOnPages(dirOf: (path: String) -> File?): SourceResults =
    if (hits.none { it.source == HitSource.Scan && it.kind == ItemKind.Notebook && it.pageId == null }) {
        this
    } else {
        copy(hits = NotebookPictures.place(hits) { path -> dirOf(path)?.let { runCatching { NotebookPictureFiles.places(it) }.getOrNull() } })
    }
