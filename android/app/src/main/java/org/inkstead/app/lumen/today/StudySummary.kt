// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import androidx.compose.runtime.*
import kotlinx.coroutines.delay
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.study.StudyBridge

internal class StudySummary(val read: Result<Workload?>?, val retry: () -> Unit) {
    val due = read?.getOrNull()?.waiting?.takeIf { it > 0 }
}

internal val LocalStudySummary = compositionLocalOf<StudySummary?> { null }

/** One lock-aware read for the active frame. Cards may become due even without a library edit. */
@Composable
internal fun rememberStudySummary(repository: InkRepository): StudySummary {
    if (!StudyBridge.core.isNative) return remember { StudySummary(Result.success(null)) {} }
    var refresh by remember { mutableIntStateOf(0) }
    LaunchedEffect(repository) {
        while (true) {
            delay(60_000L - System.currentTimeMillis() % 60_000L)
            refresh++
        }
    }
    val read = repository.overview(refresh) { workload(System.currentTimeMillis()) }
    // Keep the row stable during clock ticks only. A lock, switch or edit must immediately clear it.
    var last by remember(repository, repository.librarySwitches, repository.libraryRoot,
        repository.encryptionRevision, repository.revision) { mutableStateOf<Result<Workload?>?>(null) }
    if (read != null) SideEffect { last = read }
    val current = read ?: last
    return remember(current) { StudySummary(current) { refresh++ } }
}
