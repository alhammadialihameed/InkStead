// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.collab.CollabBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SourceHit
import org.inkstead.app.search.SourceResults
import org.inkstead.app.search.placedOnPages
import java.io.File

/**
 * Whether Search looks in the currently open library or across all registered libraries on this
 * device (Flow 5, `5:search`, `5:search-none`).
 */
enum class SearchLibraryScope {
    ThisLibrary,
    AllLibraries,
}

/** One registered library on this device that Search can query and switch to. */
data class RegisteredLibraryTarget(
    val id: String,
    val name: String,
    val path: String,
    val isOwnLibrary: Boolean,
    val isCurrent: Boolean,
    /** True when App Lock or library protection blocks reading this library right now. */
    val isLocked: Boolean = false,
)

/** A search hit tagged with the library it came from. */
data class ScopedSearchHit(
    val libraryId: String,
    val libraryName: String,
    val libraryPath: String,
    val isOwnLibrary: Boolean,
    val isCurrentLibrary: Boolean,
    val hit: SourceHit,
) {
    val key: String get() = "$libraryId|${hit.path}|${hit.source}|${hit.page}|${hit.snippet}"
}

/** One note, notebook or file in the search results, scoped to its library. */
data class ScopedSearchGroup(
    val libraryId: String,
    val libraryName: String,
    val libraryPath: String,
    val isOwnLibrary: Boolean,
    val isCurrentLibrary: Boolean,
    val path: String,
    val title: String,
    val kind: ItemKind,
    val hits: List<ScopedSearchHit>,
) {
    val key: String get() = "$libraryId|$path"

    companion object {
        /** Groups scoped hits by `(libraryId, path)`, preserving order of first appearance. */
        fun group(results: List<ScopedSearchHit>): List<ScopedSearchGroup> {
            val order = mutableListOf<String>()
            val map = linkedMapOf<String, MutableList<ScopedSearchHit>>()
            for (scoped in results) {
                val k = "${scoped.libraryId}|${scoped.hit.path}"
                if (k !in map) {
                    order.add(k)
                    map[k] = mutableListOf()
                }
                map.getValue(k).add(scoped)
            }
            return order.map { k ->
                val list = map.getValue(k)
                val first = list.first()
                ScopedSearchGroup(
                    libraryId = first.libraryId,
                    libraryName = first.libraryName,
                    libraryPath = first.libraryPath,
                    isOwnLibrary = first.isOwnLibrary,
                    isCurrentLibrary = first.isCurrentLibrary,
                    path = first.hit.path,
                    title = first.hit.title,
                    kind = first.hit.kind,
                    hits = list,
                )
            }
        }
    }
}

/** Aggregated result of a single-library or cross-library search pass. */
data class CrossLibrarySearchOutcome(
    val hits: List<ScopedSearchHit>,
    val pendingPages: Int,
    val searchedLibraryCount: Int,
    val skippedLockedLibraries: Int,
) {
    companion object {
        val Empty = CrossLibrarySearchOutcome(
            hits = emptyList(),
            pendingPages = 0,
            searchedLibraryCount = 0,
            skippedLockedLibraries = 0,
        )
    }
}

/**
 * Discovers registered libraries on this device and searches across them via the real
 * [InkLibraryHandle] layer, respecting App Lock for locked libraries.
 */
object CrossLibrarySearcher {
    /** Builds the list of all registered libraries on this device, current library first. */
    fun registeredTargets(
        repository: InkRepository,
        ownLibraryLabel: String,
        unlocked: Boolean,
    ): List<RegisteredLibraryTarget> {
        val currentAbs = File(repository.libraryRoot).absolutePath
        val ownAbs = File(repository.ownLibraryPath).absolutePath
        val seen = linkedSetOf(ownAbs)
        val ownTarget = RegisteredLibraryTarget(
            id = "own",
            name = ownLibraryLabel,
            path = ownAbs,
            isOwnLibrary = true,
            isCurrent = currentAbs == ownAbs,
            isLocked = !unlocked,
        )

        val sharedDir = repository.sharedLibrariesDir
        val shared = if (sharedDir != null) {
            runCatching { CollabBridge.support?.librariesIn(sharedDir.absolutePath) }.getOrNull().orEmpty()
        } else {
            emptyList()
        }

        val others = mutableListOf<RegisteredLibraryTarget>()
        for (ref in shared) {
            val abs = File(ref.path).absolutePath
            if (!seen.add(abs)) continue
            val fallbackName = File(ref.path).name.ifBlank { ref.id }
            others.add(
                RegisteredLibraryTarget(
                    id = ref.id.ifBlank { fallbackName },
                    name = ref.name.ifBlank { fallbackName },
                    path = abs,
                    isOwnLibrary = false,
                    isCurrent = abs == currentAbs,
                    isLocked = !unlocked,
                ),
            )
        }
        others.sortBy { it.name.lowercase(java.util.Locale.getDefault()) }

        val all = mutableListOf(ownTarget)
        all.addAll(others)
        val currentIdx = all.indexOfFirst { it.isCurrent }
        if (currentIdx > 0) {
            val current = all.removeAt(currentIdx)
            all.add(0, current)
        }
        return all
    }

    /**
     * Searches either the current library or all registered libraries via [openHandle], skipping
     * locked libraries so App Lock is respected.
     */
    fun search(
        targets: List<RegisteredLibraryTarget>,
        scope: SearchLibraryScope,
        rawQuery: String,
        limitPerLibrary: Int = 200,
        fileResolver: ((RegisteredLibraryTarget, String) -> File?)? = null,
        openHandle: (RegisteredLibraryTarget) -> InkLibraryHandle?,
    ): CrossLibrarySearchOutcome {
        val trimmed = rawQuery.trim()
        if (trimmed.isEmpty() || targets.isEmpty()) return CrossLibrarySearchOutcome.Empty

        val activeTargets = when (scope) {
            SearchLibraryScope.ThisLibrary -> listOfNotNull(targets.firstOrNull { it.isCurrent } ?: targets.firstOrNull())
            SearchLibraryScope.AllLibraries -> targets
        }

        val coreQuery = SearchSyntax.coreQuery(trimmed)
        val allHits = mutableListOf<ScopedSearchHit>()
        var pending = 0
        var searchedCount = 0
        var skippedLocked = 0

        for (target in activeTargets) {
            if (target.isLocked) {
                skippedLocked++
                continue
            }
            val handle = runCatching { openHandle(target) }.getOrNull() ?: continue
            searchedCount++

            val items = runCatching { handle.quickSwitch("", 500) }.getOrDefault(emptyList())
            val itemMeta = items.associateBy { it.path }
            val folderColors = items
                .filter { it.kind == ItemKind.Folder && !it.color.isNullOrEmpty() }
                .associate { it.path to it.color!! }

            val sourceResults = runCatching {
                if (coreQuery.isBlank() && SearchSyntax.hasClientFilters(trimmed)) {
                    val nonFolders = items.filter { it.kind != ItemKind.Folder }.take(limitPerLibrary)
                    SourceResults(
                        hits = nonFolders.map { SourceHit(it.path, it.name, it.kind, HitSource.Title, "") },
                        pendingPages = 0,
                    )
                } else {
                    val base = SearchMathBridge.search?.search(handle)?.searchAll(coreQuery, limitPerLibrary)
                        ?: SourceResults.fromTextHits(handle.search(coreQuery, limitPerLibrary))
                    if (fileResolver != null) {
                        base.placedOnPages { p -> fileResolver(target, p) }
                    } else {
                        base
                    }
                }
            }.getOrDefault(SourceResults.Empty)

            pending += sourceResults.pendingPages
            val filtered = sourceResults.hits.filter { hit ->
                SearchFilterMatcher.matches(
                    path = hit.path,
                    title = hit.title,
                    isTitleHit = hit.source == HitSource.Title,
                    item = itemMeta[hit.path],
                    folderColors = folderColors,
                    query = trimmed,
                )
            }
            for (hit in filtered) {
                allHits.add(
                    ScopedSearchHit(
                        libraryId = target.id,
                        libraryName = target.name,
                        libraryPath = target.path,
                        isOwnLibrary = target.isOwnLibrary,
                        isCurrentLibrary = target.isCurrent,
                        hit = hit,
                    ),
                )
            }
        }

        return CrossLibrarySearchOutcome(
            hits = allHits,
            pendingPages = pending,
            searchedLibraryCount = searchedCount,
            skippedLockedLibraries = skippedLocked,
        )
    }
}
