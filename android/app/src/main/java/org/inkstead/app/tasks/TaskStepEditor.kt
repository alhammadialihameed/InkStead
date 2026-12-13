// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.StepEdit
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.knowledge.TaskStep
import org.inkstead.app.knowledge.TextPromptDialog
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckboxRow
import org.inkstead.inkdesign.InkIconButton

internal fun stepFailure(error: Throwable): Int =
    if (error.message?.contains("note changed", ignoreCase = true) == true) R.string.task_steps_changed
    else R.string.toast_action_failed

internal fun stepLabelEdit(step: TaskStep?, input: String): StepEdit? {
    val label = input.trim()
    if (label.isBlank() || '\n' in label || '\r' in label) return null
    return if (step == null) StepEdit.Add(label) else StepEdit.Rename(step.id, label)
}

@Composable
internal fun TaskStepEditor(
    repository: InkRepository,
    task: TaskItem,
    busy: Boolean,
    error: Int?,
    edit: (String, StepEdit) -> Unit,
) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.tasks == true
    val read = repository.overview(task.path, task.id) {
        KnowledgeBridge.library(this).taskSteps(task.path, task.id)
    }
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).testTag("taskSteps")) {
        Text(
            stringResource(R.string.task_steps),
            Modifier.padding(bottom = if (lumen) 8.dp else 0.dp).semantics { heading() },
            color = if (lumen) ink.onSurfaceMuted else ink.onSurface,
            style = if (lumen) MaterialTheme.typography.labelLarge else MaterialTheme.typography.titleSmall,
        )
        val warning = error ?: read?.exceptionOrNull()?.let(::stepFailure)
        if (warning != null) Text(stringResource(warning), color = ink.danger, modifier = Modifier.testTag("stepError"))
        val snapshot = read?.getOrNull() ?: return@Column
        key(task.path, task.id, snapshot.revision) {
            var naming by remember { mutableStateOf(false) }
            var renaming by remember { mutableStateOf<TaskStep?>(null) }
            var removing by remember { mutableStateOf<TaskStep?>(null) }
            var invalid by remember { mutableStateOf(false) }
            Column(verticalArrangement = Arrangement.spacedBy(if (lumen) 2.dp else 0.dp)) {
                snapshot.steps.forEachIndexed { index, step ->
                    val seg = if (lumen) Modifier.lumenSegment(index, snapshot.steps.size) else Modifier
                    Row(Modifier.fillMaxWidth().then(seg), verticalAlignment = Alignment.CenterVertically) {
                        InkCheckboxRow(step.text, step.done, { edit(snapshot.revision, StepEdit.SetDone(step.id, it)) },
                            Modifier.weight(1f).testTag("stepToggle"), enabled = !busy)
                        val label = "\u2068${step.text}\u2069"
                        InkIconButton(painterResource(R.drawable.ic_pencil), stringResource(R.string.rename) + ", " + label,
                            { renaming = step; naming = true }, Modifier.testTag("stepRename"), enabled = !busy)
                        InkIconButton(painterResource(R.drawable.ic_trash), stringResource(R.string.step_remove) + ", " + label,
                            { removing = step }, Modifier.testTag("stepRemove"), enabled = !busy)
                    }
                }
            }
            InkButton(stringResource(R.string.step_add), { renaming = null; naming = true },
                Modifier.testTag("stepAdd"), InkButtonStyle.Quiet, enabled = !busy, icon = painterResource(R.drawable.ic_plus))
            if (naming) {
                TextPromptDialog(
                    title = stringResource(if (renaming == null) R.string.step_add else R.string.rename),
                    label = stringResource(R.string.step_label),
                    initial = renaming?.text.orEmpty(),
                    confirm = stringResource(R.string.save),
                    message = if (invalid) stringResource(R.string.step_invalid) else null,
                    onDismiss = { naming = false; invalid = false },
                ) { text ->
                    val action = stepLabelEdit(renaming, text)
                    invalid = action == null
                    if (action != null) {
                        naming = false
                        edit(snapshot.revision, action)
                    }
                }
            }
            removing?.let { step ->
                ConfirmDialog(
                    title = stringResource(R.string.step_remove),
                    text = stringResource(R.string.step_keep_nested, "\u2068${step.text}\u2069"),
                    confirmLabel = stringResource(R.string.step_remove),
                    onDismiss = { removing = null },
                ) {
                    removing = null
                    edit(snapshot.revision, StepEdit.Remove(step.id))
                }
            }
        }
    }
}
