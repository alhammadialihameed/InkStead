// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.graphics.Bitmap
import android.util.Size
import org.readium.r2.shared.publication.services.coverFitting
import org.readium.r2.shared.util.asset.AssetRetriever
import org.readium.r2.shared.util.http.DefaultHttpClient
import org.readium.r2.streamer.PublicationOpener
import org.readium.r2.streamer.parser.DefaultPublicationParser
import java.io.File

/** EPUB covers for the library grid, read with Readium (DOC-14). */
object EpubCovers {
    suspend fun cover(context: Context, file: File, targetPx: Int): Bitmap? = runCatching {
        val http = DefaultHttpClient()
        val assets = AssetRetriever(context.contentResolver, http)
        val parser = DefaultPublicationParser(context, http, assets, pdfFactory = null)
        val asset = assets.retrieve(file).getOrNull() ?: return null
        val publication = PublicationOpener(parser).open(asset, allowUserInteraction = false).getOrNull() ?: return null
        try {
            publication.coverFitting(Size(targetPx * 3 / 4, targetPx))
        } finally {
            publication.close()
        }
    }.getOrNull()
}
