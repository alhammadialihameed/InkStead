// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.Icon as SystemIcon
import android.service.quicksettings.Tile
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors

// Outside the app (group 10): Control Center control, Live Activity and Widget. On Android the system draws them (a
// Quick Settings tile, an ongoing notification, a Glance widget); InkDesign gives what is ours in each, from the
// element tokens, and stand-ins of how they look for the gallery.

/** Our colors in the system's surfaces: light or dark follows the system, never Material You dynamic color. */
object InkSystemColors {
    /** The colors of a widget's inside (`widget.json`), for GlanceTheme or ColorProvider(day, night). */
    class Widget(
        val fill: Color, val title: Color, val icon: Color, val text: Color, val meta: Color, val taskMark: Color, val overdue: Color,
        val button: Color, val buttonLabel: Color, val button2: Color, val button2Edge: Color, val button2Label: Color,
    )

    /** Ours in an ongoing notification (`live-activity.json`): setColor's [accent], and the progress segments. */
    class LiveUpdate(val accent: Color, val progress: Color, val track: Color, val recording: Color) {
        /** For NotificationCompat.Builder.setColor. */
        val accentArgb: Int get() = accent.toArgb()
    }

    fun widget(dark: Boolean): Widget {
        val c = (if (dark) InkTokens.Theme.DARK else InkTokens.Theme.LIGHT).colors
        return Widget(
            WidgetTokens.fill(c), WidgetTokens.title(c), WidgetTokens.icon(c), WidgetTokens.text(c), WidgetTokens.meta(c), WidgetTokens.taskMark(c), WidgetTokens.overdue(c),
            WidgetTokens.button(c), WidgetTokens.buttonLabel(c), WidgetTokens.button2(c), WidgetTokens.button2Edge(c), WidgetTokens.button2Label(c),
        )
    }

    fun liveUpdate(dark: Boolean): LiveUpdate {
        val c = (if (dark) InkTokens.Theme.DARK else InkTokens.Theme.LIGHT).colors
        return LiveUpdate(LiveActivityTokens.icon(c), LiveActivityTokens.progress(c), LiveActivityTokens.track(c), LiveActivityTokens.recording(c))
    }

    /** Whether the system is dark for [context] (notifications and widgets follow it). */
    fun isDark(context: Context): Boolean =
        context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
}

/**
 * Control Center control (`control-center-control.json`), on Android the Quick Settings tile: an action tile with our
 * monochrome pen, [label] ("Quick note") and [subtitle] ("Inkstead"); the system draws and reads the rest.
 */
object InkQuickNoteTile {
    fun apply(context: Context, tile: Tile, label: CharSequence, subtitle: CharSequence) {
        tile.label = label
        tile.subtitle = subtitle
        tile.contentDescription = label
        tile.icon = SystemIcon.createWithResource(context, InkIcon.Pen.res)
        tile.state = Tile.STATE_INACTIVE
        tile.updateTile()
    }
}

// Stand-ins for the gallery: how the system shows them, in the element tokens.

/** A stand-in of the Quick Settings tile: the pen, the title and Inkstead; [active] fills it. */
@Composable
fun InkQuickNoteTilePreview(title: String, subtitle: String, onClick: () -> Unit, modifier: Modifier = Modifier, active: Boolean = false) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(20.dp),
        color = if (active) ControlCenterControlTokens.active(ink) else ControlCenterControlTokens.tile(ink),
        modifier = modifier.widthIn(min = 160.dp).heightIn(min = 64.dp).semantics(mergeDescendants = true) { contentDescription = "$title, $subtitle" },
    ) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(InkIcon.Pen.res), contentDescription = null, tint = if (active) ControlCenterControlTokens.activeLabel(ink) else ControlCenterControlTokens.symbol(ink), modifier = Modifier.size(24.dp))
            Column {
                Text(title, style = MaterialTheme.typography.labelLarge, color = if (active) ControlCenterControlTokens.activeLabel(ink) else ControlCenterControlTokens.title(ink))
                Text(subtitle, style = MaterialTheme.typography.labelSmall, color = if (active) ControlCenterControlTokens.activeLabel(ink) else ControlCenterControlTokens.subtitle(ink))
            }
        }
    }
}

/** A notification action in a stand-in: text in the notification's color, at touch size. */
class InkLiveAction(val label: String, val onClick: () -> Unit)

/**
 * A stand-in of the ongoing notification: the app line ("Inkstead · now"), what runs ([title]), the [time], the
 * [line] ("Block 2 of 4"), one segment per block ([blocks], [done]) or the recording mark, and up to two [actions].
 */
@Composable
fun InkLiveUpdatePreview(app: String, title: String, time: String, line: String, spoken: String, modifier: Modifier = Modifier, blocks: Int = 0, done: Int = 0, recording: String? = null, actions: List<InkLiveAction> = emptyList()) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(20.dp), color = LiveActivityTokens.fill(ink), modifier = modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.semantics(mergeDescendants = true) { contentDescription = spoken }, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(painterResource(if (recording != null) InkIcon.Mic.res else InkIcon.Pen.res), contentDescription = null, tint = LiveActivityTokens.icon(ink), modifier = Modifier.size(16.dp))
                    Text(app, style = MaterialTheme.typography.labelSmall, color = LiveActivityTokens.icon(ink))
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(title, style = MaterialTheme.typography.titleSmall, color = LiveActivityTokens.title(ink), modifier = Modifier.weight(1f))
                    Text(time, style = MaterialTheme.typography.titleSmall, color = LiveActivityTokens.time(ink))
                }
                if (recording != null) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(8.dp).background(LiveActivityTokens.recording(ink), CircleShape))
                        Text(recording, style = MaterialTheme.typography.labelMedium, color = LiveActivityTokens.recording(ink))
                    }
                }
                Text(line, style = MaterialTheme.typography.bodySmall, color = LiveActivityTokens.text(ink))
                if (blocks > 0) {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.fillMaxWidth()) {
                        repeat(blocks) { i -> Box(Modifier.weight(1f).height(4.dp).background(if (i < done) LiveActivityTokens.progress(ink) else LiveActivityTokens.track(ink), RoundedCornerShape(2.dp))) }
                    }
                }
            }
            if (actions.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    actions.forEach { a ->
                        Box(contentAlignment = Alignment.Center, modifier = Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = a.onClick).padding(horizontal = 8.dp)) {
                            Text(a.label, style = MaterialTheme.typography.labelLarge, color = LiveActivityTokens.action(ink))
                        }
                    }
                }
            }
        }
    }
}

/** A widget's button in a stand-in: [main] is Write (filled); the others a fill with an edge. */
class InkWidgetButton(val label: String, val icon: InkIcon, val main: Boolean = false, val onClick: () -> Unit)

/** A task row in the Today widget stand-in: the ring, the [text], and [overdue] in danger with its word. */
class InkWidgetTask(val text: String, val meta: String, val overdue: Boolean = false)

/**
 * A stand-in of the home screen widget: the Inkstead mark and its [title], an optional [meta] line ("Goes to the
 * Inbox"), [tasks] (Today) and [buttons] (Quick note: Write, Type; Quick capture: Write, Type, Photo). An empty widget
 * says [empty].
 */
@Composable
fun InkWidgetPreview(title: String, modifier: Modifier = Modifier, meta: String? = null, buttons: List<InkWidgetButton> = emptyList(), tasks: List<InkWidgetTask> = emptyList(), empty: String? = null) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(24.dp), color = WidgetTokens.fill(ink), modifier = modifier.widthIn(max = 360.dp)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                Icon(painterResource(InkIcon.Pen.res), contentDescription = null, tint = WidgetTokens.icon(ink), modifier = Modifier.size(18.dp))
                Text(title, style = MaterialTheme.typography.titleSmall, color = WidgetTokens.title(ink))
            }
            if (meta != null) Text(meta, style = MaterialTheme.typography.bodySmall, color = WidgetTokens.meta(ink))
            tasks.forEach { t ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                    Box(Modifier.size(16.dp).border(1.5.dp, if (t.overdue) WidgetTokens.overdue(ink) else WidgetTokens.taskMark(ink), CircleShape))
                    Column {
                        Text(t.text, style = MaterialTheme.typography.bodyMedium, color = if (t.overdue) WidgetTokens.overdue(ink) else WidgetTokens.text(ink))
                        Text(t.meta, style = MaterialTheme.typography.labelSmall, color = if (t.overdue) WidgetTokens.overdue(ink) else WidgetTokens.meta(ink))
                    }
                }
            }
            if (empty != null && tasks.isEmpty() && buttons.isEmpty()) Text(empty, style = MaterialTheme.typography.bodyMedium, color = WidgetTokens.meta(ink))
            if (buttons.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    buttons.forEach { b ->
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                            modifier = Modifier
                                .weight(1f)
                                .heightIn(min = 64.dp)
                                .background(if (b.main) WidgetTokens.button(ink) else WidgetTokens.button2(ink), RoundedCornerShape(16.dp))
                                .then(if (b.main) Modifier else Modifier.border(BorderStroke(1.dp, WidgetTokens.button2Edge(ink)), RoundedCornerShape(16.dp)))
                                .clickable(role = Role.Button, onClick = b.onClick)
                                .padding(vertical = 10.dp)
                                .semantics(mergeDescendants = true) { contentDescription = b.label; role = Role.Button },
                        ) {
                            val c = if (b.main) WidgetTokens.buttonLabel(ink) else WidgetTokens.button2Label(ink)
                            Icon(painterResource(b.icon.res), contentDescription = null, tint = c, modifier = Modifier.size(22.dp))
                            Text(b.label, style = MaterialTheme.typography.labelMedium, color = c, modifier = Modifier.clearAndSetSemantics {})
                        }
                    }
                }
            }
        }
    }
}
