// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import android.content.Context
import android.os.Build
import androidx.appsearch.app.AppSearchSchema
import androidx.appsearch.app.AppSearchSession
import androidx.appsearch.app.GenericDocument
import androidx.appsearch.app.PutDocumentsRequest
import androidx.appsearch.app.RemoveByDocumentIdRequest
import androidx.appsearch.app.SearchSpec
import androidx.appsearch.app.SetSchemaRequest
import androidx.appsearch.platformstorage.PlatformStorage
import java.net.URLEncoder
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.perf.StartupGate

// Titles in system search (ORG-08, Q-ORG-10): note and notebook titles go into the device's
// AppSearch index, shown by system search (Android 12 and later), so a note can be found from the
// home screen. The core says which titles may go in: titles only, never content; never an
// encrypted note, anything in an encrypted folder, or an encrypted or locked notebook; nothing
// while "Titles in system search" is off.
//
// Privacy: AppSearch keeps the titles on the device; the note's text is never handed over.

/** A note or notebook as system search sees it. [id] is `<library id>:<path>`. */
data class SystemSearchEntry(
    val id: String,
    val path: String,
    val title: String,
    val notebook: Boolean,
    val modifiedMs: Long,
)

/** What to add and remove so the index matches the core's list; pure, so the JVM tests run it. */
data class SystemSearchPlan(val index: List<SystemSearchEntry> = emptyList(), val remove: List<String> = emptyList()) {
    companion object {
        /** [indexed] is what this run put in, by id. */
        fun make(indexed: Map<String, SystemSearchEntry>, now: List<SystemSearchEntry>): SystemSearchPlan {
            val ids = now.mapTo(HashSet()) { it.id }
            return SystemSearchPlan(
                index = now.filter { indexed[it.id] != it },
                remove = indexed.keys.filter { it !in ids }.sorted(),
            )
        }

        /** The link that opens [entry]'s note in the app (KnowledgeRoutes, `assistant/open`). */
        fun link(entry: SystemSearchEntry): String =
            "inkstead://assistant/open?path=" + URLEncoder.encode(entry.path, "UTF-8").replace("+", "%20")
    }
}

/**
 * Keeps the open library's titles in AppSearch: all of them when the library opens, then what
 * changed, two seconds after the last change. Below Android 12 there is no system index to fill.
 */
object SystemSearchKeeper {
    private const val DATABASE = "inkstead-titles"
    private const val SCHEMA = "NoteTitle"
    private const val BATCH = 200

    private val worker = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "inkstead-system-search").apply { priority = Thread.MIN_PRIORITY }
    }
    private val indexed = HashMap<String, SystemSearchEntry>()
    private var session: AppSearchSession? = null
    private var namespace = ""
    private var pending: ScheduledFuture<*>? = null

    @Volatile private var started = false

    fun attach(context: Context, repository: InkRepository) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || started) return
        started = true
        val app = context.applicationContext
        // Until the first full pass there is no session, and a change refreshes nothing.
        repository.addChangeListener { schedule(repository, 2) }
        // #258: reading every title of the library waits until the library is on screen.
        StartupGate.later("launch: system search titles") {
            worker.execute {
                runCatching { open(app, repository) }
                refresh(repository)
            }
        }
    }

    private fun schedule(repository: InkRepository, seconds: Long) {
        synchronized(this) {
            pending?.cancel(false)
            pending = worker.schedule({ refresh(repository) }, seconds, TimeUnit.SECONDS)
        }
    }

    /** Opens the index and starts this library from nothing (also another library's entries). */
    private fun open(context: Context, repository: InkRepository) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val s = PlatformStorage.createSearchSessionAsync(PlatformStorage.SearchContext.Builder(context, DATABASE).build()).get()
        val title = AppSearchSchema.StringPropertyConfig.Builder("title")
            .setCardinality(AppSearchSchema.PropertyConfig.CARDINALITY_REQUIRED)
            .setIndexingType(AppSearchSchema.StringPropertyConfig.INDEXING_TYPE_PREFIXES)
            .setTokenizerType(AppSearchSchema.StringPropertyConfig.TOKENIZER_TYPE_PLAIN)
            .build()
        val url = AppSearchSchema.StringPropertyConfig.Builder("url")
            .setCardinality(AppSearchSchema.PropertyConfig.CARDINALITY_OPTIONAL)
            .build()
        val schema = AppSearchSchema.Builder(SCHEMA).addProperty(title).addProperty(url).build()
        s.setSchemaAsync(
            SetSchemaRequest.Builder().addSchemas(schema).setSchemaTypeDisplayedBySystem(SCHEMA, true).setForceOverride(true).build(),
        ).get()
        // Nothing from an earlier run or another library stays behind.
        s.removeAsync("", SearchSpec.Builder().addFilterSchemas(SCHEMA).build()).get()
        namespace = runCatching { repository.knowledge.systemSearchLibraryId() }.getOrDefault("")
        session = s
    }

    private fun refresh(repository: InkRepository) {
        val s = session ?: return
        val now = runCatching { repository.knowledge.systemSearchItems() }.getOrNull() ?: return
        val plan = SystemSearchPlan.make(indexed, now)
        runCatching {
            if (plan.remove.isNotEmpty()) {
                s.removeAsync(RemoveByDocumentIdRequest.Builder(namespace).addIds(plan.remove).build()).get()
                plan.remove.forEach { indexed.remove(it) }
            }
            for (batch in plan.index.chunked(BATCH)) {
                val docs = batch.map { e ->
                    GenericDocument.Builder<GenericDocument.Builder<*>>(namespace, e.id, SCHEMA)
                        .setPropertyString("title", e.title)
                        .setPropertyString("url", SystemSearchPlan.link(e))
                        .setCreationTimestampMillis(e.modifiedMs)
                        .build()
                }
                s.putAsync(PutDocumentsRequest.Builder().addGenericDocuments(docs).build()).get()
                batch.forEach { indexed[it.id] = it }
            }
            s.requestFlushAsync().get()
        }
    }
}
