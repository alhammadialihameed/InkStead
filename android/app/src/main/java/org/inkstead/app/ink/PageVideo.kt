// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * A video on the page (PAG-27, docs/spec/tools/videos.md), read from the object's JSON: the file and its
 * first image in the notebook's assets, its length and title. The canvas API hands videos over as
 * objects of an unknown kind. Videos never play by themselves (UI-23).
 */
data class PageVideo(val id: String, val src: String, val poster: String?, val duration: Double, val title: String) {
    companion object {
        /** The largest video copied into a notebook: 500 MB (the core's `objects::video::MAX_BYTES`). */
        const val MAX_BYTES: Long = 500L * 1024 * 1024
        /** The width of a new frame, pt. */
        const val WIDTH = 320f

        fun of(o: CanvasObject): PageVideo? = if (o.kind != ObjectKind.Unknown) null else fromJson(o.id, o.json)

        fun fromJson(id: String, json: String): PageVideo? {
            val m = runCatching { Json.obj(json) }.getOrNull() ?: return null
            if (m["type"] != "video") return null
            return PageVideo(
                id = id,
                src = (m["src"] as? String).orEmpty(),
                poster = (m["poster"] as? String)?.takeIf { it.isNotEmpty() },
                duration = ((m["duration"] as? Number)?.toDouble() ?: 0.0).coerceAtLeast(0.0),
                title = (m["title"] as? String).orEmpty(),
            )
        }

        /** `0:07`, `12:14`, `1:02:03`: the core's `duration_label`. */
        fun label(seconds: Double): String {
            val total = if (seconds.isFinite()) Math.round(seconds.coerceAtLeast(0.0)) else 0L
            val h = total / 3600
            val m = total / 60 % 60
            val s = total % 60
            return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%d:%02d".format(m, s)
        }

        /** A new frame for a video of [width] × [height] px: 320 pt wide, the video's shape (16:9 when unknown). */
        fun frameSize(width: Int, height: Int): Pair<Float, Float> {
            val ratio = if (width > 0 && height > 0) height.toFloat() / width else 9f / 16f
            return WIDTH to (WIDTH * ratio).coerceIn(40f, 4 * WIDTH)
        }

        /** The JSON of a new video frame with its top left corner at ([x], [y]). */
        fun newJson(x: Float, y: Float, size: Pair<Float, Float>, src: String, poster: String?, duration: Double, title: String): String =
            Json.write(
                linkedMapOf(
                    "type" to "video", "x" to x, "y" to y, "w" to size.first, "h" to size.second, "rot" to 0,
                    "src" to src, "poster" to poster.orEmpty(), "duration" to duration, "title" to title,
                ),
            )
    }
}
