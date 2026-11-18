// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonVariant
import org.inkstead.inkdesign.InkTextField

/**
 * Type an exact angle for the ruler (PEN-21, ruler T5), opened by a tap on the angle the ruler
 * shows. The ruler shows its angle counter-clockwise, so the typed one is turned the same way;
 * it is kept as typed, to 0.1°, with no snap.
 */
@Composable
fun RulerAngleDialog(canvas: CanvasController) {
    var text by remember { mutableStateOf("") }
    val typed = RulerMath.typedAngle(text)
    val pose = canvas.state.ruler
    val current = RulerMath.formatAngle(-(pose?.angleDeg ?: 0f), canvas.state.prefs.easternDigits)
    val apply = { typed?.let { canvas.setRulerAngle(RulerMath.normalize(-it)) } }
    InkAlertDialog(
        onDismissRequest = { canvas.closeRulerAngle() },
        title = { Text(stringResource(R.string.cv_ruler_angle)) },
        text = {
            InkTextField(
                value = text,
                onValueChange = { text = it },
                label = stringResource(R.string.cv_angle),
                placeholder = current,
                onSubmit = { apply() },
                modifier = Modifier.testTag("ruler.angleField"),
            )
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.done),
                onClick = { apply() },
                variant = InkButtonVariant.Quiet,
                enabled = typed != null,
                modifier = Modifier.testTag("ruler.angleDone"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onClick = { canvas.closeRulerAngle() }, variant = InkButtonVariant.Quiet) },
    )
}
