// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.DeletedPage
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.NotebookInfo
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenPreset
import org.inkstead.app.ink.PendingJoin
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.InsecureTransportException
import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceDetails
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.IndexStatus
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LanAdapter
import org.inkstead.app.library.LanPeer
import org.inkstead.app.library.LibraryObserver
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.library.MoveServerResult
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.library.PairingOffer
import org.inkstead.app.library.PairingRequest
import org.inkstead.app.library.RemoteTextEdit
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SearchHit
import org.inkstead.app.library.SortField
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.SyncNotice
import org.inkstead.app.library.SyncNoticeLevel
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.TagCount
import org.inkstead.app.library.TagOperationReport
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TrashEntry
import org.inkstead.app.lumen.importer.ImportJournal
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkNote
import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage
import org.inkstead.core.JoinPending
import org.inkstead.core.InksteadException
import org.inkstead.core.NotebookKind
import org.inkstead.core.builtinTemplates as ffiBuiltinTemplates
import org.inkstead.core.cloudAuthStartForJoin as ffiCloudAuthStartForJoin
import org.inkstead.core.coreVersion as ffiCoreVersion
import org.inkstead.core.deviceFingerprint as ffiDeviceFingerprint
import org.inkstead.core.fontName as ffiFontName
import org.inkstead.core.setSecretStore as ffiSetSecretStore
import org.inkstead.core.SecretRead as FfiSecretRead
import org.inkstead.core.SecretStore as FfiSecretStore
import org.inkstead.core.markdownHtml as ffiMarkdownHtml
import org.inkstead.core.markdownSpans as ffiMarkdownSpans
import org.inkstead.core.imageEmbedAt as ffiImageEmbedAt
import org.inkstead.core.newDeviceId as ffiNewDeviceId
import org.inkstead.core.noteProperties as ffiNoteProperties
import org.inkstead.core.openLibrary as ffiOpenLibrary
import org.inkstead.core.openLibraryAsDevice as ffiOpenLibraryAsDevice
import org.inkstead.core.openLibraryWith as ffiOpenLibraryWith
import org.inkstead.core.recoverLibrary as ffiRecoverLibrary
import org.inkstead.core.isPairingWord as ffiIsPairingWord
import org.inkstead.core.startJoin as ffiStartJoin
import org.inkstead.core.startJoinFromCloud as ffiStartJoinFromCloud
import org.inkstead.core.startJoinFromWebdav as ffiStartJoinFromWebdav
import org.inkstead.core.strokeOutline as ffiStrokeOutline
import org.inkstead.core.Affine as FfiAffine
import org.inkstead.core.ChangeKind as FfiChangeKind
import org.inkstead.core.CloudAuthRequest as FfiCloudAuthRequest
import org.inkstead.core.CloudProvider as FfiCloudProvider
import org.inkstead.core.LanAdapter as FfiLanAdapter
import org.inkstead.core.Transport as FfiTransport
import org.inkstead.core.DeviceDetails as FfiDeviceDetails
import org.inkstead.core.DeviceInfo as FfiDeviceInfo
import org.inkstead.core.Handoff as FfiHandoff
import org.inkstead.core.IndexStatus as FfiIndexStatus
import org.inkstead.core.ItemKind as FfiItemKind
import org.inkstead.core.LibraryChange as FfiLibraryChange
import org.inkstead.core.LibraryItem as FfiLibraryItem
import org.inkstead.core.LibraryObserver as FfiLibraryObserver
import org.inkstead.core.LinkRef as FfiLinkRef
import org.inkstead.core.MdSpan as FfiMdSpan
import org.inkstead.core.MdSpanKind as FfiMdSpanKind
import org.inkstead.core.MoveServerResult as FfiMoveServerResult
import org.inkstead.core.SavedSearch as FfiSavedSearch
import org.inkstead.core.SearchHit as FfiSearchHit
import org.inkstead.core.SortField as FfiSortField
import org.inkstead.core.SortOrder as FfiSortOrder
import org.inkstead.core.SyncNotice as FfiSyncNotice
import org.inkstead.core.SyncNoticeLevel as FfiSyncNoticeLevel
import org.inkstead.core.SyncState as FfiSyncState
import org.inkstead.core.SyncStatus as FfiSyncStatus
import org.inkstead.core.TagOperationReport as FfiTagOperationReport
import org.inkstead.core.TrashEntry as FfiTrashEntry
import org.inkstead.core.InkPoint as FfiInkPoint
import org.inkstead.core.PageChange as FfiPageChange
import org.inkstead.core.PairingOffer as FfiPairingOffer
import org.inkstead.core.PairingRequest as FfiPairingRequest
import org.inkstead.core.PageSummary as FfiPageSummary
import org.inkstead.core.PenPreset as FfiPenPreset
import org.inkstead.core.PenTool as FfiPenTool
import org.inkstead.core.Rect as FfiRect
import org.inkstead.core.StrokeStyle as FfiStrokeStyle
import org.inkstead.core.StrokeView as FfiStrokeView

/**
 * [InkCore] on top of the UniFFI bindings of inkstead-ffi. Only translates types; every decision
 * is the core's. CoreBridge finds this object by name, so it is only compiled when the bindings
 * exist and carry the M2 library API (see app/build.gradle.kts).
 *
 * UniFFI names: records are data classes with camelCase fields, enums are UPPER_SNAKE_CASE,
 * unsigned integers are Kotlin UInt, ULong and UByte, InksteadError is thrown as
 * InksteadException, and callback interfaces (LibraryObserver) are Kotlin interfaces.
 */
object NativeCore : InkCore {
    override val isNative: Boolean = true

    override val version: String by lazy { ffiCoreVersion() }

    override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
        NativeLibrary(if (deviceId != null) ffiOpenLibraryAsDevice(path, deviceId) else ffiOpenLibrary(path))

    override fun openLibraryWith(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle =
        NativeLibrary(ffiOpenLibraryWith(path, appDataDir, deviceId ?: ffiNewDeviceId()))

    override fun isPairingWord(word: String): Boolean = ffiIsPairingWord(word.trim())

    override fun deviceFingerprint(deviceId: String): String = ffiDeviceFingerprint(deviceId)

    override fun startJoin(
        offer: String,
        serverUrl: String?,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin = NativeJoin(ffiStartJoin(offer, serverUrl, targetDir, appDataDir, deviceName, platform))

    override fun recoverLibrary(
        recoveryCode: String,
        serverUrl: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): InkLibraryHandle = NativeLibrary(ffiRecoverLibrary(recoveryCode, serverUrl, targetDir, appDataDir, deviceName, platform))

    override fun newDeviceId(): String = ffiNewDeviceId()

    override fun cloudAuthStartForJoin(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest =
        ffiCloudAuthStartForJoin(provider.toFfi(), clientId, redirectUri).toApp()

    override fun startJoinFromCloud(
        provider: CloudProvider,
        clientId: String,
        redirectUrl: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin = NativeJoin(
        ffiStartJoinFromCloud(provider.toFfi(), clientId, redirectUrl, targetDir, appDataDir, deviceName, platform),
    )

    override fun startJoinFromWebDav(
        url: String,
        user: String,
        password: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin = NativeJoin(insecureMapped { ffiStartJoinFromWebdav(url, user, password, targetDir, appDataDir, deviceName, platform) })

    override fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray =
        ffiStrokeOutline(style.toFfi(), points.map { it.toFfi() }).toFloatArray()

    override fun builtinTemplates(): List<String> = ffiBuiltinTemplates()

    override fun fontName(name: String): String = ffiFontName(name)

    override fun setSecretStore(store: org.inkstead.app.sync.DeviceSecretStore?) =
        ffiSetSecretStore(store?.let(::CoreSecretStore))

    override fun markdownSpans(text: String): List<MdSpan> = ffiMarkdownSpans(text).map { it.toApp() }

    override fun imageEmbedAt(text: String, offset: Int): org.inkstead.app.ink.ImageEmbed? =
        ffiImageEmbedAt(text, offset.coerceAtLeast(0).toUInt())?.let { org.inkstead.app.ink.ImageEmbed(it.target, it.start.toInt(), it.end.toInt()) }

    override fun markdownHtml(text: String, notePath: String): String = ffiMarkdownHtml(text, notePath)

    override fun noteProperties(text: String): List<NoteProperty> =
        ffiNoteProperties(text).map { NoteProperty(key = it.key, value = it.value) }
}

private class NativeJoin(private val join: JoinPending) : PendingJoin {
    override val confirmCode: String = join.confirmCode()

    override fun finish(): InkLibraryHandle = NativeLibrary(join.finish())

    override fun cancel() = join.cancel()
}

internal class NativeLibrary(internal val lib: InkLibrary) : InkLibraryHandle, ImportJournal by NativeImportJournal(lib) {
    private val recentHistory = RecentHistory(lib.id())
    override fun keptFonts(): List<org.inkstead.app.ink.KeptFont> = lib.keptFonts().map { it.toApp() }

    // UI-27: More fonts and the fonts in this library.
    override fun fontCatalog(query: String, group: String): List<org.inkstead.app.ink.CatalogFont> =
        lib.fontCatalog(query, group).map { f ->
            org.inkstead.app.ink.CatalogFont(f.id, f.name, f.group, f.license, f.scripts, f.size.toLong(), f.kept)
        }

    override fun refreshFontManifest(): Long = lib.refreshFontManifest(null).toLong()

    override fun downloadFont(id: String): org.inkstead.app.ink.KeptFont = lib.downloadFont(id, null).toApp()

    override fun removeFont(id: String) = lib.removeFont(id)

    override fun fontsOverMobileData(): Boolean = lib.fontsOverMobileData()

    override fun setFontsOverMobileData(on: Boolean) = lib.setFontsOverMobileData(on)

    override fun listNotebooks(): List<NotebookInfo> =
        lib.listNotebooks().filter { it.kind == NotebookKind.INK }.map { NotebookInfo(it.id, it.title, it.modifiedMs) }

    override fun createNotebook(title: String): NotebookInfo =
        lib.createNotebook(title).let { NotebookInfo(it.id, it.title, it.modifiedMs) }

    override fun seedPerfNotebook(pages: Int): Boolean {
        lib.seedPerfNotebook(pages.toUInt())
        return true
    }

    override fun openNotebook(id: String): InkNotebookHandle = NativeNotebook(lib.openNotebook(id))

    override fun movePages(from: String, pageIds: List<String>, to: String): List<String> = lib.movePages(from, pageIds, to)

    override fun undoMovePages(from: String, pageIds: List<String>, to: String, copies: List<String>) =
        lib.undoMovePages(from, pageIds, to, copies)

    override fun penPresets(): List<PenPreset> = lib.penPresets().map { it.toApp() }

    override fun setPenPresets(presets: List<PenPreset>) = lib.setPenPresets(presets.map { it.toFfi() })

    override fun listFolder(path: String, sort: SortOrder): List<LibraryItem> =
        lib.listFolder(path, sort.toFfi()).map { it.toApp() }

    override fun item(path: String): LibraryItem = lib.item(path).toApp()

    override fun notebookItem(id: String): LibraryItem = lib.notebookItem(id).toApp()

    override fun createFolder(parent: String, name: String): LibraryItem = lib.createFolder(parent, name).toApp()

    override fun createNote(parent: String, title: String): LibraryItem = lib.createNote(parent, title).toApp()

    override fun createNotebookIn(parent: String, title: String): LibraryItem =
        lib.createNotebookIn(parent, title).toApp()

    @Synchronized
    override fun renameItem(path: String, newName: String): LibraryItem =
        lib.renameItem(path, newName).toApp().also { rebaseRecent(path, it.path) }

    @Synchronized
    override fun titleFromHeading(path: String, untitled: String): LibraryItem? =
        lib.titleFromHeading(path, untitled)?.toApp()?.also { rebaseRecent(path, it.path) }

    @Synchronized
    override fun moveItem(path: String, newParent: String): LibraryItem =
        lib.moveItem(path, newParent).toApp().also { rebaseRecent(path, it.path) }

    private fun rebaseRecent(from: String, to: String) {
        try {
            recentHistory.relocate(from, to)
        } catch (error: java.io.IOException) {
            android.util.Log.w("Inkstead", "Could not update recent history", error)
        }
    }

    override fun importFile(sourcePath: String, parent: String): LibraryItem = lib.importFile(sourcePath, parent).toApp()

    override fun addSampleNotebook(parent: String, sampleJson: String): LibraryItem =
        lib.addSampleNotebook(parent, sampleJson).toApp()

    override fun trashItem(path: String): TrashEntry = lib.trashItem(path).toApp()

    override fun listTrash(): List<TrashEntry> = lib.listTrash().map { it.toApp() }

    override fun restoreTrash(id: String): LibraryItem = lib.restoreTrash(id).toApp()

    override fun deleteTrash(id: String) = lib.deleteTrash(id)

    override fun emptyTrash() = lib.emptyTrash()

    override fun purgeTrash(retentionDays: Int): Int = lib.purgeTrash(retentionDays.coerceAtLeast(0).toUInt()).toInt()

    override fun openNote(path: String): NoteHandle = NativeNote(lib.openNote(path))

    @Synchronized
    override fun attachIndex(cacheDir: String): IndexStatus =
        lib.attachIndex(cacheDir).toApp().also { recentHistory.attach(cacheDir) }

    override fun reindex(): IndexStatus = lib.reindex().toApp()

    override fun indexStatus(): IndexStatus = lib.indexStatus().toApp()

    override fun search(query: String, limit: Int): List<SearchHit> = lib.search(query, limit.toLimit()).map { it.toApp() }

    override fun quickSwitch(query: String, limit: Int): List<LibraryItem> =
        if (query.isBlank()) recent(limit) else lib.quickSwitch(query, limit.toLimit()).map { it.toApp() }

    @Synchronized
    override fun markOpened(path: String) {
        lib.markOpened(path)
        recentHistory.markOpened(org.inkstead.app.library.LibraryPaths.nfc(path))
    }

    @Synchronized
    override fun recent(limit: Int): List<LibraryItem> =
        recentHistory.items(limit) { lib.recent(it.toLimit()).map { item -> item.toApp() } }

    @Synchronized
    override fun clearRecent(cacheDir: String?) = recentHistory.clear(cacheDir)

    override fun backlinks(path: String): List<LinkRef> = lib.backlinks(path).map { it.toApp() }

    override fun unlinkedMentions(path: String): List<LinkRef> = lib.unlinkedMentions(path).map { it.toApp() }

    override fun resolveLink(target: String, fromPath: String): String? = lib.resolveLink(target, fromPath)

    override fun tags(): List<TagCount> = lib.tags().map { TagCount(tag = it.tag, count = it.count.toInt()) }

    override fun itemsWithTag(tag: String): List<LibraryItem> = lib.itemsWithTag(tag).map { it.toApp() }

    override fun removeTagEverywhere(tag: String, subtree: Boolean, preview: Boolean): org.inkstead.app.library.TagChanges =
        lib.removeTagEverywhere(tag, subtree, preview).let {
            org.inkstead.app.library.TagChanges(it.matched.toInt(), it.changed, it.locked, it.failed)
        }

    override fun baseSources(): org.inkstead.app.library.DatabaseList =
        lib.baseSources().let { result ->
            org.inkstead.app.library.DatabaseList(
                result.sources.map { base -> org.inkstead.app.library.DatabaseSource(base.source, base.views.map { it.name }) },
                result.skippedLocked.toInt(), result.skippedUnreadable.toInt(),
            )
        }

    override fun dayPreview(date: String): org.inkstead.app.library.DailyPreview =
        lib.dayPreview(date).let { day ->
            org.inkstead.app.library.DailyPreview(
                day.notePath, day.locked, day.excerpt, day.tasks.toInt(), day.events.toInt(),
                day.agenda.map { it.title },
            )
        }

    override fun readingPosition(path: String): org.inkstead.app.library.ReadingPlace? =
        lib.readingPosition(path)?.let {
            org.inkstead.app.library.ReadingPlace(it.page?.toInt(), it.total?.toInt(), it.fraction)
        }

    override fun renameTag(oldTag: String, newTag: String): TagOperationReport =
        lib.renameTag(oldTag, newTag).toApp()

    override fun mergeTags(sourceTag: String, targetTag: String): TagOperationReport =
        lib.mergeTags(sourceTag, targetTag).toApp()

    override fun removeTagFromNote(path: String, tag: String): Boolean =
        lib.removeTagFromNote(path, tag)

    override fun savedSearches(): List<SavedSearch> =
        lib.listSavedSearches().map { it.toApp() }

    override fun saveSearch(search: SavedSearch): SavedSearch =
        lib.saveSearch(search.toFfi()).toApp()

    override fun deleteSavedSearch(id: String) =
        lib.deleteSavedSearch(id)

    // Sync (M2b)

    override fun setObserver(observer: LibraryObserver?) {
        lib.setObserver(
            observer?.let { o ->
                object : FfiLibraryObserver {
                    override fun onChange(change: FfiLibraryChange) = o.onChange(change.toApp())
                }
            },
        )
    }

    // ADR 0002: the keys gone from the Keystore (offer the recovery code) or not readable yet.
    // configured: the chosen ways, also while none is connected (Settings lists them after a restart).
    override fun syncStatus(): SyncStatus = lib.syncStatus().toApp().copy(
        configured = lib.configuredTransports().mapNotNull { it.toApp() },
        secretsMissing = lib.syncSecretsMissing(),
        secretsUnavailable = lib.syncSecretsUnavailable(),
    )

    override fun enableSync(serverUrl: String, deviceName: String, platform: String): SyncStatus =
        lib.enableSync(serverUrl, deviceName, platform).toApp()

    override fun disableSync() = lib.disableSync()

    override fun moveSyncServer(serverUrl: String, inviteToken: String?, deleteFromOldServer: Boolean): MoveServerResult =
        lib.moveSyncServer(serverUrl, inviteToken, deleteFromOldServer).toApp()

    override fun deleteOldSyncServer(oldServerUrl: String) =
        lib.deleteOldSyncServer(oldServerUrl)

    override fun pairingOffer(): PairingOffer = lib.pairingOffer().toApp()

    override fun pairingRequest(): PairingRequest? = lib.pairingRequest()?.takeIf { it.id.isNotEmpty() }?.toApp()

    override fun answerPairing(id: String, accept: Boolean) = lib.answerPairing(id, accept)

    override fun devices(): List<DeviceInfo> = lib.devices().map { it.toApp() }

    override fun deviceDetails(id: String): DeviceDetails? = lib.deviceDetails(id)?.toApp()

    override fun syncNotices(): List<SyncNotice> = lib.syncNotices().map { it.toApp() }

    override fun clearSyncNotices() = lib.clearSyncNotices()

    override fun revokeDevice(id: String) = lib.revokeDevice(id)

    override fun recoveryCode(): String = lib.recoveryCode()

    override fun setOnline(online: Boolean) = lib.setOnline(online)

    override fun pause() = lib.pause()

    override fun resume() = lib.resume()

    override fun syncNow() = lib.syncNow()

    override fun setting(key: String): String? = lib.setting(key)

    override fun setSetting(key: String, value: String) = lib.setSetting(key, value)

    override fun setPosition(path: String, pageId: String?) = lib.setPosition(path, pageId)

    override fun handoff(): Handoff? = lib.handoff()?.toApp()

    // LAN and own cloud (M2b part 2)

    override fun setLanAdapter(adapter: LanAdapter?) {
        lib.setLanAdapter(adapter?.let { a ->
            object : FfiLanAdapter {
                override fun startAdvertising(serviceName: String, port: UShort, txt: Map<String, String>) =
                    a.startAdvertising(serviceName, port.toInt(), txt)

                override fun stopAdvertising() = a.stopAdvertising()

                override fun startBrowsing() = a.startBrowsing()

                override fun stopBrowsing() = a.stopBrowsing()
            }
        })
    }

    override fun lanServiceFound(serviceName: String, host: String, port: Int, txt: Map<String, String>) =
        lib.lanServiceFound(serviceName, host, port.coerceIn(0, 65535).toUShort(), txt)

    override fun lanServiceLost(serviceName: String) = lib.lanServiceLost(serviceName)

    override fun setLanEnabled(enabled: Boolean) = lib.setLanEnabled(enabled)

    override fun lanPeers(): List<LanPeer> =
        lib.lanPeers().map { LanPeer(deviceId = it.deviceId, name = it.name, connected = it.connected) }

    override fun cloudAuthStart(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest =
        lib.cloudAuthStart(provider.toFfi(), clientId, redirectUri).toApp()

    override fun cloudAuthFinish(redirectUrl: String, deviceName: String, platform: String): SyncStatus =
        lib.cloudAuthFinish(redirectUrl, deviceName, platform).toApp()

    override fun disableCloudSync(provider: CloudProvider) = lib.disableCloudSync(provider.toFfi())

    override fun enableWebDavSync(url: String, user: String, password: String, deviceName: String, platform: String): SyncStatus =
        insecureMapped { lib.enableWebdavSync(url, user, password, deviceName, platform) }.toApp()

    override fun webDavSyncAccount(): Pair<String, String>? = lib.webdavSyncAccount()?.let { it.url to it.user }

    override fun webDavNeedsHttps(): Boolean = lib.webdavNeedsHttps()

    override fun disableWebDavSync() = lib.disableCloudSync(FfiCloudProvider.WEB_DAV)
}

private fun org.inkstead.core.KeptFont.toApp() = org.inkstead.app.ink.KeptFont(
    id, name, size.toLong(), files.map { org.inkstead.app.ink.KeptFontFile(it.style, it.path) }, used, notes.toInt(),
)

/** The core's plain-http refusal (#877) as the app's [InsecureTransportException]; the rest as they are. */
internal inline fun <T> insecureMapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException.InsecureTransport) {
        throw InsecureTransportException(e.detail)
    }

/** The core's SecretStore on the app's Keystore store (ADR 0002). */
private class CoreSecretStore(private val store: org.inkstead.app.sync.DeviceSecretStore) : FfiSecretStore {
    override fun get(name: String): FfiSecretRead = when (val read = store.get(name)) {
        is org.inkstead.app.sync.SecretRead.Found -> FfiSecretRead.Found(read.value)
        org.inkstead.app.sync.SecretRead.NotFound -> FfiSecretRead.NotFound
        org.inkstead.app.sync.SecretRead.Unavailable -> FfiSecretRead.Unavailable
    }

    override fun set(name: String, value: ByteArray): Boolean = store.set(name, value)

    override fun remove(name: String) = store.remove(name)
}

private class NativeNote(private val note: InkNote) : NoteHandle {
    override fun path(): String = note.path()

    override fun title(): String = note.title()

    override fun retiredByLock(): Boolean = note.retiredByLock()
    override fun text(): String = note.text()

    override fun replace(start: Int, len: Int, text: String) = note.replace(start.toUInt(), len.toUInt(), text)

    override fun setText(text: String) = note.setText(text)

    override fun setTextInParts(text: String) = note.setTextInParts(text)

    override fun undo(): Boolean = note.undo()

    override fun redo(): Boolean = note.redo()

    override fun canUndo(): Boolean = note.canUndo()

    override fun canRedo(): Boolean = note.canRedo()

    override fun takeRemoteEdits(): List<RemoteTextEdit> =
        note.takeRemoteEdits().map { RemoteTextEdit(start = it.start.toInt(), len = it.len.toInt(), text = it.text) }

    override fun save() = note.save()
}

internal class NativeNotebook(internal val nb: InkNotebook) : InkNotebookHandle {
    override fun exportWhiteboard(page: String, area: InkRect?, background: Boolean, format: String): ByteArray =
        nb.exportWhiteboard(page, area?.let { FfiRect(it.x, it.y, it.width, it.height) }, background, format)

    override val id: String = nb.id()
    override val title: String = nb.title()

    override fun pages(): List<PageSummary> = nb.pages().map { it.toApp() }

    override fun addPage(at: Int, template: String): PageSummary = nb.addPage(at.toUInt(), template).toApp()

    override fun movePage(from: Int, to: Int) = nb.movePage(from.toUInt(), to.toUInt())

    override fun duplicatePage(pageId: String): PageSummary = nb.duplicatePage(pageId).toApp()

    override fun deletePage(pageId: String) = nb.deletePage(pageId)

    override fun deletedPages(): List<DeletedPage> =
        nb.deletedPages().map { DeletedPage(it.page.toApp(), it.deletedMs, it.daysLeft.toInt()) }

    override fun restorePage(pageId: String): PageSummary = nb.restorePage(pageId).toApp()

    override fun setTemplate(pageId: String, template: String) = nb.setTemplate(pageId, template)

    override fun setBookmark(pageId: String, bookmarked: Boolean) = nb.setBookmark(pageId, bookmarked)

    override fun rotatePages(pageIds: List<String>, quarters: Int): List<PageSummary> =
        nb.rotatePages(pageIds, quarters).map { it.toApp() }

    override fun openPage(pageId: String): InkPageHandle = NativePage(nb.openPage(pageId))

    override fun pageSvg(pageId: String): String = nb.pageSvg(pageId)

    override fun pagesToRecognize(): List<String> = nb.pagesToRecognizeForSearch()
}

internal class NativePage(internal val page: InkPage) : InkPageHandle {
    override fun summary(): PageSummary = page.summary().toApp()

    override fun strokes(): List<StrokeView> = page.strokes().map { it.toApp() }

    override fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView =
        page.addStroke(style.toFfi(), points.map { it.toFfi() }).toApp()

    override fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange =
        page.eraseStrokesAt(path.map { it.toFfi() }, radius).toApp()

    override fun erasePartial(path: List<InkPoint>, radius: Float): PageChange =
        page.erasePartial(path.map { it.toFfi() }, radius).toApp()

    override fun selectLasso(polygon: FloatArray): List<String> = page.selectLasso(polygon.toList())

    override fun transform(ids: List<String>, m: Affine): PageChange = page.transform(ids, m.toFfi()).toApp()

    override fun delete(ids: List<String>): PageChange = page.delete(ids).toApp()

    override fun undo(): PageChange = page.undo().toApp()

    override fun redo(): PageChange = page.redo().toApp()

    override fun canUndo(): Boolean = page.canUndo()

    override fun canRedo(): Boolean = page.canRedo()

    override fun takeRemoteChange(): PageChange = page.takeRemoteChange().toApp()

    override fun save() = page.save()

    override fun recognizedText(): String? = page.recognizedPageText()

    override val canRecognize: Boolean get() = canRecognizePages

    override fun recognizePage(): String? = page.recognizePageText()

    override fun recognizedWords(): List<org.inkstead.app.ink.RecognizedWordInfo> = page.recognizedWordList()

    override fun correctRecognizedWord(strokes: List<String>, text: String): Boolean = page.correctWord(strokes, text)

    override fun readStrokes(ids: List<String>): String? = page.readStrokeText(ids)
}

// By name, so this compiles against bindings with and without the M4 tools (CALLIGRAPHY,
// SOFT_PAINT, BRUSH, TAPE). A tool the other side does not know draws as a ballpoint.
internal fun PenTool.toFfi(): FfiPenTool =
    FfiPenTool.entries.firstOrNull { it.name.replace("_", "").equals(name, ignoreCase = true) } ?: FfiPenTool.BALLPOINT

internal fun FfiPenTool.toApp(): PenTool =
    PenTool.entries.firstOrNull { it.name.equals(name.replace("_", ""), ignoreCase = true) } ?: PenTool.Ballpoint

internal fun StrokeStyle.toFfi() = FfiStrokeStyle(tool = tool.toFfi(), color = color, width = width)

internal fun FfiStrokeStyle.toApp() = StrokeStyle(tool = tool.toApp(), color = color, width = width)

internal fun InkPoint.toFfi() = FfiInkPoint(
    x = x,
    y = y,
    pressure = pressure,
    altitude = altitude,
    azimuth = azimuth,
    tMs = tMs.coerceAtLeast(0).toUInt(),
)

internal fun FfiRect.toApp() = InkRect(x = x, y = y, width = width, height = height)

private fun FfiStrokeView.toApp() = StrokeView(
    id = id,
    style = style.toApp(),
    bbox = bbox.toApp(),
    outline = outline.toFloatArray(),
    opacity = opacity,
)

private fun FfiPageChange.toApp() = PageChange(added = added.map { it.toApp() }, removed = removed)

private fun FfiPageSummary.toApp() = PageSummary(
    id = id,
    index = index.toInt(),
    template = template,
    width = width,
    height = height,
    bookmarked = bookmarked,
    modifiedMs = modifiedMs,
    rotation = rotation.toInt(),
)

private fun FfiPenPreset.toApp() = PenPreset(id = id, name = name, style = style.toApp())

private fun PenPreset.toFfi() = FfiPenPreset(id = id, name = name, style = style.toFfi())

internal fun Affine.toFfi() = FfiAffine(a = a, b = b, c = c, d = d, tx = tx, ty = ty)

private fun Int.toLimit(): UInt = coerceAtLeast(0).toUInt()

private fun FfiItemKind.toApp(): ItemKind = when (this) {
    FfiItemKind.FOLDER -> ItemKind.Folder
    FfiItemKind.NOTEBOOK -> ItemKind.Notebook
    FfiItemKind.NOTE -> ItemKind.Note
    FfiItemKind.FILE -> ItemKind.File
}

private fun SortField.toFfi(): FfiSortField = when (this) {
    SortField.Name -> FfiSortField.NAME
    SortField.Modified -> FfiSortField.MODIFIED
    SortField.Created -> FfiSortField.CREATED
    SortField.Size -> FfiSortField.SIZE
    SortField.Kind -> FfiSortField.KIND
}

private fun SortOrder.toFfi() = FfiSortOrder(field = field.toFfi(), ascending = ascending, foldersFirst = foldersFirst)

internal fun FfiLibraryItem.toApp() = withTitleHidden(withLooks(itemWithoutLooks()))

private fun FfiLibraryItem.itemWithoutLooks() = LibraryItem(
    path = path,
    name = name,
    kind = kind.toApp(),
    parent = parent,
    modifiedMs = modifiedMs,
    createdMs = createdMs,
    size = size.toLong(),
    childCount = childCount.toInt(),
    notebookId = notebookId,
    encrypted = isEncryptedItem(),
)

private fun FfiTrashEntry.toApp() = TrashEntry(
    id = id,
    name = name,
    kind = kind.toApp(),
    originalParent = originalParent,
    trashedMs = trashedMs,
    daysLeft = daysLeft.toInt(),
    locked = locked,
)

private fun FfiIndexStatus.toApp() = IndexStatus(indexed = indexed.toInt(), total = total.toInt(), ready = ready)

private fun FfiSearchHit.toApp() = SearchHit(
    path = path,
    title = title,
    kind = kind.toApp(),
    snippet = snippet,
    line = line.toInt(),
)

internal fun FfiLinkRef.toApp() = LinkRef(
    sourcePath = sourcePath,
    sourceTitle = sourceTitle,
    line = line.toInt(),
    context = context,
)

private fun FfiMdSpan.toApp() = MdSpan(start = start.toInt(), end = end.toInt(), kind = kind.toApp(), level = level.toInt())

private fun FfiMdSpanKind.toApp(): MdSpanKind = when (this) {
    FfiMdSpanKind.HEADING -> MdSpanKind.Heading
    FfiMdSpanKind.BOLD -> MdSpanKind.Bold
    FfiMdSpanKind.ITALIC -> MdSpanKind.Italic
    FfiMdSpanKind.STRIKE -> MdSpanKind.Strike
    FfiMdSpanKind.HIGHLIGHT -> MdSpanKind.Highlight
    FfiMdSpanKind.INLINE_CODE -> MdSpanKind.InlineCode
    FfiMdSpanKind.CODE_BLOCK -> MdSpanKind.CodeBlock
    FfiMdSpanKind.QUOTE -> MdSpanKind.Quote
    FfiMdSpanKind.LIST_MARKER -> MdSpanKind.ListMarker
    FfiMdSpanKind.TASK_OPEN -> MdSpanKind.TaskOpen
    FfiMdSpanKind.TASK_DONE -> MdSpanKind.TaskDone
    FfiMdSpanKind.LINK -> MdSpanKind.Link
    FfiMdSpanKind.WIKILINK -> MdSpanKind.Wikilink
    FfiMdSpanKind.EMBED -> MdSpanKind.Embed
    FfiMdSpanKind.TAG -> MdSpanKind.Tag
    FfiMdSpanKind.URL -> MdSpanKind.Url
    FfiMdSpanKind.FRONT_MATTER -> MdSpanKind.FrontMatter
    FfiMdSpanKind.RULE -> MdSpanKind.Rule
    FfiMdSpanKind.TABLE -> MdSpanKind.Table
    FfiMdSpanKind.MATH -> MdSpanKind.Math
    FfiMdSpanKind.COMMENT -> MdSpanKind.Comment
    FfiMdSpanKind.SYNTAX -> MdSpanKind.Syntax
    // M6 kinds (CALLOUT, MATH_BLOCK and so on), by name, so this compiles with and without them.
    else -> MdSpanKind.entries.firstOrNull { it.name.equals(name.replace("_", ""), ignoreCase = true) } ?: MdSpanKind.Syntax
}

private fun FfiSyncState.toApp(): SyncState = when (this) {
    FfiSyncState.OFF -> SyncState.Off
    FfiSyncState.CONNECTING -> SyncState.Connecting
    FfiSyncState.ONLINE -> SyncState.Online
    FfiSyncState.OFFLINE -> SyncState.Offline
    FfiSyncState.ERROR -> SyncState.Error
}

private fun FfiSyncStatus.toApp() = SyncStatus(
    state = state.toApp(),
    server = server,
    pending = pending.toInt(),
    lastSyncedMs = lastSyncedMs,
    deviceCount = deviceCount.toInt(),
    message = message,
    transports = transports.mapNotNull { it.toApp() },
    lanPeers = lanPeers.toInt(),
    lastChangeDevice = lastChangeDevice,
    lastChangeMs = lastChangeMs,
)

// By name, so this compiles against bindings with and without the M8 ONE_DRIVE. A transport
// the app does not know yet is left out of the status.
private fun FfiTransport.toApp(): Transport? =
    Transport.entries.firstOrNull { it.name.equals(name.replace("_", ""), ignoreCase = true) }

// Older bindings have no ONE_DRIVE; asking for it there fails like any other sign-in error.
private fun CloudProvider.toFfi(): FfiCloudProvider =
    FfiCloudProvider.entries.firstOrNull { it.name.replace("_", "").equals(name, ignoreCase = true) }
        ?: throw UnsupportedOperationException("$name is not available in this build.")

private fun FfiCloudAuthRequest.toApp() = CloudAuthRequest(url = url, state = state)

private fun FfiDeviceInfo.toApp() = DeviceInfo(
    id = id,
    name = name,
    platform = platform,
    lastSeenMs = lastSeenMs,
    thisDevice = thisDevice,
    fingerprint = fingerprint,
    joinedMs = joinedMs,
)

private fun FfiDeviceDetails.toApp() = DeviceDetails(
    id = id,
    name = name,
    platform = platform,
    lastSeenMs = lastSeenMs,
    thisDevice = thisDevice,
    fingerprint = fingerprint,
    joinedMs = joinedMs,
    transports = transports.mapNotNull { it.toApp() },
    pending = pending.toInt(),
    online = online,
)

private fun FfiMoveServerResult.toApp() = MoveServerResult(
    previousServer = previousServer,
    newServer = newServer,
    unmovableFiles = unmovableFiles,
    oldServerDeleted = oldServerDeleted,
    oldServerDeleteError = oldServerDeleteError,
    status = status.toApp(),
)

private fun FfiSyncNoticeLevel.toApp(): SyncNoticeLevel = when (this) {
    FfiSyncNoticeLevel.INFO -> SyncNoticeLevel.Info
    FfiSyncNoticeLevel.WARNING -> SyncNoticeLevel.Warning
    FfiSyncNoticeLevel.ERROR -> SyncNoticeLevel.Error
}

private fun FfiSyncNotice.toApp() = SyncNotice(
    id = id.toLong(),
    timestampMs = timestampMs,
    level = level.toApp(),
    code = code,
    message = message,
    detail = detail,
)

private fun FfiTagOperationReport.toApp() = TagOperationReport(
    changedNotes = changedNotes.toInt(),
    skippedLockedNotes = skippedLockedNotes.toInt(),
)

private fun FfiSavedSearch.toApp() = SavedSearch(
    id = id,
    name = name,
    query = query,
    folder = folder,
    tag = tag,
    kind = kind,
)

private fun SavedSearch.toFfi() = FfiSavedSearch(
    id = id,
    name = name,
    query = query,
    folder = folder,
    tag = tag,
    kind = kind,
)

private fun FfiPairingOffer.toApp() = PairingOffer(qrPayload = qrPayload, code = code, expiresMs = expiresMs, words = words)

private fun FfiPairingRequest.toApp() = PairingRequest(id = id, deviceName = deviceName, platform = platform, confirmCode = confirmCode)

private fun FfiHandoff.toApp() = Handoff(path = path, pageId = pageId, deviceName = deviceName, atMs = atMs)

// By name, so older bindings without the M8 kinds (Presence, Members) compile too.
private fun FfiChangeKind.toApp(): ChangeKind = when (name) {
    "TREE" -> ChangeKind.Tree
    "DOCUMENT" -> ChangeKind.Document
    "SETTINGS" -> ChangeKind.Settings
    "HANDOFF" -> ChangeKind.Handoff
    "PRESENCE" -> ChangeKind.Presence
    "MEMBERS" -> ChangeKind.Members
    else -> ChangeKind.Status
}

private fun FfiLibraryChange.toApp() = LibraryChange(kind = kind.toApp(), path = path)
