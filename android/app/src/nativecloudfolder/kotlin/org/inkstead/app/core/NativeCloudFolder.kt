// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.cloudfolder.CloudFolderLibrary
import org.inkstead.app.cloudfolder.CloudFolderStatus
import org.inkstead.app.cloudfolder.CloudFolderSupport
import org.inkstead.app.cloudfolder.MirrorAction
import org.inkstead.app.cloudfolder.MirrorStep
import org.inkstead.app.cloudfolder.RemoteFile
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.newDeviceId as ffiNewDeviceId
import org.inkstead.core.openLibraryInCloudFolder as ffiOpenLibraryInCloudFolder
import org.inkstead.core.CloudFolderStatus as FfiCloudFolderStatus
import org.inkstead.core.MirrorAction as FfiMirrorAction
import org.inkstead.core.MirrorStep as FfiMirrorStep
import org.inkstead.core.RemoteFile as FfiRemoteFile

/**
 * The M8 cloud folder API of the bindings (docs/cloud-folders.md) adapted to
 * [CloudFolderSupport]. Compiled only when the bindings have it; CloudFolderBridge loads it by
 * name.
 */
object NativeCloudFolder : CloudFolderSupport {
    override fun open(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle =
        NativeLibrary(ffiOpenLibraryInCloudFolder(path, appDataDir, deviceId ?: ffiNewDeviceId()))

    override fun library(library: InkLibraryHandle): CloudFolderLibrary? =
        (library as? NativeLibrary)?.lib?.let { NativeCloudFolderLibrary(it) }
}

private class NativeCloudFolderLibrary(private val lib: InkLibrary) : CloudFolderLibrary {
    override val isCloudFolder: Boolean get() = lib.isCloudFolder()

    override fun rescan(): CloudFolderStatus = lib.rescan().toApp()

    override fun status(): CloudFolderStatus = lib.cloudFolderStatus().toApp()

    override fun mirrorPlan(remote: List<RemoteFile>, deviceName: String): List<MirrorStep> =
        lib.mirrorPlan(remote.map { it.toFfi() }, deviceName).map { it.toApp() }

    override fun mirrorDone(step: MirrorStep, remote: RemoteFile?) = lib.mirrorDone(step.toFfi(), remote?.toFfi())

    override fun setDeviceInfo(name: String, platform: String) = lib.setCloudDeviceInfo(name, platform)
}

private fun FfiCloudFolderStatus.toApp() = CloudFolderStatus(notLocal = notLocal, waiting = waiting)

private fun RemoteFile.toFfi() = FfiRemoteFile(path = path, isDir = isDir, size = size.coerceAtLeast(0).toULong(), modifiedMs = modifiedMs)

private fun FfiMirrorAction.toApp(): MirrorAction = when (this) {
    FfiMirrorAction.PULL -> MirrorAction.Pull
    FfiMirrorAction.PUSH -> MirrorAction.Push
    FfiMirrorAction.DELETE_HERE -> MirrorAction.DeleteHere
    FfiMirrorAction.DELETE_THERE -> MirrorAction.DeleteThere
    FfiMirrorAction.MAKE_FOLDER_THERE -> MirrorAction.MakeFolderThere
    FfiMirrorAction.MAKE_FOLDER_HERE -> MirrorAction.MakeFolderHere
    FfiMirrorAction.KEEP_BOTH -> MirrorAction.KeepBoth
}

private fun MirrorAction.toFfi(): FfiMirrorAction = when (this) {
    MirrorAction.Pull -> FfiMirrorAction.PULL
    MirrorAction.Push -> FfiMirrorAction.PUSH
    MirrorAction.DeleteHere -> FfiMirrorAction.DELETE_HERE
    MirrorAction.DeleteThere -> FfiMirrorAction.DELETE_THERE
    MirrorAction.MakeFolderThere -> FfiMirrorAction.MAKE_FOLDER_THERE
    MirrorAction.MakeFolderHere -> FfiMirrorAction.MAKE_FOLDER_HERE
    MirrorAction.KeepBoth -> FfiMirrorAction.KEEP_BOTH
}

private fun FfiMirrorStep.toApp() = MirrorStep(action = action.toApp(), path = path, copy = copy)

private fun MirrorStep.toFfi() = FfiMirrorStep(action = action.toFfi(), path = path, copy = copy)
