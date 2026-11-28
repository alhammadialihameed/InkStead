// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.fonts

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.CatalogFont
import org.inkstead.app.ink.CatalogFonts
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.KeptFont
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.InkFontCatalogRow
import org.inkstead.inkdesign.InkSearchField
import java.io.File

// More fonts (UI-27), to f2-m12 "Text box: font", f3-m12 "More fonts" and f8-m12 "Settings: fonts in
// this library": the catalog of open fonts from Inkstead's own mirror, with search, groups and a
// preview in the person's own words. Picking a catalog font downloads it once into the library
// (`.inkstead/fonts/`), so other devices and exports show it too.
//
// Privacy: the catalog and the files come from Inkstead's own mirror, signed (the core checks them);
// picking a font sends nothing to a font service.

/** The decisions of the font screens, without Compose (tested in FontChoicesTest). */
object FontChoices {
    /** The catalog's group chips as the design lists them, by the core's group ids; "" is All. */
    val GROUPS: List<String> = listOf("", "serif", "sans", "mono", "arabic", "cjk")

    /** The name of a catalog group. */
    @StringRes
    fun groupTitle(id: String): Int? = when (id) {
        "" -> R.string.fonts_group_all
        "serif" -> R.string.fonts_group_serif
        "sans" -> R.string.fonts_group_sans
        "mono" -> R.string.fonts_group_mono
        "arabic" -> R.string.fonts_group_arabic
        "cjk" -> R.string.fonts_group_cjk
        "handwriting" -> R.string.fonts_group_handwriting
        "display" -> R.string.fonts_group_display
        else -> null
    }

    /** The fonts the library keeps, by name, as the menu lists them. */
    fun keptByName(fonts: List<KeptFont>): List<KeptFont> =
        fonts.sortedWith(compareBy(java.text.Collator.getInstance()) { it.name })

    /**
     * The preview: the person's own words where the font has their letters; otherwise a line in the
     * font's own script (Arabic, CJK); the font's name when there are no words.
     */
    fun previewLine(font: CatalogFont, words: String): String {
        val w = words.trim()
        if ("arabic" in font.scripts && w.none { it.code in 0x0600..0x06FF }) return ARABIC_SAMPLE
        if (font.group == "cjk" && w.none { it.code in 0x3040..0x9FFF }) return CJK_SAMPLE
        return if (w.isEmpty()) font.name else w.take(60)
    }

    /** Why a catalog font can't be downloaded now, or null when it can. */
    enum class Blocked { NoConnection, NeedsWifi }

    fun blocked(online: Boolean, cellular: Boolean, overMobileData: Boolean): Blocked? = when {
        !online -> Blocked.NoConnection
        cellular && !overMobileData -> Blocked.NeedsWifi
        else -> null
    }

    /** The first line of a text box's words, for the catalog's previews. */
    fun firstLine(text: String): String = text.lineSequence().firstOrNull { it.isNotBlank() }.orEmpty()

    const val ARABIC_SAMPLE = "البندول البسيط"
    const val CJK_SAMPLE = "振り子の周期"
}

/** A kept family's font, from its file; the system font when it can't be read. */
fun keptFamily(id: String): FontFamily =
    CatalogFonts.fileFor(id)?.let { path -> runCatching { FontFamily(Font(File(path))) }.getOrNull() } ?: FontFamily.Default

/** Whether the device is online now and on mobile data, for "Needs a connection" and "Needs Wi-Fi". */
class FontsConnection(val online: Boolean, val cellular: Boolean)

@Composable
fun rememberFontsConnection(): FontsConnection {
    val context = LocalContext.current
    var state by remember { mutableStateOf(readConnection(context)) }
    DisposableEffect(context) {
        val manager = context.getSystemService(ConnectivityManager::class.java)
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                state = FontsConnection(caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET), caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR))
            }

            override fun onLost(network: Network) {
                state = readConnection(context)
            }
        }
        runCatching { manager?.registerDefaultNetworkCallback(callback) }
        onDispose { runCatching { manager?.unregisterNetworkCallback(callback) } }
    }
    return state
}

private fun readConnection(context: Context): FontsConnection {
    val manager = context.getSystemService(ConnectivityManager::class.java) ?: return FontsConnection(true, false)
    val caps = manager.activeNetwork?.let { manager.getNetworkCapabilities(it) } ?: return FontsConnection(false, false)
    return FontsConnection(caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET), caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR))
}

/**
 * The catalog (f3-m12 "More fonts"), as a sheet: search, the group chips, a row per family with a
 * preview in [preview] (the person's own words) and Download. A kept font is picked with a tap;
 * downloading one picks it. [onPick] gets the family id, the `font` value text uses.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun MoreFontsSheet(library: InkLibraryHandle, preview: String, onPick: (String) -> Unit, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val connection = rememberFontsConnection()
    var query by remember { mutableStateOf("") }
    var group by remember { mutableStateOf("") }
    var fonts by remember { mutableStateOf<List<CatalogFont>>(emptyList()) }
    var total by remember { mutableIntStateOf(0) }
    var overMobileData by remember { mutableStateOf(false) }
    var downloading by remember { mutableStateOf<String?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var refreshed by remember { mutableIntStateOf(0) }

    LaunchedEffect(query, group, refreshed) {
        val (list, all, mobile) = withContext(Dispatchers.IO) {
            Triple(
                runCatching { library.fontCatalog(query, group) }.getOrDefault(emptyList()),
                runCatching { library.fontCatalog("", "").size }.getOrDefault(0),
                runCatching { library.fontsOverMobileData() }.getOrDefault(false),
            )
        }
        fonts = list
        total = all
        overMobileData = mobile
    }
    // The signed list from the mirror, once per sheet; the one kept on the device works offline.
    LaunchedEffect(connection.online) {
        if (connection.online) {
            withContext(Dispatchers.IO) { runCatching { library.refreshFontManifest() } }
            refreshed++
        }
    }
    val blocked = FontChoices.blocked(connection.online, connection.cellular, overMobileData)
    val blockedText = when (blocked) {
        FontChoices.Blocked.NoConnection -> stringResource(R.string.fonts_needs_connection)
        FontChoices.Blocked.NeedsWifi -> stringResource(R.string.fonts_needs_wifi)
        null -> null
    }
    val downloaded = stringResource(R.string.fonts_downloaded)
    val getLabel = stringResource(R.string.fonts_download)

    InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("fontsCatalog")) {
        Text(
            stringResource(R.string.fonts_more),
            style = MaterialTheme.typography.titleMedium,
            color = ink.onSurface,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
        InkSearchField(
            query = query,
            onQueryChange = { query = it },
            placeholder = stringResource(R.string.fonts_search, java.text.NumberFormat.getIntegerInstance().format(total)),
            clearLabel = stringResource(R.string.fonts_clear),
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4),
            fieldModifier = Modifier.testTag("fontsSearch"),
        )
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            FontChoices.GROUPS.forEach { id ->
                InkFilterChip(
                    label = stringResource(FontChoices.groupTitle(id) ?: R.string.fonts_group_all),
                    selected = group == id,
                    onSelectedChange = { if (it) group = id },
                    modifier = Modifier.testTag("fontsGroup-${id.ifEmpty { "all" }}"),
                )
            }
        }
        LazyColumn(Modifier.fillMaxWidth().weight(1f, fill = false)) {
            items(fonts, key = { it.id }) { font ->
                val groupName = FontChoices.groupTitle(font.group)?.let { stringResource(it) } ?: font.group
                val state = if (font.kept) downloaded else blockedText
                InkFontCatalogRow(
                    name = font.name,
                    family = if (font.kept) keptFamily(font.id) else FontFamily.Default,
                    preview = FontChoices.previewLine(font, preview),
                    details = listOfNotNull(font.name, groupName, state).joinToString(" · "),
                    getLabel = getLabel,
                    progress = if (downloading == font.id) 0.35f else null,
                    onGet = if (font.kept || blocked != null || downloading != null) {
                        null
                    } else {
                        {
                            downloading = font.id
                            scope.launch {
                                runCatching { withContext(Dispatchers.IO) { library.downloadFont(font.id) } }
                                    .onSuccess { kept ->
                                        CatalogFonts.keep(listOf(kept))
                                        onPick(kept.id)
                                    }
                                    .onFailure { failure = org.inkstead.app.library.SyncErrors.clean(it.message) ?: it.message ?: "" }
                                downloading = null
                            }
                        }
                    },
                    modifier = Modifier
                        // A kept font is picked with a tap on its row.
                        .then(if (font.kept) Modifier.clickable(role = Role.Button) { onPick(font.id) } else Modifier)
                        .testTag("fontsRow-${font.id}"),
                )
            }
            item {
                Text(
                    stringResource(R.string.fonts_catalog_footer),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(Spacing.s4),
                )
            }
        }
    }
    failure?.let { message ->
        org.inkstead.app.design.InkAlertDialog(
            onDismissRequest = { failure = null },
            title = { Text(stringResource(R.string.fonts_download_failed)) },
            text = { Text(message) },
            confirmButton = { InkButton(stringResource(R.string.fonts_ok), { failure = null }, style = InkButtonStyle.Quiet) },
        )
    }
}

/**
 * Settings › Appearance: the fonts this library keeps ("Serif · 412 KB · Used in 3 notes", or "Not
 * used" with Remove), the catalog with its count, and "Download over mobile data" (f8-m12).
 */
@Composable
fun FontsInLibrarySection(library: InkLibraryHandle, header: @Composable (String) -> Unit, card: @Composable (@Composable () -> Unit) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var kept by remember { mutableStateOf<List<KeptFont>>(emptyList()) }
    var groups by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var total by remember { mutableIntStateOf(0) }
    var overMobileData by remember { mutableStateOf(false) }
    var catalog by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var reload by remember { mutableIntStateOf(0) }

    LaunchedEffect(reload) {
        withContext(Dispatchers.IO) {
            val list = runCatching { library.keptFonts() }.getOrDefault(emptyList())
            val all = runCatching { library.fontCatalog("", "") }.getOrDefault(emptyList())
            val mobile = runCatching { library.fontsOverMobileData() }.getOrDefault(false)
            Triple(list, all, mobile)
        }.let { (list, all, mobile) ->
            kept = FontChoices.keptByName(list)
            groups = all.associate { it.id to it.group }
            total = all.size
            overMobileData = mobile
        }
    }

    header(stringResource(R.string.fonts_in_library))
    card {
        if (kept.isEmpty()) {
            Text(
                stringResource(R.string.fonts_none_yet),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("settingsFontsEmpty"),
            )
        }
        kept.forEach { font ->
            val parts = listOfNotNull(
                groups[font.id]?.let { g -> FontChoices.groupTitle(g)?.let { stringResource(it) } },
                android.text.format.Formatter.formatShortFileSize(context, font.size),
                if (font.notes > 0) pluralStringResource(R.plurals.fonts_used_in, font.notes, font.notes) else stringResource(R.string.fonts_not_used),
            )
            org.inkstead.inkdesign.InkListRow(
                title = font.name,
                meta = parts.joinToString(" · "),
                modifier = Modifier.testTag("settingsFont-${font.id}"),
                trailing = if (!font.used) {
                    {
                        InkButton(
                            stringResource(R.string.fonts_remove),
                            {
                                scope.launch {
                                    runCatching { withContext(Dispatchers.IO) { library.removeFont(font.id) } }
                                        .onFailure { failure = org.inkstead.app.library.SyncErrors.clean(it.message) ?: it.message ?: "" }
                                    reload++
                                }
                            },
                            style = InkButtonStyle.Secondary,
                            modifier = Modifier.testTag("settingsFontRemove-${font.id}"),
                        )
                    }
                } else {
                    null
                },
            )
        }
        Text(
            stringResource(R.string.fonts_in_library_footer),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
        )
    }
    header(stringResource(R.string.fonts_catalog))
    card {
        org.inkstead.inkdesign.InkSettingsValueRow(
            title = stringResource(R.string.fonts_more),
            value = stringResource(R.string.fonts_catalog_count, java.text.NumberFormat.getIntegerInstance().format(total)),
            onClick = { catalog = true },
            modifier = Modifier.testTag("settingsFontsCatalog"),
        )
        org.inkstead.inkdesign.InkSwitchRow(
            title = stringResource(R.string.fonts_mobile_data),
            checked = overMobileData,
            onCheckedChange = { on ->
                scope.launch {
                    runCatching { withContext(Dispatchers.IO) { library.setFontsOverMobileData(on) } }
                        .onSuccess { overMobileData = on }
                        .onFailure { failure = org.inkstead.app.library.SyncErrors.clean(it.message) ?: it.message ?: "" }
                }
            },
            modifier = Modifier.testTag("settingsFontsMobileData"),
        )
    }
    if (catalog) {
        MoreFontsSheet(library, preview = "", onPick = {}, onDismiss = {
            catalog = false
            reload++
        })
    }
    failure?.let { message ->
        org.inkstead.app.design.InkAlertDialog(
            onDismissRequest = { failure = null },
            title = { Text(stringResource(R.string.fonts_went_wrong)) },
            text = { Text(message) },
            confirmButton = { InkButton(stringResource(R.string.fonts_ok), { failure = null }, style = InkButtonStyle.Quiet) },
        )
    }
}
