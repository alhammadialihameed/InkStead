// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import android.os.PowerManager
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenTones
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
    val scheduled = scheduledCheck()
    val exempt = batteryExempt()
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

@Composable
private fun scheduledCheck(): Boolean? {
    val context = LocalContext.current.applicationContext
    val scheduled by produceState<Boolean?>(null, context) {
        val work = runCatching { WorkManager.getInstance(context) }.getOrNull() ?: return@produceState
        work.getWorkInfosForUniqueWorkFlow(SyncStopWork.WORK)
            .catch { value = null }
            .collect { jobs -> value = jobs.any { !it.state.isFinished } }
    }
    return scheduled
}

@Composable
private fun batteryExempt(): Boolean? {
    val context = LocalContext.current.applicationContext
    val owner = LocalLifecycleOwner.current
    return produceState<Boolean?>(null, context, owner) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            value = withContext(Dispatchers.IO) {
                runCatching { context.getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(context.packageName) }.getOrNull()
            }
        }
    }.value
}

@Composable
internal fun BatteryNotice() {
    if (scheduledCheck() != true || batteryExempt() != false) return
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    Column(
        Modifier.fillMaxWidth().padding(top = 16.dp).background(LumenTones.tertiary(ink), MaterialTheme.shapes.large)
            .padding(16.dp).testTag("syncBattery"),
    ) {
        Text(stringResource(R.string.lumen_sync_battery), color = LumenTones.onTertiary(ink))
        if (intent.resolveActivity(context.packageManager) != null) InkButton(
            stringResource(R.string.lumen_sync_battery_settings), { runCatching { context.startActivity(intent) } },
            style = InkButtonStyle.Quiet,
        )
    }
}
