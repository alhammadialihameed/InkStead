// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.encryption.LocalCovered
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonRow
import org.inkstead.inkdesign.InkButtonStyle

/** The waiting photos of [library] for [target], read again after every change. Empty while loading. */
@Composable
fun rememberWaitingPhotos(library: String?, target: String): List<PendingPhotos.Photo> {
    return rememberWaitingPhotos(library, setOf(target))
}

@Composable
internal fun rememberWaitingPhotos(library: String?, targets: Set<String>): List<PendingPhotos.Photo> {
    val context = LocalContext.current
    val revision = PendingPhotos.revision
    val photos by produceState(emptyList<PendingPhotos.Photo>(), library, targets, revision) {
        value = if (library == null) emptyList() else withContext(Dispatchers.IO) {
            runCatching { PendingPhotos.waiting(context, library, targets) }.getOrDefault(emptyList())
        }
    }
    return photos
}

/**
 * One line per waiting photo, with Try again and Remove. Remove asks first and says that the photo isn't in any note
 * yet; only a confirmed Remove calls [onRemove]. A photo still in the camera's temporary place says so.
 */
@Composable
fun WaitingPhotosLines(
    photos: List<PendingPhotos.Photo>,
    onTryAgain: suspend (PendingPhotos.Photo) -> Unit,
    onRemove: (PendingPhotos.Photo) -> Unit,
    modifier: Modifier = Modifier,
    retryLabel: (PendingPhotos.Photo) -> Int? = { R.string.photo_waiting_try_again },
) {
    // The dialog lives in a separate window. Leaving composition on cover also forgets the confirmation.
    if (LocalCovered.current || photos.isEmpty()) return
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var asking by remember { mutableStateOf<PendingPhotos.Photo?>(null) }
    Column(modifier.fillMaxWidth().testTag("waitingPhotos"), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        photos.forEach { photo ->
            val adding = PendingPhotos.isAdding(photo)
            val scan = photo.target == PendingPhotos.SCAN
            // A file without a verifiable destination can only be removed here.
            val found = photo.target == PendingPhotos.FOUND || photo.hasLegacyCaptureClaim
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(ink.warningContainer, RoundedCornerShape(InkTokens.Radius.s))
                    .padding(Spacing.s3)
                    .testTag("waitingPhoto"),
                verticalArrangement = Arrangement.spacedBy(Spacing.s1),
            ) {
                Column(Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
                    Text(
                        stringResource(
                            when {
                                found -> R.string.photo_found_title
                                scan -> R.string.shot_waiting_title
                                else -> R.string.photo_waiting_title
                            },
                        ),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                    )
                    Text(
                        stringResource(
                            when {
                                found -> R.string.photo_found_body
                                !photo.moved -> R.string.photo_waiting_temporary
                                scan -> R.string.shot_waiting_body
                                else -> R.string.photo_waiting_body
                            },
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurface,
                    )
                }
                InkButtonRow {
                    InkButton(
                        stringResource(R.string.photo_waiting_remove),
                        { asking = photo },
                        style = InkButtonStyle.QuietDanger,
                        enabled = !adding,
                        modifier = Modifier.testTag("waitingPhotoRemove"),
                    )
                    val retry = if (found) null else retryLabel(photo)
                    if (retry != null) {
                        InkButton(
                            stringResource(retry),
                            { scope.launch { PendingPhotos.addOnce(photo) { onTryAgain(photo) } } },
                            style = InkButtonStyle.Secondary,
                            enabled = !adding,
                            modifier = Modifier.testTag("waitingPhotoTryAgain"),
                        )
                    }
                }
            }
        }
    }
    asking?.let { photo ->
        InkAlertDialog(
            onDismissRequest = { asking = null },
            title = { Text(stringResource(R.string.photo_remove_title)) },
            text = { Text(stringResource(R.string.photo_remove_body)) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.photo_waiting_remove),
                    {
                        asking = null
                        if (!PendingPhotos.isAdding(photo)) onRemove(photo)
                    },
                    style = InkButtonStyle.QuietDanger,
                    enabled = !PendingPhotos.isAdding(photo),
                    modifier = Modifier.testTag("waitingPhotoRemoveConfirm"),
                )
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { asking = null }, style = InkButtonStyle.Quiet) },
        )
    }
}
