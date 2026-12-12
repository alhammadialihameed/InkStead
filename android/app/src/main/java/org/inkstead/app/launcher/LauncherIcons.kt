// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.launcher

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import java.util.concurrent.Executors
import org.inkstead.app.R
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings

/** The alias suffixes are persistent Android component identities, including across package updates. */
internal enum class LauncherIcon(val alias: String, val label: Int, val artwork: Int) {
    Lumen("LumenArch", R.string.icon_lumen_arch, R.drawable.ic_arch_lumen_preview),
    Paper("PaperArch", R.string.icon_paper_arch, R.drawable.ic_arch_paper_preview),
    Light("LightOn", R.string.icon_light_on, R.drawable.ic_arch_light_preview),
    Nib("NibArch", R.string.icon_nib_arch, R.drawable.ic_arch_nib_preview),
    Stroke("OneStroke", R.string.icon_one_stroke, R.drawable.ic_arch_stroke_preview);

    fun component(packageName: String) = ComponentName(packageName, "$packageName.launcher.$alias")

    companion object {
        const val KEY = "launcher.icon"

        // A pair of single-component writes can strand the app without an icon or publish two.
        fun canSwitch(api: Int) = api >= Build.VERSION_CODES.TIRAMISU

        fun desired(stored: String?, lumen: Boolean, api: Int): LauncherIcon =
            if (lumen && canSwitch(api)) entries.firstOrNull { it.alias == stored } ?: Lumen else Lumen

        fun overrides(choice: LauncherIcon): Map<LauncherIcon, Int> = entries.associateWith { icon ->
            when {
                choice == Lumen -> PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
                icon == choice -> PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                icon == Lumen -> PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                else -> PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
            }
        }
    }
}

/** Process stop avoids rotating the icon during activity recreation, multi-window or a handoff to another editor. */
internal class LauncherIcons(private val app: Context) : DefaultLifecycleObserver {
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "inkstead-launcher") }
    @Volatile private var background = false

    override fun onStart(owner: LifecycleOwner) {
        background = false
    }

    override fun onStop(owner: LifecycleOwner) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        background = true
        worker.execute {
            val prefs = AppSettings.prefs(app)
            val flags = LumenFlags({ key -> prefs.getString(key, null) }, { _, _ -> })
            val enabled = flags.isOn(LumenArea.Settings)
            val stored = prefs.getString(LauncherIcon.KEY, null)
            val choice = LauncherIcon.desired(stored, enabled, Build.VERSION.SDK_INT)
            if (!background) return@execute
            if (choice == LauncherIcon.Lumen && stored != null) prefs.edit().remove(LauncherIcon.KEY).apply()
            // Retry on a later stop if a package update is in progress. Never fall back to two writes.
            try {
                applyChoice(app, choice) { background }
            } catch (_: IllegalArgumentException) {
                // A component may be temporarily unavailable while Android replaces the package.
            } catch (_: SecurityException) {
                // A managed device may prevent changes. The previous single launcher stays enabled.
            }
        }
    }

    companion object {
        @RequiresApi(33)
        internal fun applyChoice(context: Context, choice: LauncherIcon, stillBackground: () -> Boolean = { true }) {
            val manager = context.packageManager
            val states = LauncherIcon.overrides(choice).mapKeys { it.key.component(context.packageName) }
            if (states.all { (component, state) -> manager.getComponentEnabledSetting(component) == state }) return
            val changes = states.map { (component, state) ->
                PackageManager.ComponentEnabledSetting(
                    component, state, PackageManager.DONT_KILL_APP or PackageManager.SYNCHRONOUS,
                )
            }
            if (stillBackground()) manager.setComponentEnabledSettings(changes)
        }
    }
}
