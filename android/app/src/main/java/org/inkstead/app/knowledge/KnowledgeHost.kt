// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.lumen.extras.extrasOn
import org.inkstead.app.lumen.extras.OfflineGuide
import org.inkstead.app.lumen.knowledge.knowledgeOn
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.slides.SlidesScreen
import org.inkstead.app.tasks.CalendarTxtScreen
import org.inkstead.app.tasks.ReminderPermissionHost
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TasksScreen
import org.inkstead.app.tasks.TodoTxtScreen
import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.Place

/*
 * The M6 part of the app frame: the routes, the screens for M6 places and files, the sidebar
 * entries, app links and reminder scheduling. The frame calls each with one added line.
 */

/** What the M6 screens may ask of the frame. Set by [KnowledgeAppEffects]. */
object KnowledgeNav {
    var openPath: (String, Int?) -> Unit = { _, _ -> }
    var openDoc: (OpenDoc) -> Unit = {}
    var go: (Place) -> Unit = {}
}

/** An app link waiting for the frame (from a notification, the widget, the tile or a shortcut). */
object PendingLink {
    var uri by mutableStateOf<String?>(null)

    fun take(intent: Intent?) {
        val data = intent?.dataString ?: return
        // M8: an invite link opens the join screen instead (SYN-25).
        if (org.inkstead.app.collab.CollabText.looksLikeInvite(data)) {
            org.inkstead.app.collab.PendingInvite.link = data
            return
        }
        if (data.startsWith("inkstead://")) uri = data
    }
}

/**
 * Hands `inkstead://` links to the app: notifications, the widget, the tile and app shortcuts
 * start this, it passes the link on and brings the main activity to the front.
 */
class KnowledgeLinkActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        forward(intent)
    }

    // The same link twice (a widget's capture link, a reminder tapped again) may come back to
    // this activity instead of a new one.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        forward(intent)
    }

    private fun forward(intent: Intent?) {
        PendingLink.take(intent)
        // A reminder's notification: the opened task gets the reminder's bar (flow 9, Notify A4).
        org.inkstead.app.tasks.ArrivedReminder.take(intent)
        val main = Intent().setClassName(this, "org.inkstead.app.MainActivity")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        runCatching { startActivity(main) }
        finish()
    }
}

/** The M6 screen for a library item, or null when it opens as before. */
fun knowledgeDocFor(context: Context, item: LibraryItem): OpenDoc.Knowledge? {
    if (item.kind != ItemKind.File) return null
    val settings = KnowledgeSettings.forApp(context)
    return KnowledgeRoutes.docFor(item.path, settings[KnowledgeSettings.TODO_PATH], settings[KnowledgeSettings.CALENDAR_PATH])
}

/**
 * The frame's M6 duties: binds [KnowledgeNav], follows app links, opens today's daily note at
 * launch when that is on, schedules reminders, and asks for the reminder permissions.
 */
@Composable
fun KnowledgeAppEffects(
    repository: InkRepository,
    openPath: (String, Int?) -> Unit,
    /** Opens the item unless the app is locked by then; the last argument runs only when it opens (OutsideOpen). */
    openFromOutside: suspend (String, Int?, org.inkstead.app.tasks.ArrivedReminder.Found?, () -> Unit) -> Boolean,
    openNotebookFromOutside: suspend (String, () -> Unit) -> Boolean,
    openDoc: (OpenDoc) -> Unit,
    go: (Place) -> Unit,
    snackbar: androidx.compose.material3.SnackbarHostState? = null,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    SideEffect {
        KnowledgeNav.openPath = openPath
        KnowledgeNav.openDoc = openDoc
        KnowledgeNav.go = go
    }
    val settings = remember { KnowledgeSettings.forApp(context) }
    LaunchedEffect(repository) {
        runCatching { settings.loadFrom(repository) }
        settings.syncWriter = { key, value -> repository.setSetting(key, value) }
        Reminders.reschedule(context)
    }
    val lock = org.inkstead.app.encryption.AppLockController.of(context)

    /**
     * Opens what was just made. When the app locked meanwhile it opens after the unlock, and is never made twice. If
     * this screen is made again before the unlock, the new one opens it (1019-8).
     */
    suspend fun openMadeNote(note: OutsideOpen.Made) =
        OutsideOpen.openMade(note, { lock.locked }) { opened -> openFromOutside(note.path, null, null, opened) }

    suspend fun openMade(path: String) = openMadeNote(OutsideOpen.Made(repository.library, path))
    LaunchedEffect(repository) {
        // Undispatched: each note is waited for at once, so another window that starts now doesn't take it too.
        for (note in OutsideOpen.leftMade(repository.library)) {
            launch(start = kotlinx.coroutines.CoroutineStart.UNDISPATCHED) { openMadeNote(note) }
        }
    }
    // A note whose old wait ends after this screen looked is handed on here (1019-11).
    androidx.compose.runtime.DisposableEffect(repository) {
        val stop = OutsideOpen.addTaker(
            OutsideOpen.Taker(repository.library) { note ->
                scope.launch(start = kotlinx.coroutines.CoroutineStart.UNDISPATCHED) { openMadeNote(note) }
            },
        )
        onDispose { stop() }
    }
    var launched by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(repository) {
        if (launched) return@LaunchedEffect
        launched = true
        if (settings.bool(KnowledgeSettings.DAILY_ON_LAUNCH) && PendingLink.uri == null) {
            runCatching { repository.know { dailyNote("") } }.onSuccess { openMade(it.path) }
        }
    }
    val link = PendingLink.uri
    // Security review of ORG-20: links come from anywhere, a web page too. Nothing runs while the
    // app is locked (the effect runs again once it is unlocked), and a link that writes or records
    // asks the person first (LinkSafety).
    val locked = lock.locked
    suspend fun follow(l: KnowledgeRoutes.Link) {
        when (l) {
            is KnowledgeRoutes.Link.Go -> go(l.place)
            // ORG-20: the assistant's words go into the search field; the search runs as when typed.
            is KnowledgeRoutes.Link.Find -> {
                org.inkstead.app.ui.SearchRequest.query = l.query
                go(Place.Search)
            }
            // Handled below: it waits until it really opens.
            is KnowledgeRoutes.Link.Open, is KnowledgeRoutes.Link.OpenNotebook -> Unit
            KnowledgeRoutes.Link.Daily -> runCatching { repository.know { dailyNote("") } }.onSuccess {
                repository.changed()
                openMade(it.path)
            }
            is KnowledgeRoutes.Link.Capture -> runCatching { repository.know { quickCapture(l.kind, l.via) } }.onSuccess {
                repository.changed()
                openMade(it.path)
            }
            is KnowledgeRoutes.Link.NewNote -> runCatching { repository.know { assistantNewNote(l.text, lock.locked, lock.capturesWhileLocked) } }.onSuccess {
                repository.changed()
                openMade(it.path)
            }
            is KnowledgeRoutes.Link.AddToNote -> runCatching {
                repository.know { assistantAddToNote(l.path, l.text, lock.locked, lock.capturesWhileLocked) }
            }.onSuccess {
                repository.changed()
                openMade(l.path)
            }
            // Only after the person said yes: the recording starts as Voice notes opens.
            KnowledgeRoutes.Link.Record -> {
                org.inkstead.app.speech.VoiceNotesRequest.recordOnOpen = true
                go(Place.VoiceNotes)
            }
            is KnowledgeRoutes.Link.AddTask -> runCatching { repository.know { assistantAddTask(l.text, l.due, lock.locked, lock.capturesWhileLocked) } }.onSuccess {
                repository.changed()
                go(Place.Tasks)
            }
        }
    }
    LaunchedEffect(link, locked) {
        val uri = link ?: return@LaunchedEffect
        val l = KnowledgeRoutes.parseLink(uri)
        if (l == null) {
            PendingLink.uri = null
            return@LaunchedEffect
        }
        when (LinkSafety.step(l, locked, lock.capturesWhileLocked)) {
            LinkSafety.Step.AfterUnlock -> return@LaunchedEffect
            LinkSafety.Step.Follow -> when (l) {
                is KnowledgeRoutes.Link.OpenNotebook -> OutsideOpen.untilOpened({ lock.locked }) {
                    openNotebookFromOutside(l.id) { if (PendingLink.uri == uri) PendingLink.uri = null }
                }
                is KnowledgeRoutes.Link.Open -> {
                    // The link and its reminder keep waiting until the item opens, even if App Lock engages first.
                    OutsideOpen.untilOpened({ lock.locked }) {
                        openFromOutside(l.path, l.line, org.inkstead.app.tasks.ArrivedReminder.find(repository, l.path)) {
                            if (PendingLink.uri == uri) PendingLink.uri = null
                        }
                    }
                }
                else -> {
                    PendingLink.uri = null
                    scope.launch { follow(l) }
                }
            }
            LinkSafety.Step.Confirm -> {
                PendingLink.uri = null
                val host = snackbar ?: return@LaunchedEffect
                val (question, action) = linkQuestion(context, l)
                scope.launch {
                    val answer = host.showSnackbar(
                        question, actionLabel = action, withDismissAction = true,
                        duration = androidx.compose.material3.SnackbarDuration.Indefinite,
                    )
                    if (answer == androidx.compose.material3.SnackbarResult.ActionPerformed) follow(l)
                }
            }
        }
    }
    ReminderPermissionHost()
    KnowledgeNewFlowHost(repository, openPath)
}

/** A database view, todo.txt, calendar.txt or a slide show, full screen. */
@Composable
fun KnowledgeDocHost(repository: InkRepository, doc: OpenDoc.Knowledge, onClose: () -> Unit, onOpenPath: (String, Int?) -> Unit) {
    androidx.activity.compose.BackHandler(onBack = onClose)
    if (doc.kind == KnowledgeRoutes.SLIDES) {
        // Slides go edge to edge and pad their own controls.
        SlidesScreen(repository, doc.path, onClose = onClose)
        return
    }
    // Full screen over the frame, so keep clear of the status bar, the gesture bar and the keyboard
    // (the title bar was drawn under the clock, the add field under the gesture handle).
    androidx.compose.foundation.layout.Box(
        androidx.compose.ui.Modifier
            .fillMaxSize()
            .background(org.inkstead.app.design.LocalInkColors.current.run { if (doc.kind == KnowledgeRoutes.BASE && knowledgeOn) surfaceGrouped else surface })
            .windowInsetsPadding(androidx.compose.foundation.layout.WindowInsets.safeDrawing),
    ) {
        when (doc.kind) {
            KnowledgeRoutes.BASE -> BaseScreen(repository, doc.path, onBack = onClose, onOpen = { onOpenPath(it, null) })
            KnowledgeRoutes.TODO -> TodoTxtScreen(repository, doc.path, onBack = onClose, onOpenPath = onOpenPath)
            KnowledgeRoutes.CALENDAR -> CalendarTxtScreen(repository, doc.path, onBack = onClose)
            else -> onClose()
        }
    }
}

/** The content of an M6 place in the sidebar. */
@Composable
fun KnowledgePlaceContent(repository: InkRepository, place: Place, onOpenPath: (String, Int?) -> Unit) {
    val context = LocalContext.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    when {
        place == Place.Knowledge("knowledge") && knowledgeOn -> KnowledgeHome(repository, onOpenPath)
        place == Place.Knowledge("help") && extrasOn ->
            OfflineGuide(news = false)
        place == Place.Knowledge("news") && extrasOn ->
            OfflineGuide(news = true)
        place == Place.Tasks -> TasksScreen(repository, onOpenPath)
        place is Place.Knowledge && place.view == KnowledgeRoutes.TODAY -> org.inkstead.app.lumen.today.TodayPlace(repository, onOpenPath, onOpenStudy = org.inkstead.app.lumen.shell.LocalOpenStudy.current)
        place is Place.Knowledge && place.view == KnowledgeRoutes.TODO ->
            TodoTxtScreen(repository, settings[KnowledgeSettings.TODO_PATH], onBack = null, onOpenPath = onOpenPath)
        place is Place.Knowledge && place.view == KnowledgeRoutes.CALENDAR ->
            CalendarTxtScreen(repository, settings[KnowledgeSettings.CALENDAR_PATH], onBack = null)
        else -> org.inkstead.app.lumen.today.TodayPlace(repository, onOpenPath, onOpenStudy = org.inkstead.app.lumen.shell.LocalOpenStudy.current)
    }
}

@Composable
fun knowledgePlaceTitle(place: Place.Knowledge): String = when (place.view) {
    org.inkstead.app.ai.LUMEN_AI_ROUTE -> stringResource(R.string.lumen_area_ai)
    KnowledgeRoutes.TODO -> "todo.txt"
    KnowledgeRoutes.CALENDAR -> "calendar.txt"
    else -> stringResource(knowledgeEntries().firstOrNull { it.view == place.view }?.title ?: R.string.kb_today)
}

/** Sidebar entries: Today (Tasks is already there). todo.txt and calendar.txt are in the Tasks Views menu (T4). */
@Composable
fun KnowledgeSidebarEntries(place: Place, onPlace: (Place) -> Unit) {
    listOf(
        Triple(KnowledgeRoutes.TODAY, stringResource(R.string.kb_today), R.drawable.ic_today),
    ).forEach { (view, label, icon) ->
        KbDrawerRow(label, icon, selected = place == Place.Knowledge(view), tag = "sidebar-$view") { onPlace(Place.Knowledge(view)) }
    }
}

@Composable
private fun KbDrawerRow(label: String, icon: Int, selected: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    NavigationDrawerItem(
        label = { Text(label, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        icon = { Icon(painterResource(icon), contentDescription = null) },
        selected = selected,
        onClick = onClick,
        shape = MaterialTheme.shapes.medium,
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = ink.accentContainer,
            selectedTextColor = ink.onAccentContainer,
            selectedIconColor = ink.onAccentContainer,
            unselectedContainerColor = ink.surface,
            unselectedTextColor = ink.onSurface,
            unselectedIconColor = ink.onSurface,
        ),
        modifier = Modifier.heightIn(min = InkTokens.Size.hitTarget).testTag(tag),
    )
}

/** The phone's Today and Tasks tabs. */
@Composable
fun KnowledgePhoneTab(repository: InkRepository, today: Boolean) {
    if (today) {
        org.inkstead.app.lumen.today.TodayPlace(
            repository, onOpenPath = { p, l -> KnowledgeNav.openPath(p, l) },
            onOpenStudy = org.inkstead.app.lumen.shell.LocalOpenStudy.current,
        )
    } else {
        TasksScreen(repository, onOpenPath = { p, l -> KnowledgeNav.openPath(p, l) }, sidebarViews = false)
    }
}

/** The question a link that writes or records asks first, and its button. */
private fun linkQuestion(context: Context, link: KnowledgeRoutes.Link): Pair<String, String> {
    fun short(text: String) = text.trim().let { if (it.length > 80) it.take(79) + "…" else it }
    return when (link) {
        is KnowledgeRoutes.Link.NewNote -> context.getString(R.string.kb_link_ask_new, short(link.text)) to
            context.getString(R.string.kb_link_make)
        is KnowledgeRoutes.Link.AddToNote -> context.getString(
            R.string.kb_link_ask_add, short(link.text), link.path.substringAfterLast('/').removeSuffix(".md"),
        ) to context.getString(R.string.kb_link_add)
        is KnowledgeRoutes.Link.AddTask -> context.getString(R.string.kb_link_ask_task, short(link.text)) to
            context.getString(R.string.kb_link_add)
        else -> context.getString(R.string.kb_link_ask_record) to context.getString(R.string.kb_link_record)
    }
}

internal data class KnowledgeEntry(val view: String, val title: Int, val icon: Int)

@Composable
internal fun knowledgeEntries(repository: InkRepository? = null): List<KnowledgeEntry> = buildList {
    if (repository != null && org.inkstead.app.ai.showAssistantPlace(repository)) {
        add(KnowledgeEntry(org.inkstead.app.ai.LUMEN_AI_ROUTE, R.string.lumen_area_ai, R.drawable.ic_ai))
    }
    if (knowledgeOn) add(KnowledgeEntry("knowledge", R.string.lumen_area_knowledge, R.drawable.ic_graph))
    if (extrasOn) {
        add(KnowledgeEntry("news", R.string.lk_news, R.drawable.ic_star))
        add(KnowledgeEntry("help", R.string.lk_help, R.drawable.ic_help_circle))
    }
}
