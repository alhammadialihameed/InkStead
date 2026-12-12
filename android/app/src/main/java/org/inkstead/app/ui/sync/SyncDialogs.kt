// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.inkstead.app.BuildConfig
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.PairingOffer
import org.inkstead.app.library.PairingRequest
import org.inkstead.app.library.SyncNotice
import org.inkstead.app.library.SyncNoticeFormatting
import org.inkstead.app.library.SyncNoticeLevel
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.SyncTiming
import org.inkstead.app.lumen.sync.lumenSyncOn
import org.inkstead.app.lumen.sync.syncWord
import org.inkstead.app.sync.DeviceAuth
import org.inkstead.app.sync.QrCodes
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/** A QR code drawn module by module: black on white with a quiet zone, in every theme. */
@Composable
fun QrImage(text: String, description: String, modifier: Modifier = Modifier) {
    val matrix = remember(text) { runCatching { QrCodes.encode(text) }.getOrNull() }
    Canvas(
        modifier
            .aspectRatio(1f)
            .semantics { contentDescription = description }
            .testTag("pairingQr"),
    ) {
        drawRect(Color.White) // ink-content: a QR code is black on white so every camera reads it
        val m = matrix ?: return@Canvas
        val quiet = 4
        val cell = size.minDimension / (m.size + 2 * quiet)
        for (y in 0 until m.size) {
            for (x in 0 until m.size) {
                if (m[x, y]) {
                    // A hair of overlap so no seams show between modules.
                    drawRect(Color.Black, Offset((x + quiet) * cell, (y + quiet) * cell), Size(cell + 0.5f, cell + 0.5f)) // ink-content: a QR code is black on white so every camera reads it
                }
            }
        }
    }
}

/** A code in groups, left to right and monospaced in every language. */
@Composable
fun CodeText(code: String, modifier: Modifier = Modifier) {
    Text(
        text = SyncText.groups(code).joinToString(" "),
        style = MaterialTheme.typography.titleLarge.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
        color = LocalInkColors.current.onSurface,
        textAlign = TextAlign.Center,
        modifier = modifier.fillMaxWidth().testTag("code"),
    )
}

/** The 6-digit code both devices show while pairing (SYN-06): large, "123 456", left to right. */
@Composable
internal fun ConfirmCodeText(code: String, modifier: Modifier = Modifier) {
    Text(
        text = SyncText.confirmGroups(code),
        style = MaterialTheme.typography.displaySmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
        color = LocalInkColors.current.onSurface,
        textAlign = TextAlign.Center,
        modifier = modifier.fillMaxWidth().testTag("confirmCode"),
    )
}

@Composable
private fun DialogCard(onDismiss: () -> Unit, wide: Boolean = false, content: @Composable () -> Unit) {
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = LocalInkColors.current.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier
                .padding(Spacing.s6)
                .widthIn(max = if (wide) 640.dp else 480.dp),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6)) { content() }
        }
    }
}

/** Where the answer to a waiting device stands. */
private enum class Answer { None, Sending, Added, TurnedAway }

/**
 * "Add a device" (SYN-06): the QR code and, for a device without a camera, six words (step 10).
 * Valid for five minutes and once. When a new device answers, it asks "Add <name>?" with the
 * code both screens show; the device is added only after Add. Closes by itself when the new
 * device has joined. Closing it while a device waits turns that device away.
 */
@Composable
fun AddDeviceDialog(repository: InkRepository, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val appLock = remember(context) { org.inkstead.app.encryption.AppLockController.of(context) }
    val scope = rememberCoroutineScope()
    var offer by remember { mutableStateOf<PairingOffer?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var attempt by remember { mutableIntStateOf(0) }
    var showWords by remember { mutableStateOf(false) }
    // The request the user answered; the core forgets it once it has the answer.
    var answered by remember { mutableStateOf<PairingRequest?>(null) }
    var answer by remember { mutableStateOf(Answer.None) }
    val startCount = remember { repository.syncStatus.deviceCount }
    val now = rememberNow(1000)
    // Ali's beta: with only a cloud folder the code works over the same Wi-Fi only. Then a device joins through the
    // cloud (its steps here, the code as a choice), and its request comes in here as from a scan.
    val cloud = remember { org.inkstead.app.library.AddDeviceWay.cloud(repository.syncStatus) }
    var useCode by remember { mutableStateOf(cloud == null) }
    LaunchedEffect(attempt, useCode) {
        if (!useCode) return@LaunchedEffect
        offer = null
        error = null
        answered = null
        answer = Answer.None
        runCatching { repository.io { pairingOffer() } }
            .onSuccess {
                offer = it
                repository.refreshSync()
            }
            .onFailure { error = it.message }
    }
    LaunchedEffect(repository.syncStatus.deviceCount) {
        if (repository.syncStatus.deviceCount > startCount) onDismiss()
    }
    val request = answered ?: repository.pairingRequest
    // While this dialog is open it answers new devices itself.
    DisposableEffect(repository) {
        repository.addDeviceOpen = true
        onDispose { repository.addDeviceOpen = false }
    }

    fun reply(to: PairingRequest, accept: Boolean) {
        if (!org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) return
        answer = Answer.Sending
        error = null
        scope.launch {
            if (!org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                answer = Answer.None
                return@launch
            }
            runCatching { repository.io { answerPairing(to.id, accept) } }
                .onSuccess {
                    answered = to
                    answer = if (accept) Answer.Added else Answer.TurnedAway
                }
                .onFailure {
                    answer = Answer.None
                    error = it.message
                }
            repository.refreshSync()
        }
    }

    fun close() {
        if (answer == Answer.None && repository.pairingRequest != null && org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
            repository.turnAwayPairing()
        }
        onDismiss()
    }

    // Flow 7, Pair A1 and A2: a header with the close button, the code beside the steps (or,
    // once a device asks, beside the request), and a footer with Can't scan and Done.
    InkDialog(onDismissRequest = ::close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier.padding(Spacing.s6).widthIn(max = 760.dp).testTag("addDevice"),
        ) {
            Column {
                Box(Modifier.fillMaxWidth().padding(horizontal = Spacing.s2, vertical = Spacing.s1), contentAlignment = Alignment.Center) {
                    Text(
                        stringResource(R.string.sync_add_device),
                        style = MaterialTheme.typography.titleMedium,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), ::close, modifier = Modifier.align(Alignment.CenterEnd).testTag("pairClose"), tint = ink.onSurface)
                }
                HorizontalDivider(color = ink.outline)
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(Spacing.s6)) {
                    if (!useCode && cloud != null) {
                        if (request != null) {
                            PairingRequestBody(
                                request = request,
                                answer = answer,
                                error = error,
                                onAnswer = { accept -> reply(request, accept) },
                                onNewCode = null,
                            )
                        } else {
                            CloudSteps(cloud)
                        }
                        return@Column
                    }
                    val o = offer
                    val secondsLeft = o?.let { SyncText.secondsLeft(it.expiresMs, now) } ?: 0
                    val code: @Composable (Modifier) -> Unit = { m ->
                        Column(m, horizontalAlignment = Alignment.CenterHorizontally) {
                            when {
                                error != null && request == null -> Text(stringResource(R.string.sync_failed, error.orEmpty()), color = ink.danger)
                                o == null -> CircularProgressIndicator(Modifier.padding(Spacing.s8))
                                secondsLeft == 0L && request == null -> {
                                    Text(stringResource(R.string.pair_expired), color = ink.onSurface, textAlign = TextAlign.Center)
                                    Spacer(Modifier.height(Spacing.s3))
                                    InkButton(stringResource(R.string.pair_new_code), { attempt++ })
                                }
                                showWords && o.words.isNotEmpty() -> {
                                    PairingWords(o.words, Modifier.fillMaxWidth().widthIn(max = 300.dp))
                                    Spacer(Modifier.height(Spacing.s3))
                                    Text(
                                        syncWord(R.string.pair_words_note),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = ink.onSurface,
                                        textAlign = TextAlign.Center,
                                    )
                                    Spacer(Modifier.height(Spacing.s1))
                                    Text(
                                        stringResource(R.string.pair_words_server, "\u2066${repository.syncStatus.server.orEmpty()}\u2069"),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = ink.onSurfaceMuted,
                                        textAlign = TextAlign.Center,
                                        modifier = Modifier.testTag("pairWordsServer"),
                                    )
                                }
                                else -> QrCard(o.qrPayload, Modifier.fillMaxWidth().widthIn(max = 260.dp))
                            }
                            if (o != null && secondsLeft > 0) {
                                if (request != null && !showWords) {
                                    Spacer(Modifier.height(Spacing.s3))
                                    Text(syncWord(R.string.pair_scan_with_new), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                                }
                                Spacer(Modifier.height(Spacing.s3))
                                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                                    CountdownRing(secondsLeft)
                                    Text(
                                        if (request != null) {
                                            stringResource(R.string.pair_single_use, "\u2066${SyncText.countdown(secondsLeft)}\u2069")
                                        } else {
                                            syncWord(if (showWords) R.string.pair_works_once_words else R.string.pair_works_once)
                                        },
                                        style = MaterialTheme.typography.bodySmall,
                                        color = ink.onSurfaceMuted,
                                        modifier = Modifier.padding(start = Spacing.s2).testTag("pairCountdown"),
                                    )
                                }
                            }
                        }
                    }
                    val side: @Composable (Modifier) -> Unit = { m ->
                        Column(m) {
                            if (request != null) {
                                PairChecklist(request.deviceName, typedWords = showWords)
                                Spacer(Modifier.height(Spacing.s3))
                                PairingRequestBody(
                                    request = request,
                                    answer = answer,
                                    error = error,
                                    onAnswer = { accept -> reply(request, accept) },
                                    onNewCode = { attempt++ },
                                )
                            } else {
                                Text(syncWord(R.string.pair_scan), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                                Spacer(Modifier.height(Spacing.s1))
                                Text(stringResource(R.string.pair_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                                Spacer(Modifier.height(Spacing.s4))
                                Step(1, syncWord(R.string.pair_step1), stringResource(R.string.pair_step1_detail))
                                Step(2, stringResource(R.string.pair_step2), stringResource(R.string.pair_step2_detail))
                                if (showWords) {
                                    Step(3, stringResource(R.string.pair_step3_words), stringResource(R.string.pair_step3_words_detail))
                                } else {
                                    Step(3, stringResource(R.string.pair_step3), stringResource(R.string.pair_step3_detail))
                                }
                            }
                        }
                    }
                    if (!org.inkstead.app.ui.currentWidthClass().isCompact) {
                        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6), verticalAlignment = Alignment.CenterVertically) {
                            code(Modifier.weight(0.45f))
                            side(Modifier.weight(0.55f))
                        }
                    } else {
                        code(Modifier.fillMaxWidth())
                        Spacer(Modifier.height(Spacing.s4))
                        side(Modifier.fillMaxWidth())
                    }
                }
                HorizontalDivider(color = ink.outline)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                ) {
                    val other: @Composable () -> Unit = {
                        if (!useCode && request == null) {
                            InkButton(
                                stringResource(R.string.sync_add_cloud_same_wifi),
                                { useCode = true },
                                style = InkButtonStyle.Quiet,
                                icon = painterResource(R.drawable.ic_qr),
                                modifier = Modifier.testTag("pairSameWifi"),
                            )
                        }
                        // Over the LAN only the QR code works: no words there.
                        if (useCode && offer?.words?.isNotEmpty() == true && request == null) {
                            InkButton(stringResource(if (showWords) R.string.pair_show_qr else R.string.pair_cant_scan), { showWords = !showWords }, style = InkButtonStyle.Quiet, icon = painterResource(if (showWords) R.drawable.ic_qr else R.drawable.ic_kb_keyboard), modifier = Modifier.testTag("pairToggle"))
                        }
                    }
                    // Lumen: on a phone the longer words wrap in the room Done leaves, instead of squeezing Done.
                    if (lumenSyncOn()) {
                        Box(Modifier.weight(1f)) { other() }
                    } else {
                        other()
                        Spacer(Modifier.weight(1f))
                    }
                    InkButton(stringResource(R.string.done), ::close, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("pairDone"))
                }
            }
        }
    }
}

/**
 * Add a device through your own cloud (design/sync.md, provisional): the provider named, three steps. The other device
 * asks from "Join a library from another device"; this one says yes.
 */
@Composable
private fun CloudSteps(cloud: org.inkstead.app.library.Transport) {
    val ink = LocalInkColors.current
    val provider = org.inkstead.app.library.TransportText.providerOf(cloud)
    val webDav = provider == null
    val name = "\u2068" + (if (provider != null) org.inkstead.app.library.TransportText.providerName(provider) else stringResource(R.string.sync_webdav_title)) + "\u2069"
    Column(Modifier.testTag("addThroughCloud")) {
        Text(stringResource(R.string.sync_add_cloud_title, name), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        Spacer(Modifier.height(Spacing.s1))
        Text(stringResource(R.string.sync_add_cloud_line, name), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        Spacer(Modifier.height(Spacing.s4))
        Step(1, stringResource(R.string.sync_add_cloud_step1, name), stringResource(R.string.sync_add_cloud_step1_body))
        Step(
            2,
            stringResource(R.string.sync_add_cloud_step2),
            if (webDav) stringResource(R.string.sync_add_cloud_step2_body_webdav) else stringResource(R.string.sync_add_cloud_step2_body, name),
        )
        Step(3, stringResource(R.string.sync_add_cloud_step3), stringResource(R.string.sync_add_cloud_step3_body))
    }
}

/**
 * The six words of an offer (flow 7 Pair A3), numbered in two columns and always left to right,
 * in the order the new device asks for them.
 */
@Composable
private fun PairingWords(words: List<String>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val description = stringResource(R.string.pair_words_description, words.withIndex().joinToString(", ") { "${it.index + 1} ${it.value}" })
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = modifier.testTag("pairWords").clearAndSetSemantics { contentDescription = description },
        ) {
            for (column in 0 until 2) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    for (row in 0 until 3) {
                        val index = column * 3 + row
                        val word = words.getOrNull(index) ?: continue
                        Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.heightIn(min = 52.dp).padding(horizontal = Spacing.s3)) {
                                Text("${index + 1}", style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.width(16.dp))
                                Text(word, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The QR code on a white card, the Inkstead mark in its middle (error correction H keeps it readable). */
@Composable
private fun QrCard(payload: String, modifier: Modifier = Modifier) {
    Surface(
        color = Color.White, // ink-content: a QR code is black on white so every camera reads it
        shape = MaterialTheme.shapes.large,
        border = androidx.compose.foundation.BorderStroke(1.dp, LocalInkColors.current.outline),
        modifier = modifier,
    ) {
        Box(Modifier.padding(Spacing.s2), contentAlignment = Alignment.Center) {
            QrImage(payload, stringResource(R.string.pair_qr_description), Modifier.fillMaxWidth())
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth(0.2f)
                    .aspectRatio(1f)
                    .background(Color.White, MaterialTheme.shapes.small), // ink-content: a QR code is black on white so every camera reads it
            ) {
                org.inkstead.app.ui.BrandMark(Modifier.fillMaxSize(0.7f))
            }
        }
    }
}

/** The countdown ring: how much of the five minutes is left, with the time inside. */
@Composable
private fun CountdownRing(secondsLeft: Long) {
    val ink = LocalInkColors.current
    val track = ink.outline
    val accent = ink.accent
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(40.dp)) {
        Canvas(Modifier.fillMaxSize().padding(2.dp)) {
            val stroke = androidx.compose.ui.graphics.drawscope.Stroke(width = 3.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round)
            drawArc(track, 0f, 360f, false, style = stroke)
            drawArc(accent, -90f, 360f * SyncTiming.ring(secondsLeft), false, style = stroke)
        }
        Text(
            SyncText.countdown(secondsLeft),
            style = MaterialTheme.typography.labelSmall.copy(textDirection = TextDirection.Ltr),
            color = ink.onSurface,
        )
    }
}

/** Pair A2: what has happened so far, ticked, and what waits for the user. */
@Composable
private fun PairChecklist(deviceName: String, typedWords: Boolean = false) {
    CheckLine(stringResource(R.string.pair_code_shown), done = true)
    CheckLine(stringResource(if (typedWords) R.string.pair_typed_words else R.string.pair_scanned, isolate(deviceName)), done = true)
    CheckLine(stringResource(R.string.pair_waiting_confirm), done = false)
}

@Composable
internal fun CheckLine(text: String, done: Boolean) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 2.dp).semantics(mergeDescendants = true) {}) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(18.dp)
                .background(if (done) ink.successContainer else ink.accentContainer, androidx.compose.foundation.shape.CircleShape),
        ) {
            if (done) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.success, modifier = Modifier.size(12.dp))
        }
        Text(text, style = MaterialTheme.typography.bodyMedium, color = if (done) ink.onSurface else ink.accent, modifier = Modifier.padding(start = Spacing.s2))
    }
}

/** Six digits in boxes, left to right in every language, read as one number. */
@Composable
internal fun DigitBoxes(code: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val digits = code.filter { !it.isWhitespace() }
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = modifier
                .semantics(mergeDescendants = true) { contentDescription = digits.toList().joinToString(" ") }
                .testTag("confirmCode"),
        ) {
            digits.forEachIndexed { i, d ->
                if (i == 3) Spacer(Modifier.width(Spacing.s2))
                Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.small, modifier = Modifier.size(width = 34.dp, height = 42.dp)) {
                    Box(contentAlignment = Alignment.Center) {
                        Text(d.toString(), style = MaterialTheme.typography.titleLarge.copy(fontFamily = FontFamily.Monospace), color = ink.onSurface)
                    }
                }
            }
        }
    }
}

/**
 * "Add <name>?" for a device that asks without "Add a device" being open: a join request left in
 * the own cloud folder (SYN-29), or one that comes over the local network (SYN-09). The app frame
 * shows it whenever [InkRepository.pairingRequest] is set and Add a device is closed. Closing it
 * unanswered turns the device away.
 */
@Composable
fun PairingRequestDialog(repository: InkRepository, onDismiss: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val appLock = remember(context) { org.inkstead.app.encryption.AppLockController.of(context) }
    val scope = rememberCoroutineScope()
    var answered by remember { mutableStateOf<PairingRequest?>(null) }
    var answer by remember { mutableStateOf(Answer.None) }
    var error by remember { mutableStateOf<String?>(null) }
    val startCount = remember { repository.syncStatus.deviceCount }
    val request = answered ?: repository.pairingRequest
    LaunchedEffect(repository.syncStatus.deviceCount) {
        if (repository.syncStatus.deviceCount > startCount) onDismiss()
    }
    // The request went away unanswered (the device gave up, or the time ran out).
    LaunchedEffect(request) {
        if (request == null) onDismiss()
    }
    if (request == null || !org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) return

    fun close() {
        if (answer == Answer.None && repository.pairingRequest != null && org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
            repository.turnAwayPairing()
        }
        onDismiss()
    }

    DialogCard(::close) {
        PairingRequestBody(
            request = request,
            answer = answer,
            error = error,
            onAnswer = { accept ->
                if (!org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) return@PairingRequestBody
                answer = Answer.Sending
                error = null
                scope.launch {
                    if (!org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                        answer = Answer.None
                        return@launch
                    }
                    runCatching { repository.io { answerPairing(request.id, accept) } }
                        .onSuccess {
                            answered = request
                            answer = if (accept) Answer.Added else Answer.TurnedAway
                        }
                        .onFailure {
                            answer = Answer.None
                            error = it.message
                        }
                    repository.refreshSync()
                }
            },
            onNewCode = null,
        )
        if (answer == Answer.Added || answer == Answer.TurnedAway) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                InkButton(stringResource(R.string.done), ::close, style = InkButtonStyle.Quiet)
            }
        }
    }
}

/**
 * "Add <name>?" with the code both screens show. After Add it waits for the device to join;
 * after Don't add the offer is over and a new code can be made.
 */
@Composable
private fun PairingRequestBody(
    request: PairingRequest,
    answer: Answer,
    error: String?,
    onAnswer: (accept: Boolean) -> Unit,
    /** Null when there is no offer to renew (a request that came without one). */
    onNewCode: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    val name = isolate(request.deviceName)
    Surface(
        color = ink.surfaceRaised,
        shape = MaterialTheme.shapes.large,
        border = androidx.compose.foundation.BorderStroke(1.5.dp, ink.accent),
        modifier = Modifier.fillMaxWidth().testTag("pairRequest"),
    ) {
        Column(Modifier.padding(Spacing.s4)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.size(36.dp).background(ink.surfaceSunken, MaterialTheme.shapes.small),
                ) {
                    Icon(painterResource(R.drawable.ic_device), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
                }
                Column(Modifier.padding(start = Spacing.s3)) {
                    Text(
                        stringResource(R.string.pair_request_title, name),
                        style = MaterialTheme.typography.titleMedium,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(
                        platformName(request.platform) + " · " + stringResource(R.string.sync_just_now),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
            }
            Spacer(Modifier.height(Spacing.s3))
            when (answer) {
                Answer.None, Answer.Sending -> {
                    Text(syncWord(R.string.pair_request_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                    Spacer(Modifier.height(Spacing.s2))
                    DigitBoxes(request.confirmCode)
                    if (error != null) {
                        Spacer(Modifier.height(Spacing.s2))
                        Text(stringResource(R.string.sync_failed, error), color = ink.danger)
                    }
                    Spacer(Modifier.height(Spacing.s3))
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
                        InkButton(stringResource(R.string.pair_request_add, name), { onAnswer(true) }, enabled = answer == Answer.None, modifier = Modifier.weight(1f).testTag("pairAdd"))
                        InkButton(stringResource(R.string.pair_request_decline), { onAnswer(false) }, style = InkButtonStyle.Secondary, enabled = answer == Answer.None, modifier = Modifier.testTag("pairDecline"))
                    }
                }
                Answer.Added -> Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                    Text(
                        stringResource(R.string.pair_adding, name),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s3),
                    )
                }
                Answer.TurnedAway -> {
                    Text(
                        stringResource(if (onNewCode != null) R.string.pair_declined else R.string.pair_not_added, name),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                    )
                    if (onNewCode != null) {
                        Spacer(Modifier.height(Spacing.s3))
                        InkButton(stringResource(R.string.pair_new_code), onNewCode, modifier = Modifier.testTag("pairNewCode"))
                    }
                }
            }
        }
    }
    Spacer(Modifier.height(Spacing.s3))
    Text(syncWord(R.string.pair_request_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
}

/** A numbered step, as in the pairing design. */
@Composable
internal fun Step(number: Int, title: String, detail: String?) {
    val ink = LocalInkColors.current
    Row(Modifier.padding(vertical = Spacing.s1)) {
        Surface(color = ink.accentContainer, contentColor = ink.onAccentContainer, shape = MaterialTheme.shapes.extraLarge, modifier = Modifier.size(24.dp)) {
            Box(contentAlignment = Alignment.Center) { Text(number.toString(), style = MaterialTheme.typography.labelMedium) }
        }
        Column(Modifier.padding(start = Spacing.s3)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/**
 * The recovery code (SYN-08), shown once when sync is turned on and again on request. It stays
 * open until the user says it is saved.
 */
@Composable
fun RecoveryCodeDialog(code: String, onSaved: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var copied by remember { mutableStateOf(false) }
    // Y3: "Save as PDF" through the system's file picker; null until tried, then whether it was written.
    var savedPdf by remember { mutableStateOf<Boolean?>(null) }
    val pdfPicker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.CreateDocument("application/pdf"),
    ) { uri -> if (uri != null) savedPdf = RecoveryPdf.write(context, uri, code) }
    InkDialog(onDismissRequest = {}, properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false, usePlatformDefaultWidth = false)) {
        Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.padding(Spacing.s6).widthIn(max = 480.dp)) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6).testTag("recoveryCode")) {
                Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.accent)
                Spacer(Modifier.height(Spacing.s2))
                Text(stringResource(R.string.recovery_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                Spacer(Modifier.height(Spacing.s2))
                Text(stringResource(R.string.recovery_text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                Spacer(Modifier.height(Spacing.s4))
                Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                    // Three groups per row, so the twelve groups read as four short lines.
                    Column(Modifier.padding(Spacing.s4)) {
                        SyncText.groups(code).chunked(3).forEach { row -> CodeText(row.joinToString("-")) }
                    }
                }
                Spacer(Modifier.height(Spacing.s3))
                Text(stringResource(R.string.recovery_warning), style = MaterialTheme.typography.bodySmall, color = ink.warning)
                org.inkstead.app.encryption.HideFromRecentsWhileShown()
                Spacer(Modifier.height(Spacing.s4))
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
                    InkButton(stringResource(if (copied) R.string.recovery_copied else R.string.recovery_copy), {
                            DeviceAuth.copy(context, uiResources.getString(R.string.recovery_title), code, sensitive = true)
                            copied = true
                        }, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_copy), modifier = Modifier.weight(1f))
                    InkButton(stringResource(R.string.recovery_saved), onSaved, modifier = Modifier.weight(1f).testTag("recoverySaved"))
                }
                InkButton(
                    stringResource(R.string.recovery_save_pdf),
                    { pdfPicker.launch(uiResources.getString(R.string.recovery_pdf_name) + ".pdf") },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.padding(top = Spacing.s2).testTag("recoverySavePdf"),
                )
                savedPdf?.let { ok ->
                    Text(
                        stringResource(if (ok) R.string.recovery_pdf_saved else R.string.recovery_pdf_failed),
                        style = MaterialTheme.typography.bodySmall,
                        color = if (ok) ink.onSurfaceMuted else ink.danger,
                        modifier = Modifier.padding(top = Spacing.s1).testTag("recoveryPdfNote"),
                    )
                }
                if (copied) {
                    // Y1: Android 13 and later say "Copied" themselves; below that the whole line.
                    Text(
                        stringResource(if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) R.string.recovery_clipboard_clears else R.string.recovery_copied_clears),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s2).testTag("recoveryClipboardNote"),
                    )
                }
            }
        }
    }
}

/**
 * Diagnostics (SYN-12, Flow 7): state, server, counts and times, recent sync notices,
 * a connection test, and a copy/share of all of it without any note name, text or key.
 */
@Composable
fun DiagnosticsDialog(repository: InkRepository, coreVersion: String, onDismiss: () -> Unit) {
    DialogCard(onDismiss, wide = true) { DiagnosticsContent(repository, coreVersion, onDismiss, lumen = false) }
}

@Composable
internal fun DiagnosticsContent(repository: InkRepository, coreVersion: String, onDismiss: () -> Unit, lumen: Boolean) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val status = repository.syncStatus
    val now = rememberNow(1000)
    var testing by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(false) }
    var copiedNotices by remember { mutableStateOf(false) }
    var clearingNotices by remember { mutableStateOf(false) }
    var notices by remember { mutableStateOf<List<SyncNotice>>(emptyList()) }
    var selectedNotice by remember { mutableStateOf<SyncNotice?>(null) }

    LaunchedEffect(status) {
        notices = runCatching { repository.io { syncNotices() } }.getOrDefault(emptyList())
    }

    Column {
        if (!lumen) Text(stringResource(R.string.diag_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        Spacer(Modifier.height(Spacing.s3))
        DetailRow(stringResource(R.string.diag_state), syncStateName(status.state))
        DetailRow(stringResource(R.string.sync_detail_server), hostOf(status.server), ltr = true)
        DetailRow(stringResource(R.string.sync_detail_waiting), status.pending.toString())
        DetailRow(stringResource(R.string.sync_detail_last), relativeTime(status.lastSyncedMs, now))
        DetailRow(stringResource(R.string.sync_devices), status.deviceCount.toString())
        if (lumen) org.inkstead.app.lumen.sync.BackgroundDiagnostics()
        DetailRow(stringResource(R.string.diag_core), coreVersion, ltr = true)
        Spacer(Modifier.height(Spacing.s2))
        Text(stringResource(R.string.diag_message), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        Text(
            status.message?.takeIf { it.isNotBlank() } ?: stringResource(R.string.diag_none),
            style = MaterialTheme.typography.bodyMedium,
            color = if (status.message.isNullOrBlank()) ink.onSurface else ink.danger,
        )
        Spacer(Modifier.height(Spacing.s4))
        HorizontalDivider(color = ink.outline)
        Spacer(Modifier.height(Spacing.s3))

        // Flow 7: Diagnostics › Recent notices (newest first)
        Text(
            stringResource(R.string.diag_recent_notices),
            style = MaterialTheme.typography.titleMedium,
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() },
        )
        Text(
            stringResource(R.string.diag_recent_notices_hint),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s1, bottom = Spacing.s2),
        )
        if (notices.isEmpty()) {
            Text(
                stringResource(R.string.diag_recent_notices_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.testTag("diagNoticesEmpty"),
            )
        } else {
            Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                Column {
                    notices.forEachIndexed { i, notice ->
                        if (i > 0) HorizontalDivider(color = ink.outline)
                        SyncNoticeRow(notice, now) { selectedNotice = notice }
                    }
                }
            }
            Spacer(Modifier.height(Spacing.s2))
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
                InkButton(
                    text = stringResource(if (copiedNotices) R.string.diag_copied else R.string.diag_copy_notices),
                    onClick = {
                        DeviceAuth.copy(context, uiResources.getString(R.string.diag_recent_notices), SyncNoticeFormatting.plainText(notices))
                        copiedNotices = true
                    },
                    style = InkButtonStyle.Quiet,
                    icon = painterResource(if (copiedNotices) R.drawable.ic_check else R.drawable.ic_copy),
                    modifier = Modifier.testTag("diagCopyNotices"),
                )
                Spacer(Modifier.weight(1f))
                InkButton(
                    text = stringResource(R.string.diag_clear_notices),
                    onClick = {
                        if (clearingNotices) return@InkButton
                        clearingNotices = true
                        scope.launch {
                            runCatching { repository.io { clearSyncNotices() } }
                            notices = runCatching { repository.io { syncNotices() } }.getOrDefault(emptyList())
                            clearingNotices = false
                        }
                    },
                    style = InkButtonStyle.QuietDanger,
                    enabled = !clearingNotices,
                    modifier = Modifier.testTag("diagClearNotices"),
                )
            }
        }

        Spacer(Modifier.height(Spacing.s4))
        HorizontalDivider(color = ink.outline)
        Spacer(Modifier.height(Spacing.s3))
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
            InkButton(stringResource(if (testing) R.string.diag_testing else R.string.diag_test), {
                    testing = true
                    repository.syncNow()
                    scope.launch {
                        delay(1500)
                        repository.refreshSync()
                        notices = runCatching { repository.io { syncNotices() } }.getOrDefault(emptyList())
                        testing = false
                    }
                }, style = InkButtonStyle.Secondary, enabled = !testing && status.isOn, modifier = Modifier.weight(1f).testTag("diagTest"))
            InkButton(stringResource(if (copied) R.string.diag_copied else R.string.diag_copy), {
                    DeviceAuth.copy(context, uiResources.getString(R.string.diag_title), diagnosticsText(status, coreVersion, now, notices))
                    copied = true
                }, style = InkButtonStyle.Secondary, modifier = Modifier.weight(1f))
        }
        // Y3: the diagnostic log through the share sheet, to mail or a chat without the clipboard.
        InkButton(stringResource(R.string.diag_share), {
                val send = android.content.Intent(android.content.Intent.ACTION_SEND)
                    .setType("text/plain")
                    .putExtra(android.content.Intent.EXTRA_SUBJECT, uiResources.getString(R.string.diag_title))
                    .putExtra(android.content.Intent.EXTRA_TEXT, diagnosticsText(status, coreVersion, now, notices))
                runCatching { context.startActivity(android.content.Intent.createChooser(send, uiResources.getString(R.string.diag_share))) }
            }, style = InkButtonStyle.Quiet, modifier = Modifier.padding(top = Spacing.s2).testTag("diagShare"))
        Text(
            stringResource(R.string.diag_copy_detail),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s2),
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet)
        }
    }

    selectedNotice?.let { notice ->
        SyncNoticeDetailDialog(notice = notice, onDismiss = { selectedNotice = null })
    }
}

@Composable
private fun SyncNoticeRow(notice: SyncNotice, now: Long, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val tint = when (notice.level) {
        SyncNoticeLevel.Info -> ink.accent
        SyncNoticeLevel.Warning -> ink.warning
        SyncNoticeLevel.Error -> ink.danger
    }
    val levelLabel = when (notice.level) {
        SyncNoticeLevel.Info -> stringResource(R.string.diag_notice_level_info)
        SyncNoticeLevel.Warning -> stringResource(R.string.diag_notice_level_warning)
        SyncNoticeLevel.Error -> stringResource(R.string.diag_notice_level_error)
    }
    Row(
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(Spacing.s3)
            .testTag("diagNotice-${notice.id}"),
    ) {
        Icon(
            painterResource(if (notice.level == SyncNoticeLevel.Info) R.drawable.ic_info else R.drawable.ic_alert),
            contentDescription = null,
            tint = tint,
            modifier = Modifier.padding(top = 2.dp).size(16.dp),
        )
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(levelLabel, style = MaterialTheme.typography.labelSmall, color = tint)
                Text(
                    notice.code,
                    style = MaterialTheme.typography.labelSmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.weight(1f),
                )
                Text(relativeTime(notice.timestampMs, now), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
            }
            Text(notice.message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            notice.detail?.takeIf { it.isNotBlank() }?.let { detail ->
                Text(
                    detail,
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 2,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun SyncNoticeDetailDialog(notice: SyncNotice, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var copied by remember(notice.id) { mutableStateOf(false) }
    val levelLabel = when (notice.level) {
        SyncNoticeLevel.Info -> stringResource(R.string.diag_notice_level_info)
        SyncNoticeLevel.Warning -> stringResource(R.string.diag_notice_level_warning)
        SyncNoticeLevel.Error -> stringResource(R.string.diag_notice_level_error)
    }
    val timeText = remember(notice.timestampMs) {
        if (notice.timestampMs <= 0L) {
            ""
        } else {
            Instant.ofEpochMilli(notice.timestampMs)
                .atZone(java.time.ZoneId.systemDefault())
                .format(java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT))
        }
    }
    DialogCard(onDismiss) {
        Text(stringResource(R.string.diag_notice_detail_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        Spacer(Modifier.height(Spacing.s3))
        DetailRow(stringResource(R.string.diag_notice_level), levelLabel)
        DetailRow(stringResource(R.string.diag_notice_code), notice.code, ltr = true)
        if (timeText.isNotEmpty()) DetailRow(stringResource(R.string.diag_notice_time), timeText)
        Spacer(Modifier.height(Spacing.s2))
        Text(stringResource(R.string.diag_message), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        Text(notice.message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.padding(top = Spacing.s1))
        notice.detail?.takeIf { it.isNotBlank() }?.let { detail ->
            Spacer(Modifier.height(Spacing.s3))
            Text(stringResource(R.string.diag_notice_details_label), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1)) {
                Text(
                    detail,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                    color = ink.onSurface,
                    modifier = Modifier.padding(Spacing.s3),
                )
            }
        }
        Spacer(Modifier.height(Spacing.s4))
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
            InkButton(
                text = stringResource(if (copied) R.string.diag_copied else R.string.diag_notice_copy_detail),
                onClick = {
                    DeviceAuth.copy(context, uiResources.getString(R.string.diag_notice_detail_title), SyncNoticeFormatting.plainText(listOf(notice)))
                    copied = true
                },
                style = InkButtonStyle.Secondary,
                icon = painterResource(if (copied) R.drawable.ic_check else R.drawable.ic_copy),
                modifier = Modifier.weight(1f).testTag("diagNoticeCopyDetail"),
            )
            InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet)
        }
    }
}

/** The copied diagnostics, in English for whoever reads the report. No content, names or keys. */
internal fun diagnosticsText(
    status: SyncStatus,
    coreVersion: String,
    now: Long,
    notices: List<SyncNotice> = emptyList(),
): String = buildString {
    appendLine("Inkstead diagnostics")
    appendLine("time: ${Instant.ofEpochMilli(now)}")
    appendLine("app: ${BuildConfig.VERSION_NAME} (android)")
    appendLine("core: $coreVersion")
    appendLine("state: ${status.state}")
    appendLine("server host: ${hostOf(status.server)}")
    appendLine("pending: ${status.pending}")
    appendLine("last synced: ${if (status.lastSyncedMs > 0) Instant.ofEpochMilli(status.lastSyncedMs) else "never"}")
    appendLine("devices: ${status.deviceCount}")
    append("message: ${status.message ?: "none"}")
    if (notices.isNotEmpty()) {
        appendLine()
        appendLine("recent notices:")
        append(SyncNoticeFormatting.plainText(notices))
    }
}
