// SPDX-License-Identifier: GPL-3.0-or-later

import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupPasswords } from '../backup/BackupCenter';
import { BackupWork } from '../backup/BackupWork';

/**
 * Scheduled backups in the background (SYN-19): WorkScheduler starts this while the tablet
 * charges (and is on Wi-Fi for a server). It runs in its own process, so the backup is made by
 * the core without opening the library (BackupWork.run); the app keeps the library and its sync.
 */
export default class BackupWorkAbility extends WorkSchedulerExtensionAbility {
  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(0x0000, 'Inkstead', 'backup: background work %{public}d started', work.workId);
    BackupWork.run(this.context, (libraryId: string): string => BackupPasswords.get(libraryId) ?? '')
      .catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'backup: background work failed: %{public}s', e.message);
      });
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    hilog.info(0x0000, 'Inkstead', 'backup: background work %{public}d stopped', work.workId);
  }
}
