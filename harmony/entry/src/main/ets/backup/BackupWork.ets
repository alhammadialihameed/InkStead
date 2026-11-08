// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { workScheduler } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileShare } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeviceSettings } from '../common/DeviceSettings';
import { backUpClosedInkLibrary, errorText } from '../core/CoreBridge';
import { LibraryLocation } from '../location/LibraryLocation';
import { BACKUP_WORK_ABILITY, BACKUP_WORK_ID, BackupView, backupWorkPlan, BackupWorkPlan } from './BackupModel';

/**
 * Scheduled backups in the background (SYN-19): a WorkScheduler job that runs BackupWorkAbility
 * while the tablet charges (and is on Wi-Fi for a server), twice a day for a daily schedule and
 * once a day for a weekly one. Each run asks the core whether a backup is due; the core keeps the
 * times, so the job and the backup when the app comes to the front never both make one.
 */
export class BackupWork {
  /**
   * Starts, changes or stops the job for a setup. With `force` the job is made again (the setup
   * changed); without, only when it is missing or its conditions differ (each start of the app).
   */
  static update(context: common.Context | undefined, v: BackupView, force: boolean): void {
    if (context === undefined) {
      return;
    }
    BackupWork.apply(context.applicationInfo.name, backupWorkPlan(v), force).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'backup: WorkScheduler failed: %{public}s', e.message);
    });
  }

  private static async apply(bundleName: string, plan: BackupWorkPlan | null, force: boolean): Promise<void> {
    try {
      const existing = await BackupWork.existing();
      if (plan === null) {
        if (existing !== undefined) {
          workScheduler.stopWork(BackupWork.info(bundleName, existing.repeatCycleTime ?? 0, false), true);
        }
        return;
      }
      if (existing !== undefined && !force && BackupWork.same(existing, plan)) {
        return;
      }
      if (existing !== undefined) {
        workScheduler.stopWork(BackupWork.info(bundleName, existing.repeatCycleTime ?? 0, false), true);
      }
      const info = BackupWork.info(bundleName, plan.repeatMs, plan.wifi);
      workScheduler.startWork(info);
      hilog.info(0x0000, 'Inkstead', 'backup: background work every %{public}d h', plan.repeatMs / 3600000);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: WorkScheduler failed: %{public}d', (e as BusinessError).code);
    }
  }

  /**
   * One run of the job, from BackupWorkAbility (its own process): reads where the library is,
   * activates the folders' permissions, and lets the core back up without opening the library.
   */
  static async run(context: common.Context, passwordFor: (libraryId: string) => string): Promise<void> {
    DeviceSettings.init(context);
    await LibraryLocation.activateAtStart();
    const uri = DeviceSettings.backupFolderUri();
    if (uri.length > 0) {
      try {
        await fileShare.activatePermission([{ uri: uri, operationMode: fileShare.OperationMode.READ_MODE |
          fileShare.OperationMode.WRITE_MODE }]);
      } catch (e) {
        // Without FILE_ACCESS_PERSIST the folder may still be in reach (a folder of the app's).
        hilog.info(0x0000, 'Inkstead', 'backup: activatePermission failed: %{public}s', errorText(e));
      }
    }
    try {
      const name = await backUpClosedInkLibrary(context, passwordFor);
      hilog.info(0x0000, 'Inkstead', name.length > 0 ? 'backup: background backup made' :
        'backup: no background backup due');
    } catch (e) {
      // The core keeps the error; the Backup page shows it.
      hilog.warn(0x0000, 'Inkstead', 'backup: background backup failed: %{public}s', errorText(e));
    }
  }

  private static info(bundleName: string, repeatMs: number, wifi: boolean): workScheduler.WorkInfo {
    const info: workScheduler.WorkInfo = {
      workId: BACKUP_WORK_ID,
      bundleName: bundleName,
      abilityName: BACKUP_WORK_ABILITY,
      isRepeat: true,
      repeatCycleTime: repeatMs,
      isCharging: true,
      chargerType: workScheduler.ChargingType.CHARGING_PLUGGED_ANY
    };
    if (wifi) {
      info.networkType = workScheduler.NetworkType.NETWORK_TYPE_WIFI;
    }
    return info;
  }

  private static async existing(): Promise<workScheduler.WorkInfo | undefined> {
    try {
      const all = await workScheduler.obtainAllWorks();
      return all.find((w: workScheduler.WorkInfo) => w.workId === BACKUP_WORK_ID);
    } catch (e) {
      return undefined;
    }
  }

  private static same(w: workScheduler.WorkInfo, plan: BackupWorkPlan): boolean {
    const wifi = w.networkType === workScheduler.NetworkType.NETWORK_TYPE_WIFI;
    return (w.repeatCycleTime ?? 0) === plan.repeatMs && wifi === plan.wifi && w.isCharging === plan.charging;
  }
}
