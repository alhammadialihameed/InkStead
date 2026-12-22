// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.library.AddDeviceWay
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SyncChoice
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncOffer
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.deviceForm
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LumenTileHue

// Settings › Sync and devices in the Lumen design (boards Phone-Sync and Tablet-Sync), behind LumenArea.Sync, off by
// default. Presentation only: the classic page keeps every action and passes it in, and nothing in this folder reaches
// the core, pairing, the keys or the Keystore (ADR 0002); LumenSyncTest keeps it that way.

/** Whether Sync and devices shows its Lumen look. Read where it draws, so its dialogs follow without being told. */
@Composable
@ReadOnlyComposable
fun lumenSyncOn(): Boolean = LocalAppSettings.current?.lumen?.sync == true

/** How the Lumen look reads the states the classic page already has. */
object LumenSync {
    /**
     * Whether the status card is the glowing hero: in step, or on its way there. Offline and a problem get a plain
     * card, so the light never sits behind a warning; so does Same Wi-Fi with no other device nearby, which is not
     * on its way anywhere until one shows up.
     */
    fun isHero(line: SyncText.Line): Boolean = when (line) {
        SyncText.Line.UpToDate, SyncText.Line.Syncing, SyncText.Line.Connecting -> true
        SyncText.Line.Off, SyncText.Line.Offline, SyncText.Line.OfflineWaiting, SyncText.Line.NoDeviceNearby,
        SyncText.Line.Attention -> false
    }

    /** A device's tile by its platform, the same colours as on Apple Lumen. */
    fun deviceHue(platform: String): LumenTileHue = when (platform.lowercase()) {
        "ipados", "ios" -> LumenTileHue.Blue
        "android" -> LumenTileHue.Green
        "harmonyos", "eink", "e-ink", "boox" -> LumenTileHue.Slate
        else -> LumenTileHue.Gray
    }

    /** This device shows its own shape; another Android device may be a phone or a tablet, so it keeps the plain one. */
    @DrawableRes
    fun deviceIcon(device: DeviceInfo, form: AddDeviceWay.Form): Int = when {
        device.thisDevice -> when (form) {
            AddDeviceWay.Form.Phone -> R.drawable.ic_phone
            AddDeviceWay.Form.Tablet -> R.drawable.ic_tablet
            AddDeviceWay.Form.Computer -> R.drawable.ic_laptop
        }
        device.platform.equals("ios", ignoreCase = true) -> R.drawable.ic_phone
        device.platform.equals("ipados", ignoreCase = true) -> R.drawable.ic_tablet
        device.platform.lowercase() in setOf("chromeos", "macos", "linux", "windows") -> R.drawable.ic_laptop
        device.platform.lowercase() in setOf("eink", "e-ink", "boox") -> R.drawable.ic_ereader
        else -> R.drawable.ic_device
    }

    /** The tile of a way to sync: same Wi-Fi teal, the own cloud blue, the own server slate (as on Apple Lumen). */
    fun wayHue(method: SyncMethod): LumenTileHue = when (method) {
        SyncMethod.Wifi -> LumenTileHue.Teal
        SyncMethod.Cloud -> LumenTileHue.Cobalt
        SyncMethod.Server -> LumenTileHue.Slate
        SyncMethod.Inkstead -> LumenTileHue.Purple
    }

    /** The ways to sync this build really has, the same Wi-Fi first: a way that can't be picked is left out. */
    fun ways(offer: SyncOffer): List<SyncMethod> =
        listOf(SyncMethod.Wifi, SyncMethod.Cloud, SyncMethod.Server, SyncMethod.Inkstead)
            .filter { SyncChoice.dimmed(it, offer) == null }

    @StringRes
    fun thisDevice(form: AddDeviceWay.Form): Int = when (form) {
        AddDeviceWay.Form.Phone -> R.string.lumen_sync_this_phone
        AddDeviceWay.Form.Tablet -> R.string.lumen_sync_this_tablet
        AddDeviceWay.Form.Computer -> R.string.lumen_sync_this_computer
    }

    @StringRes
    fun keysMissingTitle(form: AddDeviceWay.Form): Int = when (form) {
        AddDeviceWay.Form.Phone -> R.string.lumen_sync_keys_title_phone
        AddDeviceWay.Form.Tablet -> R.string.lumen_sync_keys_title_tablet
        AddDeviceWay.Form.Computer -> R.string.lumen_sync_keys_title_computer
    }
}

/**
 * The words of Add a device and Join that name a device. Both say "device" for the other one, since that may be a
 * phone, a tablet or a computer; in Lumen the eyebrow also names this one as what it is ("Set up this phone").
 */
object LumenSyncWords {
    private val otherDevice: Map<Int, Int> = mapOf(
        R.string.pair_scan to R.string.lumen_pair_scan,
        R.string.pair_scan_with_new to R.string.lumen_pair_scan_with_new,
        R.string.pair_step1 to R.string.lumen_pair_step1,
        R.string.pair_words_note to R.string.lumen_pair_words_note,
        R.string.pair_request_detail to R.string.lumen_pair_request_detail,
        R.string.pair_request_note to R.string.lumen_pair_request_note,
        // On two lines: in Arabic the line broke before the middle dot, which then opened the second line.
        R.string.pair_works_once to R.string.lumen_pair_works_once,
        R.string.pair_works_once_words to R.string.lumen_pair_works_once_words,
        R.string.join_title to R.string.lumen_join_title,
        R.string.join_step1 to R.string.lumen_join_step1,
        R.string.join_step2_detail to R.string.lumen_join_step2_detail,
        R.string.join_step2_words to R.string.lumen_join_step2_words,
        R.string.join_step3_detail to R.string.lumen_join_step3_detail,
        R.string.join_point_at to R.string.lumen_join_point_at,
        R.string.join_words_hint to R.string.lumen_join_words_hint,
        R.string.join_words_none to R.string.lumen_join_words_none,
        R.string.join_words_wrong to R.string.lumen_join_words_wrong,
    )

    /** Every classic word that has a Lumen one. */
    val classic: Set<Int> = otherDevice.keys + R.string.join_eyebrow

    /** The word to show for [classic]: itself with the flag off, or when it names no device. */
    @StringRes
    fun of(@StringRes classic: Int, lumen: Boolean, form: AddDeviceWay.Form): Int = when {
        !lumen -> classic
        classic == R.string.join_eyebrow -> when (form) {
            AddDeviceWay.Form.Phone -> R.string.lumen_join_eyebrow_phone
            AddDeviceWay.Form.Tablet -> R.string.lumen_join_eyebrow_tablet
            AddDeviceWay.Form.Computer -> R.string.lumen_join_eyebrow_computer
        }
        else -> otherDevice[classic] ?: classic
    }
}

/** [classic] as the page shows it: its Lumen words when the flag is on. */
@Composable
fun syncWord(@StringRes classic: Int): String = stringResource(LumenSyncWords.of(classic, lumenSyncOn(), deviceForm()))
