// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.ai.AiListenService
import org.inkstead.app.ai.ListenVoices
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.listen.ListenMath
import org.inkstead.app.listen.ListenUtterance
import org.inkstead.app.listen.ListenVoice
import org.readium.r2.shared.ExperimentalReadiumApi
import org.readium.r2.shared.publication.Locator
import org.readium.r2.shared.publication.Publication
import org.readium.r2.shared.publication.services.content.Content
import org.readium.r2.shared.publication.services.content.content

@OptIn(ExperimentalReadiumApi::class)
private suspend fun chapterScript(book: Publication, start: Locator, service: AiListenService) =
    withContext(Dispatchers.IO) {
        val chapter = hrefKey(start.href.toString())
        val language = book.metadata.languages.firstOrNull() ?: Locale.getDefault().toLanguageTag()
        val iter = book.content(start)?.iterator() ?: return@withContext emptyList<ListenUtterance>()
        val text = StringBuilder()
        while (iter.hasNext()) {
            ensureActive()
            val element = iter.next()
            if (hrefKey(element.locator.href.toString()) != chapter) break
            if (element is Content.TextualElement) element.text?.let { text.append(it).append("\n\n") }
        }
        service.listenScriptOf(text.toString(), language).flatMap { piece ->
            speechChunks(piece.text, TextToSpeech.getMaxSpeechInputLength()).map {
                piece.copy(text = it, lang = piece.lang.ifBlank { language })
            }
        }
    }

internal fun speechChunks(text: String, limit: Int): List<String> = buildList {
    require(limit >= 2)
    var start = 0
    while (start < text.length) {
        var end = minOf(start + limit, text.length)
        if (end < text.length && text[end - 1].isHighSurrogate()) end--
        add(text.substring(start, end))
        start = end
    }
}

internal fun installedVoices(voices: List<ListenVoice>, lang: String) =
    voices.filter { it.quality > 0 && ListenVoices.sameLanguage(it.lang, lang) }

/** Invalidate queued utterance callbacks on pause, focus loss and book disposal. */
internal class SpeechSession(
    private val request: () -> Boolean,
    private val stopAndAbandon: () -> Unit,
) {
    private var generation = 0L
    var playing by mutableStateOf(false)
        private set
    private var closed = false

    fun start(): Boolean {
        if (closed || playing || !request()) return false
        playing = true
        return true
    }

    fun nextId() = (++generation).toString()
    fun accepts(id: String?) = playing && generation.toString() == id

    fun pause() {
        if (!playing) return
        playing = false
        generation++
        stopAndAbandon()
    }

    fun close() {
        closed = true
        pause()
    }
}

// Queue one utterance at a time. A late callback from before a pause cannot restart speech.
private class BookSpeech(private val context: Context, private val service: AiListenService) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    private val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes).setWillPauseWhenDucked(true)
        .setOnAudioFocusChangeListener({ if (it < 0) pause() }, main).build()
    private var closed = false
    private var script = emptyList<ListenUtterance>()
    private var offline = emptyList<android.speech.tts.Voice>()
    private var voices = emptyList<ListenVoice>()
    private var ready by mutableStateOf(false)
    val playing get() = session.playing
    var error by mutableStateOf<String?>(null)
        private set
    var position by mutableIntStateOf(0)
        private set
    var count by mutableIntStateOf(0)
        private set

    private val tts = TextToSpeech(context.applicationContext) { status ->
        main.post { if (!closed) initialize(status) }
    }

    private val session = SpeechSession(
        request = { audio.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED },
        stopAndAbandon = {
            tts.stop()
            audio.abandonAudioFocusRequest(request)
        },
    )

    private fun initialize(status: Int) {
        if (status != TextToSpeech.SUCCESS) {
            error = context.getString(R.string.book_speech_failed)
            return
        }
        tts.setAudioAttributes(attributes)
        offline = tts.voices.orEmpty().filter {
            !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
        }
        voices = offline.map { ListenVoice(it.name, it.locale.toLanguageTag(), ListenMath.quality(it.quality, false)) }
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) = Unit
            override fun onDone(id: String?) { main.post {
                if (session.accepts(id)) {
                    position++
                    if (position == count) {
                        pause()
                        position = 0
                    } else speak()
                }
            } }
            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) { main.post {
                if (session.accepts(id)) fail()
            } }
        })
        ready = true
    }

    fun loadFailed() { error = context.getString(R.string.book_read_failed) }

    fun load(parts: List<ListenUtterance>) {
        script = parts
        count = parts.size
        if (count == 0) error = context.getString(R.string.book_empty)
    }

    fun play() {
        if (closed || playing || count == 0 || !ready) return
        if (!session.start()) {
            error = context.getString(R.string.book_focus)
            return
        }
        error = null
        speak()
    }

    private fun speak() {
        val piece = script[position]
        val choices = installedVoices(voices, piece.lang)
        val chosen = runCatching {
            service.pickVoice(piece.lang, choices, null, Locale.getDefault().country)
        }.getOrElse { fail(); return }
        val voice = offline.firstOrNull { it.name == chosen && ListenVoices.sameLanguage(it.locale.toLanguageTag(), piece.lang) }
        if (voice == null || tts.setVoice(voice) != TextToSpeech.SUCCESS) {
            pause()
            error = context.getString(R.string.listen_no_voice, Locale.forLanguageTag(piece.lang).displayLanguage.ifBlank { piece.lang })
            return
        }
        if (tts.speak(piece.text, TextToSpeech.QUEUE_FLUSH, null, session.nextId()) == TextToSpeech.ERROR) fail()
    }

    private fun fail() {
        pause()
        error = context.getString(R.string.book_speech_failed)
    }

    fun pause() { session.pause() }

    fun close() {
        closed = true
        session.close()
        tts.shutdown()
    }
    val canPlay get() = ready && count > 0
}

@Composable
internal fun ChapterPlayer(book: Publication, start: Locator, service: AiListenService, close: () -> Unit) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val player = remember(lifecycle, book) { BookSpeech(context, service) }
    val locked = org.inkstead.app.design.LocalAppLocked.current
    LaunchedEffect(locked) { if (locked) player.pause() }
    DisposableEffect(player) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP) player.pause() }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            player.close()
        }
    }
    LaunchedEffect(player) {
        try {
            player.load(chapterScript(book, start, service))
        } catch (error: Exception) {
            ensureActive()
            player.loadFailed()
        }
    }
    Row(Modifier.padding(horizontal = 12.dp).testTag("epubPlayer"), verticalAlignment = Alignment.CenterVertically) {
        if (player.playing) ReaderButton(R.drawable.ic_pause, R.string.listen_pause) { player.pause() }
        else ReaderButton(R.drawable.ic_play, R.string.listen_play, enabled = player.canPlay && !locked) { player.play() }
        Text(player.error ?: if (player.count == 0) stringResource(R.string.listen_title)
            else stringResource(R.string.listen_of, (player.position + 1).toString(), player.count.toString()),
            Modifier.weight(1f), color = LocalInkColors.current.onSurface)
        ReaderButton(R.drawable.ic_close, R.string.close, tag = "epubPlayerClose", onClick = close)
    }
}
