// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.io.File
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** One library item ranked by disk size for "Largest items" (Flow 13: Storage full / Free up space). */
data class LargestLibraryItem(
    val path: String,
    val name: String,
    val kind: ItemKind,
    val sizeBytes: Long,
)

/** Snapshot of Inkstead's cache size and largest user items. */
data class StorageSnapshot(
    val cacheBytes: Long,
    val libraryBytes: Long,
    val freeDeviceBytes: Long,
    val largestItems: List<LargestLibraryItem>,
)

/**
 * Pure JVM-testable storage analyzer for Flow 13 ("Free up space", "Inkstead's cache", "Largest items").
 * Cache cleanup touches ONLY app-private cache directories — never the user's library files or
 * `noBackupFilesDir`.
 */
object StorageAnalyzer {
    fun inspect(
        cacheDirs: List<File>,
        libraryRoot: File,
        maxItems: Int = 20,
    ): StorageSnapshot {
        val cacheBytes = cacheDirs.sumOf { dirSize(it) }
        val items = ArrayList<LargestLibraryItem>()
        if (libraryRoot.exists() && libraryRoot.isDirectory) {
            collectItems(libraryRoot, libraryRoot, items)
        }
        val libraryBytes = items.sumOf { it.sizeBytes }
        val freeBytes = runCatching { libraryRoot.usableSpace }.getOrDefault(0L)
        val largest = items.sortedByDescending { it.sizeBytes }.take(maxItems)
        return StorageSnapshot(
            cacheBytes = cacheBytes,
            libraryBytes = libraryBytes,
            freeDeviceBytes = freeBytes,
            largestItems = largest,
        )
    }

    /**
     * Safely clears all files inside [cacheDirs], leaving the cache directories themselves intact
     * and never touching any file outside them. Returns total bytes reclaimed.
     */
    fun clearCache(cacheDirs: List<File>): Long {
        var freed = 0L
        for (dir in cacheDirs) {
            if (!dir.exists() || !dir.isDirectory) continue
            val children = dir.listFiles().orEmpty()
            for (child in children) {
                val size = dirSize(child)
                if (child.deleteRecursively()) {
                    freed += size
                }
            }
        }
        return freed
    }

    fun formatBytes(bytes: Long): String {
        val safe = bytes.coerceAtLeast(0L)
        return when {
            safe < 1024L -> "$safe B"
            safe < 1024L * 1024L -> String.format(Locale.US, "%.1f KB", safe / 1024.0)
            safe < 1024L * 1024L * 1024L -> String.format(Locale.US, "%.1f MB", safe / (1024.0 * 1024.0))
            else -> String.format(Locale.US, "%.2f GB", safe / (1024.0 * 1024.0 * 1024.0))
        }
    }

    private fun collectItems(root: File, current: File, out: MutableList<LargestLibraryItem>) {
        val children = current.listFiles().orEmpty()
        for (child in children) {
            val name = child.name
            if (name.startsWith(".")) continue
            val relPath = child.relativeTo(root).path.replace('\\', '/')
            when {
                child.isDirectory && name.endsWith(".ink", ignoreCase = true) -> {
                    out += LargestLibraryItem(
                        path = relPath,
                        name = name.removeSuffix(".ink"),
                        kind = ItemKind.Notebook,
                        sizeBytes = dirSize(child),
                    )
                }
                child.isDirectory && name.endsWith(".pdf.ink", ignoreCase = true) -> {
                    // Sidecar ink bundle is counted separately only if needed; skip as top-level item.
                }
                child.isDirectory -> collectItems(root, child, out)
                child.isFile -> {
                    val kind = if (name.endsWith(".md", ignoreCase = true)) ItemKind.Note else ItemKind.File
                    val sidecar = if (name.endsWith(".pdf", ignoreCase = true)) File(child.parentFile, "$name.ink") else null
                    val total = child.length() + (sidecar?.takeIf { it.isDirectory }?.let { dirSize(it) } ?: 0L)
                    out += LargestLibraryItem(
                        path = relPath,
                        name = if (kind == ItemKind.Note) name.removeSuffix(".md") else name,
                        kind = kind,
                        sizeBytes = total,
                    )
                }
            }
        }
    }

    private fun dirSize(file: File): Long {
        if (!file.exists()) return 0L
        if (file.isFile) return file.length()
        return file.listFiles().orEmpty().sumOf { dirSize(it) }
    }
}

/** Opens the "Free up space" storage dialog from Settings, low-storage alerts, or export failures. */
object StorageRequests {
    var open by mutableStateOf(false)
        private set

    fun show() {
        open = true
    }

    fun close() {
        open = false
    }
}

/**
 * Storage overview dialog ("Free up space"): shows Inkstead's cache with safe one-tap cleanup
 * and the largest items in the library with Open and Move to Trash actions.
 */
@Composable
fun StorageSheetHost(
    repository: InkRepository,
    onOpenItem: (LibraryItem) -> Unit,
    onMessage: (String) -> Unit,
) {
    if (!StorageRequests.open) return
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var snapshot by remember { mutableStateOf<StorageSnapshot?>(null) }
    var clearedMessage by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    val cacheDirs = remember(context) {
        listOfNotNull(context.cacheDir, context.codeCacheDir).distinct()
    }

    suspend fun reload() {
        val root = File(repository.libraryRoot)
        snapshot = withContext(Dispatchers.IO) { StorageAnalyzer.inspect(cacheDirs, root) }
    }

    LaunchedEffect(Unit) { reload() }

    val clearedTemplate = stringResource(R.string.storage_cleared_notice)
    val movedToTrashTemplate = stringResource(R.string.storage_item_trashed)

    InkAlertDialog(
        onDismissRequest = { if (!busy) StorageRequests.close() },
        modifier = Modifier.testTag("storageSheet"),
        title = {
            Text(
                stringResource(R.string.storage_free_up_space),
                modifier = Modifier.semantics { heading() },
            )
        },
        text = {
            val data = snapshot
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxWidth().heightIn(max = 420.dp),
            ) {
                clearedMessage?.let { msg ->
                    Text(msg, style = MaterialTheme.typography.bodyMedium, color = ink.accent, modifier = Modifier.testTag("storageClearedBanner"))
                }
                if (data == null) {
                    Text(stringResource(R.string.storage_scanning), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                } else {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                stringResource(R.string.storage_cache_title),
                                style = MaterialTheme.typography.titleSmall,
                                color = ink.onSurface,
                            )
                            Text(
                                StorageAnalyzer.formatBytes(data.cacheBytes),
                                style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.testTag("storageCacheSize"),
                            )
                        }
                        InkButton(
                            stringResource(R.string.storage_clear_cache),
                            onClick = {
                                if (!busy) {
                                    busy = true
                                    scope.launch {
                                        val freed = withContext(Dispatchers.IO) { StorageAnalyzer.clearCache(cacheDirs) }
                                        reload()
                                        clearedMessage = String.format(clearedTemplate, StorageAnalyzer.formatBytes(freed))
                                        busy = false
                                    }
                                }
                            },
                            style = InkButtonStyle.Secondary,
                            enabled = !busy && data.cacheBytes > 0L,
                            modifier = Modifier.testTag("storageClearCache"),
                        )
                    }
                    HorizontalDivider(color = ink.outline)
                    Text(
                        stringResource(R.string.storage_largest_items),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                    )
                    if (data.largestItems.isEmpty()) {
                        Text(
                            stringResource(R.string.storage_largest_empty),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                        )
                    } else {
                        LazyColumn(
                            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier.fillMaxWidth().weight(1f, fill = false),
                        ) {
                            items(data.largestItems, key = { it.path }) { item ->
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
                                ) {
                                    Column(Modifier.weight(1f)) {
                                        Text(
                                            item.name,
                                            style = MaterialTheme.typography.bodyMedium,
                                            color = ink.onSurface,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        Text(
                                            StorageAnalyzer.formatBytes(item.sizeBytes),
                                            style = MaterialTheme.typography.bodySmall,
                                            color = ink.onSurfaceMuted,
                                        )
                                    }
                                    InkButton(
                                        stringResource(R.string.open),
                                        onClick = {
                                            scope.launch {
                                                val found = runCatching { repository.io { item(item.path) } }.getOrNull()
                                                if (found != null) {
                                                    StorageRequests.close()
                                                    onOpenItem(found)
                                                }
                                            }
                                        },
                                        style = InkButtonStyle.Quiet,
                                    )
                                    InkButton(
                                        stringResource(R.string.delete),
                                        onClick = {
                                            if (!busy) {
                                                busy = true
                                                scope.launch {
                                                    runCatching { repository.io { trashItem(item.path) } }.onSuccess {
                                                        repository.changed()
                                                        reload()
                                                        onMessage(String.format(movedToTrashTemplate, item.name))
                                                    }
                                                    busy = false
                                                }
                                            }
                                        },
                                        style = InkButtonStyle.QuietDanger,
                                        enabled = !busy,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.done),
                onClick = { StorageRequests.close() },
                enabled = !busy,
            )
        },
    )
}
