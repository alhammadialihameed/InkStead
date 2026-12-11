// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import org.inkstead.app.BuildConfig
import java.io.File

/**
 * Crash reporting for the process (PLT-14). [catchCrashes] runs first in Application.onCreate and
 * writes a file when the process dies of an exception; [start] runs on the start thread before
 * the library opens: it hands last run's files and the system's exit reasons (Android 11+) to
 * the core, decides safe mode, and asks or sends according to `privacy.crashReports`.
 *
 * The same in the Play and F-Droid flavors: no SDK, and nothing leaves the device unless the
 * person taps Send or chose "always".
 */
object CrashCenter {
    /** The device-local preferences, the same file as the app lock: never synced. */
    private const val PREFS = "inkstead-privacy"
    private const val EXIT_CHECKED = "crash.exitInfoCheckedMs"
    private const val SETTLE_MS = 10_000L

    @Volatile
    var service: CrashService? = null
        private set

    private var processStartMs = 0L

    /** The image lines every Kotlin report carries: R8's mapping in a release build. */
    @Volatile
    private var images: List<String> = emptyList()

    /** The prompt on the next launch is due. */
    var promptDue by mutableStateOf(false)
        internal set

    /** This launch runs in safe mode; the prompt says so. */
    var safeModeShown by mutableStateOf(false)
        internal set

    fun folder(context: Context): File = File(context.cacheDir, "crash-reports")

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun setting(context: Context): CrashSetting = CrashSetting.parse(prefs(context).getString(CrashSetting.KEY, null))

    fun setSetting(context: Context, setting: CrashSetting) {
        prefs(context).edit().putString(CrashSetting.KEY, setting.value).apply()
    }

    fun endpoint(context: Context): CrashEndpoint = CrashEndpoint.parse(prefs(context).getString(CrashEndpoint.KEY, null))

    fun setEndpoint(context: Context, endpoint: CrashEndpoint) {
        prefs(context).edit().putString(CrashEndpoint.KEY, endpoint.value()).apply()
    }

    /** A line in this run's crash log: an event name and maybe an error code, no other text. */
    fun log(event: String, code: String? = null) {
        runCatching { CrashBridge.support?.log(event, code) }
    }

    /**
     * First thing in Application.onCreate: an exception that kills the process leaves a file, and
     * on Android 10 so does a main thread that hangs for 5 seconds (the watchdog).
     */
    fun catchCrashes(context: Context) {
        processStartMs = System.currentTimeMillis()
        val dir = folder(context)
        images = CrashImages.proguardLines(
            runCatching { context.assets.open(CrashImages.PROGUARD_ASSET).bufferedReader().use { it.readText() } }.getOrNull(),
        )
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) watchMainThread(dir)
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            // A panic in the core wrote its own report; its Kotlin side would be a second one.
            if (e.javaClass.name != "org.inkstead.core.InternalException") {
                val now = System.currentTimeMillis()
                PendingCrashes.write(
                    dir,
                    CaughtCrash(
                        kind = "kotlin-exception",
                        type = e.javaClass.name,
                        message = e.message.orEmpty(),
                        frames = PendingCrashes.frames(e) + images,
                        createdMs = now,
                        early = now - processStartMs < SETTLE_MS,
                    ),
                )
            }
            previous?.uncaughtException(thread, e)
        }
    }

    /**
     * Android 10 keeps no ANR traces for the next launch, so a watchdog thread writes a freeze
     * report with the main thread's stack when it hangs for 5 seconds (not while a debugger
     * holds it).
     */
    private fun watchMainThread(dir: File) {
        val main = Handler(Looper.getMainLooper())
        AnrWatchdog(
            post = { main.post(it) },
            mainStack = { Looper.getMainLooper().thread.stackTrace },
            uptimeMs = SystemClock::uptimeMillis,
            paused = { Debug.isDebuggerConnected() || Debug.waitingForDebugger() },
            onFreeze = { frames, blockedMs ->
                val now = System.currentTimeMillis()
                PendingCrashes.write(
                    dir,
                    AnrWatchdog.report(frames, blockedMs, now, now - processStartMs < SETTLE_MS, images),
                )
            },
        ).start()
    }

    /** On the start thread, before the library opens. Without the core it does nothing. */
    fun start(context: Context) {
        val app = context.applicationContext
        val support = CrashBridge.support ?: return
        val now = System.currentTimeMillis()
        val svc = runCatching { support.install(folder(app).path, context(app), now) }.getOrNull() ?: return
        service = svc
        PendingCrashes.drain(folder(app)) { crash -> runCatching { svc.record(crash, previousRun = true) }.isSuccess }
        recordExitReasons(app, svc)
        val launch = svc.launchBegin(now)
        SafeMode.active = launch.safeMode
        Handler(Looper.getMainLooper()).post {
            settleLater(svc)
            if (launch.safeMode) safeModeShown = true
        }
        val endpoint = endpoint(app)
        when (svc.launchAction(setting(app))) {
            CrashLaunchAction.Ask -> Handler(Looper.getMainLooper()).post { promptDue = true }
            // "Always" sends quietly; by email that needs the mail app, so it asks instead.
            CrashLaunchAction.Send ->
                if (endpoint.kind == CrashEndpoint.Kind.Email) {
                    Handler(Looper.getMainLooper()).post { promptDue = true }
                } else {
                    runCatching { svc.sendAll(endpoint) }
                }
            CrashLaunchAction.Nothing -> if (launch.safeMode) Handler(Looper.getMainLooper()).post { promptDue = true }
        }
    }

    /** The launch went well after 10 seconds, or when the app left the screen sooner. */
    private fun settleLater(svc: CrashService) {
        var settled = false
        val settle = {
            // Only the service of this start: a later start (a test) settles its own.
            if (!settled && service === svc) {
                settled = true
                Thread({ runCatching { svc.launchSettled() } }, "inkstead-crash").start()
            }
        }
        Handler(Looper.getMainLooper()).postDelayed(settle, SETTLE_MS)
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStop(owner: LifecycleOwner) {
                settle()
                owner.lifecycle.removeObserver(this)
            }
        })
    }

    /** The app store that installed Inkstead, or null (installed by hand, or not known). */
    private fun installer(app: Context): String? = runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            app.packageManager.getInstallSourceInfo(app.packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            app.packageManager.getInstallerPackageName(app.packageName)
        }
    }.getOrNull()

    private fun context(app: Context): CrashContext {
        val am = app.getSystemService(ActivityManager::class.java)
        val memory = ActivityManager.MemoryInfo().also { am?.getMemoryInfo(it) }
        return CrashContext(
            appVersion = BuildConfig.VERSION_NAME,
            channel = CrashChannel.of(BuildConfig.DEBUG, installer(app)),
            osName = "Android",
            osVersion = "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
            deviceModel = "${Build.MANUFACTURER} ${Build.MODEL}",
            memoryMb = memory.totalMem / (1024 * 1024),
        )
    }

    /**
     * Android 11+: native crashes and ANRs of earlier runs, which no handler of ours saw. Crashes
     * of Kotlin code are skipped (our handler wrote those), and so is everything from before
     * the first launch with this code.
     */
    private fun recordExitReasons(app: Context, svc: CrashService) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val prefs = prefs(app)
        val checked = prefs.getLong(EXIT_CHECKED, -1L)
        val am = app.getSystemService(ActivityManager::class.java) ?: return
        val infos = runCatching { am.getHistoricalProcessExitReasons(app.packageName, 0, 5) }.getOrNull().orEmpty()
        if (checked >= 0) {
            for (info in infos.filter { it.timestamp > checked }.sortedBy { it.timestamp }) {
                val type = when (info.reason) {
                    ApplicationExitInfo.REASON_ANR -> "ANR"
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash"
                    else -> continue
                }
                val frames = if (info.reason == ApplicationExitInfo.REASON_ANR) {
                    runCatching {
                        info.traceInputStream?.use { s -> AnrTrace.mainFrames(AnrTrace.readStart(s)) }
                    }.getOrNull().orEmpty() + images
                } else {
                    emptyList()
                }
                runCatching {
                    svc.record(
                        CaughtCrash("exit-info", type, info.description.orEmpty(), frames, info.timestamp, early = false),
                        previousRun = true,
                    )
                }
            }
        }
        val newest = infos.maxOfOrNull { it.timestamp } ?: 0L
        prefs.edit().putLong(EXIT_CHECKED, maxOf(newest, checked, System.currentTimeMillis())).apply()
    }
}
