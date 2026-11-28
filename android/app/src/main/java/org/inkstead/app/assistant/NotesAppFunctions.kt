// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.assistant

import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import androidx.annotation.RequiresApi
import androidx.appfunctions.AppFunctionDeclaration
import androidx.appfunctions.AppFunctionElementNotFoundException
import androidx.appfunctions.AppFunctionSerializable
import androidx.appfunctions.AppFunctionService
import androidx.appfunctions.AppFunctionServiceEntryPoint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.knowledge.KnowledgeLinkActivity
import org.inkstead.app.knowledge.know
import org.inkstead.app.knowledge.knowledge

/** A note the assistant can show and open: its title, and what opens it in Inkstead. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class AssistantNote(
    /** The note's title, as in the library. */
    val title: String,
    /** Where the note is in the library, to open it again with openNote. */
    val path: String,
    /** Opens the note in Inkstead; Inkstead asks to unlock first when it is locked. */
    val open: PendingIntent,
)

/**
 * ORG-20 on Android 16 and later: Inkstead's actions as App Functions, for Gemini and other system agents. They take
 * the same core paths as the App Actions links (res/xml/shortcuts_knowledge.xml, KnowledgeRoutes) and show the
 * assistant only what system search may show (AssistantNotes): titles, never text; never an encrypted note or a locked
 * notebook; nothing while "Show notes to the system assistant" is off. Starting a recording only opens Inkstead, which
 * asks the person first. KSP makes the service, NotesAppFunctionService, and its schema in assets.
 */
@RequiresApi(36)
@AppFunctionServiceEntryPoint(
    serviceName = "NotesAppFunctionService",
    appFunctionXmlFileName = "notes_app_functions",
)
abstract class BaseNotesAppFunctionService : AppFunctionService() {
    private val repository: InkRepository by lazy { InkRepository.shared(applicationContext) }

    /**
     * Makes a new note in Inkstead's inbox with the given text, and returns it.
     *
     * @param text What the note says. Empty makes an empty note to write in.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun createNote(text: String?): AssistantNote {
        val lock = AppLockController.of(applicationContext)
        val item = repository.know { assistantNewNote(AssistantNotes.noteText(text), lock.locked, lock.capturesWhileLocked) }
        repository.changed()
        return AssistantNote(item.name, item.path, openIntent(AssistantNotes.openLink(item.path)))
    }

    /**
     * Finds notes and notebooks in Inkstead whose title or text matches the words, best match first. Returns titles
     * only.
     *
     * @param query The words to look for.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun findNotes(query: String): List<AssistantNote> {
        val words = query.trim()
        if (words.isEmpty()) return emptyList()
        val found = withContext(Dispatchers.IO) {
            val allowed = runCatching { repository.knowledge.systemSearchItems() }.getOrDefault(emptyList())
            if (allowed.isEmpty()) return@withContext emptyList()
            AssistantNotes.allowed(repository.library.search(words, AssistantNotes.MAX_RESULTS * 3), allowed)
        }
        return found.map { AssistantNote(it.title, it.path, openIntent(AssistantNotes.openLink(it.path))) }
    }

    /**
     * Opens a note in Inkstead.
     *
     * @param path The note's path, as findNotes or createNote returned it.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun openNote(path: String): AssistantNote {
        val note = withContext(Dispatchers.IO) {
            AssistantNotes.find(path, runCatching { repository.knowledge.systemSearchItems() }.getOrDefault(emptyList()))
        } ?: throw AppFunctionElementNotFoundException("No note at this path that Inkstead may show.")
        return AssistantNote(note.title, note.path, openIntent(AssistantNotes.openLink(note.path)))
    }

    /**
     * Starts a voice recording in Inkstead. Inkstead opens and asks before the microphone turns on.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun startRecording(): PendingIntent = openIntent(AssistantNotes.RECORD_LINK)

    /** The app link as an intent for the assistant to start; the link activity does the rest, as for App Actions. */
    private fun openIntent(link: String): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(link))
            .setClass(applicationContext, KnowledgeLinkActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(applicationContext, link.hashCode(), intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }
}
