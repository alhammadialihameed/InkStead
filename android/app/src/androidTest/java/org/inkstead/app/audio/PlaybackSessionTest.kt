// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.ComponentName
import android.media.MediaMetadata as PlatformMetadata
import android.net.Uri
import android.os.Bundle
import android.os.Looper
import android.view.KeyEvent
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Timeline
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaController
import androidx.media3.session.MediaSession
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.TimeUnit

/**
 * The media session as other controllers see it: who may connect, and that with the app lock on none of them gets the
 * recording's title or the notebook's name, in any field. Both a Media3 and a platform controller are asked.
 */
@OptIn(UnstableApi::class)
@RunWith(AndroidJUnit4::class)
class PlaybackSessionTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val dir = File(context.cacheDir, "playback-${System.nanoTime()}/$SECRET notebook")
    private lateinit var exo: ExoPlayer
    private lateinit var player: SessionPlayer
    private lateinit var session: MediaSession
    private lateinit var controller: MediaController

    private fun <T> onMain(block: () -> T): T {
        var result: Result<T>? = null
        instrumentation.runOnMainSync { result = runCatching(block) }
        return result!!.getOrThrow()
    }

    private fun waitFor(what: String, condition: () -> Boolean) {
        val end = System.currentTimeMillis() + 10_000
        while (!onMain(condition)) {
            assertTrue("waited 10 s for $what", System.currentTimeMillis() < end)
            Thread.sleep(50)
        }
    }

    @Before
    fun start() {
        dir.mkdirs()
        val file = File(dir, "$SECRET lecture.wav").apply { writeBytes(silence()) }
        onMain {
            exo = ExoPlayer.Builder(context).build()
            exo.setMediaItem(item(file))
            player = SessionPlayer(context, exo)
            session = MediaSession.Builder(context, player).setId("test-${System.nanoTime()}").setCallback(TrustedControllers).build()
        }
        controller = MediaController.Builder(context, session.token).setApplicationLooper(Looper.getMainLooper()).buildAsync().get(10, TimeUnit.SECONDS)
    }

    @After
    fun stop() {
        onMain {
            if (::controller.isInitialized) controller.release()
            session.release()
            exo.release()
        }
        dir.parentFile?.deleteRecursively()
    }

    private fun item(file: File) = MediaItem.Builder()
        .setUri(Uri.fromFile(file))
        .setMediaId("$SECRET id")
        .setMediaMetadata(
            MediaMetadata.Builder()
                .setTitle("$SECRET lecture").setArtist("$SECRET notebook").setAlbumTitle("$SECRET album").setSubtitle("$SECRET subtitle")
                .setDescription("$SECRET description").setArtworkUri(Uri.parse("content://$SECRET/art"))
                .setArtworkData(byteArrayOf(1, 2, 3), MediaMetadata.PICTURE_TYPE_FRONT_COVER)
                .setExtras(Bundle().apply { putString("note", "$SECRET extra") })
                .build(),
        )
        .build()

    /** A second of silence as a .wav. */
    private fun silence(): ByteArray {
        val data = 8_000 * 2
        return ByteBuffer.allocate(44 + data).order(ByteOrder.LITTLE_ENDIAN)
            .put("RIFF".toByteArray()).putInt(36 + data).put("WAVEfmt ".toByteArray()).putInt(16)
            .putShort(1).putShort(1).putInt(8_000).putInt(16_000).putShort(2).putShort(16)
            .put("data".toByteArray()).putInt(data).array()
    }

    private fun platform() = android.media.session.MediaController(context, session.platformToken)

    private fun assertOnlyRecording(metadata: MediaMetadata) {
        val generic = MediaMetadata.Builder().setTitle(context.getString(R.string.home_new_recording)).build()
        assertEquals(generic, metadata)
        assertNull(metadata.extras)
        assertNull(metadata.artworkData)
        assertNull(metadata.artworkUri)
    }

    @Test
    fun withTheAppLockOnEveryFieldSaysOnlyRecording() {
        val generic = context.getString(R.string.home_new_recording)
        // Without the lock both see it, so what is checked below does reach a controller.
        waitFor("the title") { controller.mediaMetadata.title.toString() == "$SECRET lecture" }
        waitFor("the platform's title") { platform().metadata?.getString(PlatformMetadata.METADATA_KEY_TITLE) == "$SECRET lecture" }

        onMain { exo.prepare(); player.hidden = true }
        waitFor("the generic title") { controller.mediaMetadata.title.toString() == generic }
        waitFor("the platform's generic title") { platform().metadata?.getString(PlatformMetadata.METADATA_KEY_TITLE) == generic }
        // Also once the file itself has been read.
        waitFor("the file ready") { exo.duration > 0 && controller.duration > 0 }
        onMain {
            assertOnlyRecording(controller.mediaMetadata)
            assertEquals(MediaMetadata.EMPTY, controller.playlistMetadata)
            assertTrue(controller.currentTracks.isEmpty)
            assertEquals(1, controller.currentTimeline.windowCount)
            for (shown in listOf(controller.currentMediaItem!!, controller.currentTimeline.getWindow(0, Timeline.Window()).mediaItem)) {
                assertEquals(SessionPlayer.HIDDEN_ID, shown.mediaId)
                assertOnlyRecording(shown.mediaMetadata)
                assertNull(shown.localConfiguration)
                assertNull(shown.requestMetadata.mediaUri)
                assertNull(shown.requestMetadata.extras)
            }
            assertTrue(controller.sessionExtras.isEmpty)
        }
        val metadata = platform().metadata!!
        metadata.keySet().forEach { key ->
            assertFalse("$key says it", metadata.getText(key)?.contains(SECRET) == true)
            assertNull("$key has a picture", runCatching { metadata.getBitmap(key) }.getOrNull())
        }
        platform().queue.orEmpty().forEach { assertFalse(it.description.toString().contains(SECRET)) }

        onMain { player.hidden = false }
        waitFor("the title again") { controller.mediaMetadata.title.toString() == "$SECRET lecture" }
    }

    @Test
    fun anErrorDoesNotNameTheFile() {
        onMain {
            player.hidden = true
            exo.setMediaItem(item(File(dir, "$SECRET missing.wav")))
            exo.prepare()
        }
        waitFor("the error") { controller.playerError != null }
        val (shown, real) = onMain { controller.playerError!! to exo.playerError!! }
        assertEquals(real.errorCode, shown.errorCode)
        // The player's own error does name it, so there is something to hide.
        assertTrue(generateSequence<Throwable>(real) { it.cause }.any { it.toString().contains(SECRET) })
        generateSequence<Throwable>(shown) { it.cause }.forEach { assertFalse("$it", it.toString().contains(SECRET)) }
        assertFalse(platform().playbackState?.errorMessage?.contains(SECRET) == true)
    }

    @Test
    fun onlyTrustedControllersConnect() {
        fun connects(trusted: Boolean, packageName: String) = onMain {
            val info = MediaSession.ControllerInfo.createTestOnlyControllerInfo(packageName, 1, 10_999, 0, 0, trusted, Bundle.EMPTY, true)
            TrustedControllers.onConnect(session, info).isAccepted
        }
        assertTrue(connects(trusted = true, "com.android.systemui"))
        assertFalse(connects(trusted = false, "com.example.other"))
        // A name alone is no reason to accept.
        assertFalse(connects(trusted = false, context.packageName))
        assertFalse(connects(trusted = false, "com.google.android.projection.gearhead"))
        assertTrue(onMain { controller.isConnected })
    }

    @Test
    fun noOtherAppCanStartOrBindTheService() {
        val service = context.packageManager.getServiceInfo(ComponentName(context, PlaybackService::class.java), 0)
        assertFalse(service.exported)
    }

    /** The way a headset's button comes in: through the platform session. */
    @Test
    fun aMediaButtonStillPlaysAndPauses() {
        onMain { exo.prepare() }
        waitFor("the file ready") { exo.playbackState == ExoPlayer.STATE_READY }
        waitFor("a platform playback state") { platform().playbackState != null }
        press(KeyEvent.KEYCODE_MEDIA_PLAY)
        waitFor("playing") { exo.playWhenReady }
        press(KeyEvent.KEYCODE_MEDIA_PAUSE)
        waitFor("paused") { !exo.playWhenReady }
        assertNotNull(platform().playbackState)
    }

    private fun press(key: Int) {
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) platform().dispatchMediaButtonEvent(KeyEvent(action, key))
    }

    private companion object {
        /** In every private name here. */
        const val SECRET = "Private"
    }
}
