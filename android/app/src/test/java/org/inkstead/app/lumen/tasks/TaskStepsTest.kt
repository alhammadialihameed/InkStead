// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import org.inkstead.app.R
import org.inkstead.app.knowledge.StepEdit
import org.inkstead.app.knowledge.TaskStep
import org.inkstead.app.tasks.stepFailure
import org.inkstead.app.tasks.stepLabelEdit
import org.junit.Assert.*
import org.junit.Test

class TaskStepsTest {
    @Test fun renameUsesTheCurrentIdEvenWithDuplicateText() {
        val step = TaskStep("second", "Write", false)
        assertEquals(StepEdit.Rename("second", "Draft"), stepLabelEdit(step, " Draft "))
        assertEquals(StepEdit.Add("Draft"), stepLabelEdit(null, "Draft"))
        assertNull(stepLabelEdit(step, "  "))
        assertNull(stepLabelEdit(null, "A\nB"))
    }

    @Test fun conflictsExplainWhyTheEditWasNotApplied() {
        assertEquals(R.string.task_steps_changed, stepFailure(Exception("Invalid argument: note changed, reload task steps")))
        assertEquals(R.string.toast_action_failed, stepFailure(Exception("locked")))
    }
}
