// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.widget

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.RowScope
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.ColorFilter
import androidx.glance.color.ColorProvider
import org.inkstead.app.R
import org.inkstead.app.capture.QuickCaptureActivity
import org.inkstead.app.knowledge.KnowledgeLinkActivity
import org.inkstead.inkdesign.InkSystemColors

/**
 * The home-screen widget (ORG-14, MD-12): Write (a handwritten page), Type (a note) and Today
 * (the daily note). Captures land in `Inbox/`; its colors are the design system's (widget.json), light and dark.
 */
class CaptureWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            CaptureButtons()
        }
    }
}

class CaptureWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = CaptureWidget()
}

/** The widget's colors from the design system's element tokens (widget.json), light and dark, never dynamic color. */
private object WidgetColors {
    private val light = InkSystemColors.widget(dark = false)
    private val dark = InkSystemColors.widget(dark = true)
    val fill = ColorProvider(day = light.fill, night = dark.fill)
    val main = ColorProvider(day = light.button, night = dark.button)
    val mainLabel = ColorProvider(day = light.buttonLabel, night = dark.buttonLabel)
    val other = ColorProvider(day = light.button2, night = dark.button2)
    val otherLabel = ColorProvider(day = light.button2Label, night = dark.button2Label)
}

@Composable
private fun CaptureButtons() {
    val context = LocalContext.current
    val today = Intent(Intent.ACTION_VIEW, Uri.parse("inkstead://daily"))
        .setClass(context, KnowledgeLinkActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = GlanceModifier
            .fillMaxSize()
            .background(WidgetColors.fill)
            .cornerRadius(20.dp)
            .padding(8.dp),
    ) {
        CaptureButton(R.drawable.ic_kb_pen, context.getString(R.string.kb_capture_write), actionStartActivity(QuickCaptureActivity.intent(context, "notebook", "widget")), main = true)
        Spacer(GlanceModifier.width(8.dp))
        CaptureButton(R.drawable.ic_kb_keyboard, context.getString(R.string.kb_capture_type), actionStartActivity(QuickCaptureActivity.intent(context, "note", "widget")))
        Spacer(GlanceModifier.width(8.dp))
        CaptureButton(R.drawable.ic_today, context.getString(R.string.kb_today), actionStartActivity(today))
    }
}

@Composable
private fun RowScope.CaptureButton(icon: Int, label: String, action: Action, main: Boolean = false) {
    val fill = if (main) WidgetColors.main else WidgetColors.other
    val content = if (main) WidgetColors.mainLabel else WidgetColors.otherLabel
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalAlignment = Alignment.CenterVertically,
        modifier = GlanceModifier
            .defaultWeight()
            .background(fill)
            .cornerRadius(16.dp)
            .padding(vertical = 10.dp, horizontal = 4.dp)
            .clickable(action)
            .semantics { contentDescription = label },
    ) {
        Image(
            provider = ImageProvider(icon),
            contentDescription = null,
            colorFilter = ColorFilter.tint(content),
            modifier = GlanceModifier.size(24.dp),
        )
        Spacer(GlanceModifier.height(4.dp))
        Text(
            label,
            maxLines = 1,
            style = TextStyle(color = content, fontSize = 13.sp, fontWeight = FontWeight.Medium),
        )
    }
}
