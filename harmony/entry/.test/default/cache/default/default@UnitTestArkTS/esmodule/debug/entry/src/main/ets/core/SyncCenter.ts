import type common from "@ohos:app.ability.common";
import type { BusinessError } from "@ohos:base";
import deviceInfo from "@ohos:deviceInfo";
import connection from "@ohos:net.connection";
import hilog from "@ohos:hilog";
import type { DeviceInfo, Handoff, InkLibrary, LibraryChange, PairingRequest } from "@normalized:Y&&&libinkstead_ohos.so&";
import { AppSettings } from "@normalized:N&&&entry/src/main/ets/common/AppSettings&";
import type { SettingsRemote } from "@normalized:N&&&entry/src/main/ets/common/AppSettings&";
import { bumpLibrary } from "@normalized:N&&&entry/src/main/ets/common/Breakpoints&";
import { DeviceSettings } from "@normalized:N&&&entry/src/main/ets/common/DeviceSettings&";
import { appLibrary, errorText, librarySyncs } from "@normalized:N&&&entry/src/main/ets/core/CoreBridge&";
import { changeFrom, friendlyDeviceName, HANDOFF_VERSION_KEY, normDevice, normHandoff, normPairingRequest, PLATFORM, SETTINGS_VERSION_KEY, SYNC_VERSION_KEY, SyncView } from "@normalized:N&&&entry/src/main/ets/core/SyncModel&";
import type { ChangeView } from "@normalized:N&&&entry/src/main/ets/core/SyncModel&";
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
let bjccovmvpno395 = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/SyncCenter.ets", hash: "4d3447825cabffb4436b7663b89da47c219f6b2027cd70e8e505a52dbe4f75cc", lineCnt: 430, count: 0, projectPath: "", functions: { 0: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 30, col: 32 }, endLoc: { line: 30, col: 54 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "Listener.constructor", count: 0, regions: { 0: { startLoc: { line: 36, col: 3 }, endLoc: { line: 39, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 37, col: 5 }, endLoc: { line: 39, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "bump", count: 0, regions: { 0: { startLoc: { line: 42, col: 1 }, endLoc: { line: 44, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 43, col: 3 }, endLoc: { line: 44, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "LibrarySettings.constructor", count: 0, regions: { 0: { startLoc: { line: 50, col: 3 }, endLoc: { line: 52, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 51, col: 5 }, endLoc: { line: 52, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "LibrarySettings.get", count: 0, regions: { 0: { startLoc: { line: 54, col: 3 }, endLoc: { line: 57, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 55, col: 5 }, endLoc: { line: 57, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 56, col: 12 }, endLoc: { line: 56, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "LibrarySettings.set", count: 0, regions: { 0: { startLoc: { line: 59, col: 3 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 5 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 5 }, 6: { name: "SyncCenter.start", count: 0, regions: { 0: { startLoc: { line: 79, col: 3 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 81, col: 33 }, endLoc: { line: 83, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 84, col: 5 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 81, col: 9 }, endLoc: { line: 81, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 6 }, 7: { name: "SyncCenter.restart", count: 0, regions: { 0: { startLoc: { line: 89, col: 3 }, endLoc: { line: 93, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 90, col: 5 }, endLoc: { line: 93, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "SyncCenter.available", count: 0, regions: { 0: { startLoc: { line: 96, col: 3 }, endLoc: { line: 98, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 97, col: 5 }, endLoc: { line: 98, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "SyncCenter.status", count: 0, regions: { 0: { startLoc: { line: 100, col: 3 }, endLoc: { line: 102, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 101, col: 5 }, endLoc: { line: 102, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "SyncCenter.refreshStatus", count: 0, regions: { 0: { startLoc: { line: 105, col: 3 }, endLoc: { line: 118, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 107, col: 50 }, endLoc: { line: 109, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 109, col: 12 }, endLoc: { line: 115, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 110, col: 11 }, endLoc: { line: 112, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 112, col: 9 }, endLoc: { line: 114, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 116, col: 5 }, endLoc: { line: 118, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 107, col: 9 }, endLoc: { line: 107, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 10 }, 11: { name: "SyncCenter.library", count: 0, regions: { 0: { startLoc: { line: 122, col: 3 }, endLoc: { line: 124, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 123, col: 5 }, endLoc: { line: 124, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "SyncCenter.enable", count: 0, regions: { 0: { startLoc: { line: 126, col: 3 }, endLoc: { line: 132, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 127, col: 5 }, endLoc: { line: 132, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 12 }, 13: { name: "SyncCenter.disable", count: 0, regions: { 0: { startLoc: { line: 134, col: 3 }, endLoc: { line: 137, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 135, col: 5 }, endLoc: { line: 137, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "SyncCenter.devices", count: 0, regions: { 0: { startLoc: { line: 139, col: 3 }, endLoc: { line: 150, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 141, col: 77 }, endLoc: { line: 143, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 144, col: 9 }, endLoc: { line: 146, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 146, col: 7 }, endLoc: { line: 149, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 141, col: 9 }, endLoc: { line: 141, col: 75 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 14 }, 15: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 145, col: 32 }, endLoc: { line: 145, col: 64 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "SyncCenter.pairingRequest", count: 0, regions: { 0: { startLoc: { line: 153, col: 3 }, endLoc: { line: 164, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 155, col: 94 }, endLoc: { line: 157, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 158, col: 9 }, endLoc: { line: 160, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 160, col: 7 }, endLoc: { line: 163, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 155, col: 9 }, endLoc: { line: 155, col: 92 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "SyncCenter.answerPairing", count: 0, regions: { 0: { startLoc: { line: 167, col: 3 }, endLoc: { line: 170, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 168, col: 5 }, endLoc: { line: 170, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 17 }, 18: { name: "SyncCenter.revoke", count: 0, regions: { 0: { startLoc: { line: 172, col: 3 }, endLoc: { line: 175, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 173, col: 5 }, endLoc: { line: 175, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 18 }, 19: { name: "SyncCenter.syncNow", count: 0, regions: { 0: { startLoc: { line: 177, col: 3 }, endLoc: { line: 187, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 179, col: 49 }, endLoc: { line: 185, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 180, col: 11 }, endLoc: { line: 182, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 182, col: 9 }, endLoc: { line: 184, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 186, col: 5 }, endLoc: { line: 187, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 179, col: 9 }, endLoc: { line: 179, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 19 }, 20: { name: "SyncCenter.setPosition", count: 0, regions: { 0: { startLoc: { line: 191, col: 3 }, endLoc: { line: 201, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 193, col: 71 }, endLoc: { line: 195, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 196, col: 9 }, endLoc: { line: 198, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 198, col: 7 }, endLoc: { line: 200, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 193, col: 9 }, endLoc: { line: 193, col: 69 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 197, col: 29 }, endLoc: { line: 197, col: 88 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 20 }, 21: { name: "SyncCenter.handoff", count: 0, regions: { 0: { startLoc: { line: 203, col: 3 }, endLoc: { line: 214, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 205, col: 50 }, endLoc: { line: 207, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 208, col: 9 }, endLoc: { line: 210, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 210, col: 7 }, endLoc: { line: 213, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 205, col: 9 }, endLoc: { line: 205, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 21 }, 22: { name: "SyncCenter.addDocumentListener", count: 0, regions: { 0: { startLoc: { line: 218, col: 3 }, endLoc: { line: 222, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 219, col: 5 }, endLoc: { line: 222, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 22 }, 23: { name: "SyncCenter.removeDocumentListener", count: 0, regions: { 0: { startLoc: { line: 224, col: 3 }, endLoc: { line: 226, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 225, col: 5 }, endLoc: { line: 226, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 23 }, 24: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 225, col: 56 }, endLoc: { line: 225, col: 84 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "SyncCenter.onBackground", count: 0, regions: { 0: { startLoc: { line: 230, col: 3 }, endLoc: { line: 239, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 232, col: 49 }, endLoc: { line: 238, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 233, col: 11 }, endLoc: { line: 235, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 235, col: 9 }, endLoc: { line: 237, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 232, col: 9 }, endLoc: { line: 232, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 25 }, 26: { name: "SyncCenter.onForeground", count: 0, regions: { 0: { startLoc: { line: 241, col: 3 }, endLoc: { line: 253, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 243, col: 49 }, endLoc: { line: 252, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 244, col: 11 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 247, col: 9 }, endLoc: { line: 249, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 250, col: 7 }, endLoc: { line: 252, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 243, col: 9 }, endLoc: { line: 243, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 26 }, 27: { name: "SyncCenter.deviceName", count: 0, regions: { 0: { startLoc: { line: 256, col: 3 }, endLoc: { line: 262, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 257, col: 9 }, endLoc: { line: 259, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 259, col: 7 }, endLoc: { line: 261, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 27 }, 28: { name: "SyncCenter.required", count: 0, regions: { 0: { startLoc: { line: 266, col: 3 }, endLoc: { line: 272, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 268, col: 50 }, endLoc: { line: 270, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 271, col: 5 }, endLoc: { line: 272, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 268, col: 9 }, endLoc: { line: 268, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 28 }, 29: { name: "SyncCenter.attach", count: 0, regions: { 0: { startLoc: { line: 274, col: 3 }, endLoc: { line: 301, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 276, col: 29 }, endLoc: { line: 280, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 281, col: 9 }, endLoc: { line: 288, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 288, col: 7 }, endLoc: { line: 290, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 291, col: 9 }, endLoc: { line: 293, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 293, col: 7 }, endLoc: { line: 295, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 298, col: 33 }, endLoc: { line: 300, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 276, col: 9 }, endLoc: { line: 276, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 298, col: 9 }, endLoc: { line: 298, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 29 }, 30: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 282, col: 23 }, endLoc: { line: 287, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 284, col: 37 }, endLoc: { line: 286, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 284, col: 13 }, endLoc: { line: 284, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 30 }, 31: { name: "SyncCenter.dispatch", count: 0, regions: { 0: { startLoc: { line: 303, col: 3 }, endLoc: { line: 334, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 304, col: 31 }, endLoc: { line: 306, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 308, col: 7 }, endLoc: { line: 310, col: 15 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 311, col: 7 }, endLoc: { line: 321, col: 15 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 322, col: 7 }, endLoc: { line: 324, col: 15 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 325, col: 7 }, endLoc: { line: 327, col: 15 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 328, col: 7 }, endLoc: { line: 330, col: 15 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 331, col: 7 }, endLoc: { line: 332, col: 15 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 312, col: 9 }, endLoc: { line: 318, col: 10 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 313, col: 15 }, endLoc: { line: 315, col: 12 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 315, col: 13 }, endLoc: { line: 317, col: 12 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 304, col: 9 }, endLoc: { line: 304, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 308, col: 12 }, endLoc: { line: 308, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 }, 2: { startLoc: { line: 311, col: 12 }, endLoc: { line: 311, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 }, 3: { startLoc: { line: 322, col: 12 }, endLoc: { line: 322, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 }, 4: { startLoc: { line: 325, col: 12 }, endLoc: { line: 325, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 }, 5: { startLoc: { line: 328, col: 12 }, endLoc: { line: 328, col: 21 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 }, 6: { startLoc: { line: 331, col: 7 }, endLoc: { line: 331, col: 7 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6 }, ignored: 0 } }, ignored: 0, index: 31 }, 32: { name: "SyncCenter.scheduleTreeReload", count: 0, regions: { 0: { startLoc: { line: 336, col: 3 }, endLoc: { line: 344, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 337, col: 36 }, endLoc: { line: 339, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 340, col: 5 }, endLoc: { line: 344, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 342, col: 7 }, endLoc: { line: 343, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 337, col: 9 }, endLoc: { line: 337, col: 34 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 32 }, 33: { name: "anonymous_4", count: 0, regions: { 0: { startLoc: { line: 340, col: 39 }, endLoc: { line: 343, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 33 }, 34: { name: "SyncCenter.pullSettings", count: 0, regions: { 0: { startLoc: { line: 347, col: 3 }, endLoc: { line: 350, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 348, col: 5 }, endLoc: { line: 350, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 34 }, 35: { name: "SyncCenter.pushSettings", count: 0, regions: { 0: { startLoc: { line: 353, col: 3 }, endLoc: { line: 355, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 354, col: 5 }, endLoc: { line: 355, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 35 }, 36: { name: "SyncCenter.hasNetwork", count: 0, regions: { 0: { startLoc: { line: 357, col: 3 }, endLoc: { line: 364, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 358, col: 9 }, endLoc: { line: 360, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 360, col: 7 }, endLoc: { line: 363, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 36 }, 37: { name: "SyncCenter.setOnline", count: 0, regions: { 0: { startLoc: { line: 366, col: 3 }, endLoc: { line: 376, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 368, col: 50 }, endLoc: { line: 370, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 371, col: 9 }, endLoc: { line: 373, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 373, col: 7 }, endLoc: { line: 375, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 368, col: 9 }, endLoc: { line: 368, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 37 }, 38: { name: "SyncCenter.watchNetwork", count: 0, regions: { 0: { startLoc: { line: 379, col: 3 }, endLoc: { line: 404, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 380, col: 39 }, endLoc: { line: 382, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 383, col: 9 }, endLoc: { line: 401, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 401, col: 7 }, endLoc: { line: 403, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 380, col: 9 }, endLoc: { line: 380, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 38 }, 39: { name: "anonymous_5", count: 0, regions: { 0: { startLoc: { line: 385, col: 30 }, endLoc: { line: 387, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 386, col: 9 }, endLoc: { line: 387, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 39 }, 40: { name: "anonymous_6", count: 0, regions: { 0: { startLoc: { line: 388, col: 25 }, endLoc: { line: 391, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 390, col: 9 }, endLoc: { line: 391, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 40 }, 41: { name: "anonymous_7", count: 0, regions: { 0: { startLoc: { line: 392, col: 32 }, endLoc: { line: 394, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 393, col: 9 }, endLoc: { line: 394, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 41 }, 42: { name: "anonymous_8", count: 0, regions: { 0: { startLoc: { line: 395, col: 20 }, endLoc: { line: 399, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 396, col: 66 }, endLoc: { line: 398, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 396, col: 13 }, endLoc: { line: 396, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 42 }, 43: { name: "diagnosticsText", count: 0, regions: { 0: { startLoc: { line: 408, col: 1 }, endLoc: { line: 424, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 419, col: 3 }, endLoc: { line: 422, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 423, col: 3 }, endLoc: { line: 424, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 412, col: 16 }, endLoc: { line: 412, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 414, col: 21 }, endLoc: { line: 414, col: 90 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 416, col: 17 }, endLoc: { line: 416, col: 55 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 420, col: 63 }, endLoc: { line: 420, col: 92 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 421, col: 10 }, endLoc: { line: 421, col: 71 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 43 }, 44: { name: "dismissHandoff", count: 0, regions: { 0: { startLoc: { line: 427, col: 1 }, endLoc: { line: 429, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 428, col: 3 }, endLoc: { line: 429, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 44 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 6, 4: 7, 5: 8, 6: 9, 7: 10, 8: 11, 9: 12, 10: 13, 11: 14, 12: 15, 13: 16, 14: 17, 15: 18, 16: 19, 17: 20, 18: 21, 19: 22, 20: 23, 21: 24, 22: 27, 23: 30, 24: 32, 25: 33, 26: 34, 27: 36, 28: 37, 29: 38, 30: 42, 31: 43, 32: 47, 33: 48, 34: 50, 35: 51, 36: 54, 37: 55, 38: 56, 39: 59, 40: 60, 41: 70, 42: 71, 43: 72, 44: 73, 45: 74, 46: 75, 47: 76, 48: 79, 49: 80, 50: 81, 51: 82, 52: 84, 53: 85, 54: 89, 55: 90, 56: 91, 57: 92, 58: 96, 59: 97, 60: 100, 61: 101, 62: 105, 63: 106, 64: 107, 65: 108, 66: 109, 67: 110, 68: 111, 69: 112, 70: 113, 71: 116, 72: 117, 73: 122, 74: 123, 75: 126, 76: 127, 77: 128, 78: 129, 79: 130, 80: 131, 81: 134, 82: 135, 83: 136, 84: 139, 85: 140, 86: 141, 87: 142, 88: 144, 89: 145, 90: 146, 91: 147, 92: 148, 93: 153, 94: 154, 95: 155, 96: 156, 97: 158, 98: 159, 99: 160, 100: 161, 101: 162, 102: 167, 103: 168, 104: 169, 105: 172, 106: 173, 107: 174, 108: 177, 109: 178, 110: 179, 111: 180, 112: 181, 113: 182, 114: 183, 115: 186, 116: 191, 117: 192, 118: 193, 119: 194, 120: 196, 121: 197, 122: 198, 123: 199, 124: 203, 125: 204, 126: 205, 127: 206, 128: 208, 129: 209, 130: 210, 131: 211, 132: 212, 133: 218, 134: 219, 135: 220, 136: 221, 137: 224, 138: 225, 139: 230, 140: 231, 141: 232, 142: 233, 143: 234, 144: 235, 145: 236, 146: 241, 147: 242, 148: 243, 149: 244, 150: 245, 151: 246, 152: 247, 153: 248, 154: 250, 155: 251, 156: 256, 157: 257, 158: 258, 159: 259, 160: 260, 161: 266, 162: 267, 163: 268, 164: 269, 165: 271, 166: 274, 167: 275, 168: 276, 169: 277, 170: 278, 171: 279, 172: 281, 173: 282, 174: 284, 175: 285, 176: 288, 177: 289, 178: 291, 179: 292, 180: 293, 181: 294, 182: 296, 183: 297, 184: 298, 185: 299, 186: 303, 187: 304, 188: 305, 189: 307, 190: 308, 191: 309, 192: 310, 193: 311, 194: 312, 195: 313, 196: 314, 197: 315, 198: 316, 199: 320, 200: 321, 201: 322, 202: 323, 203: 324, 204: 325, 205: 326, 206: 327, 207: 328, 208: 329, 209: 330, 210: 331, 211: 332, 212: 336, 213: 337, 214: 338, 215: 340, 216: 341, 217: 342, 218: 343, 219: 347, 220: 348, 221: 349, 222: 353, 223: 354, 224: 357, 225: 358, 226: 359, 227: 360, 228: 362, 229: 366, 230: 367, 231: 368, 232: 369, 233: 371, 234: 372, 235: 373, 236: 374, 237: 379, 238: 380, 239: 381, 240: 383, 241: 384, 242: 385, 243: 386, 244: 388, 245: 390, 246: 392, 247: 393, 248: 395, 249: 396, 250: 397, 251: 400, 252: 401, 253: 402, 254: 408, 255: 409, 256: 410, 257: 411, 258: 412, 259: 413, 260: 414, 261: 415, 262: 416, 263: 417, 264: 419, 265: 420, 266: 421, 267: 423, 268: 427, 269: 428 } });
/** Lists reload at most this often while content streams in from another device. */
const TREE_DEBOUNCE_MS = 150;
/** Listener for document changes from other devices; receives the changed path. */
export type DocumentListener = (path: string) => void;
class Listener {
    id: number;
    fn: DocumentListener;
    constructor(id: number, fn: DocumentListener) {
        bjccovmvpno395.instrumentFunction(1);
        bjccovmvpno395.instrumentRegion(1, 1);
        this.id = id;
        this.fn = fn;
    }
}
function bump(key: string): void {
    bjccovmvpno395.instrumentFunction(2);
    bjccovmvpno395.instrumentRegion(2, 1);
    AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}
/** Synced settings through the library (SYN-10). */
class LibrarySettings implements SettingsRemote {
    private lib: InkLibrary;
    constructor(lib: InkLibrary) {
        bjccovmvpno395.instrumentFunction(3);
        bjccovmvpno395.instrumentRegion(3, 1);
        this.lib = lib;
    }
    get(key: string): string | undefined {
        bjccovmvpno395.instrumentFunction(4);
        bjccovmvpno395.instrumentRegion(4, 1);
        const v = this.lib.setting(key);
        return v === undefined || v === null ? (bjccovmvpno395.instrumentBranch(4, 0, true), undefined) : (bjccovmvpno395.instrumentBranch(4, 0, false), v);
    }
    set(key: string, value: string): void {
        bjccovmvpno395.instrumentFunction(5);
        bjccovmvpno395.instrumentRegion(5, 1);
        this.lib.setSetting(key, value);
    }
}
/**
 * The app side of sync: installs the core's observer and turns changes into what the screens
 * watch (list reloads, status, settings, handoff, open documents), feeds the network state and
 * the app lifecycle to the core, and keeps the synced settings in step with AppSettings.
 * Every core call is caught: a sync failure never takes a screen down.
 */
export class SyncCenter {
    private static lib: InkLibrary | undefined = undefined;
    private static view: SyncView = new SyncView();
    private static listeners: Listener[] = [];
    private static nextListener: number = 1;
    private static treeTimer: number = -1;
    private static net: connection.NetConnection | undefined = undefined;
    /** Starts sync for the app's library. Safe to call more than once. */
    static start(context: common.Context): void {
        bjccovmvpno395.instrumentFunction(6);
        const lib = appLibrary(context);
        if (SyncCenter.lib === lib) {
            bjccovmvpno395.instrumentBranch(6, 0, true);
            bjccovmvpno395.instrumentRegion(6, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(6, 0, false);
        }
        bjccovmvpno395.instrumentRegion(6, 2);
        SyncCenter.attach(lib);
        SyncCenter.watchNetwork();
    }
    /** Call after the app's library was replaced (join, recover). */
    static restart(context: common.Context): void {
        bjccovmvpno395.instrumentFunction(7);
        bjccovmvpno395.instrumentRegion(7, 1);
        SyncCenter.lib = undefined;
        SyncCenter.start(context);
        bumpLibrary();
    }
    /** The library has the sync API (a native core from M2b on, or the stub). */
    static available(): boolean {
        bjccovmvpno395.instrumentFunction(8);
        bjccovmvpno395.instrumentRegion(8, 1);
        return SyncCenter.lib !== undefined && librarySyncs(SyncCenter.lib);
    }
    static status(): SyncView {
        bjccovmvpno395.instrumentFunction(9);
        bjccovmvpno395.instrumentRegion(9, 1);
        return SyncCenter.view;
    }
    /** Reads the status from the core and tells the screens. */
    static refreshStatus(): SyncView {
        bjccovmvpno395.instrumentFunction(10);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(10, 0, true);
            bjccovmvpno395.instrumentRegion(10, 1);
            SyncCenter.view = SyncView.unavailable();
        }
        else {
            bjccovmvpno395.instrumentBranch(10, 0, false);
            bjccovmvpno395.instrumentRegion(10, 2);
            try {
                bjccovmvpno395.instrumentRegion(10, 3);
                SyncCenter.view = SyncView.from(lib.syncStatus());
            }
            catch (e) {
                bjccovmvpno395.instrumentRegion(10, 4);
                hilog.warn(0x0000, 'Inkstead', 'sync: status failed: %{public}s', errorText(e));
            }
        }
        bjccovmvpno395.instrumentRegion(10, 5);
        bump(SYNC_VERSION_KEY);
        return SyncCenter.view;
    }
    // Calls the screens make. Each returns normally or throws the core's error for the screen to show.
    static library(): InkLibrary | undefined {
        bjccovmvpno395.instrumentFunction(11);
        bjccovmvpno395.instrumentRegion(11, 1);
        return SyncCenter.lib;
    }
    static enable(serverUrl: string, deviceName: string): SyncView {
        bjccovmvpno395.instrumentFunction(12);
        bjccovmvpno395.instrumentRegion(12, 1);
        const lib = SyncCenter.required();
        SyncCenter.view = SyncView.from(lib.enableSync(serverUrl, deviceName, PLATFORM));
        bump(SYNC_VERSION_KEY);
        SyncCenter.pushSettings();
        return SyncCenter.view;
    }
    static disable(): void {
        bjccovmvpno395.instrumentFunction(13);
        bjccovmvpno395.instrumentRegion(13, 1);
        SyncCenter.required().disableSync();
        SyncCenter.refreshStatus();
    }
    static devices(): DeviceInfo[] {
        bjccovmvpno395.instrumentFunction(14);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib) || !SyncCenter.view.isOn()) {
            bjccovmvpno395.instrumentBranch(14, 0, true);
            bjccovmvpno395.instrumentRegion(14, 1);
            return [];
        }
        else {
            bjccovmvpno395.instrumentBranch(14, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(14, 2);
            return lib.devices().map((d: DeviceInfo) => { bjccovmvpno395.instrumentFunction(15); return normDevice(d); });
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(14, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: devices failed: %{public}s', errorText(e));
            return [];
        }
    }
    /** The new device waiting to be added after an offer (SYN-06 step 7), if one answered. */
    static pairingRequest(): PairingRequest | undefined {
        bjccovmvpno395.instrumentFunction(16);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib) || typeof lib.pairingRequest !== 'function') {
            bjccovmvpno395.instrumentBranch(16, 0, true);
            bjccovmvpno395.instrumentRegion(16, 1);
            return undefined;
        }
        else {
            bjccovmvpno395.instrumentBranch(16, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(16, 2);
            return normPairingRequest(lib.pairingRequest());
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(16, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: pairingRequest failed: %{public}s', errorText(e));
            return undefined;
        }
    }
    /** Adds the waiting device, or turns it away. */
    static answerPairing(accept: boolean): void {
        bjccovmvpno395.instrumentFunction(17);
        bjccovmvpno395.instrumentRegion(17, 1);
        SyncCenter.required().answerPairing(accept);
        SyncCenter.refreshStatus();
    }
    static revoke(id: string): void {
        bjccovmvpno395.instrumentFunction(18);
        bjccovmvpno395.instrumentRegion(18, 1);
        SyncCenter.required().revokeDevice(id);
        SyncCenter.refreshStatus();
    }
    static syncNow(): void {
        bjccovmvpno395.instrumentFunction(19);
        const lib = SyncCenter.lib;
        if (lib !== undefined && librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(19, 0, true);
            bjccovmvpno395.instrumentRegion(19, 1);
            try {
                bjccovmvpno395.instrumentRegion(19, 2);
                lib.syncNow();
            }
            catch (e) {
                bjccovmvpno395.instrumentRegion(19, 3);
                hilog.warn(0x0000, 'Inkstead', 'sync: syncNow failed: %{public}s', errorText(e));
            }
        }
        else {
            bjccovmvpno395.instrumentBranch(19, 0, false);
        }
        bjccovmvpno395.instrumentRegion(19, 4);
        SyncCenter.refreshStatus();
    }
    // Positions and handoff (SYN-11)
    static setPosition(path: string, pageId: string | undefined): void {
        bjccovmvpno395.instrumentFunction(20);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib) || path.length === 0) {
            bjccovmvpno395.instrumentBranch(20, 0, true);
            bjccovmvpno395.instrumentRegion(20, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(20, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(20, 2);
            lib.setPosition(path, pageId === undefined || pageId.length === 0 ? (bjccovmvpno395.instrumentBranch(20, 1, true), null) : (bjccovmvpno395.instrumentBranch(20, 1, false), pageId));
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(20, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: setPosition failed: %{public}s', errorText(e));
        }
    }
    static handoff(): Handoff | undefined {
        bjccovmvpno395.instrumentFunction(21);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(21, 0, true);
            bjccovmvpno395.instrumentRegion(21, 1);
            return undefined;
        }
        else {
            bjccovmvpno395.instrumentBranch(21, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(21, 2);
            return normHandoff(lib.handoff());
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(21, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: handoff failed: %{public}s', errorText(e));
            return undefined;
        }
    }
    // Open documents subscribe to changes from other devices.
    static addDocumentListener(fn: DocumentListener): number {
        bjccovmvpno395.instrumentFunction(22);
        bjccovmvpno395.instrumentRegion(22, 1);
        const id = SyncCenter.nextListener++;
        SyncCenter.listeners.push(new Listener(id, fn));
        return id;
    }
    static removeDocumentListener(id: number): void {
        bjccovmvpno395.instrumentFunction(23);
        bjccovmvpno395.instrumentRegion(23, 1);
        SyncCenter.listeners = SyncCenter.listeners.filter((l: Listener) => { bjccovmvpno395.instrumentFunction(24); return l.id !== id; });
    }
    // Lifecycle, from EntryAbility
    static onBackground(): void {
        bjccovmvpno395.instrumentFunction(25);
        const lib = SyncCenter.lib;
        if (lib !== undefined && librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(25, 0, true);
            bjccovmvpno395.instrumentRegion(25, 1);
            try {
                bjccovmvpno395.instrumentRegion(25, 2);
                lib.pause();
            }
            catch (e) {
                bjccovmvpno395.instrumentRegion(25, 3);
                hilog.warn(0x0000, 'Inkstead', 'sync: pause failed: %{public}s', errorText(e));
            }
        }
        else {
            bjccovmvpno395.instrumentBranch(25, 0, false);
        }
    }
    static onForeground(): void {
        bjccovmvpno395.instrumentFunction(26);
        const lib = SyncCenter.lib;
        if (lib !== undefined && librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(26, 0, true);
            bjccovmvpno395.instrumentRegion(26, 1);
            try {
                bjccovmvpno395.instrumentRegion(26, 2);
                lib.resume();
                lib.setOnline(SyncCenter.hasNetwork());
            }
            catch (e) {
                bjccovmvpno395.instrumentRegion(26, 3);
                hilog.warn(0x0000, 'Inkstead', 'sync: resume failed: %{public}s', errorText(e));
            }
            bjccovmvpno395.instrumentRegion(26, 4);
            SyncCenter.refreshStatus();
            bump(HANDOFF_VERSION_KEY);
        }
        else /** The device's name as people know it, for "Turn on sync" and joining. */ {
            bjccovmvpno395.instrumentBranch(26, 0, false);
        }
    }
    /** The device's name as people know it, for "Turn on sync" and joining. */
    static deviceName(): string {
        bjccovmvpno395.instrumentFunction(27);
        try {
            bjccovmvpno395.instrumentRegion(27, 1);
            return friendlyDeviceName(deviceInfo.marketName, deviceInfo.brand, deviceInfo.productModel);
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(27, 2);
            return friendlyDeviceName(undefined, undefined, undefined);
        }
    }
    // Internals
    private static required(): InkLibrary {
        bjccovmvpno395.instrumentFunction(28);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(28, 0, true);
            bjccovmvpno395.instrumentRegion(28, 1);
            throw new Error('This build of the core has no sync.');
        }
        else {
            bjccovmvpno395.instrumentBranch(28, 0, false);
        }
        bjccovmvpno395.instrumentRegion(28, 2);
        return lib;
    }
    private static attach(lib: InkLibrary): void {
        bjccovmvpno395.instrumentFunction(29);
        SyncCenter.lib = lib;
        if (!librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(29, 0, true);
            bjccovmvpno395.instrumentRegion(29, 1);
            AppSettings.setRemote(undefined);
            SyncCenter.refreshStatus();
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(29, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(29, 2);
            lib.setObserver((first: LibraryChange | null | undefined, second?: LibraryChange) => {
                bjccovmvpno395.instrumentFunction(30);
                // Only the library that is current may reach the screens.
                if (SyncCenter.lib === lib) {
                    bjccovmvpno395.instrumentBranch(30, 0, true);
                    bjccovmvpno395.instrumentRegion(30, 1);
                    SyncCenter.dispatch(changeFrom(first, second));
                }
                else {
                    bjccovmvpno395.instrumentBranch(30, 0, false);
                }
            });
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(29, 3);
            hilog.error(0x0000, 'Inkstead', 'sync: setObserver failed: %{public}s', errorText(e));
        }
        try {
            bjccovmvpno395.instrumentRegion(29, 4);
            lib.setOnline(SyncCenter.hasNetwork());
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(29, 5);
            hilog.warn(0x0000, 'Inkstead', 'sync: setOnline failed: %{public}s', errorText(e));
        }
        AppSettings.setRemote(new LibrarySettings(lib));
        SyncCenter.refreshStatus();
        if (SyncCenter.view.isOn()) {
            bjccovmvpno395.instrumentBranch(29, 1, true);
            bjccovmvpno395.instrumentRegion(29, 6);
            SyncCenter.pullSettings();
        }
        else {
            bjccovmvpno395.instrumentBranch(29, 1, false);
        }
    }
    private static dispatch(change: ChangeView | undefined): void {
        bjccovmvpno395.instrumentFunction(31);
        if (change === undefined) {
            bjccovmvpno395.instrumentBranch(31, 0, true);
            bjccovmvpno395.instrumentRegion(31, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(31, 0, false);
        }
        switch (change.kind) {
            case 'tree':
                bjccovmvpno395.instrumentBranch(31, 1, true);
                bjccovmvpno395.instrumentRegion(31, 2);
                SyncCenter.scheduleTreeReload();
                break;
            case 'document':
                bjccovmvpno395.instrumentBranch(31, 2, true);
                bjccovmvpno395.instrumentRegion(31, 3);
                for (const l of SyncCenter.listeners.slice()) {
                    bjccovmvpno395.instrumentRegion(31, 8);
                    try {
                        bjccovmvpno395.instrumentRegion(31, 9);
                        l.fn(change.path);
                    }
                    catch (e) {
                        bjccovmvpno395.instrumentRegion(31, 10);
                        hilog.error(0x0000, 'Inkstead', 'sync: document listener failed: %{public}s', errorText(e));
                    }
                }
                // Names, sizes and dates in the lists may have changed too.
                SyncCenter.scheduleTreeReload();
                break;
            case 'status':
                bjccovmvpno395.instrumentBranch(31, 3, true);
                bjccovmvpno395.instrumentRegion(31, 4);
                SyncCenter.refreshStatus();
                break;
            case 'settings':
                bjccovmvpno395.instrumentBranch(31, 4, true);
                bjccovmvpno395.instrumentRegion(31, 5);
                SyncCenter.pullSettings();
                break;
            case 'handoff':
                bjccovmvpno395.instrumentBranch(31, 5, true);
                bjccovmvpno395.instrumentRegion(31, 6);
                bump(HANDOFF_VERSION_KEY);
                break;
            default:
                bjccovmvpno395.instrumentBranch(31, 6, true);
                bjccovmvpno395.instrumentRegion(31, 7);
                break;
        }
    }
    private static scheduleTreeReload(): void {
        bjccovmvpno395.instrumentFunction(32);
        if (SyncCenter.treeTimer >= 0) {
            bjccovmvpno395.instrumentBranch(32, 0, true);
            bjccovmvpno395.instrumentRegion(32, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(32, 0, false);
        }
        bjccovmvpno395.instrumentRegion(32, 2);
        SyncCenter.treeTimer = setTimeout(() => {
            bjccovmvpno395.instrumentFunction(33);
            SyncCenter.treeTimer = -1;
            bjccovmvpno395.instrumentRegion(32, 3);
            bumpLibrary();
        }, TREE_DEBOUNCE_MS);
    }
    /** Settings changed on another device: apply them here, and let editors reload pen presets. */
    private static pullSettings(): void {
        bjccovmvpno395.instrumentFunction(34);
        bjccovmvpno395.instrumentRegion(34, 1);
        AppSettings.applyRemote();
        bump(SETTINGS_VERSION_KEY);
    }
    /** The first device to sync brings its local settings along. */
    private static pushSettings(): void {
        bjccovmvpno395.instrumentFunction(35);
        bjccovmvpno395.instrumentRegion(35, 1);
        AppSettings.pushAll();
    }
    private static hasNetwork(): boolean {
        bjccovmvpno395.instrumentFunction(36);
        try {
            bjccovmvpno395.instrumentRegion(36, 1);
            return connection.hasDefaultNetSync();
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(36, 2);
            // Without the answer, assume online: the core finds out soon enough.
            return true;
        }
    }
    private static setOnline(online: boolean): void {
        bjccovmvpno395.instrumentFunction(37);
        const lib = SyncCenter.lib;
        if (lib === undefined || !librarySyncs(lib)) {
            bjccovmvpno395.instrumentBranch(37, 0, true);
            bjccovmvpno395.instrumentRegion(37, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(37, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(37, 2);
            lib.setOnline(online);
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(37, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: setOnline failed: %{public}s', errorText(e));
        }
    }
    /** Network monitor (needs ohos.permission.GET_NETWORK_INFO). */
    private static watchNetwork(): void {
        bjccovmvpno395.instrumentFunction(38);
        if (SyncCenter.net !== undefined) {
            bjccovmvpno395.instrumentBranch(38, 0, true);
            bjccovmvpno395.instrumentRegion(38, 1);
            return;
        }
        else {
            bjccovmvpno395.instrumentBranch(38, 0, false);
        }
        try {
            bjccovmvpno395.instrumentRegion(38, 2);
            const net = connection.createNetConnection();
            net.on('netAvailable', (handle: connection.NetHandle) => {
                bjccovmvpno395.instrumentFunction(39);
                bjccovmvpno395.instrumentRegion(39, 1);
                SyncCenter.setOnline(true);
            });
            net.on('netLost', (handle: connection.NetHandle) => {
                bjccovmvpno395.instrumentFunction(40);
                bjccovmvpno395.instrumentRegion(40, 1);
                // Another network may still be up (Wi-Fi lost, mobile data still there).
                SyncCenter.setOnline(SyncCenter.hasNetwork());
            });
            net.on('netUnavailable', () => {
                bjccovmvpno395.instrumentFunction(41);
                bjccovmvpno395.instrumentRegion(41, 1);
                SyncCenter.setOnline(false);
            });
            net.register((err: BusinessError) => {
                bjccovmvpno395.instrumentFunction(42);
                if (err !== undefined && err !== null && err.code !== 0) {
                    bjccovmvpno395.instrumentBranch(42, 0, true);
                    bjccovmvpno395.instrumentRegion(42, 1);
                    hilog.warn(0x0000, 'Inkstead', 'sync: network monitor failed: %{public}d', err.code);
                }
                else {
                    bjccovmvpno395.instrumentBranch(42, 0, false);
                }
            });
            SyncCenter.net = net;
        }
        catch (e) {
            bjccovmvpno395.instrumentRegion(38, 3);
            hilog.warn(0x0000, 'Inkstead', 'sync: network monitor unavailable: %{public}s', errorText(e));
        }
    }
}
/** Plain text about the sync state for "Copy diagnostics": no names, paths, keys or content. */
export function diagnosticsText(v: SyncView, devices: DeviceInfo[], coreVersion: string, appVersion: string): string {
    bjccovmvpno395.instrumentFunction(43);
    const lines: string[] = [
        `Inkstead ${appVersion} on HarmonyOS, core ${coreVersion}`,
        `state: ${v.state}`,
        `server: ${v.server.length > 0 ? (bjccovmvpno395.instrumentBranch(43, 0, true), v.server) : (bjccovmvpno395.instrumentBranch(43, 0, false), '-')}`,
        `pending: ${v.pending}`,
        `last synced: ${v.lastSyncedMs > 0 ? (bjccovmvpno395.instrumentBranch(43, 1, true), new Date(v.lastSyncedMs).toISOString()) : (bjccovmvpno395.instrumentBranch(43, 1, false), 'never')}`,
        `devices: ${v.deviceCount}`,
        `message: ${v.message.length > 0 ? (bjccovmvpno395.instrumentBranch(43, 2, true), v.message) : (bjccovmvpno395.instrumentBranch(43, 2, false), '-')}`,
        `time: ${new Date().toISOString()}`
    ];
    for (const d of devices) {
        bjccovmvpno395.instrumentRegion(43, 1);
        lines.push(`device ${d.id.substring(0, 8)} ${d.platform}${d.thisDevice ? (bjccovmvpno395.instrumentBranch(43, 3, true), ' (this)') : (bjccovmvpno395.instrumentBranch(43, 3, false), '')} last seen ` +
            `${d.lastSeenMs > 0 ? (bjccovmvpno395.instrumentBranch(43, 4, true), new Date(d.lastSeenMs).toISOString()) : (bjccovmvpno395.instrumentBranch(43, 4, false), '-')}`);
    }
    bjccovmvpno395.instrumentRegion(43, 2);
    return lines.join('\n');
}
/** Remembers that the person closed the handoff bar for this position. */
export function dismissHandoff(h: Handoff): void {
    bjccovmvpno395.instrumentFunction(44);
    bjccovmvpno395.instrumentRegion(44, 1);
    DeviceSettings.setHandoffDismissedAt(h.atMs);
}
