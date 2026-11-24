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

/** Where the titles go: AppSearch in the app, a fake in the tests. Each call returns the ids it handled. */
interface TitleIndex {
    fun remove(ids: List<String>): Set<String>

    fun put(entries: List<SystemSearchEntry>): Set<String>
}

/** What this run put in the index, and bringing it in line with the core's list; pure, so the JVM tests run it. */
class SystemSearchSync(private val batch: Int = 200) {
    private val indexed = HashMap<String, SystemSearchEntry>()

    val indexedIds: Set<String> get() = indexed.keys.toSet()

    /**
     * What the index holds already, read when it opens: the next [apply] sends only what changed
     * since, and removes what is gone, instead of rebuilding every title at each start.
     */
    fun seed(stored: List<SystemSearchEntry>) {
        indexed.clear()
        stored.forEach { indexed[it.id] = it }
    }

    companion object {
        /** The namespaces in the index that belong to another library (one opened before). */
        fun staleNamespaces(found: Set<String>, current: String): List<String> = found.filter { it != current }.sorted()
    }

    /**
     * Brings [index] in line with [listed]. A failed listing (a core error) changes nothing: an error
     * must not empty the index. An id is forgotten only once the index reports it removed, so a
     * title that must leave (an encrypted note, a locked notebook, the setting off) is removed again
     * on the retry. Returns false when something failed and a retry is due.
     */
    fun apply(listed: Result<List<SystemSearchEntry>>, index: TitleIndex): Boolean {
        val now = listed.getOrNull() ?: return false
        val plan = SystemSearchPlan.make(indexed, now)
        var ok = true
        if (plan.remove.isNotEmpty()) {
            val removed = runCatching { index.remove(plan.remove) }.getOrDefault(emptySet())
            removed.forEach { indexed.remove(it) }
            if (!removed.containsAll(plan.remove)) ok = false
        }
        for (chunk in plan.index.chunked(batch)) {
            val put = runCatching { index.put(chunk) }.getOrDefault(emptySet())
            chunk.filter { it.id in put }.forEach { indexed[it.id] = it }
            if (put.size < chunk.size) ok = false
        }
        return ok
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
    /** A failed removal, addition or listing is tried again this much later. */
    private const val RETRY_SECONDS = 30L

    private val worker = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "inkstead-system-search").apply { priority = Thread.MIN_PRIORITY }
    }
    private val sync = SystemSearchSync(BATCH)
    private var session: AppSearchSession? = null
    private var namespace = ""
    private var pending: ScheduledFuture<*>? = null
    private var context: Context? = null

    @Volatile private var started = false

    fun attach(context: Context, repository: InkRepository) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || started) return
        started = true
        this.context = context.applicationContext
        // Until the first full pass there is no session, and a change refreshes nothing.
        repository.addChangeListener { schedule(repository, 2) }
        // #258: reading every title of the library waits until the library is on screen.
        StartupGate.later("launch: system search titles") { worker.execute { refresh(repository) } }
    }

    /** "Titles in system search" for the open library (Q-ORG-10). */
    fun isOn(repository: InkRepository): Boolean = repository.knowledge.systemSearchOn()

    /** Off removes the library's titles from system search; on puts them back. */
    fun setOn(repository: InkRepository, on: Boolean) {
        repository.knowledge.setSystemSearchOn(on)
        schedule(repository, 0)
    }

    private fun schedule(repository: InkRepository, seconds: Long) {
        if (!started) return
        synchronized(this) {
            pending?.cancel(false)
            pending = worker.schedule({ refresh(repository) }, seconds, TimeUnit.SECONDS)
        }
    }

    /**
     * Opens the index and reads what it holds. Another library's titles are removed; this
     * library's seed the sync, so the first pass removes what must go (deleted, encrypted, locked,
     * the setting off) and sends only what changed. Nothing is added before that removal succeeded.
     */
    private fun open(context: Context, repository: InkRepository): AppSearchSession {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) error("no AppSearch before Android 12")
        val s = PlatformStorage.createSearchSessionAsync(PlatformStorage.SearchContext.Builder(context, DATABASE).build()).get()
        val title = AppSearchSchema.StringPropertyConfig.Builder("title")
            .setCardinality(AppSearchSchema.PropertyConfig.CARDINALITY_REQUIRED)
            .setIndexingType(AppSearchSchema.StringPropertyConfig.INDEXING_TYPE_PREFIXES)
            .setTokenizerType(AppSearchSchema.StringPropertyConfig.TOKENIZER_TYPE_PLAIN)
            .build()
        fun plain(name: String) = AppSearchSchema.StringPropertyConfig.Builder(name)
            .setCardinality(AppSearchSchema.PropertyConfig.CARDINALITY_OPTIONAL)
            .build()
        val schema = AppSearchSchema.Builder(SCHEMA).addProperty(title).addProperty(plain("url"))
            .addProperty(plain("path")).addProperty(plain("kind")).build()
        s.setSchemaAsync(
            SetSchemaRequest.Builder().addSchemas(schema).setSchemaTypeDisplayedBySystem(SCHEMA, true).setForceOverride(true).build(),
        ).get()
        namespace = repository.knowledge.systemSearchLibraryId()
        // What the last run left: another library's titles go; this library's are the start for
        // the first pass, which then sends only what changed since (#258 follow-up).
        val stored = stored(s)
        for (ns in SystemSearchSync.staleNamespaces(stored.map { it.namespace }.toSet(), namespace)) {
            s.removeAsync("", SearchSpec.Builder().addFilterSchemas(SCHEMA).addFilterNamespaces(ns).build()).get()
        }
        sync.seed(stored.filter { it.namespace == namespace }.map { it.entry })
        return s
    }

    private class Stored(val namespace: String, val entry: SystemSearchEntry)

    /** Every title the index holds, read page by page. */
    private fun stored(session: AppSearchSession): List<Stored> {
        val results = session.search("", SearchSpec.Builder().addFilterSchemas(SCHEMA).setResultCountPerPage(500).build())
        val out = ArrayList<Stored>()
        try {
            while (true) {
                val page = results.nextPageAsync.get()
                if (page.isEmpty()) break
                for (r in page) {
                    val d = r.genericDocument
                    out += Stored(
                        d.namespace,
                        SystemSearchEntry(
                            id = d.id,
                            path = d.getPropertyString("path").orEmpty(),
                            title = d.getPropertyString("title").orEmpty(),
                            notebook = d.getPropertyString("kind") == "notebook",
                            modifiedMs = d.creationTimestampMillis,
                        ),
                    )
                }
            }
        } finally {
            results.close()
        }
        return out
    }

    private fun refresh(repository: InkRepository) {
        val s = session ?: runCatching { open(context ?: return, repository) }.getOrNull()?.also { session = it }
        val ok = s != null && sync.apply(runCatching { repository.knowledge.systemSearchItems() }, AppSearchIndex(s, namespace))
        if (ok) {
            runCatching { s?.requestFlushAsync()?.get() }
        } else {
            schedule(repository, RETRY_SECONDS)
        }
    }

    /** AppSearch as [SystemSearchSync] uses it: the ids each batch handled, from its batch result. */
    private class AppSearchIndex(private val session: AppSearchSession, private val namespace: String) : TitleIndex {
        override fun remove(ids: List<String>): Set<String> =
            session.removeAsync(RemoveByDocumentIdRequest.Builder(namespace).addIds(ids).build()).get().successes.keys

        override fun put(entries: List<SystemSearchEntry>): Set<String> {
            val docs = entries.map { e ->
                GenericDocument.Builder<GenericDocument.Builder<*>>(namespace, e.id, SCHEMA)
                    .setPropertyString("title", e.title)
                    .setPropertyString("url", SystemSearchPlan.link(e))
                    .setPropertyString("path", e.path)
                    .setPropertyString("kind", if (e.notebook) "notebook" else "note")
                    .setCreationTimestampMillis(e.modifiedMs)
                    .build()
            }
            return session.putAsync(PutDocumentsRequest.Builder().addGenericDocuments(docs).build()).get().successes.keys
        }
    }
}
