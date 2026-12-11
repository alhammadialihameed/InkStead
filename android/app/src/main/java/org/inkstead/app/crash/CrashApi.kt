// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

/*
 * Crash reporting without tracking (PLT-14, M9). The core keeps the reports, cleans every text in
 * them and sends them; NativeCrash (src/nativecrash) adapts the bindings and CrashBridge loads it
 * by name. Without it (the stub build, older bindings) crashes are still caught and kept as
 * files, and offered once a core that can clean them is there. No Android imports, so the rules
 * are tested on the JVM.
 */

/** `privacy.crashReports`: whether a report is sent. */
enum class CrashSetting(val value: String) {
    Never("never"),

    /** Ask on the next launch: the default. */
    Ask("ask"),
    Always("always"),
    ;

    companion object {
        const val KEY = "privacy.crashReports"

        /** Anything unknown is "ask", so a damaged value never sends on its own. */
        fun parse(value: String?): CrashSetting = entries.firstOrNull { it.value == value?.trim() } ?: Ask
    }
}

/** `privacy.crashReports.endpoint`: where a report goes. */
data class CrashEndpoint(val kind: Kind = Kind.Inkstead, val address: String = "") {
    enum class Kind { Inkstead, Email, Custom }

    /** Stored as `inkstead`, `mailto:<address>` or the DSN, as in the core. */
    fun value(): String = when (kind) {
        Kind.Inkstead -> "inkstead"
        Kind.Email -> "mailto:${address.trim()}"
        Kind.Custom -> address.trim()
    }

    /**
     * Whether the endpoint has a valid destination: a DSN for a custom server, an explicit email
     * address, or the build's `INKSTEAD_CRASH_EMAIL` when the core reports one.
     */
    val valid: Boolean
        get() = isValid(CrashBridge.support)

    internal fun isValid(support: CrashSupport?): Boolean {
        if (support != null) {
            try {
                return support.isEndpointValid(this)
            } catch (_: LinkageError) {
                // Bindings compiled without the native library (for example JVM unit tests): fall back.
            } catch (_: RuntimeException) {
                // Native bindings failed to initialise: fall back.
            }
        }
        return fallbackValid
    }

    internal val fallbackValid: Boolean
        get() = when (kind) {
            Kind.Inkstead -> true
            Kind.Email -> '@' in address.trim()
            Kind.Custom -> DSN.matches(address.trim())
        }

    companion object {
        const val KEY = "privacy.crashReports.endpoint"

        /** `https://<key>@<host>/<project>`, as a GlitchTip or Sentry project shows it. */
        private val DSN = Regex("https?://[^@/\\s]+@[^/\\s]+(/[^\\s]*)?/[A-Za-z0-9]+/?")

        fun parse(value: String?): CrashEndpoint {
            val v = value?.trim().orEmpty()
            return when {
                v.startsWith("mailto:") -> CrashEndpoint(Kind.Email, v.removePrefix("mailto:").trim())
                v == "email" -> CrashEndpoint(Kind.Email)
                v.startsWith("https://") || v.startsWith("http://") -> CrashEndpoint(Kind.Custom, v)
                else -> CrashEndpoint()
            }
        }
    }
}

/** What the app tells the core about itself. */
data class CrashContext(
    val appVersion: String,
    /** `play`, `fdroid`, `appgallery`, `github`, `dev` (CrashChannel). */
    val channel: String,
    val osName: String,
    val osVersion: String,
    val deviceModel: String,
    val memoryMb: Long,
)

/** A report in the list; [id] is local only and never sent. */
data class CrashSummary(val id: String, val createdMs: Long, val kind: String, val title: String, val early: Boolean)

/** A report as an email, for the mail app. */
data class CrashMail(val to: String, val subject: String, val body: String)

/** What to do on launch about waiting reports. */
enum class CrashLaunchAction { Nothing, Ask, Send }

/** Safe mode for this launch: no tab restore, no AI, sync paused. */
data class CrashLaunch(val safeMode: Boolean, val earlyCrashes: Int)

/** A crash the app caught or found, before the core cleaned it. */
data class CaughtCrash(
    /** `kotlin-exception`, `exit-info`, `rust-panic`. */
    val kind: String,
    val type: String,
    val message: String,
    val frames: List<String>,
    val createdMs: Long,
    val early: Boolean,
)

/** The crash folder of the core. Sending is network: call it off the main thread. */
interface CrashService {
    fun record(crash: CaughtCrash, previousRun: Boolean): String

    fun reports(): List<CrashSummary>

    /** Exactly what would be sent. */
    fun view(id: String): String

    fun delete(id: String)

    fun deleteAll()

    fun markOffered()

    fun launchAction(setting: CrashSetting): CrashLaunchAction

    /** Throws when it couldn't go; the report then stays. */
    fun send(id: String, endpoint: CrashEndpoint)

    fun sendAll(endpoint: CrashEndpoint): Int

    fun email(id: String, endpoint: CrashEndpoint): CrashMail

    /** Right after recording the last run's crashes. */
    fun launchBegin(nowMs: Long): CrashLaunch

    /** After 10 seconds, or when the app leaves the screen sooner. */
    fun launchSettled()
}

/** The crash side of the core. */
interface CrashSupport {
    /** Starts crash reporting for this run; [dir] is `<cache>/crash-reports`. */
    fun install(dir: String, context: CrashContext, nowMs: Long): CrashService

    /** A line in this run's crash log: an event name and maybe an error code, no other text. */
    fun log(event: String, code: String? = null)

    /** Whether this build has the Inkstead crash server built in (release builds). */
    val hasBuiltInServer: Boolean

    /** Whether [endpoint] has a valid destination according to the core. */
    fun isEndpointValid(endpoint: CrashEndpoint): Boolean = endpoint.fallbackValid

    /** A deliberate panic in the core, for the developer row. */
    fun testPanic()
}

/** The prompt's three answers, and what each does. */
object CrashPromptRules {
    /**
     * After the prompt closed: the setting to store (Always when the box was ticked, else
     * unchanged) and whether to send now.
     */
    fun answer(current: CrashSetting, send: Boolean, alwaysTicked: Boolean): Pair<CrashSetting, Boolean> =
        if (send && alwaysTicked) CrashSetting.Always to true else current to send
}

/** Picks the crash side of the core: the adapter in src/nativecrash when it was compiled. */
object CrashBridge {
    internal const val NATIVE_CRASH_CLASS = "org.inkstead.app.core.NativeCrash"

    val support: CrashSupport? by lazy { load(NATIVE_CRASH_CLASS) }

    internal fun load(className: String): CrashSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as CrashSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/**
 * Safe mode (PLT-14): after two launches in a row that didn't live 10 seconds. Set once at the
 * start of the process, before the library opens; read by tab restore, the AI and sync.
 */
object SafeMode {
    @Volatile
    var active: Boolean = false
        internal set
}
