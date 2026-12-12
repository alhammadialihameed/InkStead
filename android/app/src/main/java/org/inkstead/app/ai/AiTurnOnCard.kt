// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.lumen.ai.LumenTurnOnCard
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.inkdesign.InkBanner
import org.inkstead.inkdesign.InkBannerKind

/**
 * The quiet "Turn on AI features" invitation (AUD-22, `f14_library_turn_on_ai_features`, Ali 2026-11-27 S1): shown while
 * AI is off and the person has not said Not now; managed devices never see it.
 */
/** Bumped whenever an AI switch changes here, so cards and menus that read [AiState] look again. */
object AiSwitchEvents {
    var version by mutableIntStateOf(0)
        private set

    fun changed() {
        version++
    }
}

@Stable
class AiTurnOn(private val service: AiService?) {
    /** Read fresh after every switch change ([AiSwitchEvents]). */
    val state: AiState?
        get() {
            AiSwitchEvents.version
            return service?.let { runCatching { it.aiState }.getOrNull() }
        }

    /** The library card: until AI is on or the person taps Not now. */
    val showsCard: Boolean get() = state?.let { it.showCard && !it.enabled && !it.managedOff } == true

    /** The notebook's More row: while AI is off, also after Not now (S1). */
    val showsMenuRow: Boolean get() = state?.let { !it.enabled && !it.managedOff } == true

    fun turnOn() {
        val s = service ?: return
        runCatching { s.setAiEnabled(true) }
        refresh()
    }

    fun notNow() {
        val s = service ?: return
        runCatching { s.closeAiCard() }
        refresh()
    }

    fun refresh() = AiSwitchEvents.changed()
}

@Composable
fun rememberAiTurnOn(library: InkLibraryHandle?): AiTurnOn =
    remember(library) { AiTurnOn(library?.let { lib -> runCatching { AiBridge.support?.service(lib) }.getOrNull() }) }

/**
 * The card at the top of the library: "Turn on AI features for note views, summaries and questions. They run on this
 * tablet." with Turn on and Not now (S1). Turn on switches AI on and opens Settings › Audio and AI, where the engine and
 * model are chosen.
 */
@Composable
fun AiTurnOnCard(turnOn: AiTurnOn, modifier: Modifier = Modifier) {
    val onTurnOn: () -> Unit = {
        turnOn.turnOn()
        org.inkstead.app.ui.SettingsRequests.open()
    }
    if (lumenAiOn()) {
        LumenTurnOnCard(stringResource(R.string.ai_turn_on_card, thisDevice()), onTurnOn, turnOn::notNow, modifier)
        return
    }
    InkBanner(
        title = stringResource(R.string.ai_turn_on_title),
        kind = InkBannerKind.Quiet,
        message = stringResource(R.string.ai_turn_on_card, thisDevice()),
        actionLabel = stringResource(R.string.ai_turn_on),
        onAction = onTurnOn,
        closeLabel = stringResource(R.string.ai_not_now),
        onClose = { turnOn.notNow() },
        modifier = modifier.fillMaxWidth().testTag("libraryAiCard"),
    )
}
