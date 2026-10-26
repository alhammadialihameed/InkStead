import type { ChangeKind, DeviceInfo, Handoff, LibraryChange, PairingRequest, SyncStatus, TextEdit } from "@normalized:Y&&&libinkstead_ohos.so&";
class BjcCov {
    coverage: {
        [key: string]: string | number;
    };
    constructor(covData: object) {
        const gcv = "__coverage__";
        let coverage = globalThis[gcv] 
        // Plain logic around the sync API, kept apart from the UI so it can be unit tested: normalizing
        // the records the core sends, the status the sidebar shows, and moving a caret through edits.
        /** 'inkstead.syncVersion': bumped when the sync status may have changed. */
        || (globalThis[gcv] = {});
        if (!coverage[covData.path] && true) {
            coverage[covData.path] 
            /** 'inkstead.syncVersion': bumped when the sync status may have changed. */
            = covData;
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
let bjccovmvpno3a5 = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/SyncModel.ets", hash: "a8e750e53bf1d65a552b0d1cfa998cd0917fcd13e31ada9a1764d5188ca8fccb", lineCnt: 271, count: 0, projectPath: "", functions: { 0: { name: "norm", count: 0, regions: { 0: { startLoc: { line: 22, col: 1 }, endLoc: { line: 24, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 23, col: 3 }, endLoc: { line: 24, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "text", count: 0, regions: { 0: { startLoc: { line: 26, col: 1 }, endLoc: { line: 28, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 27, col: 3 }, endLoc: { line: 28, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 27, col: 10 }, endLoc: { line: 27, col: 60 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "SyncView.unavailable", count: 0, regions: { 0: { startLoc: { line: 40, col: 3 }, endLoc: { line: 44, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 41, col: 5 }, endLoc: { line: 44, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "SyncView.from", count: 0, regions: { 0: { startLoc: { line: 46, col: 3 }, endLoc: { line: 56, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 47, col: 5 }, endLoc: { line: 56, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 49, col: 15 }, endLoc: { line: 49, col: 119 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "SyncView.isOn", count: 0, regions: { 0: { startLoc: { line: 59, col: 3 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 5 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "statusKind", count: 0, regions: { 0: { startLoc: { line: 68, col: 1 }, endLoc: { line: 81, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 70, col: 5 }, endLoc: { line: 71, col: 53 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 72, col: 5 }, endLoc: { line: 73, col: 24 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 74, col: 5 }, endLoc: { line: 75, col: 24 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 76, col: 5 }, endLoc: { line: 77, col: 26 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 78, col: 5 }, endLoc: { line: 79, col: 22 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 70, col: 10 }, endLoc: { line: 70, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 1: { startLoc: { line: 72, col: 10 }, endLoc: { line: 72, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 2: { startLoc: { line: 74, col: 10 }, endLoc: { line: 74, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 3: { startLoc: { line: 76, col: 10 }, endLoc: { line: 76, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 4: { startLoc: { line: 78, col: 5 }, endLoc: { line: 78, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 5: { startLoc: { line: 71, col: 14 }, endLoc: { line: 71, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "ChangeView.constructor", count: 0, regions: { 0: { startLoc: { line: 88, col: 3 }, endLoc: { line: 91, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 89, col: 5 }, endLoc: { line: 91, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "changeFrom", count: 0, regions: { 0: { startLoc: { line: 98, col: 1 }, endLoc: { line: 113, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 100, col: 48 }, endLoc: { line: 102, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 102, col: 10 }, endLoc: { line: 104, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 102, col: 81 }, endLoc: { line: 104, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 105, col: 24 }, endLoc: { line: 107, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 109, col: 98 }, endLoc: { line: 111, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 112, col: 3 }, endLoc: { line: 113, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 100, col: 7 }, endLoc: { line: 100, col: 46 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 102, col: 14 }, endLoc: { line: 102, col: 79 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 105, col: 7 }, endLoc: { line: 105, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 109, col: 7 }, endLoc: { line: 109, col: 96 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "concerns", count: 0, regions: { 0: { startLoc: { line: 116, col: 1 }, endLoc: { line: 121, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 117, col: 50 }, endLoc: { line: 119, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 120, col: 3 }, endLoc: { line: 121, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 117, col: 7 }, endLoc: { line: 117, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "normDevice", count: 0, regions: { 0: { startLoc: { line: 123, col: 1 }, endLoc: { line: 131, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 124, col: 3 }, endLoc: { line: 131, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "normPairingRequest", count: 0, regions: { 0: { startLoc: { line: 134, col: 1 }, endLoc: { line: 143, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 135, col: 99 }, endLoc: { line: 137, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 138, col: 3 }, endLoc: { line: 143, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 135, col: 7 }, endLoc: { line: 135, col: 97 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 10 }, 11: { name: "spacedCode", count: 0, regions: { 0: { startLoc: { line: 146, col: 1 }, endLoc: { line: 148, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 147, col: 3 }, endLoc: { line: 148, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 147, col: 10 }, endLoc: { line: 147, col: 108 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 11 }, 12: { name: "friendlyDeviceName", count: 0, regions: { 0: { startLoc: { line: 154, col: 1 }, endLoc: { line: 169, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 157, col: 26 }, endLoc: { line: 159, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 162, col: 27 }, endLoc: { line: 164, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 165, col: 74 }, endLoc: { line: 167, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 168, col: 3 }, endLoc: { line: 169, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 157, col: 7 }, endLoc: { line: 157, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 162, col: 7 }, endLoc: { line: 162, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 163, col: 12 }, endLoc: { line: 163, col: 42 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 165, col: 7 }, endLoc: { line: 165, col: 72 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 }, 13: { name: "platformLabel", count: 0, regions: { 0: { startLoc: { line: 172, col: 1 }, endLoc: { line: 185, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 174, col: 5 }, endLoc: { line: 175, col: 23 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 176, col: 5 }, endLoc: { line: 177, col: 20 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 178, col: 5 }, endLoc: { line: 179, col: 24 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 180, col: 5 }, endLoc: { line: 181, col: 26 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 182, col: 5 }, endLoc: { line: 183, col: 23 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 174, col: 10 }, endLoc: { line: 174, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 1: { startLoc: { line: 176, col: 10 }, endLoc: { line: 176, col: 15 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 2: { startLoc: { line: 178, col: 10 }, endLoc: { line: 178, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 3: { startLoc: { line: 180, col: 10 }, endLoc: { line: 180, col: 21 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 }, 4: { startLoc: { line: 182, col: 5 }, endLoc: { line: 182, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4 }, ignored: 0 } }, ignored: 0, index: 13 }, 14: { name: "normHandoff", count: 0, regions: { 0: { startLoc: { line: 187, col: 1 }, endLoc: { line: 198, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 188, col: 85 }, endLoc: { line: 190, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 191, col: 3 }, endLoc: { line: 198, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 188, col: 7 }, endLoc: { line: 188, col: 83 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 194, col: 13 }, endLoc: { line: 194, col: 88 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 14 }, 15: { name: "offersHandoff", count: 0, regions: { 0: { startLoc: { line: 201, col: 1 }, endLoc: { line: 203, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 202, col: 3 }, endLoc: { line: 203, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "shiftCaret", count: 0, regions: { 0: { startLoc: { line: 210, col: 1 }, endLoc: { line: 222, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 212, col: 3 }, endLoc: { line: 220, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 215, col: 27 }, endLoc: { line: 217, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 217, col: 12 }, endLoc: { line: 219, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 217, col: 27 }, endLoc: { line: 219, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 221, col: 3 }, endLoc: { line: 222, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 215, col: 9 }, endLoc: { line: 215, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 217, col: 16 }, endLoc: { line: 217, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "applyEdits", count: 0, regions: { 0: { startLoc: { line: 225, col: 1 }, endLoc: { line: 233, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 227, col: 3 }, endLoc: { line: 231, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 232, col: 3 }, endLoc: { line: 233, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 17 }, 18: { name: "serverAddress", count: 0, regions: { 0: { startLoc: { line: 236, col: 1 }, endLoc: { line: 242, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 238, col: 23 }, endLoc: { line: 240, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 241, col: 3 }, endLoc: { line: 242, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 238, col: 7 }, endLoc: { line: 238, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 241, col: 10 }, endLoc: { line: 241, col: 70 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 18 }, 19: { name: "isPairingPayload", count: 0, regions: { 0: { startLoc: { line: 245, col: 1 }, endLoc: { line: 247, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 246, col: 3 }, endLoc: { line: 247, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 19 }, 20: { name: "codeRows", count: 0, regions: { 0: { startLoc: { line: 250, col: 1 }, endLoc: { line: 257, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 253, col: 3 }, endLoc: { line: 255, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 256, col: 3 }, endLoc: { line: 257, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 20 }, 21: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 251, col: 41 }, endLoc: { line: 251, col: 68 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 21 }, 22: { name: "jsonString", count: 0, regions: { 0: { startLoc: { line: 260, col: 1 }, endLoc: { line: 270, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 261, col: 68 }, endLoc: { line: 263, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 264, col: 7 }, endLoc: { line: 267, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 267, col: 5 }, endLoc: { line: 269, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 261, col: 7 }, endLoc: { line: 261, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 266, col: 12 }, endLoc: { line: 266, col: 62 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 22 } }, exeLine: { 0: 3, 1: 9, 2: 11, 3: 13, 4: 16, 5: 19, 6: 22, 7: 23, 8: 26, 9: 27, 10: 31, 11: 33, 12: 34, 13: 35, 14: 36, 15: 37, 16: 38, 17: 40, 18: 41, 19: 42, 20: 43, 21: 46, 22: 47, 23: 48, 24: 49, 25: 50, 26: 51, 27: 52, 28: 53, 29: 54, 30: 55, 31: 59, 32: 60, 33: 68, 34: 69, 35: 70, 36: 71, 37: 72, 38: 73, 39: 74, 40: 75, 41: 76, 42: 77, 43: 78, 44: 79, 45: 84, 46: 85, 47: 86, 48: 88, 49: 89, 50: 90, 51: 98, 52: 99, 53: 100, 54: 101, 55: 102, 56: 103, 57: 105, 58: 106, 59: 108, 60: 109, 61: 110, 62: 112, 63: 116, 64: 117, 65: 118, 66: 120, 67: 123, 68: 124, 69: 125, 70: 126, 71: 127, 72: 128, 73: 129, 74: 134, 75: 135, 76: 136, 77: 138, 78: 139, 79: 140, 80: 141, 81: 146, 82: 147, 83: 154, 84: 155, 85: 156, 86: 157, 87: 158, 88: 160, 89: 161, 90: 162, 91: 163, 92: 165, 93: 166, 94: 168, 95: 172, 96: 173, 97: 174, 98: 175, 99: 176, 100: 177, 101: 178, 102: 179, 103: 180, 104: 181, 105: 182, 106: 183, 107: 187, 108: 188, 109: 189, 110: 191, 111: 192, 112: 193, 113: 194, 114: 195, 115: 196, 116: 201, 117: 202, 118: 210, 119: 211, 120: 212, 121: 213, 122: 214, 123: 215, 124: 216, 125: 217, 126: 218, 127: 221, 128: 225, 129: 226, 130: 227, 131: 228, 132: 229, 133: 230, 134: 232, 135: 236, 136: 237, 137: 238, 138: 239, 139: 241, 140: 245, 141: 246, 142: 250, 143: 251, 144: 252, 145: 253, 146: 254, 147: 256, 148: 260, 149: 261, 150: 262, 151: 264, 152: 265, 153: 266, 154: 267, 155: 268 } });
// Plain logic around the sync API, kept apart from the UI so it can be unit tested: normalizing
// the records the core sends, the status the sidebar shows, and moving a caret through edits.
/** 'inkstead.syncVersion': bumped when the sync status may have changed. */
export const SYNC_VERSION_KEY: string = 'inkstead.syncVersion';
/** 'inkstead.settingsVersion': bumped when synced settings or pen presets changed elsewhere. */
export const SETTINGS_VERSION_KEY: string = 'inkstead.settingsVersion';
/** 'inkstead.handoffVersion': bumped when another device reported a newer position. */
export const HANDOFF_VERSION_KEY: string = 'inkstead.handoffVersion';
/** The platform name this app reports to the core. */
export const PLATFORM: string = 'harmonyos';
/** How old a handoff may be and still offer "Continue" (SYN-11). */
export const HANDOFF_WINDOW_MS: number = 24 * 60 * 60 * 1000;
/** 'InlineCode', 'inline_code' and 'inlinecode' all become 'inlinecode'. */
function norm(value: string): string {
    bjccovmvpno3a5.instrumentFunction(0);
    bjccovmvpno3a5.instrumentRegion(0, 1);
    return value.replace(/[_\-\s]/g, '').toLowerCase();
}
function text(value: string | null | undefined): string {
    bjccovmvpno3a5.instrumentFunction(1);
    bjccovmvpno3a5.instrumentRegion(1, 1);
    return value === undefined || value === null ? (bjccovmvpno3a5.instrumentBranch(1, 0, true), '') : (bjccovmvpno3a5.instrumentBranch(1, 0, false), value);
}
/** The sync status as the screens use it: no nulls, numbers as numbers, the state lowercase. */
export class SyncView {
    /** 'off', 'connecting', 'online', 'offline' or 'error'; 'unavailable' when the core has no sync. */
    state: string = 'off';
    server: string = '';
    pending: number = 0;
    lastSyncedMs: number = 0;
    deviceCount: number = 0;
    message: string = '';
    static unavailable(): SyncView {
        bjccovmvpno3a5.instrumentFunction(2);
        bjccovmvpno3a5.instrumentRegion(2, 1);
        const v = new SyncView();
        v.state = 'unavailable';
        return v;
    }
    static from(s: SyncStatus): SyncView {
        bjccovmvpno3a5.instrumentFunction(3);
        bjccovmvpno3a5.instrumentRegion(3, 1);
        const v = new SyncView();
        const state = norm(`${s.state}`);
        v.state = state === 'connecting' || state === 'online' || state === 'offline' || state === 'error' ? (bjccovmvpno3a5.instrumentBranch(3, 0, true), state) : (bjccovmvpno3a5.instrumentBranch(3, 0, false), 'off');
        v.server = text(s.server);
        v.pending = Number(s.pending);
        v.lastSyncedMs = Number(s.lastSyncedMs);
        v.deviceCount = Number(s.deviceCount);
        v.message = text(s.message);
        return v;
    }
    /** Sync is set up on this device (whatever the connection is doing). */
    isOn(): boolean {
        bjccovmvpno3a5.instrumentFunction(4);
        bjccovmvpno3a5.instrumentRegion(4, 1);
        return this.state !== 'off' && this.state !== 'unavailable';
    }
}
/**
 * The five looks of the status icon (SYN-12), plus 'local' when sync is off:
 * 'upToDate', 'syncing', 'offline', 'attention', 'local'.
 */
export function statusKind(v: SyncView): string {
    bjccovmvpno3a5.instrumentFunction(5);
    switch (v.state) {
        case 'online':
            bjccovmvpno3a5.instrumentBranch(5, 0, true);
            bjccovmvpno3a5.instrumentRegion(5, 1);
            return v.pending > 0 ? (bjccovmvpno3a5.instrumentBranch(5, 5, true), 'syncing') : (bjccovmvpno3a5.instrumentBranch(5, 5, false), 'upToDate');
        case 'connecting':
            bjccovmvpno3a5.instrumentBranch(5, 1, true);
            bjccovmvpno3a5.instrumentRegion(5, 2);
            return 'syncing';
        case 'offline':
            bjccovmvpno3a5.instrumentBranch(5, 2, true);
            bjccovmvpno3a5.instrumentRegion(5, 3);
            return 'offline';
        case 'error':
            bjccovmvpno3a5.instrumentBranch(5, 3, true);
            bjccovmvpno3a5.instrumentRegion(5, 4);
            return 'attention';
        default:
            bjccovmvpno3a5.instrumentBranch(5, 4, true);
            bjccovmvpno3a5.instrumentRegion(5, 5);
            return 'local';
    }
}
/** A change from the observer with the kind normalized and the path as a string ('' for none). */
export class ChangeView {
    kind: ChangeKind;
    path: string;
    constructor(kind: ChangeKind, path: string) {
        bjccovmvpno3a5.instrumentFunction(6);
        bjccovmvpno3a5.instrumentRegion(6, 1);
        this.kind = kind;
        this.path = path;
    }
}
/**
 * The observer's arguments as one change, or undefined. napi-rs threadsafe functions call
 * either (change) or, when error-first, (null, change); see LibraryObserver.
 */
export function changeFrom(first: LibraryChange | null | undefined, second?: LibraryChange): ChangeView | undefined {
    bjccovmvpno3a5.instrumentFunction(7);
    let c: LibraryChange | undefined = undefined;
    if (second !== undefined && second !== null) {
        bjccovmvpno3a5.instrumentBranch(7, 0, true);
        bjccovmvpno3a5.instrumentRegion(7, 1);
        c = second;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(7, 0, false);
        bjccovmvpno3a5.instrumentRegion(7, 2);
        if (first !== undefined && first !== null && first.kind !== undefined) {
            bjccovmvpno3a5.instrumentBranch(7, 1, true);
            bjccovmvpno3a5.instrumentRegion(7, 3);
            c = first;
        }
        else {
            bjccovmvpno3a5.instrumentBranch(7, 1, false);
        }
    }
    if (c === undefined) {
        bjccovmvpno3a5.instrumentBranch(7, 2, true);
        bjccovmvpno3a5.instrumentRegion(7, 4);
        return undefined;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(7, 2, false);
    }
    const k = norm(`${c.kind}`);
    if (k !== 'tree' && k !== 'document' && k !== 'status' && k !== 'settings' && k !== 'handoff') {
        bjccovmvpno3a5.instrumentBranch(7, 3, true);
        bjccovmvpno3a5.instrumentRegion(7, 5);
        return undefined;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(7, 3, false);
    }
    bjccovmvpno3a5.instrumentRegion(7, 6);
    return new ChangeView(k as ChangeKind, text(c.path));
}
/** Whether a document change at `changed` concerns the item at `path` (a note, or a notebook folder). */
export function concerns(changed: string, path: string): boolean {
    bjccovmvpno3a5.instrumentFunction(8);
    if (changed.length === 0 || path.length === 0) {
        bjccovmvpno3a5.instrumentBranch(8, 0, true);
        bjccovmvpno3a5.instrumentRegion(8, 1);
        return changed.length === 0;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(8, 0, false);
    }
    bjccovmvpno3a5.instrumentRegion(8, 2);
    return changed === path || changed.startsWith(`${path}/`);
}
export function normDevice(d: DeviceInfo): DeviceInfo {
    bjccovmvpno3a5.instrumentFunction(9);
    bjccovmvpno3a5.instrumentRegion(9, 1);
    return {
        id: d.id,
        name: d.name,
        platform: norm(d.platform),
        lastSeenMs: Number(d.lastSeenMs),
        thisDevice: d.thisDevice === true
    };
}
/** A pairing request with the platform normalized, or undefined when no device is waiting. */
export function normPairingRequest(r: PairingRequest | null | undefined): PairingRequest | undefined {
    bjccovmvpno3a5.instrumentFunction(10);
    if (r === undefined || r === null || r.confirmCode === undefined || r.confirmCode.length === 0) {
        bjccovmvpno3a5.instrumentBranch(10, 0, true);
        bjccovmvpno3a5.instrumentRegion(10, 1);
        return undefined;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(10, 0, false);
    }
    bjccovmvpno3a5.instrumentRegion(10, 2);
    return {
        deviceName: text(r.deviceName),
        platform: norm(text(r.platform)),
        confirmCode: r.confirmCode
    };
}
/** "482913" as "482 913"; anything else as it is. */
export function spacedCode(code: string): string {
    bjccovmvpno3a5.instrumentFunction(11);
    bjccovmvpno3a5.instrumentRegion(11, 1);
    return code.length === 6 && /^[0-9]+$/.test(code) ? (bjccovmvpno3a5.instrumentBranch(11, 0, true), `${code.substring(0, 3)} ${code.substring(3)}`) : (bjccovmvpno3a5.instrumentBranch(11, 0, false), code);
}
/**
 * The device's name as people know it (SYN-06: the system name, editable): the market name
 * ("HUAWEI MatePad Pro 13.2"), else brand and model ("HUAWEI PCE-W40"), else 'HarmonyOS'.
 */
export function friendlyDeviceName(marketName: string | undefined, brand: string | undefined, productModel: string | undefined): string {
    bjccovmvpno3a5.instrumentFunction(12);
    const market = text(marketName).trim();
    if (market.length > 0) {
        bjccovmvpno3a5.instrumentBranch(12, 0, true);
        bjccovmvpno3a5.instrumentRegion(12, 1);
        return market;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(12, 0, false);
    }
    const b = text(brand).trim();
    const model = text(productModel).trim();
    if (model.length === 0) {
        bjccovmvpno3a5.instrumentBranch(12, 1, true);
        bjccovmvpno3a5.instrumentRegion(12, 2);
        return b.length > 0 ? (bjccovmvpno3a5.instrumentBranch(12, 2, true), b) : (bjccovmvpno3a5.instrumentBranch(12, 2, false), 'HarmonyOS');
    }
    else {
        bjccovmvpno3a5.instrumentBranch(12, 1, false);
    }
    if (b.length === 0 || model.toLowerCase().startsWith(b.toLowerCase())) {
        bjccovmvpno3a5.instrumentBranch(12, 3, true);
        bjccovmvpno3a5.instrumentRegion(12, 3);
        return model;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(12, 3, false);
    }
    bjccovmvpno3a5.instrumentRegion(12, 4);
    return `${b} ${model}`;
}
/** The platform as people know it. */
export function platformLabel(platform: string): string {
    bjccovmvpno3a5.instrumentFunction(13);
    switch (norm(platform)) {
        case 'ipados':
            bjccovmvpno3a5.instrumentBranch(13, 0, true);
            bjccovmvpno3a5.instrumentRegion(13, 1);
            return 'iPadOS';
        case 'ios':
            bjccovmvpno3a5.instrumentBranch(13, 1, true);
            bjccovmvpno3a5.instrumentRegion(13, 2);
            return 'iOS';
        case 'android':
            bjccovmvpno3a5.instrumentBranch(13, 2, true);
            bjccovmvpno3a5.instrumentRegion(13, 3);
            return 'Android';
        case 'harmonyos':
            bjccovmvpno3a5.instrumentBranch(13, 3, true);
            bjccovmvpno3a5.instrumentRegion(13, 4);
            return 'HarmonyOS';
        default:
            bjccovmvpno3a5.instrumentBranch(13, 4, true);
            bjccovmvpno3a5.instrumentRegion(13, 5);
            return platform;
    }
}
export function normHandoff(h: Handoff | null | undefined): Handoff | undefined {
    bjccovmvpno3a5.instrumentFunction(14);
    if (h === undefined || h === null || h.path === undefined || h.path.length === 0) {
        bjccovmvpno3a5.instrumentBranch(14, 0, true);
        bjccovmvpno3a5.instrumentRegion(14, 1);
        return undefined;
    }
    else {
        bjccovmvpno3a5.instrumentBranch(14, 0, false);
    }
    bjccovmvpno3a5.instrumentRegion(14, 2);
    const page = h.pageId;
    return {
        path: h.path,
        pageId: page === undefined || page === null || page.length === 0 ? (bjccovmvpno3a5.instrumentBranch(14, 1, true), undefined) : (bjccovmvpno3a5.instrumentBranch(14, 1, false), page),
        deviceName: h.deviceName,
        atMs: Number(h.atMs)
    };
}
/** Whether to show the "Continue where you left off" bar for this handoff. */
export function offersHandoff(h: Handoff | undefined, nowMs: number, dismissedAtMs: number): boolean {
    bjccovmvpno3a5.instrumentFunction(15);
    bjccovmvpno3a5.instrumentRegion(15, 1);
    return h !== undefined && nowMs - h.atMs <= HANDOFF_WINDOW_MS && h.atMs > dismissedAtMs;
}
/**
 * Where a caret ends up after edits from another device, applied in order. An edit before the
 * caret moves it by the length difference; an edit that covers the caret puts it after the
 * inserted text; an edit after it leaves it alone.
 */
export function shiftCaret(caret: number, edits: TextEdit[]): number {
    bjccovmvpno3a5.instrumentFunction(16);
    let c = caret;
    for (const e of edits) {
        bjccovmvpno3a5.instrumentRegion(16, 1);
        const start = Number(e.start);
        const len = Number(e.len);
        if (start + len <= c) {
            bjccovmvpno3a5.instrumentBranch(16, 0, true);
            bjccovmvpno3a5.instrumentRegion(16, 2);
            c += e.text.length - len;
        }
        else {
            bjccovmvpno3a5.instrumentBranch(16, 0, false);
            bjccovmvpno3a5.instrumentRegion(16, 3);
            if (start < c) {
                bjccovmvpno3a5.instrumentBranch(16, 1, true);
                bjccovmvpno3a5.instrumentRegion(16, 4);
                c = start + e.text.length;
            }
            else {
                bjccovmvpno3a5.instrumentBranch(16, 1, false);
            }
        }
    }
    bjccovmvpno3a5.instrumentRegion(16, 5);
    return Math.max(0, c);
}
/** Applies edits to a string in order, clamped to its length. */
export function applyEdits(value: string, edits: TextEdit[]): string {
    bjccovmvpno3a5.instrumentFunction(17);
    let t = value;
    for (const e of edits) {
        bjccovmvpno3a5.instrumentRegion(17, 1);
        const start = Math.max(0, Math.min(t.length, Number(e.start)));
        const end = Math.max(start, Math.min(t.length, start + Number(e.len)));
        t = t.substring(0, start) + e.text + t.substring(end);
    }
    bjccovmvpno3a5.instrumentRegion(17, 2);
    return t;
}
/** A server address as typed, with https:// added when no scheme is given. */
export function serverAddress(typed: string): string {
    bjccovmvpno3a5.instrumentFunction(18);
    const t = typed.trim();
    if (t.length === 0) {
        bjccovmvpno3a5.instrumentBranch(18, 0, true);
        bjccovmvpno3a5.instrumentRegion(18, 1);
        return '';
    }
    else {
        bjccovmvpno3a5.instrumentBranch(18, 0, false);
    }
    bjccovmvpno3a5.instrumentRegion(18, 2);
    return /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(t) ? (bjccovmvpno3a5.instrumentBranch(18, 1, true), t) : (bjccovmvpno3a5.instrumentBranch(18, 1, false), `https://${t}`);
}
/** Whether a scanned or pasted text is a pairing QR payload rather than a typed code. */
export function isPairingPayload(value: string): boolean {
    bjccovmvpno3a5.instrumentFunction(19);
    bjccovmvpno3a5.instrumentRegion(19, 1);
    return value.trim().toLowerCase().startsWith('inkstead://pair');
}
/** Groups of a code for display, one per line pair, e.g. a recovery code in rows of three groups. */
export function codeRows(code: string, perRow: number): string[] {
    bjccovmvpno3a5.instrumentFunction(20);
    const groups = code.split('-').filter((g: string) => { bjccovmvpno3a5.instrumentFunction(21); return g.length > 0; });
    const rows: string[] = [];
    for (let i = 0; i < groups.length; i += perRow) {
        bjccovmvpno3a5.instrumentRegion(20, 1);
        rows.push(groups.slice(i, i + perRow).join('-'));
    }
    bjccovmvpno3a5.instrumentRegion(20, 2);
    return rows;
}
/** Synced setting values are JSON strings; this reads one string value, or '' when it is not one. */
export function jsonString(value: string | null | undefined): string {
    bjccovmvpno3a5.instrumentFunction(22);
    if (value === undefined || value === null || value.length === 0) {
        bjccovmvpno3a5.instrumentBranch(22, 0, true);
        bjccovmvpno3a5.instrumentRegion(22, 1);
        return '';
    }
    else {
        bjccovmvpno3a5.instrumentBranch(22, 0, false);
    }
    try {
        bjccovmvpno3a5.instrumentRegion(22, 2);
        const parsed: Object | null = JSON.parse(value) as Object | null;
        return typeof parsed === 'string' ? (bjccovmvpno3a5.instrumentBranch(22, 1, true), parsed as string) : (bjccovmvpno3a5.instrumentBranch(22, 1, false), '');
    }
    catch (e) {
        bjccovmvpno3a5.instrumentRegion(22, 3);
        return '';
    }
}
