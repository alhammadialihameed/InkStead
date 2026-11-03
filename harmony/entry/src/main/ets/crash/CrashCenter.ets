// SPDX-License-Identifier: GPL-3.0-or-later

import { bundleManager, common, errorManager } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hiAppEvent, hidebug, hilog } from '@kit.PerformanceAnalysisKit';
import BuildProfile from 'BuildProfile';
import inkstead, { CrashContext, CrashEmail, CrashEndpoint, CrashReports, CrashReportSummary } from 'libinkstead_ohos.so';
import {
  CaughtCrash,
  CRASH_ENDPOINT_KEY,
  CRASH_PROMPT_KEY,
  CRASH_SETTING_KEY,
  CrashSettingValue,
  CrashTarget,
  decodePending,
  EARLY_MS,
  encodePending,
  keptByErrorManager,
  NativeFrame,
  nativeFrames,
  nativeImages,
  parseCrashSetting,
  parseTarget,
  PENDING_PREFIX,
  processPrefix,
  SafeMode,
  sourcemapImage,
  stackFrames,
  targetValue
} from './CrashModel';

// The app's side of crash reporting (PLT-14, M9): ArkTS errors through errorManager, crashes
// and freezes of earlier runs through hiAppEvent (not the AGC Crash service, which is tied to
// Huawei analytics), safe mode, and the prompt according to privacy.crashReports. The core
// keeps the reports, cleans them and sends them; nothing leaves the device unless the person
// taps Send or chose "always".

const PREFS = 'inkstead-privacy';
const TAG = 'Inkstead';

function bump(key: string): void {
  AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}

export class CrashCenter {
  private static prefs: preferences.Preferences | undefined = undefined;
  private static reports: CrashReports | undefined = undefined;
  private static dir: string = '';
  private static launchMs: number = 0;
  private static settled: boolean = false;
  private static observer: number = -1;
  private static lastCaughtMs: number = 0;
  /** The image lines of ArkTS frames: this release's source maps. */
  private static images: string[] = [];
  /** The prompt is up or was answered on this launch. */
  private static asked: boolean = false;
  /** This launch runs in safe mode; the prompt says so. */
  static safeModeShown: boolean = false;

  /** Whether the core can keep reports (a native core from M9 on). */
  static available(): boolean {
    return inkstead !== undefined && typeof inkstead.installCrashReporting === 'function';
  }

  /** First thing in EntryAbility.onCreate, before the library opens. */
  static start(context: common.UIAbilityContext): void {
    CrashCenter.launchMs = Date.now();
    CrashCenter.dir = `${context.cacheDir}/crash-reports`;
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      CrashCenter.images = [sourcemapImage(info.versionName, info.versionCode)];
    } catch (e) {
      CrashCenter.images = [];
    }
    try {
      CrashCenter.prefs = preferences.getPreferencesSync(context, { name: PREFS });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'crash reports: no preferences');
    }
    try {
      fs.mkdirSync(CrashCenter.dir, true);
    } catch (e) {
      // It exists.
    }
    if (CrashCenter.observer < 0) {
      try {
        const watch: errorManager.ErrorObserver = {
          onUnhandledException: (message: string) => {
            CrashCenter.caught('Error', message, []);
          },
          onException: (e: Error) => {
            CrashCenter.caught(e.name, e.message, stackFrames(e.stack));
          }
        };
        CrashCenter.observer = errorManager.on('error', watch);
      } catch (e) {
        hilog.warn(0x0000, TAG, 'crash reports: errorManager.on failed');
      }
    }
    if (!CrashCenter.available()) {
      return;
    }
    try {
      CrashCenter.reports = inkstead.installCrashReporting(CrashCenter.dir, CrashCenter.context(), CrashCenter.launchMs);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'crash reports: the core refused the folder');
      return;
    }
    CrashCenter.drain();
    const launch = CrashCenter.reports.launchBegin(CrashCenter.launchMs);
    SafeMode.active = launch.safeMode;
    CrashCenter.safeModeShown = launch.safeMode;
    setTimeout(() => CrashCenter.settle(), EARLY_MS);
    CrashCenter.watchSystem();
    CrashCenter.decide();
    inkstead.crashLog('app.start', null);
  }

  /** The app left the screen: the launch went well. */
  static onBackground(): void {
    CrashCenter.settle();
  }

  private static settle(): void {
    if (CrashCenter.settled || CrashCenter.reports === undefined) {
      return;
    }
    CrashCenter.settled = true;
    CrashCenter.reports.launchSettled();
  }

  /** An ArkTS error. Kept right away: the process may not live long. */
  static caught(type: string, message: string, frames: string[]): void {
    const now = Date.now();
    // onException and onUnhandledException can both come for one error.
    if (now - CrashCenter.lastCaughtMs < 1000) {
      return;
    }
    CrashCenter.lastCaughtMs = now;
    const crash = new CaughtCrash('arkts-error', type, message, frames.concat(CrashCenter.images), now,
      now - CrashCenter.launchMs < EARLY_MS);
    if (CrashCenter.reports !== undefined) {
      try {
        CrashCenter.reports.record(crash.kind, crash.type, crash.message, crash.frames, crash.createdMs, false, crash.early);
        return;
      } catch (e) {
        // Kept as a file instead.
      }
    }
    try {
      const file = fs.openSync(`${CrashCenter.dir}/${PENDING_PREFIX}${now}.txt`,
        fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, encodePending(crash));
      fs.closeSync(file);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'crash reports: writing the file failed');
    }
  }

  /** Files from runs without the core go to it now. */
  private static drain(): void {
    const reports = CrashCenter.reports;
    if (reports === undefined) {
      return;
    }
    let names: string[] = [];
    try {
      names = fs.listFileSync(CrashCenter.dir).filter((n: string) => n.startsWith(PENDING_PREFIX)).sort();
    } catch (e) {
      return;
    }
    for (const name of names) {
      const path = `${CrashCenter.dir}/${name}`;
      try {
        const crash = decodePending(fs.readTextSync(path));
        if (crash !== undefined) {
          reports.record(crash.kind, crash.type, crash.message, crash.frames, crash.createdMs, true, crash.early);
        }
        fs.unlinkSync(path);
      } catch (e) {
        // Tried again on the next launch.
      }
    }
  }

  /**
   * Crashes and freezes of earlier runs, which the system reports on the next launch. ArkTS
   * crashes are skipped there: errorManager kept those already.
   */
  private static watchSystem(): void {
    try {
      hiAppEvent.addWatcher({
        name: 'inksteadCrashes',
        appEventFilters: [{
          domain: hiAppEvent.domain.OS,
          names: [hiAppEvent.event.APP_CRASH, hiAppEvent.event.APP_FREEZE]
        }],
        onReceive: (domain: string, groups: Array<hiAppEvent.AppEventGroup>) => {
          let added = false;
          for (const group of groups) {
            for (const info of group.appEventInfos) {
              added = CrashCenter.systemEvent(group.name, info.params as Record<string, Object>) || added;
            }
          }
          if (added && !CrashCenter.asked) {
            CrashCenter.decide();
          }
        }
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'crash reports: hiAppEvent.addWatcher failed');
    }
  }

  private static systemEvent(name: string, params: Record<string, Object>): boolean {
    const reports = CrashCenter.reports;
    if (reports === undefined) {
      return false;
    }
    const freeze = name === hiAppEvent.event.APP_FREEZE;
    const crashType = params['crash_type'] as string | undefined;
    // The service card runs in a process of its own; its crashes come here too.
    const prefix = processPrefix(params['process_name'] as string | undefined, CrashCenter.bundleName());
    if (!freeze && keptByErrorManager(crashType, prefix)) {
      return false;
    }
    const time = (params['time'] as number | undefined) ?? Date.now();
    const exception = (params['exception'] ?? {}) as Record<string, Object>;
    const type = (exception['name'] as string | undefined) ?? (freeze ? 'APP_FREEZE' : crashType ?? 'NativeCrash');
    const message = (exception['message'] as string | undefined) ?? '';
    let frames: string[] = [];
    const native = exception['frames'] as NativeFrame[] | undefined;
    if (native !== undefined && Array.isArray(native)) {
      frames = nativeFrames(native).concat(nativeImages(native));
    } else {
      frames = stackFrames(exception['stack'] as string | undefined).concat(CrashCenter.images);
    }
    try {
      reports.record(prefix + (freeze ? 'app-freeze' : 'app-crash'), type, message, frames, time, true, false);
      return true;
    } catch (e) {
      return false;
    }
  }

  private static bundleName(): string {
    try {
      return bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name;
    } catch (e) {
      return '';
    }
  }

  /** Asks, sends or does nothing for the waiting reports. */
  static decide(): void {
    const reports = CrashCenter.reports;
    if (reports === undefined) {
      return;
    }
    const action = reports.launchAction(CrashCenter.setting());
    const target = CrashCenter.target();
    if (action === 'ask' || (action === 'send' && target.kind === 'email') ||
      (action === 'nothing' && CrashCenter.safeModeShown)) {
      CrashCenter.asked = true;
      bump(CRASH_PROMPT_KEY);
    } else if (action === 'send') {
      reports.sendAll(CrashCenter.endpoint(target)).catch(() => {
        // Waits for the next launch.
      });
    }
  }

  static closePrompt(): void {
    try {
      CrashCenter.reports?.markOffered();
    } catch (e) {
      // Asked again next time.
    }
    CrashCenter.safeModeShown = false;
  }

  // The setting, on this device only

  static setting(): CrashSettingValue {
    return parseCrashSetting(CrashCenter.read(CRASH_SETTING_KEY));
  }

  static setSetting(value: CrashSettingValue): void {
    CrashCenter.store(CRASH_SETTING_KEY, value);
  }

  static target(): CrashTarget {
    return parseTarget(CrashCenter.read(CRASH_ENDPOINT_KEY));
  }

  private static read(key: string): string | undefined {
    try {
      return CrashCenter.prefs?.getSync(key, '') as string | undefined;
    } catch (e) {
      return undefined;
    }
  }

  static setTarget(target: CrashTarget): void {
    CrashCenter.store(CRASH_ENDPOINT_KEY, targetValue(target));
  }

  private static store(key: string, value: string): void {
    try {
      CrashCenter.prefs?.putSync(key, value);
      CrashCenter.prefs?.flush();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'crash reports: saving the setting failed');
    }
  }

  static endpoint(t: CrashTarget): CrashEndpoint {
    return { kind: t.kind, address: t.address };
  }

  static hasBuiltInServer(): boolean {
    return CrashCenter.available() && inkstead.crashHasBuiltInServer();
  }

  // The reports, for the prompt and Settings

  static list(): CrashReportSummary[] {
    return CrashCenter.reports?.reports() ?? [];
  }

  static view(id: string): string {
    return CrashCenter.reports?.view(id) ?? '';
  }

  static delete(id: string): void {
    CrashCenter.reports?.delete(id);
  }

  static deleteAll(): void {
    CrashCenter.reports?.deleteAll();
  }

  /** To the server; the reports are deleted once they went. */
  static async sendAll(): Promise<boolean> {
    const reports = CrashCenter.reports;
    if (reports === undefined) {
      return false;
    }
    try {
      await reports.sendAll(CrashCenter.endpoint(CrashCenter.target()));
      return true;
    } catch (e) {
      return false;
    }
  }

  /** Every waiting report as one email, for the mail app. */
  static email(): CrashEmail | undefined {
    const reports = CrashCenter.reports;
    if (reports === undefined) {
      return undefined;
    }
    const endpoint = CrashCenter.endpoint(CrashCenter.target());
    const mails: CrashEmail[] = reports.reports().map((r: CrashReportSummary) => reports.email(r.id, endpoint));
    if (mails.length === 0) {
      return undefined;
    }
    const first = mails[0];
    const body = mails.map((m: CrashEmail) => m.body).join('\n\n');
    return {
      to: first.to,
      subject: first.subject,
      body: body,
      mailtoUrl: `mailto:${first.to}?subject=${encodeURIComponent(first.subject)}&body=${encodeURIComponent(body)}`
    };
  }

  /** A deliberate panic in the core, for the developer row. */
  static testPanic(): void {
    if (CrashCenter.available()) {
      inkstead.crashTestPanic();
    }
  }

  private static context(): CrashContext {
    let version = '';
    try {
      version = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
    } catch (e) {
      version = '';
    }
    let memory = 0;
    try {
      memory = Math.round(Number(hidebug.getSystemMemInfo().totalMem) / 1024);
    } catch (e) {
      memory = 0;
    }
    return {
      appVersion: version,
      channel: BuildProfile.DEBUG ? 'dev' : 'appgallery',
      osName: 'HarmonyOS',
      osVersion: `${deviceInfo.displayVersion} (API ${deviceInfo.sdkApiVersion})`,
      deviceModel: deviceInfo.productModel,
      memoryMb: memory
    };
  }
}
