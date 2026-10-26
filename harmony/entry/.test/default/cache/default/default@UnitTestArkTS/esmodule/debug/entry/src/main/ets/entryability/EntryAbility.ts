import type AbilityConstant from "@ohos:app.ability.AbilityConstant";
import type { Configuration } from "@ohos:app.ability.Configuration";
import ConfigurationConstant from "@ohos:app.ability.ConfigurationConstant";
import UIAbility from "@ohos:app.ability.UIAbility";
import type Want from "@ohos:app.ability.Want";
import type { BusinessError } from "@ohos:base";
import display from "@ohos:display";
import type window from "@ohos:window";
import hilog from "@ohos:hilog";
import { AppSettings } from "@normalized:N&&&entry/src/main/ets/common/AppSettings&";
import { AppKeys, Breakpoints } from "@normalized:N&&&entry/src/main/ets/common/Breakpoints&";
import { DeviceSettings } from "@normalized:N&&&entry/src/main/ets/common/DeviceSettings&";
import { SyncCenter } from "@normalized:N&&&entry/src/main/ets/core/SyncCenter&";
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
let bjccovmvplp8jc = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/entryability/EntryAbility.ets", hash: "64187cbe2b5d5acf79805b03361711baafa8c77c25531486fc2fdedb15dd6054", lineCnt: 75, count: 0, projectPath: "", functions: { 0: { name: "EntryAbility.onCreate", count: 0, regions: { 0: { startLoc: { line: 16, col: 3 }, endLoc: { line: 22, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 17, col: 5 }, endLoc: { line: 22, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "EntryAbility.onBackground", count: 0, regions: { 0: { startLoc: { line: 25, col: 3 }, endLoc: { line: 28, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 26, col: 5 }, endLoc: { line: 28, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "EntryAbility.onForeground", count: 0, regions: { 0: { startLoc: { line: 34, col: 3 }, endLoc: { line: 37, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 35, col: 5 }, endLoc: { line: 37, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "EntryAbility.onConfigurationUpdate", count: 0, regions: { 0: { startLoc: { line: 39, col: 3 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 40, col: 5 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "EntryAbility.onWindowStageCreate", count: 0, regions: { 0: { startLoc: { line: 43, col: 3 }, endLoc: { line: 58, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 44, col: 5 }, endLoc: { line: 58, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 46, col: 7 }, endLoc: { line: 49, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 44, col: 38 }, endLoc: { line: 49, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 5 }, 6: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 46, col: 34 }, endLoc: { line: 48, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 47, col: 9 }, endLoc: { line: 48, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 49, col: 14 }, endLoc: { line: 51, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 50, col: 7 }, endLoc: { line: 51, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 53, col: 44 }, endLoc: { line: 57, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 54, col: 21 }, endLoc: { line: 56, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 54, col: 11 }, endLoc: { line: 54, col: 19 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "EntryAbility.storeColorMode", count: 0, regions: { 0: { startLoc: { line: 61, col: 3 }, endLoc: { line: 67, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 63, col: 43 }, endLoc: { line: 65, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 66, col: 5 }, endLoc: { line: 67, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 63, col: 9 }, endLoc: { line: 63, col: 41 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 9 }, 10: { name: "EntryAbility.storeBreakpoint", count: 0, regions: { 0: { startLoc: { line: 70, col: 3 }, endLoc: { line: 73, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 71, col: 5 }, endLoc: { line: 73, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 6, 4: 7, 5: 8, 6: 9, 7: 10, 8: 12, 9: 13, 10: 15, 11: 16, 12: 17, 13: 18, 14: 19, 15: 20, 16: 21, 17: 25, 18: 26, 19: 27, 20: 34, 21: 35, 22: 36, 23: 39, 24: 40, 25: 43, 26: 44, 27: 45, 28: 46, 29: 47, 30: 49, 31: 50, 32: 53, 33: 54, 34: 55, 35: 61, 36: 62, 37: 63, 38: 64, 39: 66, 40: 70, 41: 71, 42: 72 } });
const DOMAIN = 0x0000;
const TAG = 'Inkstead';
export default class EntryAbility extends UIAbility {
    onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        bjccovmvplp8jc.instrumentFunction(0);
        bjccovmvplp8jc.instrumentRegion(0, 1);
        AppStorage.setOrCreate<number>(AppKeys.SYSTEM_COLOR_MODE, this.context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
        AppSettings.init(this.context);
        this.storeColorMode(this.context.config.colorMode);
        DeviceSettings.init(this.context);
    }
    /** The editors watch this key and save; then sync pauses. */
    onBackground(): void {
        bjccovmvplp8jc.instrumentFunction(1);
        bjccovmvplp8jc.instrumentRegion(1, 1);
        AppStorage.setOrCreate<number>(AppKeys.BACKGROUND_AT, Date.now());
        SyncCenter.onBackground();
    }
    /**
     * Sync resumes (and rescans the folder), and the library watches this key and brings the index
     * up to date (files may have changed).
     */
    onForeground(): void {
        bjccovmvplp8jc.instrumentFunction(2);
        bjccovmvplp8jc.instrumentRegion(2, 1);
        SyncCenter.onForeground();
        AppStorage.setOrCreate<number>(AppKeys.FOREGROUND_AT, Date.now());
    }
    onConfigurationUpdate(config: Configuration): void {
        bjccovmvplp8jc.instrumentFunction(3);
        bjccovmvplp8jc.instrumentRegion(3, 1);
        this.storeColorMode(config.colorMode);
    }
    onWindowStageCreate(windowStage: window.WindowStage): void {
        bjccovmvplp8jc.instrumentFunction(4);
        bjccovmvplp8jc.instrumentRegion(4, 1);
        windowStage.getMainWindow().then((win: window.Window) => {
            bjccovmvplp8jc.instrumentFunction(5);
            this.storeBreakpoint(win.getWindowProperties().windowRect.width);
            bjccovmvplp8jc.instrumentRegion(4, 2);
            win.on('windowSizeChange', (size: window.Size) => {
                bjccovmvplp8jc.instrumentFunction(6);
                bjccovmvplp8jc.instrumentRegion(6, 1);
                this.storeBreakpoint(size.width);
            });
        }).catch((err: BusinessError) => {
            bjccovmvplp8jc.instrumentFunction(7);
            bjccovmvplp8jc.instrumentRegion(7, 1);
            hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}s', JSON.stringify(err));
        });
        windowStage.loadContent('pages/Index', (err: BusinessError) => {
            bjccovmvplp8jc.instrumentFunction(8);
            if (err.code) {
                bjccovmvplp8jc.instrumentBranch(8, 0, true);
                bjccovmvplp8jc.instrumentRegion(8, 1);
                hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
            }
            else {
                bjccovmvplp8jc.instrumentBranch(8, 0, false);
            }
        });
    }
    /** The system mode, unless Settings forces Light or Dark (then the forced one). */
    private storeColorMode(mode: ConfigurationConstant.ColorMode | undefined): void {
        bjccovmvplp8jc.instrumentFunction(9);
        const system = mode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
        if (AppSettings.theme() === 'system') {
            bjccovmvplp8jc.instrumentBranch(9, 0, true);
            bjccovmvplp8jc.instrumentRegion(9, 1);
            AppStorage.setOrCreate<number>(AppKeys.SYSTEM_COLOR_MODE, system);
        }
        else {
            bjccovmvplp8jc.instrumentBranch(9, 0, false);
        }
        bjccovmvplp8jc.instrumentRegion(9, 2);
        AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, AppSettings.effectiveColorMode(system));
    }
    /** Window sizes arrive in px; breakpoints are in vp. */
    private storeBreakpoint(widthPx: number): void {
        bjccovmvplp8jc.instrumentFunction(10);
        bjccovmvplp8jc.instrumentRegion(10, 1);
        const density = display.getDefaultDisplaySync().densityPixels;
        AppStorage.setOrCreate<string>(AppKeys.BREAKPOINT, Breakpoints.fromWidth(widthPx / density));
    }
}
