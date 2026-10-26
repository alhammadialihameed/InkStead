import type common from "@ohos:app.ability.common";
import preferences from "@ohos:data.preferences";
import hilog from "@ohos:hilog";
class BjcCov {
    coverage: {
        [key: string]: string | number;
    };
    constructor(covData: object) {
        const gcv = "__coverage__";
        let coverage = globalThis[gcv] || (globalThis[gcv] = {});
        if (!coverage[covData.path] && true) {
            coverage[covData.path] = covData;
        }
        this.coverage = coverage[covData.path];
    }
    instrumentFunction(func: number) {
        this.coverage.functions[func].count++;
        this.coverage.functions[func].regions[0].count++;
    }
    instrumentRegion(func: number, region: number) {
        this.coverage.functions[func].regions[region].count++;
    }
    instrumentReturn(func: number, retIdx: number) {
        this.coverage.functions[func].returnes[retIdx].count++;
    }
    instrumentBranch(func: number, branch: number, trueOrFalse: boolean) {
        if (trueOrFalse) {
            this.coverage.functions[func].branches[branch].trueCount++;
            for (let r of Object.values(this.coverage.functions[func].branches[branch].group)) {
                if (r !== branch) {
                    this.coverage.functions[func].branches[r as number].falseCount++;
                }
            }
        }
        else {
            this.coverage.functions[func].branches[branch].falseCount++;
        }
    }
}
let bjccovmvplp8k1 = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/common/DeviceSettings.ets", hash: "7dbfc1ac79601a78595c42fd0f6683f55019fe130f2ab800a15353784ccf50ba", lineCnt: 116, count: 0, projectPath: "", functions: { 0: { name: "DeviceSettings.init", count: 0, regions: { 0: { startLoc: { line: 23, col: 3 }, endLoc: { line: 36, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 24, col: 9 }, endLoc: { line: 33, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 33, col: 7 }, endLoc: { line: 35, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 28, col: 35 }, endLoc: { line: 28, col: 105 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "DeviceSettings.fingerDrawing", count: 0, regions: { 0: { startLoc: { line: 38, col: 3 }, endLoc: { line: 40, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 39, col: 5 }, endLoc: { line: 40, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "DeviceSettings.setFingerDrawing", count: 0, regions: { 0: { startLoc: { line: 42, col: 3 }, endLoc: { line: 45, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 43, col: 5 }, endLoc: { line: 45, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "DeviceSettings.penSeen", count: 0, regions: { 0: { startLoc: { line: 47, col: 3 }, endLoc: { line: 49, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 48, col: 5 }, endLoc: { line: 49, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "DeviceSettings.markPenSeen", count: 0, regions: { 0: { startLoc: { line: 52, col: 3 }, endLoc: { line: 59, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 53, col: 33 }, endLoc: { line: 55, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 56, col: 5 }, endLoc: { line: 59, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 53, col: 9 }, endLoc: { line: 53, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "DeviceSettings.fingerDraws", count: 0, regions: { 0: { startLoc: { line: 62, col: 3 }, endLoc: { line: 71, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 64, col: 7 }, endLoc: { line: 65, col: 21 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 66, col: 7 }, endLoc: { line: 67, col: 22 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 68, col: 7 }, endLoc: { line: 69, col: 40 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 64, col: 12 }, endLoc: { line: 64, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 }, 1: { startLoc: { line: 66, col: 12 }, endLoc: { line: 66, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 }, 2: { startLoc: { line: 68, col: 7 }, endLoc: { line: 68, col: 7 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "DeviceSettings.libraryPath", count: 0, regions: { 0: { startLoc: { line: 74, col: 3 }, endLoc: { line: 76, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 75, col: 5 }, endLoc: { line: 76, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "DeviceSettings.setLibraryPath", count: 0, regions: { 0: { startLoc: { line: 78, col: 3 }, endLoc: { line: 81, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 79, col: 5 }, endLoc: { line: 81, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "DeviceSettings.deviceId", count: 0, regions: { 0: { startLoc: { line: 84, col: 3 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 85, col: 5 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "DeviceSettings.setDeviceId", count: 0, regions: { 0: { startLoc: { line: 88, col: 3 }, endLoc: { line: 91, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 89, col: 5 }, endLoc: { line: 91, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "DeviceSettings.handoffDismissedAt", count: 0, regions: { 0: { startLoc: { line: 94, col: 3 }, endLoc: { line: 96, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 95, col: 5 }, endLoc: { line: 96, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "DeviceSettings.setHandoffDismissedAt", count: 0, regions: { 0: { startLoc: { line: 98, col: 3 }, endLoc: { line: 101, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 99, col: 5 }, endLoc: { line: 101, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "DeviceSettings.write", count: 0, regions: { 0: { startLoc: { line: 103, col: 3 }, endLoc: { line: 114, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 105, col: 30 }, endLoc: { line: 107, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 108, col: 9 }, endLoc: { line: 111, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 111, col: 7 }, endLoc: { line: 113, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 105, col: 9 }, endLoc: { line: 105, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 8, 4: 15, 5: 16, 6: 17, 7: 18, 8: 19, 9: 20, 10: 21, 11: 23, 12: 24, 13: 25, 14: 26, 15: 27, 16: 28, 17: 29, 18: 30, 19: 31, 20: 32, 21: 33, 22: 34, 23: 38, 24: 39, 25: 42, 26: 43, 27: 44, 28: 47, 29: 48, 30: 52, 31: 53, 32: 54, 33: 56, 34: 57, 35: 58, 36: 62, 37: 63, 38: 64, 39: 65, 40: 66, 41: 67, 42: 68, 43: 69, 44: 74, 45: 75, 46: 78, 47: 79, 48: 80, 49: 84, 50: 85, 51: 88, 52: 89, 53: 90, 54: 94, 55: 95, 56: 98, 57: 99, 58: 100, 59: 103, 60: 104, 61: 105, 62: 106, 63: 108, 64: 109, 65: 110, 66: 111, 67: 112 } });
/** PEN-04 "Draw with finger". */
export type FingerDrawing = 'auto' | 'always' | 'never';
/**
 * Settings that stay on this device (app preferences, not the library): finger drawing, whether
 * a pen has been seen, and for sync the library folder, this device's id and the last handoff
 * the person dismissed. Falls back to defaults in memory when preferences fail.
 */
export class DeviceSettings {
    private static store: preferences.Preferences | undefined = undefined;
    private static fingerMode: FingerDrawing = 'auto';
    private static seenPen: boolean = false;
    private static libraryDir: string = '';
    private static device: string = '';
    private static dismissedHandoff: number = 0;
    static init(context: common.UIAbilityContext): void {
        bjccovmvplp8k1.instrumentFunction(0);
        try {
            bjccovmvplp8k1.instrumentRegion(0, 1);
            const store = preferences.getPreferencesSync(context, { name: 'device' });
            DeviceSettings.store = store;
            const mode = store.getSync('pen.fingerDrawing', 'auto') as string;
            DeviceSettings.fingerMode = mode === 'always' || mode === 'never' ? (bjccovmvplp8k1.instrumentBranch(0, 0, true), mode as FingerDrawing) : (bjccovmvplp8k1.instrumentBranch(0, 0, false), 'auto');
            DeviceSettings.seenPen = store.getSync('pen.seen', false) as boolean;
            DeviceSettings.libraryDir = store.getSync('library.path', '') as string;
            DeviceSettings.device = store.getSync('sync.deviceId', '') as string;
            DeviceSettings.dismissedHandoff = store.getSync('sync.handoffDismissedAt', 0) as number;
        }
        catch (e) {
            bjccovmvplp8k1.instrumentRegion(0, 2);
            hilog.warn(0x0000, 'Inkstead', 'preferences unavailable: %{public}s', JSON.stringify(e));
        }
    }
    static fingerDrawing(): FingerDrawing {
        bjccovmvplp8k1.instrumentFunction(1);
        bjccovmvplp8k1.instrumentRegion(1, 1);
        return DeviceSettings.fingerMode;
    }
    static setFingerDrawing(mode: FingerDrawing): void {
        bjccovmvplp8k1.instrumentFunction(2);
        bjccovmvplp8k1.instrumentRegion(2, 1);
        DeviceSettings.fingerMode = mode;
        DeviceSettings.write('pen.fingerDrawing', mode);
    }
    static penSeen(): boolean {
        bjccovmvplp8k1.instrumentFunction(3);
        bjccovmvplp8k1.instrumentRegion(3, 1);
        return DeviceSettings.seenPen;
    }
    /** Called on the first pen touch. Returns true only that first time, to explain the switch once. */
    static markPenSeen(): boolean {
        bjccovmvplp8k1.instrumentFunction(4);
        if (DeviceSettings.seenPen) {
            bjccovmvplp8k1.instrumentBranch(4, 0, true);
            bjccovmvplp8k1.instrumentRegion(4, 1);
            return false;
        }
        else {
            bjccovmvplp8k1.instrumentBranch(4, 0, false);
        }
        bjccovmvplp8k1.instrumentRegion(4, 2);
        DeviceSettings.seenPen = true;
        DeviceSettings.write('pen.seen', true);
        return true;
    }
    /** Whether a finger on the canvas draws (true) or scrolls (false). */
    static fingerDraws(): boolean {
        bjccovmvplp8k1.instrumentFunction(5);
        switch (DeviceSettings.fingerMode) {
            case 'always':
                bjccovmvplp8k1.instrumentBranch(5, 0, true);
                bjccovmvplp8k1.instrumentRegion(5, 1);
                return true;
            case 'never':
                bjccovmvplp8k1.instrumentBranch(5, 1, true);
                bjccovmvplp8k1.instrumentRegion(5, 2);
                return false;
            default:
                bjccovmvplp8k1.instrumentBranch(5, 2, true);
                bjccovmvplp8k1.instrumentRegion(5, 3);
                return !DeviceSettings.seenPen;
        }
    }
    /** The library folder in use, '' for the default (filesDir/library). Joining a library changes it. */
    static libraryPath(): string {
        bjccovmvplp8k1.instrumentFunction(6);
        bjccovmvplp8k1.instrumentRegion(6, 1);
        return DeviceSettings.libraryDir;
    }
    static setLibraryPath(path: string): void {
        bjccovmvplp8k1.instrumentFunction(7);
        bjccovmvplp8k1.instrumentRegion(7, 1);
        DeviceSettings.libraryDir = path;
        DeviceSettings.write('library.path', path);
    }
    /** This install's device id for the core, '' until the first native open. */
    static deviceId(): string {
        bjccovmvplp8k1.instrumentFunction(8);
        bjccovmvplp8k1.instrumentRegion(8, 1);
        return DeviceSettings.device;
    }
    static setDeviceId(id: string): void {
        bjccovmvplp8k1.instrumentFunction(9);
        bjccovmvplp8k1.instrumentRegion(9, 1);
        DeviceSettings.device = id;
        DeviceSettings.write('sync.deviceId', id);
    }
    /** Time (atMs) of the last "continue where you left off" bar the person closed. */
    static handoffDismissedAt(): number {
        bjccovmvplp8k1.instrumentFunction(10);
        bjccovmvplp8k1.instrumentRegion(10, 1);
        return DeviceSettings.dismissedHandoff;
    }
    static setHandoffDismissedAt(atMs: number): void {
        bjccovmvplp8k1.instrumentFunction(11);
        bjccovmvplp8k1.instrumentRegion(11, 1);
        DeviceSettings.dismissedHandoff = atMs;
        DeviceSettings.write('sync.handoffDismissedAt', atMs);
    }
    private static write(key: string, value: preferences.ValueType): void {
        bjccovmvplp8k1.instrumentFunction(12);
        const store = DeviceSettings.store;
        if (store === undefined) {
            bjccovmvplp8k1.instrumentBranch(12, 0, true);
            bjccovmvplp8k1.instrumentRegion(12, 1);
            return;
        }
        else {
            bjccovmvplp8k1.instrumentBranch(12, 0, false);
        }
        try {
            bjccovmvplp8k1.instrumentRegion(12, 2);
            store.putSync(key, value);
            store.flush();
        }
        catch (e) {
            bjccovmvplp8k1.instrumentRegion(12, 3);
            hilog.warn(0x0000, 'Inkstead', 'preferences write failed: %{public}s', JSON.stringify(e));
        }
    }
}
