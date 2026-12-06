// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.crash.CaughtCrash
import org.inkstead.app.crash.CrashContext
import org.inkstead.app.crash.CrashEndpoint
import org.inkstead.app.crash.CrashLaunch
import org.inkstead.app.crash.CrashLaunchAction
import org.inkstead.app.crash.CrashMail
import org.inkstead.app.crash.CrashService
import org.inkstead.app.crash.CrashSetting
import org.inkstead.app.crash.CrashSummary
import org.inkstead.app.crash.CrashSupport
import org.inkstead.core.CrashContext as FfiCrashContext
import org.inkstead.core.CrashEndpoint as FfiCrashEndpoint
import org.inkstead.core.CrashEndpointKind
import org.inkstead.core.CrashLaunchAction as FfiCrashLaunchAction
import org.inkstead.core.CrashReports
import org.inkstead.core.CrashSetting as FfiCrashSetting
import org.inkstead.core.crashEndpointValid
import org.inkstead.core.crashHasBuiltInServer
import org.inkstead.core.crashLog
import org.inkstead.core.crashTestPanic
import org.inkstead.core.installCrashReporting

/**
 * The M9 crash reports of the bindings (PLT-14) adapted to [CrashSupport]. Compiled only when
 * the bindings have them; CrashBridge loads it by name.
 */
object NativeCrash : CrashSupport {
    override fun install(dir: String, context: CrashContext, nowMs: Long): CrashService {
        val ffi = FfiCrashContext(
            appVersion = context.appVersion,
            channel = context.channel,
            osName = context.osName,
            osVersion = context.osVersion,
            deviceModel = context.deviceModel,
            memoryMb = context.memoryMb.coerceAtLeast(0).toULong(),
        )
        return NativeCrashService(installCrashReporting(dir, ffi, nowMs))
    }

    override fun log(event: String, code: String?) = crashLog(event, code)

    override val hasBuiltInServer: Boolean get() = crashHasBuiltInServer()

    override fun isEndpointValid(endpoint: CrashEndpoint): Boolean = crashEndpointValid(endpoint.ffi())

    override fun testPanic() = crashTestPanic()
}

private fun CrashEndpoint.ffi() = FfiCrashEndpoint(
    kind = when (kind) {
        CrashEndpoint.Kind.Inkstead -> CrashEndpointKind.INKSTEAD
        CrashEndpoint.Kind.Email -> CrashEndpointKind.EMAIL
        CrashEndpoint.Kind.Custom -> CrashEndpointKind.CUSTOM
    },
    address = address,
)

private class NativeCrashService(private val reports: CrashReports) : CrashService {
    override fun record(crash: CaughtCrash, previousRun: Boolean): String =
        reports.record(crash.kind, crash.type, crash.message, crash.frames, crash.createdMs, previousRun, crash.early)

    override fun reports(): List<CrashSummary> =
        reports.reports().map { CrashSummary(it.id, it.createdMs, it.kind, it.title, it.early) }

    override fun view(id: String): String = reports.view(id)

    override fun delete(id: String) = reports.delete(id)

    override fun deleteAll() = reports.deleteAll()

    override fun markOffered() = reports.markOffered()

    override fun launchAction(setting: CrashSetting): CrashLaunchAction {
        val ffi = when (setting) {
            CrashSetting.Never -> FfiCrashSetting.NEVER
            CrashSetting.Ask -> FfiCrashSetting.ASK
            CrashSetting.Always -> FfiCrashSetting.ALWAYS
        }
        return when (reports.launchAction(ffi)) {
            FfiCrashLaunchAction.NOTHING -> CrashLaunchAction.Nothing
            FfiCrashLaunchAction.ASK -> CrashLaunchAction.Ask
            FfiCrashLaunchAction.SEND -> CrashLaunchAction.Send
        }
    }

    override fun send(id: String, endpoint: CrashEndpoint) = reports.send(id, endpoint.ffi())

    override fun sendAll(endpoint: CrashEndpoint): Int = reports.sendAll(endpoint.ffi()).toInt()

    override fun email(id: String, endpoint: CrashEndpoint): CrashMail =
        reports.email(id, endpoint.ffi()).let { CrashMail(it.to, it.subject, it.body) }

    override fun launchBegin(nowMs: Long): CrashLaunch =
        reports.launchBegin(nowMs).let { CrashLaunch(it.safeMode, it.earlyCrashes.toInt()) }

    override fun launchSettled() = reports.launchSettled()
}
