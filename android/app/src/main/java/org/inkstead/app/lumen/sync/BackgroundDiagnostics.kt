// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import android.os.PowerManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.work.WorkManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.ui.sync.DetailRow
import org.inkstead.app.ui.sync.SyncStopWork

/** Android schedules a daily check for stalled sync. The sync engine itself follows the process lifecycle. */
@Composable
internal fun BackgroundDiagnostics() {
    val context = LocalContext.current.applicationContext
    val scheduled by produceState<Boolean?>(null, context) {
        val work = runCatching { WorkManager.getInstance(context) }.getOrNull() ?: return@produceState
        work.getWorkInfosForUniqueWorkFlow(SyncStopWork.WORK)
            .catch { value = null }
            .collect { jobs -> value = jobs.any { !it.state.isFinished } }
    }
    val exempt by produceState<Boolean?>(null, context) {
        value = withContext(Dispatchers.IO) {
            runCatching { context.getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(context.packageName) }.getOrNull()
        }
    }
    DetailRow(stringResource(R.string.shell_check), stringResource(when (scheduled) {
        true -> R.string.shell_scheduled
        false -> R.string.shell_unscheduled
        null -> R.string.sync_device_unknown
    }))
    DetailRow(stringResource(R.string.shell_battery), stringResource(when (exempt) {
        true -> R.string.shell_exempt
        false -> R.string.shell_optimized
        null -> R.string.sync_device_unknown
    }))
}
