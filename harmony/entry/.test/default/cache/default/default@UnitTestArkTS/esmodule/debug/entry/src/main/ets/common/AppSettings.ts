import type common from "@ohos:app.ability.common";
import ConfigurationConstant from "@ohos:app.ability.ConfigurationConstant";
import preferences from "@ohos:data.preferences";
import i18n from "@ohos:i18n";
import hilog from "@ohos:hilog";
import type { SortField, SortOrder } from "@normalized:Y&&&libinkstead_ohos.so&";
import { jsonString } from "@normalized:N&&&entry/src/main/ets/core/SyncModel&";
import { AppKeys } from "@normalized:N&&&entry/src/main/ets/common/Breakpoints&";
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
let bjccovmvpno386 = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/common/AppSettings.ets", hash: "a6b2a1f8b35d2f32431e798c9f77a98d425c52876b935ac9f221a45a5a0396c2", lineCnt: 371, count: 0, projectPath: "", functions: { 0: { name: "FolderView.decode", count: 0, regions: { 0: { startLoc: { line: 25, col: 3 }, endLoc: { line: 36, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 28, col: 29 }, endLoc: { line: 34, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 31, col: 116 }, endLoc: { line: 33, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 35, col: 5 }, endLoc: { line: 36, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 28, col: 9 }, endLoc: { line: 28, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 31, col: 11 }, endLoc: { line: 31, col: 114 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "FolderView.encode", count: 0, regions: { 0: { startLoc: { line: 38, col: 3 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 39, col: 5 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 39, col: 15 }, endLoc: { line: 39, col: 42 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 39, col: 65 }, endLoc: { line: 39, col: 92 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 40, col: 10 }, endLoc: { line: 40, col: 40 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "get", count: 0, regions: { 0: { startLoc: { line: 46, col: 3 }, endLoc: { line: 46, col: 40 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "set", count: 0, regions: { 0: { startLoc: { line: 47, col: 3 }, endLoc: { line: 47, col: 41 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "isTheme", count: 0, regions: { 0: { startLoc: { line: 58, col: 1 }, endLoc: { line: 60, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 59, col: 3 }, endLoc: { line: 60, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "isLanguage", count: 0, regions: { 0: { startLoc: { line: 62, col: 1 }, endLoc: { line: 64, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 63, col: 3 }, endLoc: { line: 64, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 5 }, 6: { name: "isDarkPages", count: 0, regions: { 0: { startLoc: { line: 66, col: 1 }, endLoc: { line: 68, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 67, col: 3 }, endLoc: { line: 68, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "isNoteView", count: 0, regions: { 0: { startLoc: { line: 70, col: 1 }, endLoc: { line: 72, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 71, col: 3 }, endLoc: { line: 72, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "AppSettings.init", count: 0, regions: { 0: { startLoc: { line: 90, col: 3 }, endLoc: { line: 109, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 92, col: 9 }, endLoc: { line: 103, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 103, col: 7 }, endLoc: { line: 105, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 106, col: 5 }, endLoc: { line: 109, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 96, col: 33 }, endLoc: { line: 96, col: 104 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 98, col: 37 }, endLoc: { line: 98, col: 76 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 100, col: 36 }, endLoc: { line: 100, col: 119 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 102, col: 30 }, endLoc: { line: 102, col: 97 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "AppSettings.theme", count: 0, regions: { 0: { startLoc: { line: 113, col: 3 }, endLoc: { line: 115, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 114, col: 5 }, endLoc: { line: 115, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "AppSettings.setTheme", count: 0, regions: { 0: { startLoc: { line: 117, col: 3 }, endLoc: { line: 122, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 118, col: 5 }, endLoc: { line: 122, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "AppSettings.effectiveColorMode", count: 0, regions: { 0: { startLoc: { line: 125, col: 3 }, endLoc: { line: 134, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 127, col: 7 }, endLoc: { line: 128, col: 65 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 129, col: 7 }, endLoc: { line: 130, col: 64 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 131, col: 7 }, endLoc: { line: 132, col: 27 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 127, col: 12 }, endLoc: { line: 127, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 }, 1: { startLoc: { line: 129, col: 12 }, endLoc: { line: 129, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 }, 2: { startLoc: { line: 131, col: 7 }, endLoc: { line: 131, col: 7 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2 }, ignored: 0 } }, ignored: 0, index: 11 }, 12: { name: "AppSettings.applyTheme", count: 0, regions: { 0: { startLoc: { line: 136, col: 3 }, endLoc: { line: 157, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 139, col: 46 }, endLoc: { line: 141, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 141, col: 12 }, endLoc: { line: 143, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 141, col: 52 }, endLoc: { line: 143, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 144, col: 9 }, endLoc: { line: 146, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 146, col: 7 }, endLoc: { line: 148, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 149, col: 70 }, endLoc: { line: 151, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 151, col: 12 }, endLoc: { line: 156, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 153, col: 33 }, endLoc: { line: 155, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 139, col: 9 }, endLoc: { line: 139, col: 44 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 141, col: 16 }, endLoc: { line: 141, col: 50 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 149, col: 9 }, endLoc: { line: 149, col: 68 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 153, col: 11 }, endLoc: { line: 153, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 }, 13: { name: "AppSettings.darkPages", count: 0, regions: { 0: { startLoc: { line: 161, col: 3 }, endLoc: { line: 163, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 162, col: 5 }, endLoc: { line: 163, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "AppSettings.setDarkPages", count: 0, regions: { 0: { startLoc: { line: 165, col: 3 }, endLoc: { line: 170, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 166, col: 5 }, endLoc: { line: 170, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 14 }, 15: { name: "AppSettings.language", count: 0, regions: { 0: { startLoc: { line: 174, col: 3 }, endLoc: { line: 176, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 175, col: 5 }, endLoc: { line: 176, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "AppSettings.setLanguage", count: 0, regions: { 0: { startLoc: { line: 178, col: 3 }, endLoc: { line: 185, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 179, col: 5 }, endLoc: { line: 185, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 16 }, 17: { name: "AppSettings.languageTag", count: 0, regions: { 0: { startLoc: { line: 188, col: 3 }, endLoc: { line: 197, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 189, col: 50 }, endLoc: { line: 191, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 192, col: 9 }, endLoc: { line: 194, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 194, col: 7 }, endLoc: { line: 196, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 189, col: 9 }, endLoc: { line: 189, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 17 }, 18: { name: "AppSettings.localeTag", count: 0, regions: { 0: { startLoc: { line: 200, col: 3 }, endLoc: { line: 209, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 201, col: 50 }, endLoc: { line: 203, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 204, col: 9 }, endLoc: { line: 206, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 206, col: 7 }, endLoc: { line: 208, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 201, col: 9 }, endLoc: { line: 201, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 18 }, 19: { name: "AppSettings.isRtl", count: 0, regions: { 0: { startLoc: { line: 211, col: 3 }, endLoc: { line: 217, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 212, col: 9 }, endLoc: { line: 214, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 214, col: 7 }, endLoc: { line: 216, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 19 }, 20: { name: "AppSettings.applyLanguage", count: 0, regions: { 0: { startLoc: { line: 219, col: 3 }, endLoc: { line: 234, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 221, col: 50 }, endLoc: { line: 227, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 222, col: 11 }, endLoc: { line: 224, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 224, col: 9 }, endLoc: { line: 226, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 228, col: 9 }, endLoc: { line: 230, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 230, col: 7 }, endLoc: { line: 232, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 233, col: 5 }, endLoc: { line: 234, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 221, col: 9 }, endLoc: { line: 221, col: 48 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 20 }, 21: { name: "AppSettings.defaultNoteView", count: 0, regions: { 0: { startLoc: { line: 238, col: 3 }, endLoc: { line: 240, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 239, col: 5 }, endLoc: { line: 240, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 21 }, 22: { name: "AppSettings.setDefaultNoteView", count: 0, regions: { 0: { startLoc: { line: 242, col: 3 }, endLoc: { line: 246, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 243, col: 5 }, endLoc: { line: 246, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 22 }, 23: { name: "AppSettings.viewFor", count: 0, regions: { 0: { startLoc: { line: 249, col: 3 }, endLoc: { line: 252, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 250, col: 5 }, endLoc: { line: 252, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 251, col: 12 }, endLoc: { line: 251, col: 100 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 23 }, 24: { name: "AppSettings.setViewFor", count: 0, regions: { 0: { startLoc: { line: 254, col: 3 }, endLoc: { line: 256, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 255, col: 5 }, endLoc: { line: 256, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "AppSettings.folderView", count: 0, regions: { 0: { startLoc: { line: 260, col: 3 }, endLoc: { line: 263, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 261, col: 5 }, endLoc: { line: 263, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 262, col: 12 }, endLoc: { line: 262, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 25 }, 26: { name: "AppSettings.setFolderView", count: 0, regions: { 0: { startLoc: { line: 265, col: 3 }, endLoc: { line: 267, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 266, col: 5 }, endLoc: { line: 267, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 26 }, 27: { name: "AppSettings.setRemote", count: 0, regions: { 0: { startLoc: { line: 272, col: 3 }, endLoc: { line: 274, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 273, col: 5 }, endLoc: { line: 274, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 27 }, 28: { name: "AppSettings.applyRemote", count: 0, regions: { 0: { startLoc: { line: 280, col: 3 }, endLoc: { line: 305, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 282, col: 62 }, endLoc: { line: 286, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 288, col: 70 }, endLoc: { line: 292, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 294, col: 60 }, endLoc: { line: 297, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 299, col: 66 }, endLoc: { line: 304, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 282, col: 9 }, endLoc: { line: 282, col: 60 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 288, col: 9 }, endLoc: { line: 288, col: 68 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 294, col: 9 }, endLoc: { line: 294, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 299, col: 9 }, endLoc: { line: 299, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 28 }, 29: { name: "AppSettings.pushAll", count: 0, regions: { 0: { startLoc: { line: 308, col: 3 }, endLoc: { line: 313, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 309, col: 5 }, endLoc: { line: 313, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 29 }, 30: { name: "AppSettings.remoteValue", count: 0, regions: { 0: { startLoc: { line: 315, col: 3 }, endLoc: { line: 326, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 317, col: 31 }, endLoc: { line: 319, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 320, col: 9 }, endLoc: { line: 322, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 322, col: 7 }, endLoc: { line: 325, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 317, col: 9 }, endLoc: { line: 317, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 30 }, 31: { name: "AppSettings.push", count: 0, regions: { 0: { startLoc: { line: 328, col: 3 }, endLoc: { line: 338, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 330, col: 31 }, endLoc: { line: 332, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 333, col: 9 }, endLoc: { line: 335, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 335, col: 7 }, endLoc: { line: 337, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 330, col: 9 }, endLoc: { line: 330, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 31 }, 32: { name: "AppSettings.pushIfMissing", count: 0, regions: { 0: { startLoc: { line: 340, col: 3 }, endLoc: { line: 344, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 341, col: 88 }, endLoc: { line: 343, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 341, col: 9 }, endLoc: { line: 341, col: 86 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 32 }, 33: { name: "AppSettings.read", count: 0, regions: { 0: { startLoc: { line: 346, col: 3 }, endLoc: { line: 356, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 348, col: 30 }, endLoc: { line: 350, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 351, col: 9 }, endLoc: { line: 353, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 353, col: 7 }, endLoc: { line: 355, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 348, col: 9 }, endLoc: { line: 348, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 33 }, 34: { name: "AppSettings.write", count: 0, regions: { 0: { startLoc: { line: 358, col: 3 }, endLoc: { line: 369, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 360, col: 30 }, endLoc: { line: 362, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 363, col: 9 }, endLoc: { line: 366, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 366, col: 7 }, endLoc: { line: 368, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 360, col: 9 }, endLoc: { line: 360, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 34 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 6, 4: 7, 5: 8, 6: 9, 7: 12, 8: 14, 9: 16, 10: 18, 11: 21, 12: 22, 13: 23, 14: 25, 15: 26, 16: 27, 17: 28, 18: 29, 19: 30, 20: 31, 21: 32, 22: 35, 23: 38, 24: 39, 25: 40, 26: 45, 27: 46, 28: 47, 29: 51, 30: 52, 31: 53, 32: 54, 33: 55, 34: 58, 35: 59, 36: 62, 37: 63, 38: 66, 39: 67, 40: 70, 41: 71, 42: 80, 43: 81, 44: 82, 45: 83, 46: 84, 47: 85, 48: 86, 49: 87, 50: 90, 51: 91, 52: 92, 53: 93, 54: 94, 55: 95, 56: 96, 57: 97, 58: 98, 59: 99, 60: 100, 61: 101, 62: 102, 63: 103, 64: 104, 65: 106, 66: 107, 67: 108, 68: 113, 69: 114, 70: 117, 71: 118, 72: 119, 73: 120, 74: 121, 75: 125, 76: 126, 77: 127, 78: 128, 79: 129, 80: 130, 81: 131, 82: 132, 83: 136, 84: 137, 85: 138, 86: 139, 87: 140, 88: 141, 89: 142, 90: 144, 91: 145, 92: 146, 93: 147, 94: 149, 95: 150, 96: 151, 97: 152, 98: 153, 99: 154, 100: 161, 101: 162, 102: 165, 103: 166, 104: 167, 105: 168, 106: 169, 107: 174, 108: 175, 109: 178, 110: 179, 111: 180, 112: 181, 113: 182, 114: 184, 115: 188, 116: 189, 117: 190, 118: 192, 119: 193, 120: 194, 121: 195, 122: 200, 123: 201, 124: 202, 125: 204, 126: 205, 127: 206, 128: 207, 129: 211, 130: 212, 131: 213, 132: 214, 133: 215, 134: 219, 135: 220, 136: 221, 137: 222, 138: 223, 139: 224, 140: 225, 141: 228, 142: 229, 143: 230, 144: 231, 145: 233, 146: 238, 147: 239, 148: 242, 149: 243, 150: 244, 151: 245, 152: 249, 153: 250, 154: 251, 155: 254, 156: 255, 157: 260, 158: 261, 159: 262, 160: 265, 161: 266, 162: 272, 163: 273, 164: 280, 165: 281, 166: 282, 167: 283, 168: 284, 169: 285, 170: 287, 171: 288, 172: 289, 173: 290, 174: 291, 175: 293, 176: 294, 177: 295, 178: 296, 179: 298, 180: 299, 181: 300, 182: 301, 183: 302, 184: 303, 185: 308, 186: 309, 187: 310, 188: 311, 189: 312, 190: 315, 191: 316, 192: 317, 193: 318, 194: 320, 195: 321, 196: 322, 197: 323, 198: 324, 199: 328, 200: 329, 201: 330, 202: 331, 203: 333, 204: 334, 205: 335, 206: 336, 207: 340, 208: 341, 209: 342, 210: 346, 211: 347, 212: 348, 213: 349, 214: 351, 215: 352, 216: 353, 217: 354, 218: 358, 219: 359, 220: 360, 221: 361, 222: 363, 223: 364, 224: 365, 225: 366, 226: 367 } });
/** UI-07 `ui.theme`, without Paper until M9. */
export type ThemeChoice = 'system' | 'light' | 'dark';
/** `ui.theme.darkPages`. */
export type DarkPagesChoice = 'paper' | 'tinted';
/** The in-app language override; 'system' follows the device. */
export type LanguageChoice = 'system' | 'en' | 'nl' | 'ar';
/** MD-01 views. */
export type NoteView = 'live' | 'source' | 'reading';
/** View and sort of one folder (ORG-04). */
export class FolderView {
    grid: boolean = true;
    sort: SortOrder = { field: 'name', ascending: true, foldersFirst: true };
    static decode(value: string): FolderView {
        bjccovmvpno386.instrumentFunction(0);
        const view = new FolderView();
        const parts = value.split('|');
        if (parts.length === 4) {
            bjccovmvpno386.instrumentBranch(0, 0, true);
            bjccovmvpno386.instrumentRegion(0, 1);
            view.grid = parts[0] === 'grid';
            const field = parts[1];
            if (field === 'name' || field === 'modified' || field === 'created' || field === 'size' || field === 'kind') {
                bjccovmvpno386.instrumentBranch(0, 1, true);
                bjccovmvpno386.instrumentRegion(0, 2);
                view.sort = { field: field as SortField, ascending: parts[2] === '1', foldersFirst: parts[3] === '1' };
            }
            else {
                bjccovmvpno386.instrumentBranch(0, 1, false);
            }
        }
        else {
            bjccovmvpno386.instrumentBranch(0, 0, false);
        }
        bjccovmvpno386.instrumentRegion(0, 3);
        return view;
    }
    encode(): string {
        bjccovmvpno386.instrumentFunction(1);
        bjccovmvpno386.instrumentRegion(1, 1);
        return `${this.grid ? (bjccovmvpno386.instrumentBranch(1, 0, true), 'grid') : (bjccovmvpno386.instrumentBranch(1, 0, false), 'list')}|${this.sort.field}|${this.sort.ascending ? (bjccovmvpno386.instrumentBranch(1, 1, true), 1) : (bjccovmvpno386.instrumentBranch(1, 1, false), 0)}|` +
            `${this.sort.foldersFirst ? (bjccovmvpno386.instrumentBranch(1, 2, true), 1) : (bjccovmvpno386.instrumentBranch(1, 2, false), 0)}`;
    }
}
/** Synced settings (SYN-10) as AppSettings sees them: JSON strings by key. */
export interface SettingsRemote {
    get(key: string): string | undefined;
    set(key: string, value: string): void;
}
/** Keys in the synced settings document, shared with the iPad and Android apps. */
export class SyncedKeys {
    static readonly THEME: string = 'theme';
    static readonly LANGUAGE: string = 'language';
    static readonly DARK_PAGES: string = 'darkPages';
    static readonly NOTE_VIEW: string = 'editor.mode';
}
function isTheme(v: string): boolean {
    bjccovmvpno386.instrumentFunction(4);
    bjccovmvpno386.instrumentRegion(4, 1);
    return v === 'system' || v === 'light' || v === 'dark';
}
function isLanguage(v: string): boolean {
    bjccovmvpno386.instrumentFunction(5);
    bjccovmvpno386.instrumentRegion(5, 1);
    return v === 'system' || v === 'en' || v === 'nl' || v === 'ar';
}
function isDarkPages(v: string): boolean {
    bjccovmvpno386.instrumentFunction(6);
    bjccovmvpno386.instrumentRegion(6, 1);
    return v === 'paper' || v === 'tinted';
}
function isNoteView(v: string): boolean {
    bjccovmvpno386.instrumentFunction(7);
    bjccovmvpno386.instrumentRegion(7, 1);
    return v === 'live' || v === 'source' || v === 'reading';
}
/**
 * Settings kept on this device in app preferences, and, once the library syncs, in the synced
 * settings (SYN-10) as well. The local copy is the fallback: it is what the app starts with and
 * what it keeps when sync is off. Applies the theme and the language as they change and
 * publishes what screens need in AppStorage.
 */
export class AppSettings {
    private static remote: SettingsRemote | undefined = undefined;
    private static store: preferences.Preferences | undefined = undefined;
    private static appContext: common.ApplicationContext | undefined = undefined;
    private static themeChoice: ThemeChoice = 'system';
    private static darkPagesChoice: DarkPagesChoice = 'paper';
    private static languageChoice: LanguageChoice = 'system';
    private static noteView: NoteView = 'live';
    /** Reads the settings and applies theme and language. Call before the first page loads. */
    static init(context: common.UIAbilityContext): void {
        bjccovmvpno386.instrumentFunction(8);
        AppSettings.appContext = context.getApplicationContext();
        try {
            bjccovmvpno386.instrumentRegion(8, 1);
            const store = preferences.getPreferencesSync(context, { name: 'app' });
            AppSettings.store = store;
            const theme = store.getSync('ui.theme', 'system') as string;
            AppSettings.themeChoice = theme === 'light' || theme === 'dark' ? (bjccovmvpno386.instrumentBranch(8, 0, true), theme as ThemeChoice) : (bjccovmvpno386.instrumentBranch(8, 0, false), 'system');
            const pages = store.getSync('ui.theme.darkPages', 'paper') as string;
            AppSettings.darkPagesChoice = pages === 'tinted' ? (bjccovmvpno386.instrumentBranch(8, 1, true), 'tinted') : (bjccovmvpno386.instrumentBranch(8, 1, false), 'paper');
            const lang = store.getSync('ui.language', 'system') as string;
            AppSettings.languageChoice = lang === 'en' || lang === 'nl' || lang === 'ar' ? (bjccovmvpno386.instrumentBranch(8, 2, true), lang as LanguageChoice) : (bjccovmvpno386.instrumentBranch(8, 2, false), 'system');
            const view = store.getSync('md.defaultView', 'live') as string;
            AppSettings.noteView = view === 'source' || view === 'reading' ? (bjccovmvpno386.instrumentBranch(8, 3, true), view as NoteView) : (bjccovmvpno386.instrumentBranch(8, 3, false), 'live');
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(8, 2);
            hilog.warn(0x0000, 'Inkstead', 'app preferences unavailable: %{public}s', JSON.stringify(e));
        }
        bjccovmvpno386.instrumentRegion(8, 3);
        AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, AppSettings.darkPagesChoice === 'tinted');
        AppSettings.applyTheme();
        AppSettings.applyLanguage();
    }
    // Theme
    static theme(): ThemeChoice {
        bjccovmvpno386.instrumentFunction(9);
        bjccovmvpno386.instrumentRegion(9, 1);
        return AppSettings.themeChoice;
    }
    static setTheme(choice: ThemeChoice): void {
        bjccovmvpno386.instrumentFunction(10);
        bjccovmvpno386.instrumentRegion(10, 1);
        AppSettings.themeChoice = choice;
        AppSettings.write('ui.theme', choice);
        AppSettings.push(SyncedKeys.THEME, choice);
        AppSettings.applyTheme();
    }
    /** The color mode the app shows: the forced one, or the system's. */
    static effectiveColorMode(systemMode: number): number {
        bjccovmvpno386.instrumentFunction(11);
        switch (AppSettings.themeChoice) {
            case 'light':
                bjccovmvpno386.instrumentBranch(11, 0, true);
                bjccovmvpno386.instrumentRegion(11, 1);
                return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
            case 'dark':
                bjccovmvpno386.instrumentBranch(11, 1, true);
                bjccovmvpno386.instrumentRegion(11, 2);
                return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
            default:
                bjccovmvpno386.instrumentBranch(11, 2, true);
                bjccovmvpno386.instrumentRegion(11, 3);
                return systemMode;
        }
    }
    private static applyTheme(): void {
        bjccovmvpno386.instrumentFunction(12);
        const ctx = AppSettings.appContext;
        let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
        if (AppSettings.themeChoice === 'light') {
            bjccovmvpno386.instrumentBranch(12, 0, true);
            bjccovmvpno386.instrumentRegion(12, 1);
            mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
        }
        else {
            bjccovmvpno386.instrumentBranch(12, 0, false);
            bjccovmvpno386.instrumentRegion(12, 2);
            if (AppSettings.themeChoice === 'dark') {
                bjccovmvpno386.instrumentBranch(12, 1, true);
                bjccovmvpno386.instrumentRegion(12, 3);
                mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
            }
            else {
                bjccovmvpno386.instrumentBranch(12, 1, false);
            }
        }
        try {
            bjccovmvpno386.instrumentRegion(12, 4);
            ctx?.setColorMode(mode);
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(12, 5);
            hilog.warn(0x0000, 'Inkstead', 'setColorMode failed: %{public}s', JSON.stringify(e));
        }
        if (mode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
            bjccovmvpno386.instrumentBranch(12, 2, true);
            bjccovmvpno386.instrumentRegion(12, 6);
            AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, mode);
        }
        else {
            bjccovmvpno386.instrumentBranch(12, 2, false);
            bjccovmvpno386.instrumentRegion(12, 7);
            const system = AppStorage.get<number>(AppKeys.SYSTEM_COLOR_MODE);
            if (system !== undefined) {
                bjccovmvpno386.instrumentBranch(12, 3, true);
                bjccovmvpno386.instrumentRegion(12, 8);
                AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, system);
            }
            else {
                bjccovmvpno386.instrumentBranch(12, 3, false);
            }
        }
    }
    // Pages in dark theme (PAG-23)
    static darkPages(): DarkPagesChoice {
        bjccovmvpno386.instrumentFunction(13);
        bjccovmvpno386.instrumentRegion(13, 1);
        return AppSettings.darkPagesChoice;
    }
    static setDarkPages(choice: DarkPagesChoice): void {
        bjccovmvpno386.instrumentFunction(14);
        bjccovmvpno386.instrumentRegion(14, 1);
        AppSettings.darkPagesChoice = choice;
        AppSettings.write('ui.theme.darkPages', choice);
        AppSettings.push(SyncedKeys.DARK_PAGES, choice);
        AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, choice === 'tinted');
    }
    // Language (UI-08)
    static language(): LanguageChoice {
        bjccovmvpno386.instrumentFunction(15);
        bjccovmvpno386.instrumentRegion(15, 1);
        return AppSettings.languageChoice;
    }
    static setLanguage(choice: LanguageChoice): void {
        bjccovmvpno386.instrumentFunction(16);
        bjccovmvpno386.instrumentRegion(16, 1);
        AppSettings.languageChoice = choice;
        AppSettings.write('ui.language', choice);
        AppSettings.push(SyncedKeys.LANGUAGE, choice);
        AppSettings.applyLanguage();
        // Index rebuilds its tree when this changes, so every $r() string is looked up again.
        AppStorage.setOrCreate<number>(AppKeys.LANGUAGE_EPOCH, (AppStorage.get<number>(AppKeys.LANGUAGE_EPOCH) ?? 0) + 1);
    }
    /** The language tag the app shows, for example "ar" or "nl-NL". */
    static languageTag(): string {
        bjccovmvpno386.instrumentFunction(17);
        if (AppSettings.languageChoice !== 'system') {
            bjccovmvpno386.instrumentBranch(17, 0, true);
            bjccovmvpno386.instrumentRegion(17, 1);
            return AppSettings.languageChoice;
        }
        else {
            bjccovmvpno386.instrumentBranch(17, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(17, 2);
            return i18n.System.getSystemLanguage();
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(17, 3);
            return 'en';
        }
    }
    /** Locale for dates and numbers: the system locale unless the app language is overridden. */
    static localeTag(): string {
        bjccovmvpno386.instrumentFunction(18);
        if (AppSettings.languageChoice !== 'system') {
            bjccovmvpno386.instrumentBranch(18, 0, true);
            bjccovmvpno386.instrumentRegion(18, 1);
            return AppSettings.languageChoice;
        }
        else {
            bjccovmvpno386.instrumentBranch(18, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(18, 2);
            return i18n.System.getSystemLocale();
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(18, 3);
            return 'en';
        }
    }
    static isRtl(): boolean {
        bjccovmvpno386.instrumentFunction(19);
        try {
            bjccovmvpno386.instrumentRegion(19, 1);
            return i18n.isRTL(AppSettings.languageTag());
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(19, 2);
            return AppSettings.languageTag().startsWith('ar');
        }
    }
    private static applyLanguage(): void {
        bjccovmvpno386.instrumentFunction(20);
        let tag = AppSettings.languageChoice as string;
        if (AppSettings.languageChoice === 'system') {
            bjccovmvpno386.instrumentBranch(20, 0, true);
            bjccovmvpno386.instrumentRegion(20, 1);
            try {
                bjccovmvpno386.instrumentRegion(20, 2);
                tag = i18n.System.getSystemLanguage();
            }
            catch (e) {
                bjccovmvpno386.instrumentRegion(20, 3);
                tag = 'en';
            }
        }
        else {
            bjccovmvpno386.instrumentBranch(20, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(20, 4);
            i18n.System.setAppPreferredLanguage(tag);
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(20, 5);
            hilog.warn(0x0000, 'Inkstead', 'setAppPreferredLanguage failed: %{public}s', JSON.stringify(e));
        }
        bjccovmvpno386.instrumentRegion(20, 6);
        AppStorage.setOrCreate<boolean>(AppKeys.RTL, AppSettings.isRtl());
    }
    // Markdown
    static defaultNoteView(): NoteView {
        bjccovmvpno386.instrumentFunction(21);
        bjccovmvpno386.instrumentRegion(21, 1);
        return AppSettings.noteView;
    }
    static setDefaultNoteView(view: NoteView): void {
        bjccovmvpno386.instrumentFunction(22);
        bjccovmvpno386.instrumentRegion(22, 1);
        AppSettings.noteView = view;
        AppSettings.write('md.defaultView', view);
        AppSettings.push(SyncedKeys.NOTE_VIEW, view);
    }
    /** The view last used for a note, else the default (MD-01). */
    static viewFor(path: string): NoteView {
        bjccovmvpno386.instrumentFunction(23);
        bjccovmvpno386.instrumentRegion(23, 1);
        const v = AppSettings.read(`md.view.${path}`, '');
        return v === 'live' || v === 'source' || v === 'reading' ? (bjccovmvpno386.instrumentBranch(23, 0, true), v as NoteView) : (bjccovmvpno386.instrumentBranch(23, 0, false), AppSettings.noteView);
    }
    static setViewFor(path: string, view: NoteView): void {
        bjccovmvpno386.instrumentFunction(24);
        bjccovmvpno386.instrumentRegion(24, 1);
        AppSettings.write(`md.view.${path}`, view);
    }
    // Folder views (ORG-04): remembered per folder path in app-local settings for now.
    static folderView(path: string): FolderView {
        bjccovmvpno386.instrumentFunction(25);
        bjccovmvpno386.instrumentRegion(25, 1);
        const v = AppSettings.read(`folders.${path}.view`, '');
        return v.length > 0 ? (bjccovmvpno386.instrumentBranch(25, 0, true), FolderView.decode(v)) : (bjccovmvpno386.instrumentBranch(25, 0, false), new FolderView());
    }
    static setFolderView(path: string, view: FolderView): void {
        bjccovmvpno386.instrumentFunction(26);
        bjccovmvpno386.instrumentRegion(26, 1);
        AppSettings.write(`folders.${path}.view`, view.encode());
    }
    // Synced settings
    /** Set by SyncCenter when the library syncs; undefined keeps everything local. */
    static setRemote(remote: SettingsRemote | undefined): void {
        bjccovmvpno386.instrumentFunction(27);
        bjccovmvpno386.instrumentRegion(27, 1);
        AppSettings.remote = remote;
    }
    /**
     * Takes over the synced values that differ from the local ones and applies them. Unknown or
     * malformed values are ignored, so a newer app on another device cannot break this one.
     */
    static applyRemote(): void {
        bjccovmvpno386.instrumentFunction(28);
        const theme = AppSettings.remoteValue(SyncedKeys.THEME);
        if (isTheme(theme) && theme !== AppSettings.themeChoice) {
            bjccovmvpno386.instrumentBranch(28, 0, true);
            bjccovmvpno386.instrumentRegion(28, 1);
            AppSettings.themeChoice = theme as ThemeChoice;
            AppSettings.write('ui.theme', theme);
            AppSettings.applyTheme();
        }
        else {
            bjccovmvpno386.instrumentBranch(28, 0, false);
        }
        const pages = AppSettings.remoteValue(SyncedKeys.DARK_PAGES);
        if (isDarkPages(pages) && pages !== AppSettings.darkPagesChoice) {
            bjccovmvpno386.instrumentBranch(28, 1, true);
            bjccovmvpno386.instrumentRegion(28, 2);
            AppSettings.darkPagesChoice = pages as DarkPagesChoice;
            AppSettings.write('ui.theme.darkPages', pages);
            AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, pages === 'tinted');
        }
        else {
            bjccovmvpno386.instrumentBranch(28, 1, false);
        }
        const view = AppSettings.remoteValue(SyncedKeys.NOTE_VIEW);
        if (isNoteView(view) && view !== AppSettings.noteView) {
            bjccovmvpno386.instrumentBranch(28, 2, true);
            bjccovmvpno386.instrumentRegion(28, 3);
            AppSettings.noteView = view as NoteView;
            AppSettings.write('md.defaultView', view);
        }
        else {
            bjccovmvpno386.instrumentBranch(28, 2, false);
        }
        const lang = AppSettings.remoteValue(SyncedKeys.LANGUAGE);
        if (isLanguage(lang) && lang !== AppSettings.languageChoice) {
            bjccovmvpno386.instrumentBranch(28, 3, true);
            bjccovmvpno386.instrumentRegion(28, 4);
            AppSettings.languageChoice = lang as LanguageChoice;
            AppSettings.write('ui.language', lang);
            AppSettings.applyLanguage();
            AppStorage.setOrCreate<number>(AppKeys.LANGUAGE_EPOCH, (AppStorage.get<number>(AppKeys.LANGUAGE_EPOCH) ?? 0) + 1);
        }
        else /** Writes every local value to the synced settings that has none there yet (first device). */ {
            bjccovmvpno386.instrumentBranch(28, 3, false);
        }
    }
    /** Writes every local value to the synced settings that has none there yet (first device). */
    static pushAll(): void {
        bjccovmvpno386.instrumentFunction(29);
        bjccovmvpno386.instrumentRegion(29, 1);
        AppSettings.pushIfMissing(SyncedKeys.THEME, AppSettings.themeChoice);
        AppSettings.pushIfMissing(SyncedKeys.DARK_PAGES, AppSettings.darkPagesChoice);
        AppSettings.pushIfMissing(SyncedKeys.NOTE_VIEW, AppSettings.noteView);
        AppSettings.pushIfMissing(SyncedKeys.LANGUAGE, AppSettings.languageChoice);
    }
    private static remoteValue(key: string): string {
        bjccovmvpno386.instrumentFunction(30);
        const remote = AppSettings.remote;
        if (remote === undefined) {
            bjccovmvpno386.instrumentBranch(30, 0, true);
            bjccovmvpno386.instrumentRegion(30, 1);
            return '';
        }
        else {
            bjccovmvpno386.instrumentBranch(30, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(30, 2);
            return jsonString(remote.get(key));
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(30, 3);
            hilog.warn(0x0000, 'Inkstead', 'synced setting %{public}s unreadable: %{public}s', key, JSON.stringify(e));
            return '';
        }
    }
    private static push(key: string, value: string): void {
        bjccovmvpno386.instrumentFunction(31);
        const remote = AppSettings.remote;
        if (remote === undefined) {
            bjccovmvpno386.instrumentBranch(31, 0, true);
            bjccovmvpno386.instrumentRegion(31, 1);
            return;
        }
        else {
            bjccovmvpno386.instrumentBranch(31, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(31, 2);
            remote.set(key, JSON.stringify(value));
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(31, 3);
            hilog.warn(0x0000, 'Inkstead', 'synced setting %{public}s not written: %{public}s', key, JSON.stringify(e));
        }
    }
    private static pushIfMissing(key: string, value: string): void {
        bjccovmvpno386.instrumentFunction(32);
        if (AppSettings.remote !== undefined && AppSettings.remoteValue(key).length === 0) {
            bjccovmvpno386.instrumentBranch(32, 0, true);
            bjccovmvpno386.instrumentRegion(32, 1);
            AppSettings.push(key, value);
        }
        else {
            bjccovmvpno386.instrumentBranch(32, 0, false);
        }
    }
    private static read(key: string, fallback: string): string {
        bjccovmvpno386.instrumentFunction(33);
        const store = AppSettings.store;
        if (store === undefined) {
            bjccovmvpno386.instrumentBranch(33, 0, true);
            bjccovmvpno386.instrumentRegion(33, 1);
            return fallback;
        }
        else {
            bjccovmvpno386.instrumentBranch(33, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(33, 2);
            return store.getSync(key, fallback) as string;
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(33, 3);
            return fallback;
        }
    }
    private static write(key: string, value: preferences.ValueType): void {
        bjccovmvpno386.instrumentFunction(34);
        const store = AppSettings.store;
        if (store === undefined) {
            bjccovmvpno386.instrumentBranch(34, 0, true);
            bjccovmvpno386.instrumentRegion(34, 1);
            return;
        }
        else {
            bjccovmvpno386.instrumentBranch(34, 0, false);
        }
        try {
            bjccovmvpno386.instrumentRegion(34, 2);
            store.putSync(key, value);
            store.flush();
        }
        catch (e) {
            bjccovmvpno386.instrumentRegion(34, 3);
            hilog.warn(0x0000, 'Inkstead', 'preferences write failed: %{public}s', JSON.stringify(e));
        }
    }
}
